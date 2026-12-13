import logging
import time
from typing import Iterator

from sqlalchemy import create_engine, text
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.config import settings

logger = logging.getLogger("app.database")

engine = create_engine(
    settings.sqlalchemy_url,
    pool_pre_ping=True,   # cek koneksi sebelum dipakai (aman setelah DB restart)
    pool_recycle=1800,
)

SessionLocal = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


def get_db() -> Iterator[Session]:
    """Dependency FastAPI: satu session per request."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def wait_for_db(retries: int = 30, delay: float = 2.0) -> None:
    """Tunggu sampai database siap (tambahan di luar healthcheck Docker)."""
    for attempt in range(1, retries + 1):
        try:
            with engine.connect() as conn:
                conn.execute(text("SELECT 1"))
            logger.info("Database siap.")
            return
        except Exception as exc:  # noqa: BLE001
            logger.warning("Database belum siap (%s/%s): %s", attempt, retries, exc)
            time.sleep(delay)
    raise RuntimeError("Tidak dapat terhubung ke database.")
