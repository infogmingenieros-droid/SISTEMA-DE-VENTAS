"""Ajustes de saldo: tolerancia de Contabilidad, aprobación de Gerencia y anulación."""

from datetime import date, timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba

URL = "/api/v1/cobranzas/ajustes"
HOY = hoy_peru()


@pytest.fixture
def contabilidad(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("CONTABILIDAD")


@pytest.fixture
def gerencia(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("GERENCIA")


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: Any = None
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _factura_pagada(db: Session, pagado: str) -> int:
    """Factura de 1 180 con detracción depositada por el cliente: neto 1 038."""
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, factura)
    f.registrar_pago(db, factura, monto=Decimal(pagado), fecha=date(2026, 2, 1))
    return factura


def _ajuste(factura: int, **cambios: Any) -> dict[str, Any]:
    return {
        "id_comprobante": factura,
        "tipo": "REDONDEO",
        "observacion": "Diferencia por redondeo en la transferencia del cliente",
        **cambios,
    }


def _solicitar(
    cliente: TestClient, sesion: SesionPrueba, factura: int, **cambios: Any
) -> httpx.Response:
    return _enviar(cliente, "POST", URL, sesion, _ajuste(factura, **cambios))


def _saldo(cliente: TestClient, sesion: SesionPrueba, factura: int) -> tuple[str, str]:
    datos = _enviar(cliente, "GET", f"/api/v1/cobranzas/facturas/{factura}", sesion).json()
    return str(datos["estado"]), str(datos["saldo"])


# ----------------------------------------------------------------------------- tolerancia


def test_contabilidad_aprueba_dentro_de_la_tolerancia(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "1037.60")

    respuesta = _solicitar(cliente_http, contabilidad, factura)

    assert respuesta.status_code == 201, respuesta.text
    ajuste = respuesta.json()
    assert (ajuste["naturaleza"], ajuste["monto"], ajuste["estado"]) == (
        "FALTANTE",
        "0.40",
        "APROBADA",
    )
    assert ajuste["nivel_aprobacion"] == "CONTABILIDAD"
    assert ajuste["solicitado_por"] == ajuste["resuelto_por"] == contabilidad.usuario
    assert ajuste["fecha"] == str(HOY)
    assert _saldo(cliente_http, contabilidad, factura) == ("PAGADA", "0.00")


def test_excedente_dentro_de_la_tolerancia(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "1039.50")

    ajuste = _solicitar(cliente_http, contabilidad, factura, tipo="OTRO").json()

    assert (ajuste["naturaleza"], ajuste["monto"], ajuste["estado"]) == (
        "EXCEDENTE",
        "1.50",
        "APROBADA",
    )
    assert _saldo(cliente_http, contabilidad, factura) == ("PAGADA", "0.00")


def test_gerencia_aprueba_por_encima_de_la_tolerancia(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, gerencia: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "938.00")  # penalidad de 100 aplicada por la entidad
    solicitado = _solicitar(
        cliente_http,
        contabilidad,
        factura,
        tipo="PENALIDAD",
        hipervinculo_documento="https://drive.google.com/file/d/penalidad/view",
    ).json()
    url = f"{URL}/{solicitado['id_ajuste']}"

    por_contabilidad = _enviar(cliente_http, "POST", f"{url}/aprobar", contabilidad)
    pendientes = _enviar(cliente_http, "GET", f"{URL}?estado=PENDIENTE", gerencia).json()
    otro = _solicitar(cliente_http, contabilidad, factura, monto="1.00")
    aprobado = _enviar(cliente_http, "POST", f"{url}/aprobar", gerencia)
    de_nuevo = _enviar(cliente_http, "POST", f"{url}/aprobar", gerencia)

    assert (solicitado["estado"], solicitado["nivel_aprobacion"]) == ("PENDIENTE", "GERENCIA")
    assert solicitado["resuelto_por"] is None
    assert (por_contabilidad.status_code, por_contabilidad.json()["codigo"]) == (
        403,
        "APROBACION_GERENCIA",
    )
    assert [a["id_ajuste"] for a in pendientes["items"]] == [solicitado["id_ajuste"]]
    assert (otro.status_code, otro.json()["codigo"]) == (409, "AJUSTE_PENDIENTE")
    assert aprobado.status_code == 200
    assert (aprobado.json()["estado"], aprobado.json()["resuelto_por"]) == (
        "APROBADA",
        gerencia.usuario,
    )
    assert de_nuevo.json()["codigo"] == "AJUSTE_NO_PENDIENTE"
    assert _saldo(cliente_http, contabilidad, factura) == ("PAGADA", "0.00")
    acciones = db.scalars(
        select(EventoAuditoriaDB.accion).where(EventoAuditoriaDB.entidad == "ajuste_saldo")
    ).all()
    assert sorted(acciones) == ["APROBAR", "CREAR"]


def test_la_tolerancia_es_acumulada_por_factura(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, gerencia: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "1032.00")  # faltan 6.00

    primero = _solicitar(cliente_http, contabilidad, factura, monto="3.00").json()
    segundo = _solicitar(cliente_http, contabilidad, factura, monto="3.00").json()
    aprobado = _enviar(cliente_http, "POST", f"{URL}/{segundo['id_ajuste']}/aprobar", gerencia)

    assert primero["estado"] == "APROBADA"
    # 3.00 + 3.00 supera los S/ 5.00: el segundo ajuste no lo aprueba Contabilidad.
    assert (segundo["estado"], segundo["nivel_aprobacion"]) == ("PENDIENTE", "GERENCIA")
    assert aprobado.json()["estado"] == "APROBADA"
    assert _saldo(cliente_http, contabilidad, factura) == ("PAGADA", "0.00")


def test_validaciones_de_la_solicitud(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "1037.00")
    pagada = _factura_pagada(db, "1038.00")
    cliente = f.crear_cliente(db)
    anulada = f.crear_comprobante(db, id_cliente=cliente)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=nota, id_factura=anulada)

    def codigo(id_comprobante: int, **cambios: Any) -> str:
        return str(
            _solicitar(cliente_http, contabilidad, id_comprobante, **cambios).json()["codigo"]
        )

    assert codigo(pagada) == "SIN_DIFERENCIA"
    assert codigo(factura, monto="1.01") == "AJUSTE_EXCEDE_SALDO"
    assert codigo(factura, fecha=str(HOY + timedelta(days=1))) == "FECHA_FUTURA"
    assert codigo(factura, fecha="2026-01-14") == "FECHA_ANTERIOR"
    assert codigo(anulada) == "FACTURA_ANULADA"
    assert codigo(nota) == "NO_ES_FACTURA"
    assert codigo(999999) == "FACTURA_INEXISTENTE"
    sin_sustento = _enviar(
        cliente_http, "POST", URL, contabilidad, _ajuste(factura, observacion="")
    )
    assert sin_sustento.status_code == 422


