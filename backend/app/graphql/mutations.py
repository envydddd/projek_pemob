import datetime as dt

import strawberry
from sqlalchemy import select
from starlette.concurrency import run_in_threadpool
from strawberry.types import Info

from app.graphql import types as T
from app.graphql.context import IsAuthenticated
from app.models import PaymentMethod, User
from app.services import auth_service, booking_service
from app.services.errors import AppError


@strawberry.input
class CreateBookingInput:
    table_id: int
    date: dt.date
    start_hour: int
    duration_hours: int
    method: T.PaymentMethodEnum
    phone: str


@strawberry.type
class Mutation:
    @strawberry.mutation
    async def login_with_google(self, info: Info, id_token: str) -> T.AuthPayload:
        ctx = info.context
        google_info = await run_in_threadpool(auth_service.verify_google_token, id_token)
        user = await run_in_threadpool(auth_service.login_with_google_info, ctx.db, google_info)
        return T.AuthPayload(token=auth_service.create_access_token(user), user=T.to_user(user))

    @strawberry.mutation
    async def login_with_password(self, info: Info, email: str, password: str) -> T.AuthPayload:
        ctx = info.context
        user = await run_in_threadpool(auth_service.login_with_password, ctx.db, email, password)
        return T.AuthPayload(token=auth_service.create_access_token(user), user=T.to_user(user))

    @strawberry.mutation
    async def register_with_password(self, info: Info, name: str, email: str, password: str) -> T.AuthPayload:
        """Daftar akun pelanggan baru dengan email + password, sekaligus langsung login."""
        ctx = info.context
        user = await run_in_threadpool(auth_service.register_with_password, ctx.db, name, email, password)
        return T.AuthPayload(token=auth_service.create_access_token(user), user=T.to_user(user))

    @strawberry.mutation(permission_classes=[IsAuthenticated])
    def refresh_session(self, info: Info) -> T.AuthPayload:
        """Menerbitkan token baru (masa berlaku diperpanjang) untuk pengguna yang tokennya masih valid.
        Dipanggil aplikasi setiap dibuka agar pengguna tidak logout otomatis."""
        user = info.context.user
        return T.AuthPayload(token=auth_service.create_access_token(user), user=T.to_user(user))

    @strawberry.mutation(permission_classes=[IsAuthenticated])
    def update_profile(self, info: Info, name: str | None = None, phone: str | None = None) -> T.UserType:
        ctx = info.context
        user: User = ctx.db.scalar(select(User).where(User.id == ctx.user.id))
        if name is not None:
            name = name.strip()
            if not 2 <= len(name) <= 100:
                raise AppError("Nama harus 2-100 karakter.")
            user.name = name
        if phone is not None:
            import re
            cleaned = re.sub(r"[\s\-()]", "", phone)
            if cleaned and not re.match(r"^\+?\d{8,15}$", cleaned):
                raise AppError("Nomor WhatsApp tidak valid (8-15 digit).")
            user.phone = cleaned or None
        ctx.db.commit()
        return T.to_user(user)

    @strawberry.mutation(permission_classes=[IsAuthenticated])
    async def create_booking(self, info: Info, input: CreateBookingInput) -> T.BookingType:
        ctx = info.context
        booking = await run_in_threadpool(
            lambda: booking_service.create_booking(
                ctx.db, ctx.user, table_id=input.table_id, day=input.date, start_hour=input.start_hour,
                duration_hours=input.duration_hours, method=PaymentMethod(input.method.value.lower()),
                phone=input.phone))
        return T.to_booking(booking)

    @strawberry.mutation(permission_classes=[IsAuthenticated])
    async def cancel_booking(self, info: Info, id: int) -> T.BookingType:
        ctx = info.context
        booking = await run_in_threadpool(booking_service.cancel_booking, ctx.db, ctx.user, id)
        return T.to_booking(booking)

    @strawberry.mutation(permission_classes=[IsAuthenticated])
    async def sync_payment(self, info: Info, booking_id: int) -> T.BookingType:
        """Minta backend menanyakan status resmi ke Midtrans (status TIDAK diterima dari aplikasi)."""
        ctx = info.context
        booking = await run_in_threadpool(booking_service.sync_payment, ctx.db, ctx.user, booking_id)
        return T.to_booking(booking)
