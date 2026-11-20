"""Fixtures de integración: base MySQL real, aislada y con reversión por prueba.

- Una vez por sesión se recrea `gmingenieros_test` desde docs/db/esquema.sql
  (tablas, vistas, triggers y procedimientos reales) más los catálogos base.
- Cada prueba corre dentro de una transacción que se revierte al terminar, así
  ninguna prueba ve los datos de otra.

Requiere el MySQL local (Docker) y las credenciales administrativas:
TEST_DB_ADMIN_USER (por defecto `root`) y MYSQL_ROOT_PASSWORD (entorno o .env).
"""

import os
from collections.abc import Iterator

import pytest
from dotenv import dotenv_values
from fastapi.testclient import TestClient
from sqlalchemy import URL, Engine, create_engine
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from main import app
from tests.soporte.esquema import recrear_base_pruebas


def _credencial_admin() -> tuple[str, str]:
    archivo = dotenv_values(".env")
    usuario = os.environ.get("TEST_DB_ADMIN_USER") or archivo.get("TEST_DB_ADMIN_USER") or "root"
    clave = os.environ.get("MYSQL_ROOT_PASSWORD") or archivo.get("MYSQL_ROOT_PASSWORD")
    if not clave:
        pytest.exit("Defina MYSQL_ROOT_PASSWORD para ejecutar las pruebas de integración.", 2)
    return usuario, clave


@pytest.fixture(scope="session")
def motor_pruebas() -> Iterator[Engine]:
    usuario, clave = _credencial_admin()
    recrear_base_pruebas(
        host=settings.DB_HOST,
        puerto=settings.DB_PORT,
        usuario=usuario,
        clave=clave,
        nombre_bd=settings.DB_NAME,
    )
    motor = create_engine(
        URL.create(
            "mysql+pymysql",
            username=usuario,
            password=clave,
            host=settings.DB_HOST,
            port=settings.DB_PORT,
            database=settings.DB_NAME,
            query={"charset": "utf8mb4"},
        )
    )
    yield motor
    motor.dispose()


@pytest.fixture
def db(motor_pruebas: Engine) -> Iterator[Session]:
    """Sesión dentro de una transacción que se revierte al finalizar la prueba."""
    with motor_pruebas.connect() as conexion:
        transaccion = conexion.begin()
        sesion = Session(bind=conexion, join_transaction_mode="create_savepoint")
        try:
            yield sesion
        finally:
            sesion.close()
            transaccion.rollback()


@pytest.fixture
def cliente_http(db: Session) -> Iterator[TestClient]:
    """Cliente HTTP cuya API usa la sesión transaccional de la prueba."""
    app.dependency_overrides[get_db] = lambda: db
    try:
        with TestClient(app) as cliente:
            yield cliente
    finally:
        app.dependency_overrides.pop(get_db, None)