# ----------------------------------------------------------------------------- resolución


def test_rechazo_y_retiro(
    db: Session,
    cliente_http: TestClient,
    contabilidad: SesionPrueba,
    gerencia: SesionPrueba,
    sesion_de: CrearSesion,
) -> None:
    factura = _factura_pagada(db, "1000.00")
    otra_contadora = sesion_de("CONTABILIDAD")
    solicitado = _solicitar(cliente_http, contabilidad, factura, tipo="COMISION_BANCARIA").json()
    url = f"{URL}/{solicitado['id_ajuste']}"
    motivo = {"motivo": "No corresponde: el cliente completará el pago"}

    ajeno = _enviar(cliente_http, "POST", f"{url}/rechazar", otra_contadora, motivo)
    rechazado = _enviar(cliente_http, "POST", f"{url}/rechazar", gerencia, motivo)
    otra_vez = _enviar(cliente_http, "POST", f"{url}/rechazar", gerencia, motivo)
    retirable = _solicitar(cliente_http, contabilidad, factura, monto="10.00").json()
    retirado = _enviar(
        cliente_http, "POST", f"{URL}/{retirable['id_ajuste']}/rechazar", contabilidad, motivo
    )

    assert ajeno.json()["codigo"] == "APROBACION_GERENCIA"
    assert (rechazado.json()["estado"], rechazado.json()["motivo_rechazo"]) == (
        "RECHAZADA",
        motivo["motivo"],
    )
    assert otra_vez.json()["codigo"] == "AJUSTE_NO_PENDIENTE"
    assert retirado.json()["estado"] == "RECHAZADA"
    assert _saldo(cliente_http, contabilidad, factura) == ("PARCIAL", "38.00")


