import logging

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import settings
from app.models import BilliardTable, Floor, User, UserRole
from app.services.auth_service import hash_password

logger = logging.getLogger("app.seed")

TABLE_SPEC = "9 Feet Slate Stone\nSimonis Cloth"
STICK_SPEC = "Kayu Premium\nStandard 19-21 oz"

SAMPLE = [
    ("Lantai 1", "Area reguler lantai 1.", 50000, [
        ("Meja 1", "Ada Diujung"), ("Meja 2", "Sebelah Kiri"),
        ("Meja 3", "Sisi Jendela"), ("Meja 4", "Dekat Pintu")]),
    ("Lantai 2", "Area reguler lantai 2, lebih tenang.", 50000, [
        ("Meja 1", "Dekat Tangga"), ("Meja 2", "Area Tengah")]),
    ("VIP Lantai 3", "Ruang VIP dengan AC dan sofa.", 75000, [
        ("VIP 1", "Ruang Privat"), ("VIP 2", "Ruang Privat")]),
]


def ensure_admin(db: Session) -> None:
    if not settings.admin_password:
        logger.warning("ADMIN_PASSWORD kosong: admin pertama TIDAK dibuat.")
        return
    email = settings.admin_email.strip().lower()
    if db.scalar(select(User).where(User.email == email)):
        return
    db.add(User(name=settings.admin_name, email=email, role=UserRole.ADMIN,
                password_hash=hash_password(settings.admin_password)))
    db.commit()
    logger.info("Admin pertama dibuat: %s", email)


def seed_sample_data(db: Session) -> None:
    if not settings.seed_sample_data:
        return
    if (db.scalar(select(func.count()).select_from(Floor)) or 0) == 0:
        for floor_name, desc, price, tables in SAMPLE:
            floor = Floor(name=floor_name, description=desc)
            for t_name, t_desc in tables:
                floor.tables.append(BilliardTable(name=t_name, description=t_desc, specification=TABLE_SPEC,
                                                  stick_specification=STICK_SPEC, price_per_hour=price))
            db.add(floor)
        db.commit()
        logger.info("Data contoh lantai & meja dibuat.")
    email = settings.demo_customer_email.strip().lower()
    if email and settings.demo_customer_password and not db.scalar(select(User).where(User.email == email)):
        db.add(User(name="Pelanggan Demo", email=email, role=UserRole.CUSTOMER,
                    password_hash=hash_password(settings.demo_customer_password)))
        db.commit()
        logger.info("Pelanggan demo dibuat: %s", email)


def run_seed(db: Session) -> None:
    ensure_admin(db)
    seed_sample_data(db)
