import logging

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.database import get_db
from app.schemas.midtrans import MidtransNotification
from app.services import payment_service

logger = logging.getLogger("app.webhook")
router = APIRouter(prefix="/payments", tags=["payments"])


@router.post("/midtrans/notification")
def midtrans_notification(payload: MidtransNotification, db: Session = Depends(get_db)) -> dict:
    """Webhook Midtrans (HTTP Notification). Isi 'Payment Notification URL' di dashboard Midtrans
    dengan: https://<alamat-publik-anda>/payments/midtrans/notification"""
    try:
        payment_service.handle_notification(db, payload.model_dump())
    except payment_service.NotificationError as exc:
        logger.warning("Webhook ditolak (%s): %s", exc.status_code, exc.message)
        raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc
    return {"status": "ok"}
