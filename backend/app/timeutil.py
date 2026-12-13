from datetime import datetime
from zoneinfo import ZoneInfo

from app.config import settings


def now_local() -> datetime:
    """Waktu sekarang di zona waktu aplikasi (Asia/Jakarta), TANPA info tzinfo.

    Seluruh kolom datetime di database disimpan sebagai waktu lokal tanpa zona
    supaya sederhana dan konsisten antara backend, admin panel, dan Flutter.
    """
    return datetime.now(ZoneInfo(settings.timezone)).replace(tzinfo=None, microsecond=0)
