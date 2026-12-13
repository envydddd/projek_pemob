from pydantic import BaseModel, ConfigDict


class MidtransNotification(BaseModel):
    """Isi webhook Midtrans. Field lain dibiarkan masuk (extra=allow) karena Midtrans mengirim banyak field."""

    model_config = ConfigDict(extra="allow")

    order_id: str
    status_code: str
    gross_amount: str
    signature_key: str
    transaction_status: str
    fraud_status: str | None = None
    payment_type: str | None = None
    transaction_id: str | None = None
