import enum
from datetime import datetime

from sqlalchemy import DateTime, Enum as SAEnum, ForeignKey, Index, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base
from app.timeutil import now_local


class BookingStatus(str, enum.Enum):
    PENDING = "pending"        # Menunggu Pembayaran
    PAID = "paid"              # LUNAS
    CANCELLED = "cancelled"    # DIBATALKAN
    EXPIRED = "expired"        # KEDALUWARSA


class Booking(Base):
    __tablename__ = "bookings"
    __table_args__ = (Index("ix_booking_table_start", "table_id", "start_at"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    code: Mapped[str] = mapped_column(String(20), unique=True)  # juga dipakai sebagai order_id Midtrans
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"), index=True)
    table_id: Mapped[int] = mapped_column(ForeignKey("billiard_tables.id", ondelete="RESTRICT"))
    start_at: Mapped[datetime] = mapped_column(DateTime)
    end_at: Mapped[datetime] = mapped_column(DateTime)
    duration_hours: Mapped[int] = mapped_column(Integer)
    total_amount: Mapped[int] = mapped_column(Integer)
    customer_name: Mapped[str] = mapped_column(String(100))
    customer_phone: Mapped[str] = mapped_column(String(30))
    status: Mapped[BookingStatus] = mapped_column(
        SAEnum(BookingStatus, native_enum=False, length=20, values_callable=lambda e: [m.value for m in e]),
        default=BookingStatus.PENDING,
        index=True,
    )
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now_local)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=now_local, onupdate=now_local)

    user = relationship("User", back_populates="bookings")
    table = relationship("BilliardTable", back_populates="bookings")
    slots = relationship("BookingSlot", back_populates="booking", cascade="all, delete-orphan")
    payment = relationship("Payment", back_populates="booking", uselist=False)

    def __str__(self) -> str:
        return self.code


class BookingSlot(Base):
    """Satu baris = satu jam yang SEDANG DIPAKAI sebuah booking.

    Constraint UNIQUE(table_id, slot_start) adalah penjaga double booking di level
    database: jika dua permintaan memesan jam yang sama secara bersamaan, database
    hanya mengizinkan satu yang berhasil. Baris dihapus saat booking batal/kedaluwarsa.
    """

    __tablename__ = "booking_slots"
    __table_args__ = (UniqueConstraint("table_id", "slot_start", name="uq_table_slot"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    booking_id: Mapped[int] = mapped_column(ForeignKey("bookings.id", ondelete="CASCADE"), index=True)
    table_id: Mapped[int] = mapped_column(ForeignKey("billiard_tables.id", ondelete="RESTRICT"))
    slot_start: Mapped[datetime] = mapped_column(DateTime)

    booking = relationship("Booking", back_populates="slots")
