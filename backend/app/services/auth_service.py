import logging
import re
import threading
import time
from collections import defaultdict, deque
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import settings
from app.models import User, UserRole
from app.services.errors import AppError

logger = logging.getLogger("app.auth")
JWT_ALGORITHM = "HS256"
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


# ---------- password ----------
def hash_password(plain: str) -> str:
    return bcrypt.hashpw(plain.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def verify_password(plain: str, hashed: str | None) -> bool:
    if not hashed:
        return False
    try:
        return bcrypt.checkpw(plain.encode("utf-8"), hashed.encode("utf-8"))
    except ValueError:
        return False


# ---------- JWT ----------
def create_access_token(user: User) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user.id),
        "role": user.role.value,
        "iat": now,
        "exp": now + timedelta(minutes=settings.jwt_expire_minutes),
    }
    return jwt.encode(payload, settings.jwt_secret, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str) -> int | None:
    try:
        payload = jwt.decode(token, settings.jwt_secret, algorithms=[JWT_ALGORITHM])
        return int(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        return None


# ---------- pembatas percobaan login gagal ----------
class LoginThrottle:
    """Menolak sementara login password setelah terlalu banyak percobaan gagal untuk satu email.

    Disimpan di memori proses (cukup untuk satu proses uvicorn; hilang saat server restart).
    """

    def __init__(self) -> None:
        self._fails: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def _prune(self, key: str, now: float) -> deque[float]:
        window = settings.login_lock_minutes * 60
        q = self._fails[key]
        while q and now - q[0] > window:
            q.popleft()
        return q

    def check(self, key: str) -> None:
        with self._lock:
            if len(self._prune(key, time.monotonic())) >= settings.login_max_attempts:
                raise AppError(f"Terlalu banyak percobaan login gagal. Coba lagi dalam "
                               f"{settings.login_lock_minutes} menit.")

    def fail(self, key: str) -> None:
        with self._lock:
            self._prune(key, time.monotonic()).append(time.monotonic())

    def reset(self, key: str) -> None:
        with self._lock:
            self._fails.pop(key, None)


throttle = LoginThrottle()


# ---------- validasi ----------
def clean_email(email: str) -> str:
    email = (email or "").strip().lower()
    if len(email) > 190 or not EMAIL_RE.match(email):
        raise AppError("Format email tidak valid.")
    return email


def validate_password(password: str) -> None:
    if len(password or "") < 8:
        raise AppError("Password minimal 8 karakter.")
    if len(password.encode("utf-8")) > 72:   # batas bcrypt
        raise AppError("Password terlalu panjang (maksimal 72 karakter).")


# ---------- login / daftar dengan email + password ----------
def register_with_password(db: Session, name: str, email: str, password: str) -> User:
    name = (name or "").strip()
    if not 2 <= len(name) <= 100:
        raise AppError("Nama harus 2-100 karakter.")
    email = clean_email(email)
    validate_password(password)
    if db.scalar(select(User.id).where(User.email == email)) is not None:
        raise AppError("Email sudah terdaftar. Silakan masuk.")
    user = User(name=name, email=email, password_hash=hash_password(password),
                role=UserRole.CUSTOMER, is_active=True)
    db.add(user)
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise AppError("Email sudah terdaftar. Silakan masuk.") from exc
    return user


def login_with_password(db: Session, email: str, password: str) -> User:
    email = clean_email(email)
    throttle.check(email)
    user = db.scalar(select(User).where(User.email == email))
    if user is None or not user.is_active or not verify_password(password or "", user.password_hash):
        throttle.fail(email)
        if user is not None and user.is_active and not user.password_hash and user.google_sub:
            raise AppError("Akun ini terdaftar lewat Google. Masuk dengan tombol Google.")
        raise AppError("Email atau password salah.")
    throttle.reset(email)
    return user


# ---------- login Google ----------
def verify_google_token(token: str) -> dict:
    """Verifikasi ID token Google ke server Google (tanda tangan, kedaluwarsa, dan audience)."""
    if not settings.google_web_client_id:
        raise AppError("Login Google belum dikonfigurasi di server (GOOGLE_WEB_CLIENT_ID kosong).")
    try:
        info = google_id_token.verify_oauth2_token(
            token, google_requests.Request(), settings.google_web_client_id
        )
    except ValueError as exc:
        logger.warning("ID token Google ditolak: %s", exc)
        raise AppError("Token Google tidak valid. Silakan login ulang.") from exc
    if not info.get("email_verified"):
        raise AppError("Email Google belum terverifikasi.")
    return info


def login_with_google_info(db: Session, info: dict) -> User:
    """Cari/buat user dari data Google yang SUDAH diverifikasi.

    Akun baru dibuat OTOMATIS (role customer) sehingga langsung muncul di Admin Panel, menu Pengguna.
    """
    sub = info["sub"]
    email = info["email"].strip().lower()
    user = db.scalar(select(User).where(User.google_sub == sub))
    if user is None:
        user = db.scalar(select(User).where(User.email == email))
        if user is None:
            # is_active diisi eksplisit: nilai bawaan kolom baru terisi saat disimpan, padahal
            # pengecekan 'akun dinonaktifkan' di bawah dilakukan SEBELUM disimpan.
            user = User(name=info.get("name") or email.split("@")[0], email=email,
                        google_sub=sub, role=UserRole.CUSTOMER, is_active=True)
            db.add(user)
            logger.info("Akun baru dibuat dari Google: %s", email)
        else:
            if user.role == UserRole.CUSTOMER and user.password_hash and user.google_sub is None:
                # Anti pengambilalihan akun: pendaftaran password tidak memverifikasi kepemilikan email.
                # Google kini membuktikan siapa pemilik email ini, jadi password lama (yang bisa saja
                # dipasang orang lain) dihapus. Pemilik sah tetap masuk lewat Google.
                user.password_hash = None
                logger.warning("Password akun %s dihapus karena email terverifikasi lewat Google.", email)
            user.google_sub = sub
    if not user.is_active:
        raise AppError("Akun Anda dinonaktifkan. Hubungi admin.")
    db.commit()
    return user
