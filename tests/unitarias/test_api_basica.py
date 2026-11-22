"""Comportamiento HTTP que no requiere base de datos: raíz, validación y salud."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.core.database import get_db
from app.seguridad.dependencias import UsuarioActual, usuario_autenticado
from app.seguridad.permisos import Permiso
from main import app

cliente = TestClient(app)

_USUARIO_TOTAL = UsuarioActual(
    id_usuario=1,
    usuario="simulado",
    nombre_completo="Usuario Simulado",
    correo="simulado@pruebas.local",
    debe_cambiar_clave=False,
    familia="0" * 32,
    roles=frozenset({"ADMINISTRADOR"}),
    permisos=frozenset(p.value for p in Permiso),
)


@pytest.fixture
def autenticado() -> Iterator[None]:
    """Simula un usuario con todos los permisos (sin base de datos)."""
    app.dependency_overrides[usuario_autenticado] = lambda: _USUARIO_TOTAL
    yield
    app.dependency_overrides.pop(usuario_autenticado, None)


def test_raiz() -> None:
    respuesta = cliente.get("/")

    assert respuesta.status_code == 200
    assert respuesta.json() == {"sistema": "GM Ventas Backend", "estado": "activo"}


@pytest.mark.parametrize(
    ("ruta", "parametros", "campo"),
    [
        ("/api/v1/comprobantes/no-es-un-numero", {}, "path.id_comprobante"),
        ("/api/v1/comprobantes/0", {}, "path.id_comprobante"),
        ("/api/v1/comprobantes", {"limite": 101}, "query.limite"),
        ("/api/v1/comprobantes", {"desplazamiento": -1}, "query.desplazamiento"),
        ("/api/v1/comprobantes", {"tipo": "99"}, "query.tipo"),
        ("/api/v1/clientes/0", {}, "path.id_contratante"),
    ],
)
@pytest.mark.usefixtures("autenticado")
def test_validacion_de_entrada_con_formato_estandar(
    ruta: str, parametros: dict[str, object], campo: str
) -> None:
    respuesta = cliente.get(ruta, params=parametros)

    assert respuesta.status_code == 422
    assert respuesta.headers["content-type"] == "application/problem+json"
    cuerpo = respuesta.json()
    assert cuerpo["codigo"] == "VALIDACION"
    assert campo in [error["campo"] for error in cuerpo["errores"]]


@pytest.mark.parametrize(
    "ruta",
    [
        "/api/v1/comprobantes",
        "/api/v1/comprobantes/0",
        "/api/v1/clientes",
        "/api/v1/detracciones",
        "/api/v1/usuarios",
        "/api/v1/roles",
        "/api/v1/permisos",
        "/api/v1/auditoria",
        "/api/v1/auth/yo",
    ],
)
def test_endpoints_protegidos_exigen_sesion(ruta: str) -> None:
    respuesta = cliente.get(ruta)

    assert respuesta.status_code == 401
    assert respuesta.headers["WWW-Authenticate"] == "Bearer"
    assert respuesta.json()["codigo"] == "NO_AUTENTICADO"


def test_token_mal_formado_es_rechazado() -> None:
    respuesta = cliente.get("/api/v1/clientes", headers={"Authorization": "Bearer no.es.jwt"})

    assert respuesta.status_code == 401
    assert respuesta.json()["codigo"] == "TOKEN_INVALIDO"


def test_salud_no_depende_de_la_base() -> None:
    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 200
    assert respuesta.json()["estado"] == "ok"
    assert respuesta.json()["entorno"] == "pruebas"


class _SesionCaida:
    def execute(self, *_: object, **__: object) -> None:
        raise OperationalError("SELECT 1", {}, Exception("sin conexión"))


@pytest.fixture
def base_caida() -> Iterator[None]:
    app.dependency_overrides[get_db] = lambda: _SesionCaida()
    yield
    app.dependency_overrides.pop(get_db, None)


@pytest.mark.usefixtures("base_caida")
def test_listo_devuelve_503_si_la_base_no_responde() -> None:
    respuesta = cliente.get("/salud/listo")

    assert respuesta.status_code == 503
    assert respuesta.json()["codigo"] == "SERVICIO_NO_DISPONIBLE"
    assert "sin conexión" not in respuesta.text


def test_documentacion_openapi_disponible() -> None:
    esquema = cliente.get("/openapi.json").json()

    assert esquema["info"]["title"] == "GM Ventas Backend"
    assert "Problema" in esquema["components"]["schemas"]
    assert "TokenAcceso" in esquema["components"]["securitySchemes"]
