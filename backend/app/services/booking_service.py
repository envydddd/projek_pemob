import logging
import re
import secrets
from datetime import date, datetime, time, timedelta

from sqlalchemy import and_, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.config import settings
from app.models import (BilliardTable, Booking, BookingSlot, BookingStatus, Floor, Payment,
                        PaymentMethod, PaymentStatus, User)
from app.services import midtrans_service, payment_service
from app.services.errors import AppError
from app.timeutil import now_local

logger = logging.getLogger("app.booking")
CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"   # tanpa karakter yang mirip (0/O, 1/I/L)
PHONE_RE = re.compile(r"^\+?\d{8,15}$")


# ---------------------------------------------------------------- katalog
def list_floors(db: Session) -> list[Floor]:
    floors = db.scalars(
        select(Floor).where(Floor.is_active.is_(True)).options(selectinload(Floor.tables)).order_by(Floor.id)
    ).all()
    for f in floors:   # hanya meja aktif yang ditampilkan ke pelanggan
        f.visible_tables = [t for t in f.tables if t.is_active]
    return floors


def get_floor(db: Session, floor_id: int) -> Floor | None:
    return next((f for f in list_floors(db) if f.id == floor_id), None)


def list_tables(db: Session, floor_id: int | None = None) -> list[BilliardTable]:
    q = (select(BilliardTable).join(Floor).where(BilliardTable.is_active.is_(True), Floor.is_active.is_(True))
         .order_by(BilliardTable.id))
    if floor_id is not None:
        q = q.where(BilliardTable.floor_id == floor_id)
    return list(db.scalars(q).all())


def get_table(db: Session, table_id: int) -> BilliardTable | None:
    t = db.get(BilliardTable, table_id)
    if t is None or not t.is_active or not t.floor.is_active:
        return None
    return t


# ---------------------------------------------------------------- kedaluwarsa
def expire_stale(db: Session) -> int:
    """Bebaskan jadwal booking PENDING yang sudah lewat masa tahan.

    - Midtrans: kedaluwarsa setelah BOOKING_HOLD_MINUTES sejak dibuat.
    - Semua metode: kedaluwarsa jika jam mulai sudah terlewat.
    Dipanggil secara 'lazy' setiap kali jadwal diminta / booking dibuat.
    """
    now = now_local()
    hold_limit = now - timedelta(minutes=settings.booking_hold_minutes)
    stale = db.scalars(
        select(Booking).join(Payment, Payment.booking_id == Booking.id)
        .where(Booking.status == BookingStatus.PENDING,
               or_(and_(Payment.method == PaymentMethod.MIDTRANS, Booking.created_at < hold_limit),
                   Booking.start_at <= now))
    ).all()
    for b in stale:
        payment_service.release_booking(db, b, BookingStatus.EXPIRED, PaymentStatus.EXPIRED)
    if stale:
        db.commit()
        logger.info("%s booking kedaluwarsa dibebaskan.", len(stale))
    return len(stale)


# ---------------------------------------------------------------- jadwal
def get_availability(db: Session, table_id: int, day: date) -> list[dict]:
    if get_table(db, table_id) is None:
        raise AppError("Meja tidak ditemukan atau tidak aktif.")
    expire_stale(db)
    now = now_local()
    day_start = datetime.combine(day, time(0, 0))
    taken = {
        s for s in db.scalars(
            select(BookingSlot.slot_start).where(
                BookingSlot.table_id == table_id,
                BookingSlot.slot_start >= day_start,
                BookingSlot.slot_start < day_start + timedelta(days=1),
            )
        ).all()
    }
    slots = []
    for hour in range(settings.open_hour, settings.close_hour):
        start = datetime.combine(day, time(hour, 0))
        if start in taken:
            status = "BOOKED"
        elif start <= now:
            status = "PAST"
        else:
            status = "AVAILABLE"
        slots.append({"hour": hour, "start_time": f"{hour:02d}:00",
                      "end_time": f"{hour + 1:02d}:00", "status": status})
    return slots


# ---------------------------------------------------------------- booking
def _new_code(db: Session) -> str:
    for _ in range(10):
        code = "BK-" + "".join(secrets.choice(CODE_ALPHABET) for _ in range(8))
        if db.scalar(select(Booking.id).where(Booking.code == code)) is None:
            return code
    raise AppError("Gagal membuat kode booking, coba lagi.")