def test_aprobacion_de_un_ajuste_desactualizado(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, gerencia: SesionPrueba
) -> None:
    factura = _factura_pagada(db, "1000.00")
    solicitado = _solicitar(cliente_http, contabilidad, factura).json()  # 38.00, Gerencia
    f.registrar_pago(db, factura, monto=Decimal("30.00"), fecha=date(2026, 3, 1))

    respuesta = _enviar(cliente_http, "POST", f"{URL}/{solicitado['id_ajuste']}/aprobar", gerencia)

    assert respuesta.json()["codigo"] == "AJUSTE_DESACTUALIZADO"


def test_anular_un_ajuste_aprobado(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, gerencia: SesionPrueba
) -> None:
    menor = _factura_pagada(db, "1037.00")
    mayor = _factura_pagada(db, "1000.00")
    aprobado = _solicitar(cliente_http, contabilidad, menor).json()
    de_gerencia = _solicitar(cliente_http, gerencia, mayor).json()
    motivo = {"motivo": "Se registró en la factura equivocada"}

    anulado = _enviar(
        cliente_http, "POST", f"{URL}/{aprobado['id_ajuste']}/anular", contabilidad, motivo
    )
    otra_vez = _enviar(
        cliente_http, "POST", f"{URL}/{aprobado['id_ajuste']}/anular", contabilidad, motivo
    )
    mayor_por_contabilidad = _enviar(
        cliente_http, "POST", f"{URL}/{de_gerencia['id_ajuste']}/anular", contabilidad, motivo
    )
    detalle = _enviar(cliente_http, "GET", f"{URL}/{aprobado['id_ajuste']}", contabilidad).json()
    filtrado = _enviar(
        cliente_http,
        "GET",
        f"{URL}?id_comprobante={menor}&tipo=REDONDEO&desde=2026-01-01&hasta={HOY}",
        contabilidad,
    ).json()

    assert de_gerencia["estado"] == "APROBADA"  # Gerencia registra y aprueba
    assert anulado.status_code == 200
    assert (detalle["estado"], detalle["anulado_por"]) == ("ANULADA", contabilidad.usuario)
    assert detalle["motivo_anulacion"] == motivo["motivo"]
    assert otra_vez.json()["codigo"] == "AJUSTE_NO_APROBADO"
    assert mayor_por_contabilidad.json()["codigo"] == "APROBACION_GERENCIA"
    assert _saldo(cliente_http, contabilidad, menor) == ("PARCIAL", "1.00")
    assert filtrado["total"] == 1
    assert _enviar(cliente_http, "GET", f"{URL}/999999", contabilidad).status_code == 404


def test_permisos_de_ajustes(db: Session, cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    factura = _factura_pagada(db, "1037.00")
    ventas = sesion_de("VENTAS")

    assert _enviar(cliente_http, "GET", URL, ventas).status_code == 200
    assert _solicitar(cliente_http, ventas, factura).status_code == 403
    assert _enviar(cliente_http, "POST", f"{URL}/1/aprobar", ventas).status_code == 403
