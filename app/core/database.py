from collections.abc import Generator
from pathlib import Path
from typing import Any

from sqlalchemy import URL, create_engine
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.core.config import settings

PROJECT_ROOT = Path(__file__).resolve().parents[2]

# Tiempos de espera base (siempre activos)
connect_args: dict[str, Any] = {
    "connect_timeout": 10,
    "read_timeout": 15,
    "write_timeout": 15,
}

ca_setting = (settings.DB_SSL_CA or "").strip()
if ca_setting:
    ca_path = Path(ca_setting).expanduser()
    if not ca_path.is_absolute():
        ca_path = PROJECT_ROOT / ca_path
    if ca_path.is_file():
        connect_args["ssl_ca"] = str(ca_path)
        connect_args["ssl_verify_cert"] = True
        connect_args["ssl_verify_identity"] = True

DATABASE_URL = URL.create(
    drivername="mysql+pymysql",
    username=settings.DB_USER,
    password=settings.DB_PASSWORD,
    host=settings.DB_HOST,
    port=settings.DB_PORT,
    database=settings.DB_NAME,
    query={"charset": "utf8mb4"},
)

engine = create_engine(
    DATABASE_URL,
    connect_args=connect_args,
    pool_pre_ping=True,
    echo=False,
    hide_parameters=True,
)

SessionLocal = sessionmaker(bind=engine, autoflush=False)


class Base(DeclarativeBase):
    """Base declarativa de los modelos ORM."""


def get_db() -> Generator[Session]:
    """Entrega una sesion por solicitud y siempre la cierra."""
    with SessionLocal() as db:
        yield db
