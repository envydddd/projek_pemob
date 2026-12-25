from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import URL


class Settings(BaseSettings):
    """Semua konfigurasi dibaca dari environment variable (file .env)."""

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: str = "development"
    timezone: str = "Asia/Jakarta"

    # --- Database (MariaDB) ---
    db_host: str = "mariadb"      # nama service di docker-compose, BUKAN localhost
    db_port: int = 3306
    db_name: str = "billiard"
    db_user: str = "billiard"
    db_password: str = ""
    database_url: str = ""        # opsional: isi untuk menimpa semua pengaturan DB_* di atas

    # --- Keamanan ---
    jwt_secret: str = "ganti-di-env"
    jwt_expire_minutes: int = 60 * 24 * 30   # 30 hari; diperpanjang otomatis setiap aplikasi dibuka
    session_secret: str = "ganti-di-env"

    # --- Batas percobaan login password (anti tebak password) ---
    login_max_attempts: int = 5
    login_lock_minutes: int = 10

    # --- Admin pertama (dibuat otomatis saat backend start) ---
    admin_name: str = "Administrator"
    admin_email: str = "admin@billiard.local"
    admin_password: str = ""

    # --- Google Sign-In (Web Client ID yang sama dengan serverClientId di Flutter) ---
    google_web_client_id: str = ""

    # --- Midtrans ---
    midtrans_server_key: str = ""
    midtrans_client_key: str = ""
    midtrans_signature_secret_key: str = ""   # kosong -> pakai server key
    midtrans_is_production: bool = False

    # --- Aturan bisnis booking ---
    open_hour: int = 10
    close_hour: int = 23
    max_duration_hours: int = 4
    max_days_ahead: int = 30
    booking_hold_minutes: int = 30
    max_pending_per_user: int = 3

    # --- Data contoh ---
    seed_sample_data: bool = True
    demo_customer_email: str = ""
    demo_customer_password: str = ""

    @property
    def sqlalchemy_url(self) -> str | URL:
        if self.database_url:
            return self.database_url
        return URL.create(
            "mysql+pymysql",
            username=self.db_user,
            password=self.db_password,
            host=self.db_host,
            port=self.db_port,
            database=self.db_name,
            query={"charset": "utf8mb4"},
        )

    @property
    def midtrans_snap_base(self) -> str:
        return "https://app.midtrans.com" if self.midtrans_is_production else "https://app.sandbox.midtrans.com"

    @property
    def midtrans_api_base(self) -> str:
        return "https://api.midtrans.com" if self.midtrans_is_production else "https://api.sandbox.midtrans.com"


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
