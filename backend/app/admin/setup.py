from pathlib import Path

from fastapi import FastAPI
from sqladmin import Admin

from app.admin.auth import AdminAuth
from app.admin.views import (BookingAdmin, DashboardView, FloorAdmin, PaymentAdmin, TableAdmin, UserAdmin)
from app.config import settings
from app.database import engine


def setup_admin(app: FastAPI) -> Admin:
    admin = Admin(
        app,
        engine,
        title="Admin Booking Billiard",
        base_url="/admin",
        authentication_backend=AdminAuth(secret_key=settings.session_secret),
        templates_dir=str(Path(__file__).parent / "templates"),
    )
    admin.add_view(DashboardView)
    admin.add_view(FloorAdmin)
    admin.add_view(TableAdmin)
    admin.add_view(BookingAdmin)
    admin.add_view(PaymentAdmin)
    admin.add_view(UserAdmin)
    return admin
