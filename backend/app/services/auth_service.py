import logging
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import settings
from app.models import User, UserRole
from app.services.errors import AppError

logger = logging.getLogger("app.auth")
JWT_ALGORITHM = "HS256"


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


# ---------- login ----------
def login_with_password(db: Session, email: str, password: str) -> User:
    user = db.scalar(select(User).where(User.email == email.strip().lower()))
    if not user or not user.is_active or not verify_password(password, user.password_hash):
        raise AppError("Email atau password salah.")
    return user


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
    """Cari/buat user dari data Google yang SUDAH diverifikasi."""
    sub = info["sub"]
    email = info["email"].strip().lower()
    user = db.scalar(select(User).where(User.google_sub == sub))
    if user is None:
        user = db.scalar(select(User).where(User.email == email))
        if user is None:
            user = User(name=info.get("name") or email.split("@")[0], email=email,
                        google_sub=sub, role=UserRole.CUSTOMER)
            db.add(user)
        else:
            user.google_sub = sub  # akun lama dengan email sama -> tautkan ke Google
    if not user.is_active:
        raise AppError("Akun Anda dinonaktifkan. Hubungi admin.")
    db.commit()
    return user
