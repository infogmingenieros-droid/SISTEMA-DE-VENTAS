"""Catálogo de servicios, parámetros, tasas, series, cuentas de la empresa y referencias."""

from decimal import Decimal
from typing import Any

import httpx
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: dict[str, Any]
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


# ----------------------------------------------------------------------------- catálogo

LINEAS = "/api/v1/catalogo/lineas-servicio"


def test_cualquier_usuario_con_sesion_lee_el_catalogo(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    practicante = sesion_de("PRACTICANTE")

    lineas = cliente_http.get(LINEAS, headers=practicante.cabeceras).json()

    sst = next(linea for linea in lineas if linea["codigo"] == "SST")
    assert "SPCI" in [e["codigo"] for e in sst["entregables"]]
    assert len(lineas) == 8


def test_administrar_el_catalogo(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    nueva = _enviar(
        cliente_http, "POST", LINEAS, admin, {"codigo": "geomatica", "nombre": "Geomática"}
    )
    id_linea = nueva.json()["id_linea_servicio"]
    duplicada = _enviar(
        cliente_http, "POST", LINEAS, admin, {"codigo": "GEOMATICA", "nombre": "X Y"}
    )
    entregable = _enviar(
        cliente_http,
        "POST",
        f"{LINEAS}/{id_linea}/entregables",
        admin,
        {"codigo": "levantamiento_topografico", "nombre": "Levantamiento topográfico"},
    )
    id_entregable = entregable.json()["id_tipo_entregable"]
    desactivado = _enviar(
        cliente_http,
        "PATCH",
        f"/api/v1/catalogo/entregables/{id_entregable}",
        admin,
        {"activo": False},
    )
    linea_inactiva = _enviar(
        cliente_http, "PATCH", f"{LINEAS}/{id_linea}", admin, {"activo": False}
    )

    assert nueva.status_code == 201
    assert nueva.json()["codigo"] == "GEOMATICA"
    assert duplicada.json()["codigo"] == "CODIGO_DUPLICADO"
    assert entregable.json()["codigo"] == "LEVANTAMIENTO_TOPOGRAFICO"
    assert desactivado.json()["activo"] is False
    assert linea_inactiva.json()["activo"] is False
    activas = cliente_http.get(LINEAS, headers=admin.cabeceras).json()
    todas = cliente_http.get(
        LINEAS, params={"incluir_inactivos": True}, headers=admin.cabeceras
    ).json()
    assert "GEOMATICA" not in [linea["codigo"] for linea in activas]
    assert "GEOMATICA" in [linea["codigo"] for linea in todas]
    acciones = db.scalars(
        select(EventoAuditoriaDB.accion).where(EventoAuditoriaDB.entidad == "linea_servicio")
    ).all()
    assert list(acciones) == ["CREAR", "ACTUALIZAR"]


def test_solo_el_administrador_modifica_el_catalogo(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    gerencia = sesion_de("GERENCIA")

    respuesta = _enviar(cliente_http, "POST", LINEAS, gerencia, {"codigo": "X1", "nombre": "X Y"})

    assert respuesta.status_code == 403
    assert (
        _enviar(
            cliente_http,
            "POST",
            f"{LINEAS}/999/entregables",
            sesion_de("ADMINISTRADOR"),
            {"codigo": "X1", "nombre": "X Y"},
        ).status_code
        == 404
    )


# ----------------------------------------------------------------------------- parámetros


def test_actualizar_un_parametro_queda_auditado(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    url = "/api/v1/parametros/TOLERANCIA_CONTABILIDAD_PEN"

    respuesta = _enviar(cliente_http, "PUT", url, admin, {"valor": "4.50"})
    inexistente = _enviar(
        cliente_http, "PUT", "/api/v1/parametros/NO_EXISTE", admin, {"valor": "1"}
    )
    negativo = _enviar(cliente_http, "PUT", url, admin, {"valor": "-1"})

    assert Decimal(respuesta.json()["valor"]) == Decimal("4.50")
    assert inexistente.status_code == 404
    assert negativo.status_code == 422
    evento = db.scalars(
        select(EventoAuditoriaDB).where(EventoAuditoriaDB.entidad == "parametro")
    ).one()
    assert evento.antes == {"valor": "5.0000"}
    assert evento.despues == {"valor": "4.50"}
    listado = cliente_http.get("/api/v1/parametros", headers=admin.cabeceras).json()
    assert {p["codigo"] for p in listado} >= {"DETRACCION_MONTO_MINIMO"}


# ----------------------------------------------------------------------------- tasas


def test_tasa_vigente_segun_la_fecha(cliente_lector: TestClient) -> None:
    def vigente(fecha: str) -> str:
        datos = cliente_lector.get(
            "/api/v1/tasas/vigente",
            params={"tributo": "DETRACCION", "codigo": "022", "fecha": fecha},
        ).json()
        return str(datos["porcentaje"])

    assert vigente("2017-12-15") == "10.00"
    assert vigente("2018-04-01") == "12.00"
    sin_tasa = cliente_lector.get(
        "/api/v1/tasas/vigente",
        params={"tributo": "DETRACCION", "codigo": "022", "fecha": "2010-01-01"},
    )
    assert sin_tasa.status_code == 404


def test_programar_una_tasa_cierra_la_vigente(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    cuerpo = {
        "tributo": "DETRACCION",
        "codigo": "022",
        "descripcion": "Otros servicios empresariales",
        "porcentaje": "15.00",
        "vigente_desde": "2030-01-01",
        "base_legal": "R.S. hipotética de prueba",
    }

    nueva = _enviar(cliente_http, "POST", "/api/v1/tasas", admin, cuerpo)
    retroactiva = _enviar(
        cliente_http, "POST", "/api/v1/tasas", admin, {**cuerpo, "vigente_desde": "2029-01-01"}
    )

    assert nueva.status_code == 201
    assert retroactiva.json()["codigo"] == "VIGENCIA_INVALIDA"
    historial = cliente_http.get(
        "/api/v1/tasas", params={"tributo": "DETRACCION", "codigo": "022"}, headers=admin.cabeceras
    ).json()
    assert [(t["porcentaje"], t["vigente_hasta"]) for t in historial] == [
        ("10.00", "2018-03-31"),
        ("12.00", "2029-12-31"),
        ("15.00", None),
    ]


# ----------------------------------------------------------------------------- series


def test_series(cliente_http: TestClient, admin: SesionPrueba) -> None:
    creada = _enviar(
        cliente_http, "POST", "/api/v1/series", admin, {"codigo_sunat": "01", "serie": "f001"}
    )
    duplicada = _enviar(
        cliente_http, "POST", "/api/v1/series", admin, {"codigo_sunat": "01", "serie": "F001"}
    )
    id_serie = creada.json()["id_serie"]
    desactivada = _enviar(
        cliente_http, "PATCH", f"/api/v1/series/{id_serie}", admin, {"activa": False}
    )

    assert creada.json()["serie"] == "F001"
    assert creada.json()["siguiente_correlativo"] == 1
    assert duplicada.json()["codigo"] == "SERIE_DUPLICADA"
    assert desactivada.json()["activa"] is False
    series = cliente_http.get("/api/v1/series", headers=admin.cabeceras).json()
    assert {(s["codigo_sunat"], s["serie"]) for s in series} == {
        ("01", "E001"),
        ("01", "F001"),
        ("07", "E001"),
    }


def test_series_reflejan_el_ultimo_correlativo(db: Session, cliente_lector: TestClient) -> None:
    f.crear_comprobante(db, id_cliente=f.crear_cliente(db))

    series = cliente_lector.get("/api/v1/series").json()

    factura = next(s for s in series if s["codigo_sunat"] == "01")
    assert factura["ultimo_correlativo"] == 1
    assert factura["siguiente_correlativo"] == 2


# ----------------------------------------------------------------------------- cuentas

CUENTAS = "/api/v1/cuentas-empresa"


def test_cuentas_de_la_empresa(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    contabilidad = sesion_de("CONTABILIDAD")
    cuenta = {
        "id_banco": 1,
        "moneda": "PEN",
        "tipo_cuenta": "CORRIENTE",
        "numero_cuenta": "193-1234567-0-01",
    }

    creada = _enviar(cliente_http, "POST", CUENTAS, contabilidad, cuenta)
    duplicada = _enviar(cliente_http, "POST", CUENTAS, contabilidad, cuenta)
    detracciones_usd = _enviar(
        cliente_http,
        "POST",
        CUENTAS,
        contabilidad,
        {
            **cuenta,
            "id_banco": 4,
            "moneda": "USD",
            "tipo_cuenta": "DETRACCIONES",
            "numero_cuenta": "00-123-456789",
        },
    )
    banco_inexistente = _enviar(
        cliente_http, "POST", CUENTAS, contabilidad, {**cuenta, "id_banco": 99}
    )
    id_cuenta = creada.json()["id_cuenta_empresa"]
    actualizada = _enviar(
        cliente_http,
        "PATCH",
        f"{CUENTAS}/{id_cuenta}",
        contabilidad,
        {"cci": "00219300123456701012", "activa": False},
    )

    assert creada.status_code == 201
    assert creada.json()["banco"] == "BCP"
    assert duplicada.json()["codigo"] == "CUENTA_DUPLICADA"
    assert detracciones_usd.json()["codigo"] == "DETRACCION_EN_SOLES"
    assert banco_inexistente.json()["codigo"] == "BANCO_INEXISTENTE"
    assert actualizada.json()["cci"] == "00219300123456701012"
    activas = cliente_http.get(CUENTAS, headers=contabilidad.cabeceras).json()
    todas = cliente_http.get(
        CUENTAS, params={"incluir_inactivas": True}, headers=contabilidad.cabeceras
    ).json()
    assert activas == []
    assert len(todas) == 1


def test_permisos_de_cuentas(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    ventas = sesion_de("VENTAS")
    practicante = sesion_de("PRACTICANTE")
    cuerpo = {"id_banco": 1, "moneda": "PEN", "tipo_cuenta": "CORRIENTE", "numero_cuenta": "193-1"}

    assert cliente_http.get(CUENTAS, headers=ventas.cabeceras).status_code == 200
    assert _enviar(cliente_http, "POST", CUENTAS, ventas, cuerpo).status_code == 403
    assert cliente_http.get(CUENTAS, headers=practicante.cabeceras).status_code == 403


# ----------------------------------------------------------------------------- referencias


def test_catalogos_de_referencia(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    f.cargar_ubigeos(db)
    practicante = sesion_de("PRACTICANTE")

    bancos = cliente_http.get("/api/v1/bancos", headers=practicante.cabeceras).json()
    monedas = cliente_http.get("/api/v1/monedas", headers=practicante.cabeceras).json()
    cusco = cliente_http.get(
        "/api/v1/ubigeos", params={"texto": "CUSCO"}, headers=practicante.cabeceras
    ).json()
    urubamba = cliente_http.get(
        "/api/v1/ubigeos", params={"codigo": "0813"}, headers=practicante.cabeceras
    ).json()

    assert {b["descripcion"] for b in bancos} == {"BCP", "BBVA", "IBK", "BN", "OTRO"}
    assert [m["codigo"] for m in monedas] == ["PEN", "USD"]
    assert {u["codigo"] for u in cusco} == {"080101", "080108", "081301"}
    assert urubamba == [
        {
            "codigo": "081301",
            "departamento": "CUSCO",
            "provincia": "URUBAMBA",
            "distrito": "URUBAMBA",
        }
    ]
    assert cliente_http.get("/api/v1/bancos").status_code == 401


def test_codigo_de_entregable_unico_por_linea(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    url = f"{LINEAS}/1/entregables"  # línea PAC de la semilla

    duplicado = _enviar(cliente_http, "POST", url, admin, {"codigo": "general", "nombre": "Otro"})
    en_otra_linea = _enviar(
        cliente_http,
        "POST",
        f"{LINEAS}/8/entregables",
        admin,
        {"codigo": "general", "nombre": "Otro"},
    )

    assert duplicado.json()["codigo"] == "CODIGO_DUPLICADO"
    assert en_otra_linea.status_code == 201  # CAPACITACION no tenía GENERAL
