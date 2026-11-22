"""Formato estándar de errores (RFC 9457) para cada tipo de falla."""

from collections.abc import Callable

import pymysql
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy.exc import IntegrityError, OperationalError

from app.aplicacion import crear_app
from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio, ServicioNoDisponible


def _app_con_falla(falla: Callable[[], None]) -> TestClient:
    app: FastAPI = crear_app()

    @app.get("/falla")
    def ruta_con_falla() -> None:
        falla()

    return TestClient(app, raise_server_exceptions=False)


def _lanzar(exc: Exception) -> Callable[[], None]:
    def lanzar() -> None:
        raise exc

    return lanzar


@pytest.mark.parametrize(
    ("excepcion", "estado", "codigo"),
    [
        (NoEncontrado("No existe."), 404, "NO_ENCONTRADO"),
        (Conflicto("Ya existe."), 409, "CONFLICTO"),
        (ReglaNegocio("No permitido."), 422, "REGLA_NEGOCIO"),
        (ServicioNoDisponible("Caído."), 503, "SERVICIO_NO_DISPONIBLE"),
    ],
)
def test_errores_de_dominio(excepcion: Exception, estado: int, codigo: str) -> None:
    respuesta = _app_con_falla(_lanzar(excepcion)).get("/falla")

    assert respuesta.status_code == estado
    assert respuesta.headers["content-type"] == "application/problem+json"
    cuerpo = respuesta.json()
    assert cuerpo["status"] == estado
    assert cuerpo["codigo"] == codigo
    assert cuerpo["detail"] == str(excepcion)
    assert cuerpo["type"] == f"urn:gm-ventas:error:{codigo.lower().replace('_', '-')}"
    assert cuerpo["instance"] == "/falla"
    assert cuerpo["request_id"] == respuesta.headers["x-request-id"]


def test_signal_de_trigger_se_convierte_en_regla_de_negocio() -> None:
    original = pymysql.err.OperationalError(
        1644, "La detraccion solo puede asociarse a un comprobante tipo 01 FACTURA"
    )
    exc = OperationalError("INSERT ...", {}, original)

    cuerpo = _app_con_falla(_lanzar(exc)).get("/falla").json()

    assert cuerpo["status"] == 422
    assert cuerpo["codigo"] == "REGLA_NEGOCIO"
    assert cuerpo["detail"] == "La detraccion solo puede asociarse a un comprobante tipo 01 FACTURA"


def test_violacion_de_integridad_es_conflicto_sin_detalle_tecnico() -> None:
    original = pymysql.err.IntegrityError(1062, "Duplicate entry 'E001-1' for key 'uk_...'")
    exc = IntegrityError("INSERT ...", {}, original)

    respuesta = _app_con_falla(_lanzar(exc)).get("/falla")

    assert respuesta.status_code == 409
    assert "Duplicate" not in respuesta.text
    assert respuesta.json()["codigo"] == "INTEGRIDAD"


@pytest.mark.parametrize(
    ("codigo_mysql", "mensaje"),
    [
        (3819, "Check constraint 'chk_contrato_fechas' is violated."),
        (1406, "Data too long for column 'Direccion' at row 1"),
        (1264, "Out of range value for column 'Correlativo' at row 1"),
    ],
)
def test_datos_rechazados_por_la_base_son_422_sin_detalle_tecnico(
    codigo_mysql: int, mensaje: str
) -> None:
    exc = OperationalError("INSERT ...", {}, pymysql.err.OperationalError(codigo_mysql, mensaje))

    respuesta = _app_con_falla(_lanzar(exc)).get("/falla")

    assert respuesta.status_code == 422
    assert respuesta.json()["codigo"] == "DATOS_INVALIDOS"
    assert "chk_" not in respuesta.text
    assert "column" not in respuesta.text


def test_falla_de_base_de_datos_no_expone_detalles() -> None:
    original = pymysql.err.OperationalError(2003, "Can't connect to MySQL server on '10.0.0.1'")
    exc = OperationalError("SELECT 1", {}, original)

    respuesta = _app_con_falla(_lanzar(exc)).get("/falla")

    assert respuesta.status_code == 503
    assert "10.0.0.1" not in respuesta.text
    assert respuesta.json()["detail"] == "No se pudo consultar la base de datos."


def test_error_inesperado_es_500_con_request_id_y_cabeceras_de_seguridad() -> None:
    respuesta = _app_con_falla(_lanzar(RuntimeError("detalle interno secreto"))).get(
        "/falla", headers={"X-Request-ID": "traza-500"}
    )

    assert respuesta.status_code == 500
    assert "secreto" not in respuesta.text
    assert respuesta.json()["request_id"] == "traza-500"
    assert respuesta.headers["x-request-id"] == "traza-500"
    assert respuesta.headers["x-content-type-options"] == "nosniff"


def test_ruta_inexistente_usa_formato_estandar() -> None:
    respuesta = _app_con_falla(_lanzar(RuntimeError())).get("/no-existe")

    assert respuesta.status_code == 404
    assert respuesta.headers["content-type"] == "application/problem+json"
    assert respuesta.json()["codigo"] == "NOT_FOUND"
