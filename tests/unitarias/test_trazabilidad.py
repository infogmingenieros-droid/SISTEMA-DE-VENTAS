"""Identificador de solicitud, cabeceras de seguridad, CORS y logs estructurados."""

import json
import logging

import pytest
from fastapi.testclient import TestClient

from app.core.registro import FiltroRequestId, FormateadorJson, fijar_request_id
from main import app

cliente = TestClient(app)


def test_genera_request_id_si_no_viene() -> None:
    respuesta = cliente.get("/salud")

    request_id = respuesta.headers["x-request-id"]
    assert len(request_id) == 32
    assert request_id != cliente.get("/salud").headers["x-request-id"]


def test_reutiliza_request_id_valido_del_cliente() -> None:
    respuesta = cliente.get("/salud", headers={"X-Request-ID": "front-123.abc_X"})

    assert respuesta.headers["x-request-id"] == "front-123.abc_X"


@pytest.mark.parametrize("invalido", ["con espacios", "x" * 65, "inyección", "<script>"])
def test_reemplaza_request_id_inseguro(invalido: str) -> None:
    respuesta = cliente.get("/salud", headers={"X-Request-ID": invalido.encode("utf-8")})

    assert respuesta.headers["x-request-id"] != invalido
    assert len(respuesta.headers["x-request-id"]) == 32


def test_cabeceras_de_seguridad() -> None:
    cabeceras = cliente.get("/salud").headers

    assert cabeceras["x-content-type-options"] == "nosniff"
    assert cabeceras["x-frame-options"] == "DENY"
    assert cabeceras["referrer-policy"] == "no-referrer"


def test_cors_permite_al_frontend_leer_el_request_id() -> None:
    respuesta = cliente.get("/salud", headers={"Origin": "http://localhost:5173"})

    assert respuesta.headers["access-control-allow-origin"] == "http://localhost:5173"
    assert "X-Request-ID" in respuesta.headers["access-control-expose-headers"]
    # y el nombre de los reportes descargados (si el frontend no está en el mismo origen).
    assert "Content-Disposition" in respuesta.headers["access-control-expose-headers"]


def test_cors_rechaza_origenes_no_autorizados() -> None:
    respuesta = cliente.get("/salud", headers={"Origin": "https://sitio-malicioso.example"})

    assert "access-control-allow-origin" not in respuesta.headers


def test_log_json_incluye_request_id_y_campos_extra() -> None:
    registro = logging.makeLogRecord(
        {"name": "app.acceso", "levelname": "INFO", "msg": "GET %s", "args": ("/salud",)}
    )
    registro.duracion_ms = 1.5
    fijar_request_id("abc123")
    FiltroRequestId().filter(registro)

    evento = json.loads(FormateadorJson().format(registro))

    assert evento["mensaje"] == "GET /salud"
    assert evento["request_id"] == "abc123"
    assert evento["duracion_ms"] == 1.5
    assert evento["nivel"] == "INFO"


def test_log_json_incluye_excepcion() -> None:
    try:
        raise ValueError("falla")
    except ValueError:
        import sys

        registro = logging.makeLogRecord({"msg": "error", "exc_info": sys.exc_info()})

    evento = json.loads(FormateadorJson().format(registro))

    assert "ValueError: falla" in evento["excepcion"]
