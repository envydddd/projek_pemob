import datetime as dt
from enum import Enum

import strawberry

from app.config import settings
from app.models import BilliardTable, Booking, BookingStatus, Floor, Payment, PaymentMethod, PaymentStatus, User

BOOKING_LABELS = {
    BookingStatus.PENDING: "Menunggu Pembayaran",
    BookingStatus.PAID: "LUNAS",
    BookingStatus.CANCELLED: "DIBATALKAN",
    BookingStatus.EXPIRED: "KEDALUWARSA",
}
PAYMENT_LABELS = {
    PaymentStatus.PENDING: "Menunggu Pembayaran",
    PaymentStatus.PAID: "LUNAS",
    PaymentStatus.FAILED: "GAGAL",
    PaymentStatus.EXPIRED: "KEDALUWARSA",
    PaymentStatus.CANCELLED: "DIBATALKAN",
}


@strawberry.enum
class PaymentMethodEnum(Enum):
    CASH = "CASH"
    MIDTRANS = "MIDTRANS"


# ---------------------------------------------------------------- katalog
@strawberry.type
class TableType:
    id: int
    floor_id: int
    name: str
    description: str | None
    specification: str | None
    stick_specification: str | None
    price_per_hour: int
    is_active: bool


@strawberry.type
class FloorType:
    id: int
    name: str
    description: str | None
    is_active: bool
    tables: list[TableType]


@strawberry.type
class SlotType:
    hour: int
    start_time: str
    end_time: str
    status: str   # AVAILABLE | BOOKED | PAST


@strawberry.type
class BookingRulesType:
    open_hour: int
    close_hour: int
    max_duration_hours: int
    hold_minutes: int
    max_days_ahead: int


@strawberry.type
class PaymentConfigType:
    client_key: str
    is_production: bool


# ---------------------------------------------------------------- user & auth
@strawberry.type
class UserType:
    id: int
    name: str
    email: str
    phone: str | None
    role: str


@strawberry.type
class AuthPayload:
    token: str
    user: UserType


# ---------------------------------------------------------------- booking & pembayaran
@strawberry.type
class PaymentType:
    id: int
    method: str                   # CASH | MIDTRANS
    amount: int
    status: str                   # PENDING | PAID | FAILED | EXPIRED | CANCELLED
    status_label: str
    order_id: str
    snap_token: str | None        # hanya terisi untuk MIDTRANS yang masih PENDING
    payment_type: str | None
    paid_at: dt.datetime | None


@strawberry.type
class BookingType:
    id: int
    code: str
    table: TableType
    floor_name: str
    start_at: dt.datetime
    end_at: dt.datetime
    duration_hours: int
    total_amount: int
    customer_name: str
    customer_phone: str
    status: str                   # PENDING | PAID | CANCELLED | EXPIRED
    status_label: str
    created_at: dt.datetime
    expires_at: dt.datetime | None   # batas bayar untuk Midtrans yang masih PENDING
    can_cancel: bool
    payment: PaymentType | None


# ---------------------------------------------------------------- konversi ORM -> GraphQL
def to_user(u: User) -> UserType:
    return UserType(id=u.id, name=u.name, email=u.email, phone=u.phone, role=u.role.value.upper())


def to_table(t: BilliardTable) -> TableType:
    return TableType(id=t.id, floor_id=t.floor_id, name=t.name, description=t.description,
                     specification=t.specification, stick_specification=t.stick_specification,
                     price_per_hour=t.price_per_hour, is_active=t.is_active)


def to_floor(f: Floor) -> FloorType:
    tables = getattr(f, "visible_tables", f.tables)
    return FloorType(id=f.id, name=f.name, description=f.description, is_active=f.is_active,
                     tables=[to_table(t) for t in tables])


def to_payment(p: Payment) -> PaymentType:
    show_token = p.method == PaymentMethod.MIDTRANS and p.status == PaymentStatus.PENDING
    return PaymentType(id=p.id, method=p.method.value.upper(), amount=p.amount, status=p.status.value.upper(),
                       status_label=PAYMENT_LABELS[p.status], order_id=p.midtrans_order_id,
                       snap_token=p.snap_token if show_token else None, payment_type=p.payment_type,
                       paid_at=p.paid_at)


def to_booking(b: Booking) -> BookingType:
    expires_at = None
    if (b.payment and b.payment.method == PaymentMethod.MIDTRANS and b.status == BookingStatus.PENDING):
        expires_at = b.created_at + dt.timedelta(minutes=settings.booking_hold_minutes)
    return BookingType(
        id=b.id, code=b.code, table=to_table(b.table), floor_name=b.table.floor.name, start_at=b.start_at,
        end_at=b.end_at, duration_hours=b.duration_hours, total_amount=b.total_amount,
        customer_name=b.customer_name, customer_phone=b.customer_phone, status=b.status.value.upper(),
        status_label=BOOKING_LABELS[b.status], created_at=b.created_at, expires_at=expires_at,
        can_cancel=b.status == BookingStatus.PENDING, payment=to_payment(b.payment) if b.payment else None,
    )
