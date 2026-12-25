import logging

from sqladmin import BaseView, ModelView, action, expose
from sqlalchemy import func, select
from starlette.requests import Request
from starlette.responses import RedirectResponse

from app.database import SessionLocal
from app.models import (BilliardTable, Booking, BookingStatus, Floor, Payment, PaymentStatus, User, UserRole)
from app.services import booking_service
from app.services.auth_service import hash_password
from app.timeutil import now_local

logger = logging.getLogger("app.admin")


def _has_active_future_bookings(db, *, table_ids: list[int]) -> bool:
    if not table_ids:
        return False
    count = db.scalar(
        select(func.count()).select_from(Booking).where(
            Booking.table_id.in_(table_ids),
            Booking.status.in_([BookingStatus.PENDING, BookingStatus.PAID]),
            Booking.end_at > now_local(),
        )
    )
    return bool(count)


# ------------------------------------------------------------------ Lantai
class FloorAdmin(ModelView, model=Floor):
    name = "Lantai"
    name_plural = "Lantai"
    icon = "fa-solid fa-layer-group"
    column_list = [Floor.id, Floor.name, Floor.description, Floor.is_active, Floor.created_at]
    column_searchable_list = [Floor.name]
    column_sortable_list = [Floor.id, Floor.name, Floor.is_active]
    column_default_sort = [(Floor.id, False)]
    form_columns = [Floor.name, Floor.description, Floor.is_active]
    column_labels = {Floor.name: "Nama Lantai", Floor.description: "Deskripsi",
                     Floor.is_active: "Aktif", Floor.created_at: "Dibuat"}
    can_delete = False   # riwayat transaksi harus aman: nonaktifkan, jangan hapus

    async def on_model_change(self, data: dict, model: Floor, is_created: bool, request: Request) -> None:
        name = (data.get("name") or "").strip()
        if len(name) < 2:
            raise ValueError("Nama lantai minimal 2 karakter.")
        data["name"] = name
        if not is_created and data.get("is_active") is False and model.id:
            with SessionLocal() as db:
                ids = list(db.scalars(select(BilliardTable.id).where(BilliardTable.floor_id == model.id)))
                if _has_active_future_bookings(db, table_ids=ids):
                    raise ValueError("Lantai tidak bisa dinonaktifkan: masih ada reservasi aktif di mejanya. "
                                     "Batalkan reservasi tersebut dulu.")


# ------------------------------------------------------------------ Meja
class TableAdmin(ModelView, model=BilliardTable):
    name = "Meja"
    name_plural = "Meja"
    icon = "fa-solid fa-table-cells"
    column_list = [BilliardTable.id, BilliardTable.floor, BilliardTable.name, BilliardTable.description,
                   BilliardTable.price_per_hour, BilliardTable.is_active]
    column_searchable_list = [BilliardTable.name, BilliardTable.description]
    column_sortable_list = [BilliardTable.id, BilliardTable.name, BilliardTable.price_per_hour, BilliardTable.is_active]
    column_default_sort = [(BilliardTable.id, False)]
    form_columns = [BilliardTable.floor, BilliardTable.name, BilliardTable.description,
                    BilliardTable.specification, BilliardTable.stick_specification,
                    BilliardTable.price_per_hour, BilliardTable.is_active]
    column_labels = {BilliardTable.floor: "Lantai", BilliardTable.name: "Nama Meja",
                     BilliardTable.description: "Keterangan Lokasi",
                     BilliardTable.specification: "Spesifikasi Meja",
                     BilliardTable.stick_specification: "Spesifikasi Stik",
                     BilliardTable.price_per_hour: "Harga per Jam (Rp)", BilliardTable.is_active: "Aktif"}
    can_delete = False

    async def on_model_change(self, data: dict, model: BilliardTable, is_created: bool, request: Request) -> None:
        name = (data.get("name") or "").strip()
        if len(name) < 1:
            raise ValueError("Nama meja wajib diisi.")
        data["name"] = name
        price = data.get("price_per_hour")
        if price is None or int(price) < 1000:
            raise ValueError("Harga per jam minimal Rp 1.000.")
        if not is_created and data.get("is_active") is False and model.id:
            with SessionLocal() as db:
                if _has_active_future_bookings(db, table_ids=[model.id]):
                    raise ValueError("Meja tidak bisa dinonaktifkan: masih ada reservasi aktif. "
                                     "Batalkan reservasi tersebut dulu.")


