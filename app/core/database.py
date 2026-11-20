from collections.abc import Generator
from typing import Any

from sqlalchemy import URL, Engine, create_engine
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.core.config import Settings, settings


def crear_motor(config: Settings) -> Engine:
    """Crea el motor de conexión. No abre conexiones hasta el primer uso."""
    connect_args: dict[str, Any] = {
        "connect_timeout": 10,
        "read_timeout": 15,
        "write_timeout": 15,
    }
    ruta_ca = config.ruta_ssl_ca
    if ruta_ca is not None and ruta_ca.is_file():
        connect_args["ssl_ca"] = str(ruta_ca)
        connect_args["ssl_verify_cert"] = True
        connect_args["ssl_verify_identity"] = True

    url = URL.create(
        drivername="mysql+pymysql",
        username=config.DB_USER,
        password=config.DB_PASSWORD,
        host=config.DB_HOST,
        port=config.DB_PORT,
        database=config.DB_NAME,
        query={"charset": "utf8mb4"},
    )
    return create_engine(
        url,
        connect_args=connect_args,
        pool_pre_ping=True,
        pool_recycle=1800,
        echo=False,
        hide_parameters=True,
    )


engine = crear_motor(settings)
SessionLocal = sessionmaker(bind=engine, autoflush=False)


class Base(DeclarativeBase):
    """Base declarativa de los modelos ORM."""


def get_db() -> Generator[Session]:
    """Entrega una sesión por solicitud y siempre la cierra."""
    with SessionLocal() as db:
        yield db
