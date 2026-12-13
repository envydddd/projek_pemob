import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from strawberry.fastapi import GraphQLRouter

from app.admin.setup import setup_admin
from app.config import settings
from app.database import Base, SessionLocal, engine, wait_for_db
from app.graphql.context import get_context
from app.graphql.schema import schema
from app.routers import health, payments
from app.services.seed import run_seed

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s [%(name)s] %(message)s")
logger = logging.getLogger("app")

# Import model agar semua tabel terdaftar di Base.metadata sebelum create_all
import app.models  # noqa: E402,F401


@asynccontextmanager
async def lifespan(_: FastAPI):
    if settings.jwt_secret == "ganti-di-env" or settings.session_secret == "ganti-di-env":
        logger.warning("JWT_SECRET / SESSION_SECRET masih nilai bawaan. Ganti di .env!")
    wait_for_db()
    Base.metadata.create_all(engine)      # membuat tabel jika belum ada
    with SessionLocal() as db:
        run_seed(db)                      # admin pertama + data contoh (jika diaktifkan)
    yield


app = FastAPI(title="Booking Billiard API", version="1.0.0", lifespan=lifespan)

app.include_router(health.router)
app.include_router(payments.router)
app.include_router(
    GraphQLRouter(schema, context_getter=get_context,
                  graphql_ide="graphiql" if settings.app_env != "production" else None),
    prefix="/graphql",
)
setup_admin(app)
