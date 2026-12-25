import base64
import hashlib
import hmac
import logging

import httpx

from app.config import settings
from app.models import Booking, PaymentStatus, User

logger = logging.getLogger("app.midtrans")
TIMEOUT = httpx.Timeout(15.0)


class MidtransError(Exception):
    """Gagal berkomunikasi dengan Midtrans (detail hanya masuk log server)."""


def _auth_headers() -> dict:
    server_key = (settings.midtrans_server_key or "").strip(" \"'\t\r\n")
    if not server_key:
        raise MidtransError("MIDTRANS_SERVER_KEY belum diisi di .env")
    token = base64.b64encode(f"{server_key}:".encode()).decode()
    return {"Authorization": f"Basic {token}", "Accept": "application/json", "Content-Type": "application/json"}


def create_snap_token(booking: Booking, user: User) -> str:
    """Setara dengan endpoint POST /create-transaction di server Node.js lama.

    Bedanya: nominal & order_id dihitung SERVER dari data booking, bukan dikirim client.
    """
    t = booking.table
    item_name = f"{t.name} {booking.start_at:%d/%m %H:%M} ({booking.duration_hours}j)"[:50]
    payload = {
        "transaction_details": {"order_id": booking.code, "gross_amount": booking.total_amount},
        "customer_details": {"first_name": user.name[:50], "email": user.email, "phone": booking.customer_phone},
        "item_details": [{"id": f"table-{t.id}", "price": booking.total_amount, "quantity": 1, "name": item_name}],
        # Token Snap kedaluwarsa bersamaan dengan masa tahan jadwal
        "expiry": {"unit": "minutes", "duration": settings.booking_hold_minutes},
    }
    try:
        resp = httpx.post(f"{settings.midtrans_snap_base}/snap/v1/transactions",
                          json=payload, headers=_auth_headers(), timeout=TIMEOUT)
    except httpx.HTTPError as exc:
        raise MidtransError(f"Gagal menghubungi Midtrans: {exc}") from exc
    if resp.status_code not in (200, 201):
        raise MidtransError(f"Midtrans menolak pembuatan transaksi: {resp.status_code} {resp.text}")
    token = resp.json().get("token")
    if not token:
        raise MidtransError(f"Respons Midtrans tanpa token: {resp.text}")
    return token


def get_status(order_id: str) -> dict | None:
    """Ambil status resmi transaksi dari Midtrans. None jika belum ada / ditolak / gagal."""
    try:
        resp = httpx.get(f"{settings.midtrans_api_base}/v2/{order_id}/status",
                         headers=_auth_headers(), timeout=TIMEOUT)
        data = resp.json()
    except (httpx.HTTPError, ValueError, MidtransError) as exc:
        logger.warning("Gagal mengambil status Midtrans %s: %s", order_id, exc)
        return None
    code = str(data.get("status_code"))
    if resp.status_code in (401, 403) or code in ("401", "403"):
        logger.error("Midtrans MENOLAK cek status %s (HTTP %s): %s -> Server Key perlu permission 'Core API = Read'.",
                     order_id, resp.status_code, resp.text[:300])
        return None
    if code == "404" or "transaction_status" not in data:
        logger.info("Midtrans belum punya transaksi %s (status_code=%s).", order_id, code)
        return None
    logger.info("Status Midtrans %s: %s", order_id, data.get("transaction_status"))
    return data


def cancel_transaction(order_id: str) -> None:
    """Batalkan transaksi di Midtrans (best effort; kegagalan hanya dicatat)."""
    try:
        resp = httpx.post(f"{settings.midtrans_api_base}/v2/{order_id}/cancel",
                          headers=_auth_headers(), timeout=TIMEOUT)
        logger.info("Cancel Midtrans %s -> %s %s", order_id, resp.status_code, resp.text[:200])
    except (httpx.HTTPError, MidtransError) as exc:
        logger.warning("Cancel Midtrans %s gagal: %s", order_id, exc)


def verify_signature(order_id: str, status_code: str, gross_amount: str, signature_key: str) -> bool:
    """Rumus resmi: SHA512(order_id + status_code + gross_amount + SecretKey).

    Sejak 28 Okt 2026 kunci penandatangan adalah 'Signature Secret Key'. Untuk akun lama,
    nilainya sama dengan Server Key, jadi keduanya dicoba.
    """
    raw_keys = (settings.midtrans_signature_secret_key, settings.midtrans_server_key)
    candidates = [k.strip(" \"'\t\r\n") for k in raw_keys if k and k.strip(" \"'\t\r\n")]
    raw = f"{order_id}{status_code}{gross_amount}"
    for key in candidates:
        expected = hashlib.sha512((raw + key).encode()).hexdigest()
        if hmac.compare_digest(expected, signature_key or ""):
            return True
    return False


def map_status(transaction_status: str, fraud_status: str | None) -> PaymentStatus | None:
    """Terjemahkan status Midtrans ke status internal. None = abaikan (mis. refund)."""
    ts = (transaction_status or "").lower()
    fs = (fraud_status or "").lower()
    if ts == "settlement":
        return PaymentStatus.PAID
    if ts == "capture":
        return PaymentStatus.PAID if fs in ("", "accept") else PaymentStatus.PENDING
    if ts == "pending":
        return PaymentStatus.PENDING
    if ts in ("deny", "failure"):
        return PaymentStatus.FAILED
    if ts == "cancel":
        return PaymentStatus.CANCELLED
    if ts == "expire":
        return PaymentStatus.EXPIRED
    return None