# ------------------------------------------------------------------ User
class UserAdmin(ModelView, model=User):
    name = "Pengguna"
    name_plural = "Pengguna"
    icon = "fa-solid fa-users"
    column_list = [User.id, User.name, User.email, User.role, User.google_sub, User.password_hash,
                   User.phone, User.is_active, User.created_at]
    # Menampilkan CARA LOGIN tanpa pernah menampilkan hash password / ID Google
    column_formatters = {
        User.google_sub: lambda m, a: "Google" if m.google_sub else "-",
        User.password_hash: lambda m, a: "Ada" if m.password_hash else "-",
    }
    column_searchable_list = [User.name, User.email]
    column_sortable_list = [User.id, User.name, User.email, User.role, User.created_at]
    column_default_sort = [(User.id, True)]
    form_columns = [User.name, User.email, User.phone, User.role, User.is_active, User.password_hash]
    column_labels = {User.name: "Nama", User.phone: "No. WhatsApp", User.role: "Role", User.is_active: "Aktif",
                     User.google_sub: "Login via Google", User.password_hash: "Password",
                     User.created_at: "Dibuat"}
    # Label khusus untuk FORM (di daftar kolomnya cukup 'Password')
    form_args = {"password_hash": {"label": "Password (ketik teks biasa, otomatis di-hash)"}}
    can_delete = False

    async def on_model_change(self, data: dict, model: User, is_created: bool, request: Request) -> None:
        data["email"] = (data.get("email") or "").strip().lower()
        raw = data.get("password_hash")
        if raw and not str(raw).startswith("$2"):   # teks biasa -> hash; yang sudah bcrypt dibiarkan
            data["password_hash"] = hash_password(str(raw))
        elif not raw:
            data["password_hash"] = model.password_hash if not is_created else None
        role = data.get("role")
        role_value = role.value if hasattr(role, "value") else role
        if role_value == UserRole.ADMIN.value and not data.get("password_hash"):
            raise ValueError("Admin wajib punya password.")


# ------------------------------------------------------------------ Booking
def _selected_ids(request: Request) -> list[int]:
    return [int(p) for p in request.query_params.get("pks", "").split(",") if p.strip().isdigit()]


class BookingAdmin(ModelView, model=Booking):
    name = "Reservasi"
    name_plural = "Reservasi"
    icon = "fa-solid fa-calendar-check"
    column_list = [Booking.id, Booking.code, Booking.user, Booking.table, Booking.start_at, Booking.end_at,
                   Booking.total_amount, Booking.status, Booking.created_at]
    column_details_list = [Booking.id, Booking.code, Booking.user, Booking.table, Booking.start_at, Booking.end_at,
                           Booking.duration_hours, Booking.total_amount, Booking.customer_name,
                           Booking.customer_phone, Booking.status, Booking.payment, Booking.created_at,
                           Booking.updated_at]
    column_searchable_list = [Booking.code, Booking.customer_name, Booking.customer_phone]
    column_sortable_list = [Booking.id, Booking.start_at, Booking.total_amount, Booking.status, Booking.created_at]
    column_default_sort = [(Booking.id, True)]
    column_labels = {Booking.code: "Kode", Booking.user: "Pelanggan", Booking.table: "Meja",
                     Booking.start_at: "Mulai", Booking.end_at: "Selesai", Booking.total_amount: "Total (Rp)",
                     Booking.status: "Status", Booking.created_at: "Dibuat", Booking.payment: "Pembayaran"}
    can_create = False
    can_edit = False      # status diubah lewat aksi di bawah agar jadwal ikut dibebaskan dengan benar
    can_delete = False

    @action(name="mark-paid", label="Tandai Lunas (Cash)",
            confirmation_message="Tandai reservasi Cash terpilih sebagai LUNAS?",
            add_in_detail=True, add_in_list=True)
    async def mark_paid(self, request: Request):
        with SessionLocal() as db:
            for pk in _selected_ids(request):
                booking_service.admin_mark_paid(db, pk)
        return RedirectResponse(request.headers.get("Referer") or request.url_for("admin:list", identity=self.identity))

    @action(name="cancel-booking", label="Batalkan Reservasi",
            confirmation_message="Batalkan reservasi terpilih dan bebaskan jadwalnya?",
            add_in_detail=True, add_in_list=True)
    async def cancel_booking(self, request: Request):
        with SessionLocal() as db:
            for pk in _selected_ids(request):
                booking_service.admin_cancel(db, pk)
        return RedirectResponse(request.headers.get("Referer") or request.url_for("admin:list", identity=self.identity))


