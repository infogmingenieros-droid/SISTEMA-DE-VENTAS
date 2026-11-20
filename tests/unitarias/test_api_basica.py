"""Comportamiento HTTP que no requiere base de datos: raíz, validación y salud."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.core.database import get_db
from main import app

cliente = TestClient(app)


def test_raiz() -> None:
    respuesta = cliente.get("/")

    assert respuesta.status_code == 200
    assert respuesta.json() == {"sistema": "GM Ventas Backend", "estado": "activo"}


@pytest.mark.parametrize(
    ("ruta", "parametros", "campo"),
    [
        ("/api/v1/comprobante/no-es-un-numero", {}, "path.id_comprobante"),
        ("/api/v1/comprobante/0", {}, "path.id_comprobante"),
        ("/api/v1/comprobante", {"limite": 101}, "query.limite"),
        ("/api/v1/comprobante", {"desplazamiento": -1}, "query.desplazamiento"),
        ("/api/v1/comprobante", {"tipo": "99"}, "query.tipo"),
        ("/api/v1/clientes/0", {}, "path.id_contratante"),
    ],
)
def test_validacion_de_entrada_con_formato_estandar(
    ruta: str, parametros: dict[str, object], campo: str
) -> None:
    respuesta = cliente.get(ruta, params=parametros)

    assert respuesta.status_code == 422
    assert respuesta.headers["content-type"] == "application/problem+json"
    cuerpo = respuesta.json()
    assert cuerpo["codigo"] == "VALIDACION"
    assert campo in [error["campo"] for error in cuerpo["errores"]]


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
