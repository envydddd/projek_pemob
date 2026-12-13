
import json
import logging
from decimal import Decimal, InvalidOperation

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Booking, BookingStatus, Payment, PaymentMethod, PaymentStatus
from app.services import midtrans_service
from app.timeutil import now_local

logger = logging.getLogger("app.payment")


class NotificationError(Exception):
    def __init__(self, status_code: int, message: str):
        super().__init__(message)
        self.status_code = status_code
        self.message = message


def release_booking(
        db: Session,
        booking: Booking,
        booking_status: BookingStatus,
        payment_status: PaymentStatus
) -> None:
    """Ubah status booking dan payment serta bebaskan jadwal."""
    booking.status = booking_status

    if booking.payment is not None:
        booking.payment.status = payment_status

    for slot in list(booking.slots):
        db.delete(slot)


def _to_rupiah(value) -> int:
    try:
        return int(Decimal(str(value)))
    except (InvalidOperation, ValueError) as exc:
        raise NotificationError(400, "gross_amount tidak valid") from exc


def apply_gateway_status(
        db: Session,
        payment: Payment,
        *,
        transaction_status: str,
        fraud_status: str | None,
        payment_type: str | None,
        transaction_id: str | None,
        raw: dict
) -> None:
    """Terapkan status Midtrans ke payment dan booking."""

    gateway_key = f"{transaction_status}/{fraud_status or ''}"

    if payment.gateway_status == gateway_key:
        logger.info(
            "Notifikasi %s sama dengan sebelumnya (%s), diabaikan.",
            payment.midtrans_order_id,
            gateway_key
        )
        return

    payment.gateway_status = gateway_key
    payment.last_notification = json.dumps(raw, default=str)
    payment.payment_type = payment_type or payment.payment_type
    payment.transaction_id = transaction_id or payment.transaction_id

    mapped = midtrans_service.map_status(transaction_status, fraud_status)
    booking = payment.booking

    if mapped is None:
        logger.info(
            "Status %s untuk %s diabaikan.",
            transaction_status,
            payment.midtrans_order_id
        )

    elif payment.status == PaymentStatus.PAID:
        logger.info(
            "Payment %s sudah PAID, status %s diabaikan.",
            payment.midtrans_order_id,
            transaction_status
        )

    elif mapped == PaymentStatus.PAID:
        payment.status = PaymentStatus.PAID
        payment.paid_at = now_local()

        if booking.status == BookingStatus.PENDING:
            booking.status = BookingStatus.PAID
        else:
            logger.error(
                "Pembayaran %s diterima tetapi booking berstatus %s. PERLU REFUND MANUAL.",
                payment.midtrans_order_id,
                booking.status.value
            )

    elif mapped == PaymentStatus.PENDING:
        payment.status = PaymentStatus.PENDING

    else:
        payment.status = mapped

        if booking.status == BookingStatus.PENDING:
            target = (
                BookingStatus.EXPIRED
                if mapped == PaymentStatus.EXPIRED
                else BookingStatus.CANCELLED
            )
            release_booking(db, booking, target, mapped)

    db.commit()


def handle_notification(db: Session, payload: dict) -> None:
    """Proses webhook Midtrans: verifikasi signature, cocokkan DB, dan update."""

    order_id = str(payload.get("order_id", ""))

    if not midtrans_service.verify_signature(
            order_id,
            str(payload.get("status_code", "")),
            str(payload.get("gross_amount", "")),
            str(payload.get("signature_key", ""))
    ):
        logger.warning(
            "Signature webhook TIDAK VALID untuk order %s",
            order_id
        )
        raise NotificationError(403, "Signature tidak valid")

    payment = db.scalar(
        select(Payment)
        .where(Payment.midtrans_order_id == order_id)
        .with_for_update()
    )

    if payment is None:
        logger.error(
            "ORDER WEBHOOK TIDAK DITEMUKAN: order_id=%s",
            order_id
        )
        raise NotificationError(404, "Order tidak ditemukan")

    logger.info(
        "Payment ditemukan: order_id=%s, payment_id=%s, status=%s",
        order_id,
        payment.id,
        payment.status.value
    )

    if payment.method != PaymentMethod.MIDTRANS:
        raise NotificationError(400, "Order bukan pembayaran Midtrans")

    if _to_rupiah(payload.get("gross_amount")) != payment.amount:
        logger.error(
            "Nominal webhook %s tidak cocok dengan database",
            order_id
        )
        raise NotificationError(400, "Nominal tidak cocok")

    source = payload
    official = midtrans_service.get_status(order_id)

    if official is not None:
        if (
                official.get("order_id") != order_id
                or _to_rupiah(official.get("gross_amount")) != payment.amount
        ):
            raise NotificationError(400, "Data status Midtrans tidak cocok")

        source = official

    apply_gateway_status(
        db,
        payment,
        transaction_status=str(source.get("transaction_status", "")),
        fraud_status=source.get("fraud_status"),
        payment_type=source.get("payment_type"),
        transaction_id=source.get("transaction_id"),
        raw=source
    )


def sync_from_gateway(db: Session, payment: Payment) -> None:
    """Sinkronisasi status pembayaran dari Midtrans."""

    if payment.method != PaymentMethod.MIDTRANS:
        return

    locked = db.scalar(
        select(Payment)
        .where(Payment.id == payment.id)
        .with_for_update()
    )

    if locked is None:
        logger.error("Payment ID %s tidak ditemukan.", payment.id)
        return

    official = midtrans_service.get_status(locked.midtrans_order_id)

    if official is None:
        return

    if (
            official.get("order_id") != locked.midtrans_order_id
            or _to_rupiah(official.get("gross_amount")) != locked.amount
    ):
        logger.error(
            "Status Midtrans %s tidak cocok dengan database",
            locked.midtrans_order_id
        )
        return

    apply_gateway_status(
        db,
        locked,
        transaction_status=str(official.get("transaction_status", "")),
        fraud_status=official.get("fraud_status"),
        payment_type=official.get("payment_type"),
        transaction_id=official.get("transaction_id"),
        raw=official
    )
