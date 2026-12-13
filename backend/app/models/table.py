from datetime import datetime

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base
from app.timeutil import now_local


class BilliardTable(Base):
    """Meja billiard. Nama tabel 'billiard_tables' agar tidak bentrok dengan kata 'tables' di SQL."""

    __tablename__ = "billiard_tables"
    __table_args__ = (UniqueConstraint("floor_id", "name", name="uq_floor_table_name"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    floor_id: Mapped[int] = mapped_column(ForeignKey("floors.id", ondelete="RESTRICT"), index=True)
    name: Mapped[str] = mapped_column(String(100))
    description: Mapped[str | None] = mapped_column(String(255), nullable=True)          # mis. "Dekat Pintu"
    specification: Mapped[str | None] = mapped_column(Text, nullable=True)               # spesifikasi meja
    stick_specification: Mapped[str | None] = mapped_column(Text, nullable=True)         # spesifikasi stik
    price_per_hour: Mapped[int] = mapped_column(Integer, default=50000)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_local)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now_local, onupdate=now_local)

    floor = relationship("Floor", back_populates="tables")
    bookings = relationship("Booking", back_populates="table")

    def __str__(self) -> str:
        return f"{self.name}"
