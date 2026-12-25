"""Fixtures de integración: base MySQL real, aislada y con reversión por prueba.

- Una vez por sesión se recrea `gmingenieros_test` desde docs/db/esquema.sql
  (tablas, vistas, triggers y procedimientos reales) más los catálogos base.
- Cada prueba corre dentro de una transacción que se revierte al terminar, así
  ninguna prueba ve los datos de otra.

Requiere el MySQL local (Docker) y las credenciales administrativas:
TEST_DB_ADMIN_USER (por defecto `root`) y MYSQL_ROOT_PASSWORD (entorno o .env).
"""

import os
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from dataclasses import dataclass
from typing import Any

import pytest
from dotenv import dotenv_values
from fastapi.testclient import TestClient
from sqlalchemy import URL, Engine, create_engine, event
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from main import app
from tests.integracion import fabricas as f
from tests.soporte.esquema import recrear_base_pruebas

# HTTPS para que la cookie `Secure` del token de refresco circule igual que en producción.
URL_BASE = "https://testserver"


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
    """Cliente HTTP cuya API usa la sesión transaccional de la prueba.

    Cada solicitud corre dentro de un SAVEPOINT propio: si falla, se revierte solo lo que
    ella hizo (no los datos que la prueba preparó con las fábricas) y la sesión queda
    utilizable, como en producción, donde cada solicitud tiene su propia sesión. Lo que un
    servicio ya confirmó con commit (p. ej. un intento de inicio de sesión fallido) se
    conserva, también como en producción.
    """

    def sesion_por_solicitud() -> Iterator[Session]:
        punto = db.begin_nested()
        try:
            yield db
        except Exception:
            # Sigue abierto si el servicio no llegó a confirmar; puede estar desactivado
            # (no "activo") tras un flush fallido, y aun así debe revertirse.
            if db.get_nested_transaction() is punto:
                punto.rollback()
            raise
        if db.get_nested_transaction() is punto:
            punto.commit()

    app.dependency_overrides[get_db] = sesion_por_solicitud
    try:
        with TestClient(app, base_url=URL_BASE) as cliente:
            yield cliente
    finally:
        app.dependency_overrides.pop(get_db, None)


@dataclass(frozen=True)
class SesionPrueba:
    id_usuario: int
    usuario: str
    token: str
    refresco: str

    @property
    def cabeceras(self) -> dict[str, str]:
        return {"Authorization": f"Bearer {self.token}"}


CrearSesion = Callable[..., SesionPrueba]


def iniciar_sesion(cliente: TestClient, usuario: str, clave: str = f.CLAVE_PRUEBAS) -> dict:  # type: ignore[type-arg]
    respuesta = cliente.post("/api/v1/auth/login", json={"usuario": usuario, "clave": clave})
    assert respuesta.status_code == 200, respuesta.text
    return {**respuesta.json(), "refresco": respuesta.cookies.get("gm_refresco")}


@pytest.fixture
def sesion_de(db: Session, cliente_http: TestClient) -> CrearSesion:
    """Crea un usuario con los roles/permisos indicados e inicia su sesión."""

    def crear(
        *roles: str, permisos: tuple[str, ...] = (), debe_cambiar_clave: bool = False
    ) -> SesionPrueba:
        id_usuario, usuario = f.crear_usuario(
            db,
            roles=roles or ("VENTAS",),
            permisos=permisos,
            debe_cambiar_clave=debe_cambiar_clave,
        )
        datos = iniciar_sesion(cliente_http, usuario)
        return SesionPrueba(
            id_usuario=id_usuario,
            usuario=usuario,
            token=datos["access_token"],
            refresco=datos["refresco"],
        )

    return crear


@pytest.fixture
def admin(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("ADMINISTRADOR")


@pytest.fixture
def cliente_lector(cliente_http: TestClient, sesion_de: CrearSesion) -> TestClient:
    """Cliente HTTP autenticado como Gerencia (lectura de todos los módulos de negocio)."""
    cliente_http.headers.update(sesion_de("GERENCIA").cabeceras)
    return cliente_http


@contextmanager
def consultas_ejecutadas(db: Session) -> Iterator[list[str]]:
    """Sentencias SQL que la sesión envía a la base mientras dura el bloque.

    Sirve para comprobar que un listado no hace una consulta por fila (N+1): el número de
    sentencias no debe crecer con el tamaño de la página.
    """
    db.flush()
    conexion = db.connection()
    sentencias: list[str] = []

    def registrar(*args: Any) -> None:
        sentencias.append(str(args[2]))

    event.listen(conexion, "before_cursor_execute", registrar)
    try:
        yield sentencias
    finally:
        event.remove(conexion, "before_cursor_execute", registrar)