def create_booking(db: Session, user: User, *, table_id: int, day: date, start_hour: int,
                   duration_hours: int, method: PaymentMethod, phone: str) -> Booking:
    phone = re.sub(r"[\s\-()]", "", phone or "")
    if not PHONE_RE.match(phone):
        raise AppError("Nomor WhatsApp tidak valid (8-15 digit).")
    if not 1 <= duration_hours <= settings.max_duration_hours:
        raise AppError(f"Durasi harus 1 sampai {settings.max_duration_hours} jam.")
    if start_hour < settings.open_hour or start_hour + duration_hours > settings.close_hour:
        raise AppError(f"Jam operasional {settings.open_hour:02d}:00 - {settings.close_hour:02d}:00.")

    start_at = datetime.combine(day, time(start_hour, 0))
    end_at = start_at + timedelta(hours=duration_hours)
    now = now_local()
    if start_at <= now:
        raise AppError("Jadwal yang dipilih sudah lewat.")
    if start_at.date() > now.date() + timedelta(days=settings.max_days_ahead):
        raise AppError(f"Reservasi maksimal {settings.max_days_ahead} hari ke depan.")

    table = get_table(db, table_id)
    if table is None:
        raise AppError("Meja tidak ditemukan atau tidak aktif.")

    expire_stale(db)
    pending = db.scalar(select(func.count()).select_from(Booking).where(
        Booking.user_id == user.id, Booking.status == BookingStatus.PENDING)) or 0
    if pending >= settings.max_pending_per_user:
        raise AppError("Anda masih punya terlalu banyak reservasi yang menunggu pembayaran. "
                       "Selesaikan atau batalkan dulu.")

    code = _new_code(db)
    booking = Booking(code=code, user_id=user.id, table_id=table.id, start_at=start_at, end_at=end_at,
                      duration_hours=duration_hours, total_amount=table.price_per_hour * duration_hours,
                      customer_name=user.name, customer_phone=phone, status=BookingStatus.PENDING)
    booking.payment = Payment(midtrans_order_id=code, method=method, amount=booking.total_amount,
                              status=PaymentStatus.PENDING)
    for i in range(duration_hours):
        booking.slots.append(BookingSlot(table_id=table.id, slot_start=start_at + timedelta(hours=i)))
    if not user.phone:
        user.phone = phone
    db.add(booking)
    try:
        db.commit()   # UNIQUE(table_id, slot_start) menolak jika jam sudah dipakai booking lain
    except IntegrityError as exc:
        db.rollback()
        logger.info("Double booking ditolak database: %s", exc.orig)
        raise AppError("Maaf, jadwal tersebut baru saja dipesan orang lain. Pilih jadwal lain.") from exc

    if method == PaymentMethod.MIDTRANS:
        try:
            booking.payment.snap_token = midtrans_service.create_snap_token(booking, user)
            db.commit()
        except midtrans_service.MidtransError as exc:
            logger.error("Snap token gagal untuk %s: %s", code, exc)
            payment_service.release_booking(db, booking, BookingStatus.CANCELLED, PaymentStatus.FAILED)
            db.commit()
            raise AppError("Gagal membuat transaksi pembayaran online. Coba lagi atau pilih Cash.") from exc
    return booking


def _owned_booking(db: Session, user: User, booking_id: int) -> Booking:
    booking = db.get(Booking, booking_id)
    if booking is None or booking.user_id != user.id:
        raise AppError("Reservasi tidak ditemukan.")
    return booking


def list_my_bookings(db: Session, user: User) -> list[Booking]:
    expire_stale(db)
    return list(db.scalars(
        select(Booking).where(Booking.user_id == user.id)
        .options(selectinload(Booking.payment), selectinload(Booking.table).selectinload(BilliardTable.floor))
        .order_by(Booking.created_at.desc(), Booking.id.desc()).limit(100)
    ).all())


def get_my_booking(db: Session, user: User, booking_id: int) -> Booking:
    expire_stale(db)
    return _owned_booking(db, user, booking_id)


def sync_payment(db: Session, user: User, booking_id: int) -> Booking:
    booking = _owned_booking(db, user, booking_id)
    if booking.payment and booking.payment.method == PaymentMethod.MIDTRANS:
        payment_service.sync_from_gateway(db, booking.payment)
        db.refresh(booking)
    expire_stale(db)
    return booking


def cancel_booking(db: Session, user: User, booking_id: int) -> Booking:
    booking = _owned_booking(db, user, booking_id)
    if booking.payment and booking.payment.method == PaymentMethod.MIDTRANS:
        payment_service.sync_from_gateway(db, booking.payment)   # jangan batalkan yang ternyata sudah dibayar
        db.refresh(booking)
    if booking.status == BookingStatus.PAID:
        raise AppError("Reservasi yang sudah lunas tidak dapat dibatalkan dari aplikasi. Hubungi admin.")
    if booking.status != BookingStatus.PENDING:
        raise AppError("Reservasi ini sudah tidak aktif.")
    payment_service.release_booking(db, booking, BookingStatus.CANCELLED, PaymentStatus.CANCELLED)
    db.commit()
    if booking.payment and booking.payment.method == PaymentMethod.MIDTRANS:
        midtrans_service.cancel_transaction(booking.payment.midtrans_order_id)
    return booking


# ---------------------------------------------------------------- aksi admin
def admin_mark_paid(db: Session, booking_id: int) -> bool:
    """Tandai LUNAS untuk pembayaran CASH yang masih menunggu."""
    booking = db.get(Booking, booking_id)
    if (booking is None or booking.status != BookingStatus.PENDING or booking.payment is None
            or booking.payment.method != PaymentMethod.CASH):
        return False
    booking.status = BookingStatus.PAID
    booking.payment.status = PaymentStatus.PAID
    booking.payment.paid_at = now_local()
    db.commit()
    return True


def admin_cancel(db: Session, booking_id: int) -> bool:
    """Batalkan booking. PENDING (semua metode) atau PAID dengan CASH. Refund Midtrans dilakukan di dashboard Midtrans."""
    booking = db.get(Booking, booking_id)
    if booking is None or booking.payment is None:
        return False
    cash_paid = booking.status == BookingStatus.PAID and booking.payment.method == PaymentMethod.CASH
    if booking.status != BookingStatus.PENDING and not cash_paid:
        return False
    was_midtrans = booking.payment.method == PaymentMethod.MIDTRANS
    payment_service.release_booking(db, booking, BookingStatus.CANCELLED, PaymentStatus.CANCELLED)
    db.commit()
    if was_midtrans:
        midtrans_service.cancel_transaction(booking.payment.midtrans_order_id)
    return True
