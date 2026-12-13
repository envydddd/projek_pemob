from sqladmin.authentication import AuthenticationBackend
from sqlalchemy import select
from starlette.requests import Request

from app.database import SessionLocal
from app.models import User, UserRole
from app.services.auth_service import verify_password


class AdminAuth(AuthenticationBackend):
    """Login SQLAdmin: hanya user dengan role ADMIN yang aktif dan password benar.

    Pelanggan biasa (role customer) TIDAK bisa masuk walau akunnya valid.
    """

    async def login(self, request: Request) -> bool:
        form = await request.form()
        email = str(form.get("username", "")).strip().lower()
        password = str(form.get("password", ""))
        with SessionLocal() as db:
            user = db.scalar(select(User).where(User.email == email))
            if (user and user.is_active and user.role == UserRole.ADMIN
                    and verify_password(password, user.password_hash)):
                request.session.update({"admin_id": user.id})
                return True
        return False

    async def logout(self, request: Request) -> bool:
        request.session.clear()
        return True

    async def authenticate(self, request: Request) -> bool:
        admin_id = request.session.get("admin_id")
        if not admin_id:
            return False
        # Cek ulang ke database di setiap request: admin yang dinonaktifkan langsung kehilangan akses.
        with SessionLocal() as db:
            user = db.get(User, admin_id)
            return bool(user and user.is_active and user.role == UserRole.ADMIN)