# ------------------------------------------------------------------ Payment
class PaymentAdmin(ModelView, model=Payment):
    name = "Pembayaran"
    name_plural = "Pembayaran"
    icon = "fa-solid fa-money-bill-wave"
    column_list = [Payment.id, Payment.midtrans_order_id, Payment.booking, Payment.method, Payment.amount,
                   Payment.status, Payment.payment_type, Payment.paid_at, Payment.created_at]
    column_details_list = [Payment.id, Payment.midtrans_order_id, Payment.booking, Payment.method, Payment.amount,
                           Payment.status, Payment.payment_type, Payment.transaction_id, Payment.gateway_status,
                           Payment.paid_at, Payment.last_notification, Payment.created_at, Payment.updated_at]
    column_searchable_list = [Payment.midtrans_order_id, Payment.transaction_id]
    column_sortable_list = [Payment.id, Payment.amount, Payment.status, Payment.paid_at, Payment.created_at]
    column_default_sort = [(Payment.id, True)]
    column_labels = {Payment.midtrans_order_id: "Order ID", Payment.booking: "Reservasi", Payment.method: "Metode",
                     Payment.amount: "Nominal (Rp)", Payment.status: "Status", Payment.payment_type: "Tipe Bayar",
                     Payment.paid_at: "Dibayar Pada", Payment.created_at: "Dibuat"}
    can_create = False
    can_edit = False      # status pembayaran hanya berubah lewat webhook Midtrans / aksi 'Tandai Lunas'
    can_delete = False


# ------------------------------------------------------------------ Dashboard
class DashboardView(BaseView):
    name = "Dashboard"
    icon = "fa-solid fa-chart-column"

    @expose("/dashboard", methods=["GET"])
    async def dashboard(self, request: Request):
        with SessionLocal() as db:
            count = lambda model, *where: db.scalar(select(func.count()).select_from(model).where(*where)) or 0  # noqa: E731
            revenue = db.scalar(select(func.coalesce(func.sum(Payment.amount), 0))
                                .where(Payment.status == PaymentStatus.PAID)) or 0
            stats = [
                {"label": "Lantai Aktif", "value": count(Floor, Floor.is_active.is_(True))},
                {"label": "Meja Aktif", "value": count(BilliardTable, BilliardTable.is_active.is_(True))},
                {"label": "Total Pengguna", "value": count(User)},
                {"label": "Total Reservasi", "value": count(Booking)},
                {"label": "Pendapatan Lunas (Rp)", "value": f"{revenue:,}".replace(",", ".")},
            ]
            booking_status = [{"label": s.value.upper(), "count": count(Booking, Booking.status == s)}
                              for s in BookingStatus]
            payment_status = [{"label": s.value.upper(), "count": count(Payment, Payment.status == s)}
                              for s in PaymentStatus]
        return await self.templates.TemplateResponse(
            request, "dashboard.html",
            context={"stats": stats, "booking_status": booking_status, "payment_status": payment_status})
