"""Facturación de punta a punta: borradores, emisión de facturas y notas de crédito."""

from datetime import timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import (
    CrearSesion,
    SesionPrueba,
    consultas_ejecutadas,
    iniciar_sesion,
)

BORRADORES = "/api/v1/borradores"
COMPROBANTES = "/api/v1/comprobantes"
HOY = hoy_peru()
EN_30_DIAS = (HOY + timedelta(days=30)).isoformat()


@pytest.fixture
def ventas(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("VENTAS")


@pytest.fixture
def contabilidad(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("CONTABILIDAD")


@pytest.fixture
def escenario(db: Session) -> dict[str, int]:
    """Cliente con dirección principal, proyecto asociado y un entregable del catálogo."""
    cliente = f.crear_cliente(db, nombre="MINISTERIO DE TRANSPORTES")
    entregable = db.execute(
        text(
            "SELECT e.IdTipoEntregable FROM cat_tipo_entregable e JOIN cat_linea_servicio l "
            "USING (IdLineaServicio) WHERE l.Codigo = 'PAC' AND e.Codigo = 'PROPUESTA_TECNICA'"
        )
    ).scalar_one()
    return {
        "cliente": cliente,
        "direccion": f.crear_direccion(
            db, cliente, direccion="JR. ZORRITOS 1203 - LIMA", principal=True
        ),
        "proyecto": f.crear_proyecto(db, cliente, nombre="PAC CARRETERA LIMA - CANTA"),
        "entregable": int(entregable),
    }


def _factura(escenario: dict[str, int], **cambios: Any) -> dict[str, Any]:
    """Base 15 000 (IGV 2 700, total 17 700); detracción 12 % = 2 124; neto 15 576."""
    return {
        "tipo": "FACTURA",
        "id_contratante": escenario["cliente"],
        "id_direccion": escenario["direccion"],
        "id_proyecto": escenario["proyecto"],
        "conceptos": [
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "PAGO 1: Plan de trabajo",
                "valor_unitario": "10000",
            },
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "PAGO 2: Informe de campo",
                "cantidad": "2",
                "valor_unitario": "2500",
            },
        ],
        "cuotas": [{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "15576.00"}],
        **cambios,
    }


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: Any = None
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _borrador(cliente: TestClient, sesion: SesionPrueba, cuerpo: dict[str, Any]) -> dict[str, Any]:
    respuesta = _enviar(cliente, "POST", BORRADORES, sesion, cuerpo)
    assert respuesta.status_code == 201, respuesta.text
    datos: dict[str, Any] = respuesta.json()
    return datos


def _emitir(
    cliente: TestClient, sesion: SesionPrueba, id_borrador: int, **datos: Any
) -> httpx.Response:
    return _enviar(cliente, "POST", f"{BORRADORES}/{id_borrador}/emitir", sesion, datos)


def _factura_emitida(
    cliente: TestClient, ventas: SesionPrueba, contabilidad: SesionPrueba, cuerpo: dict[str, Any]
) -> dict[str, Any]:
    borrador = _borrador(cliente, ventas, cuerpo)
    respuesta = _emitir(cliente, contabilidad, borrador["id_borrador"])
    assert respuesta.status_code == 201, respuesta.text
    datos: dict[str, Any] = respuesta.json()
    return datos


# ----------------------------------------------------------------------------- facturas


def test_flujo_completo_de_factura_al_credito_con_detraccion(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario))

    calculo = borrador["calculo"]
    assert borrador["estado"] == "BORRADOR"
    assert [Decimal(calculo[k]) for k in ("valor_venta", "igv", "total")] == [
        Decimal("15000.00"),
        Decimal("2700.00"),
        Decimal("17700.00"),
    ]
    assert calculo["detraccion"]["aplica"] is True
    assert Decimal(calculo["detraccion"]["monto_soles"]) == Decimal("2124")
    assert Decimal(calculo["neto_pendiente"]) == Decimal("15576.00")

    # Ventas prepara pero no emite.
    assert _emitir(cliente_http, ventas, borrador["id_borrador"]).status_code == 403

    emitida = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert emitida.status_code == 201, emitida.text
    factura = emitida.json()
    assert emitida.headers["Location"] == f"{COMPROBANTES}/{factura['id_comprobante']}"
    assert factura["numero_comprobante"] == "E001-00000001"
    assert factura["fecha_emision"] == HOY.isoformat()
    assert factura["tipo_operacion"] == "1001"
    assert factura["condicion_pago"] == "CREDITO"
    assert Decimal(factura["total"]) == Decimal("17700.00")
    assert factura["cliente"]["fuente"] == "EMISION"
    assert factura["cliente"]["nombre_empresa"] == "MINISTERIO DE TRANSPORTES"
    assert factura["direccion"]["direccion"] == "JR. ZORRITOS 1203 - LIMA"
    assert [c["descripcion"] for c in factura["conceptos"]] == [
        "PAGO 1: Plan de trabajo",
        "PAGO 2: Informe de campo",
    ]
    assert factura["cuotas"] == [{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "15576.00"}]
    detraccion = factura["detraccion"]
    assert (detraccion["estado"], detraccion["codigo_bien_servicio"]) == ("PENDIENTE", "022")
    assert (Decimal(detraccion["porcentaje"]), Decimal(detraccion["monto"])) == (
        Decimal("12.00"),
        Decimal("2124.00"),
    )

    cerrado = _enviar(cliente_http, "GET", f"{BORRADORES}/{borrador['id_borrador']}", ventas).json()
    assert cerrado["estado"] == "EMITIDO"
    assert cerrado["id_comprobante"] == factura["id_comprobante"]
    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "EMITIR",
            EventoAuditoriaDB.id_entidad == str(factura["id_comprobante"]),
        )
    ).one()
    assert evento.id_usuario == contabilidad.id_usuario
    assert evento.despues is not None and evento.despues["numero"] == "E001-00000001"


def test_el_comprobante_conserva_los_datos_del_cliente_al_emitir(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    db.execute(
        text("UPDATE contratantes SET NombreEmpresa = 'NOMBRE NUEVO' WHERE IdContratante = :c"),
        {"c": escenario["cliente"]},
    )
    db.commit()

    datos = _enviar(
        cliente_http, "GET", f"{COMPROBANTES}/{factura['id_comprobante']}", ventas
    ).json()

    assert datos["cliente"]["nombre_empresa"] == "MINISTERIO DE TRANSPORTES"
    assert datos["cliente_razon_social"] == "MINISTERIO DE TRANSPORTES"


def test_numeracion_correlativa_por_tipo(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    primera = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    segunda = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))

    assert [primera["correlativo"], segunda["correlativo"]] == [1, 2]
    series = _enviar(cliente_http, "GET", "/api/v1/series", ventas).json()
    factura = next(s for s in series if s["codigo_sunat"] == "01")
    assert factura["siguiente_correlativo"] == 3


def test_factura_al_contado_bajo_el_minimo_de_detraccion(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    cuerpo = _factura(
        escenario,
        condicion_pago="CONTADO",
        cuotas=[],
        conceptos=[
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "Capacitación",
                "valor_unitario": "500",
            }
        ],
    )

    factura = _factura_emitida(cliente_http, ventas, contabilidad, cuerpo)

    assert Decimal(factura["total"]) == Decimal("590.00")
    assert factura["tipo_operacion"] == "0101"
    assert factura["detraccion"]["estado"] == "NO_APLICA"
    assert factura["detraccion"]["monto"] is None
    assert factura["cuotas"] == []


def test_venta_no_sujeta_a_detraccion(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    cuerpo = _factura(
        escenario,
        codigo_detraccion=None,
        cuotas=[{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "17700.00"}],
    )

    factura = _factura_emitida(cliente_http, ventas, contabilidad, cuerpo)

    assert factura["tipo_operacion"] == "0101"
    assert factura["detraccion"]["estado"] == "NO_APLICA"


def test_factura_en_dolares(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    conceptos = [
        {
            "id_tipo_entregable": escenario["entregable"],
            "descripcion": "Supervisión",
            "valor_unitario": "1000",
        }
    ]
    sin_tipo_cambio = _enviar(
        cliente_http,
        "POST",
        BORRADORES,
        ventas,
        _factura(escenario, moneda="USD", conceptos=conceptos),
    )
    cuerpo = _factura(
        escenario,
        moneda="USD",
        tipo_cambio="3.7500",
        conceptos=conceptos,
        cuotas=[{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "1038.40"}],
    )

    factura = _factura_emitida(cliente_http, ventas, contabilidad, cuerpo)

    assert sin_tipo_cambio.json()["codigo"] == "TIPO_CAMBIO_REQUERIDO"
    assert factura["moneda"] == "USD"
    assert Decimal(factura["tipo_cambio"]) == Decimal("3.7500")
    assert Decimal(factura["detraccion"]["monto"]) == Decimal("531")  # en soles


@pytest.mark.parametrize(
    ("cambios", "codigo"),
    [
        (
            {"conceptos": [{"descripcion": "Sin catálogo", "valor_unitario": "100"}]},
            "ENTREGABLE_REQUERIDO",
        ),
        (
            {
                "conceptos": [
                    {"id_tipo_entregable": 9999, "descripcion": "X Y Z", "valor_unitario": "100"}
                ]
            },
            "ENTREGABLE_INVALIDO",
        ),
        ({"id_proyecto": 999999}, "PROYECTO_NO_ASOCIADO"),
        ({"id_direccion": 999999}, "DIRECCION_AJENA"),
        ({"tipo_cambio": "3.75"}, "TIPO_CAMBIO_INNECESARIO"),
        ({"id_contrato": 999999}, "CONTRATO_AJENO"),
        ({"conceptos": []}, "VALIDACION"),
    ],
)
def test_borrador_rechazado(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    escenario: dict[str, int],
    cambios: dict[str, Any],
    codigo: str,
) -> None:
    respuesta = _enviar(cliente_http, "POST", BORRADORES, ventas, _factura(escenario, **cambios))

    assert respuesta.status_code == 422, respuesta.text
    assert respuesta.json()["codigo"] == codigo


def test_cliente_inactivo_no_recibe_comprobantes(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario))
    db.execute(
        text("UPDATE contratantes SET Activo = 0 WHERE IdContratante = :c"),
        {"c": escenario["cliente"]},
    )
    db.commit()

    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert respuesta.json()["codigo"] == "CLIENTE_INACTIVO"


@pytest.mark.parametrize(
    ("cambios", "emision", "codigo"),
    [
        (
            {"cuotas": [{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "15000.00"}]},
            {},
            "CUOTAS_NO_CUADRAN",
        ),
        ({"cuotas": []}, {}, "CUOTAS_REQUERIDAS"),
        ({"condicion_pago": "CONTADO"}, {}, "CUOTAS_EN_CONTADO"),
        ({}, {"fecha_emision": (HOY + timedelta(days=1)).isoformat()}, "FECHA_FUTURA"),
        ({}, {"correlativo": 5}, "CORRELATIVO_INVALIDO"),
        ({}, {"serie": "Z999"}, "SERIE_NO_DISPONIBLE"),
    ],
)
def test_emision_rechazada(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
    cambios: dict[str, Any],
    emision: dict[str, Any],
    codigo: str,
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario, **cambios))

    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"], **emision)

    assert respuesta.status_code == 422, respuesta.text
    assert respuesta.json()["codigo"] == codigo
    # El número no se consumió.
    assert (
        _enviar(cliente_http, "GET", f"{BORRADORES}/{borrador['id_borrador']}", ventas).json()[
            "estado"
        ]
        == "BORRADOR"
    )


def test_fecha_no_anterior_al_comprobante_previo(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    f.crear_comprobante(db, id_cliente=escenario["cliente"], fecha=HOY)  # E001-1 de hoy
    borrador = _borrador(cliente_http, ventas, _factura(escenario))

    ayer = _emitir(
        cliente_http,
        contabilidad,
        borrador["id_borrador"],
        fecha_emision=(HOY - timedelta(days=1)).isoformat(),
    )
    usado = _emitir(cliente_http, contabilidad, borrador["id_borrador"], correlativo=1)
    valido = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert ayer.json()["codigo"] == "FECHA_FUERA_DE_ORDEN"
    assert usado.status_code == 409
    assert usado.json()["codigo"] == "CORRELATIVO_USADO"
    assert valido.json()["correlativo"] == 2


def test_varias_series_activas_exigen_indicar_cual(
    cliente_http: TestClient,
    admin: SesionPrueba,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    _enviar(cliente_http, "POST", "/api/v1/series", admin, {"codigo_sunat": "01", "serie": "F001"})
    borrador = _borrador(cliente_http, ventas, _factura(escenario))

    sin_serie = _emitir(cliente_http, contabilidad, borrador["id_borrador"])
    con_serie = _emitir(cliente_http, contabilidad, borrador["id_borrador"], serie="F001")

    assert sin_serie.json()["codigo"] == "SERIE_REQUERIDA"
    assert con_serie.json()["numero_comprobante"] == "F001-00000001"


# ----------------------------------------------------------------------------- borradores


def test_reemplazar_y_descartar_un_borrador(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario))
    url = f"{BORRADORES}/{borrador['id_borrador']}"
    nuevo = _factura(
        escenario,
        condicion_pago="CONTADO",
        cuotas=[],
        conceptos=[
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "Único pago",
                "valor_unitario": "100",
            }
        ],
    )

    reemplazado = _enviar(cliente_http, "PUT", url, ventas, nuevo)
    otro_tipo = _enviar(
        cliente_http,
        "PUT",
        url,
        ventas,
        {
            "tipo": "NOTA_CREDITO",
            "codigo_tipo_nota": "04",
            "motivo": "X Y Z",
            "facturas": [{"id_factura": 1}],
        },
    )
    descartado = _enviar(
        cliente_http, "POST", f"{url}/descartar", ventas, {"motivo": "Se facturará en enero"}
    )
    editar_descartado = _enviar(cliente_http, "PUT", url, ventas, nuevo)
    emitir_descartado = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert [c["descripcion"] for c in reemplazado.json()["conceptos"]] == ["Único pago"]
    assert otro_tipo.json()["codigo"] == "TIPO_DISTINTO"
    assert descartado.json()["estado"] == "DESCARTADO"
    assert descartado.json()["motivo_descarte"] == "Se facturará en enero"
    assert editar_descartado.json()["codigo"] == "BORRADOR_CERRADO"
    assert emitir_descartado.json()["codigo"] == "BORRADOR_CERRADO"


def test_listado_de_borradores(
    cliente_http: TestClient, ventas: SesionPrueba, escenario: dict[str, int]
) -> None:
    primero = _borrador(cliente_http, ventas, _factura(escenario))
    _borrador(cliente_http, ventas, _factura(escenario))
    _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/{primero['id_borrador']}/descartar",
        ventas,
        {"motivo": "Duplicado"},
    )

    pendientes = _enviar(cliente_http, "GET", BORRADORES, ventas).json()
    descartados = cliente_http.get(
        BORRADORES, params={"estado": "DESCARTADO"}, headers=ventas.cabeceras
    ).json()

    assert pendientes["total"] == 1
    assert Decimal(pendientes["items"][0]["total_estimado"]) == Decimal("17700.00")
    assert [b["id_borrador"] for b in descartados["items"]] == [primero["id_borrador"]]


def test_practicante_sin_permiso_no_ve_borradores(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    practicante = sesion_de("PRACTICANTE")
    con_lectura = sesion_de("PRACTICANTE", permisos=("comprobantes:leer",))

    assert _enviar(cliente_http, "GET", BORRADORES, practicante).status_code == 403
    assert _enviar(cliente_http, "GET", BORRADORES, con_lectura).status_code == 200


# ----------------------------------------------------------------------------- notas de crédito


def _nota(factura: dict[str, Any], **cambios: Any) -> dict[str, Any]:
    return {
        "tipo": "NOTA_CREDITO",
        "codigo_tipo_nota": "04",
        "motivo": "Descuento acordado en acta de conformidad",
        "facturas": [{"id_factura": factura["id_comprobante"]}],
        "conceptos": [{"descripcion": "Descuento global", "valor_unitario": "1000"}],
        **cambios,
    }


def test_nota_de_credito_por_descuento(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    borrador = _borrador(cliente_http, ventas, _nota(factura))

    nota = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert nota.status_code == 201, nota.text
    datos = nota.json()
    assert datos["numero_comprobante"] == "E001-00000001"  # serie propia de las notas
    assert datos["tipo_comprobante"] == "NC"
    assert datos["cliente"]["id_contratante"] == escenario["cliente"]
    assert datos["nota_credito"]["codigo_tipo_nota"] == "04"
    assert datos["nota_credito"]["tipo_afectacion"] == "DESCUENTO"
    assert Decimal(datos["nota_credito"]["facturas"][0]["monto_afectado"]) == Decimal("1180.00")
    afectada = _enviar(
        cliente_http, "GET", f"{COMPROBANTES}/{factura['id_comprobante']}", ventas
    ).json()
    assert [n["id_comprobante"] for n in afectada["notas_credito"]] == [datos["id_comprobante"]]
    assert afectada["detraccion"]["estado"] == "PENDIENTE"  # un descuento no anula la detracción

    excesiva = _borrador(
        cliente_http,
        ventas,
        _nota(factura, conceptos=[{"descripcion": "Descuento", "valor_unitario": "15000"}]),
    )
    respuesta = _emitir(cliente_http, contabilidad, excesiva["id_borrador"])
    assert respuesta.json()["codigo"] == "CREDITO_INSUFICIENTE"


def test_anulacion_copia_las_lineas_y_libera_la_detraccion(
    db: Session,
    cliente_http: TestClient,
    admin: SesionPrueba,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    anulacion = _nota(
        factura, codigo_tipo_nota="01", motivo="Anulación de la operación", conceptos=[]
    )
    borrador = _borrador(cliente_http, ventas, anulacion)
    assert [c["descripcion"] for c in borrador["conceptos"]] == [
        c["descripcion"] for c in factura["conceptos"]
    ]

    # Emitir una anulación exige además comprobantes:anular.
    _enviar(
        cliente_http,
        "POST",
        "/api/v1/roles",
        admin,
        {
            "codigo": "EMISOR",
            "nombre": "Emisor sin anulación",
            "descripcion": "Prueba",
            "permisos": ["comprobantes:leer", "comprobantes:emitir"],
        },
    )
    _, usuario = f.crear_usuario(db, roles=["EMISOR"])
    emisor = iniciar_sesion(cliente_http, usuario)
    sin_permiso = cliente_http.post(
        f"{BORRADORES}/{borrador['id_borrador']}/emitir",
        json={},
        headers={"Authorization": f"Bearer {emisor['access_token']}"},
    )
    assert sin_permiso.status_code == 403

    nota = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert nota.status_code == 201, nota.text
    assert Decimal(nota.json()["total"]) == Decimal("17700.00")
    assert nota.json()["nota_credito"]["tipo_afectacion"] == "ANULACION"
    anulada = _enviar(
        cliente_http, "GET", f"{COMPROBANTES}/{factura['id_comprobante']}", ventas
    ).json()
    assert anulada["detraccion"]["estado"] == "NO_APLICA"
    otra = _enviar(cliente_http, "POST", BORRADORES, ventas, anulacion)
    assert otra.json()["codigo"] == "FACTURA_ANULADA"


def test_anulacion_parcial_rechazada(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    borrador = _borrador(cliente_http, ventas, _nota(factura, codigo_tipo_nota="01"))

    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert respuesta.json()["codigo"] == "ANULACION_PARCIAL"


def test_nota_que_modifica_varias_facturas(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    pequena = _factura(
        escenario,
        conceptos=[
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "Entregable",
                "valor_unitario": "1000",
            }
        ],
        cuotas=[{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "1038.00"}],  # 1180 - 142
    )
    primera = _factura_emitida(cliente_http, ventas, contabilidad, pequena)
    segunda = _factura_emitida(cliente_http, ventas, contabilidad, pequena)
    facturas = [
        {"id_factura": primera["id_comprobante"], "monto_afectado": "590.00"},
        {"id_factura": segunda["id_comprobante"], "monto_afectado": "590.00"},
    ]
    sin_sustento = _enviar(
        cliente_http,
        "POST",
        BORRADORES,
        ventas,
        _nota(primera, codigo_tipo_nota="09", facturas=facturas),
    )
    descuadre = _borrador(
        cliente_http,
        ventas,
        _nota(
            primera,
            codigo_tipo_nota="09",
            facturas=[facturas[0], {**facturas[1], "monto_afectado": "100.00"}],
            sustento_multiple="Ajuste de valor",
        ),
    )
    correcta = _borrador(
        cliente_http,
        ventas,
        _nota(
            primera,
            codigo_tipo_nota="09",
            facturas=facturas,
            sustento_multiple="Ajuste de valor sobre ambos entregables",
        ),
    )

    assert sin_sustento.json()["codigo"] == "SUSTENTO_REQUERIDO"
    assert (
        _emitir(cliente_http, contabilidad, descuadre["id_borrador"]).json()["codigo"]
        == "MONTOS_NO_CUADRAN"
    )
    nota = _emitir(cliente_http, contabilidad, correcta["id_borrador"])
    assert nota.status_code == 201, nota.text
    afectadas = nota.json()["nota_credito"]["facturas"]
    assert [Decimal(a["monto_afectado"]) for a in afectadas] == [
        Decimal("590.00"),
        Decimal("590.00"),
    ]


# ----------------------------------------------------------------------------- consulta y enlaces


def test_enlaces_del_comprobante(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    url = f"{COMPROBANTES}/{factura['id_comprobante']}/enlaces"
    enlaces = {
        "pdf": "https://drive.google.com/file/d/pdf/view",
        "xml": "https://drive.google.com/file/d/xml/view",
        "cdr": "https://drive.google.com/file/d/cdr/view",
    }

    registrado = _enviar(cliente_http, "PATCH", url, contabilidad, enlaces)
    inseguro = _enviar(cliente_http, "PATCH", url, contabilidad, {"pdf": "http://x.pe/a.pdf"})
    sin_permiso = _enviar(cliente_http, "PATCH", url, ventas, enlaces)

    assert registrado.json()["enlaces"] == enlaces
    assert inseguro.status_code == 422
    assert sin_permiso.status_code == 403


def test_listado_de_comprobantes_con_filtros(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    otro_cliente = f.crear_cliente(db)
    f.crear_comprobante(db, id_cliente=otro_cliente, fecha=HOY)

    del_cliente = cliente_http.get(
        COMPROBANTES, params={"id_contratante": escenario["cliente"]}, headers=ventas.cabeceras
    ).json()
    por_numero = cliente_http.get(
        COMPROBANTES, params={"tipo": "01", "correlativo": 1}, headers=ventas.cabeceras
    ).json()
    por_fecha = cliente_http.get(
        COMPROBANTES,
        params={"desde": HOY.isoformat(), "hasta": HOY.isoformat()},
        headers=ventas.cabeceras,
    ).json()

    assert del_cliente["total"] == 1
    assert del_cliente["items"][0]["cliente_razon_social"] == "MINISTERIO DE TRANSPORTES"
    assert por_numero["total"] == 1
    assert por_fecha["total"] == 2


# ------------------------------------------------------------------------ validaciones de notas


def test_validaciones_del_borrador_de_nota(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    otro_cliente = f.crear_cliente(db)
    ajena = f.crear_comprobante(db, id_cliente=otro_cliente, fecha=HOY)
    nc_historica = f.crear_comprobante(db, id_cliente=escenario["cliente"], codigo_sunat="07")
    sin_lineas = f.crear_comprobante(db, id_cliente=escenario["cliente"], fecha=HOY)
    id_factura = factura["id_comprobante"]

    casos: list[tuple[dict[str, Any], str]] = [
        (
            {"facturas": [{"id_factura": id_factura}, {"id_factura": id_factura}]},
            "FACTURA_REPETIDA",
        ),
        ({"facturas": [{"id_factura": nc_historica}]}, "FACTURA_INEXISTENTE"),
        ({"facturas": [{"id_factura": 999999}]}, "FACTURA_INEXISTENTE"),
        (
            {
                "facturas": [
                    {"id_factura": id_factura, "monto_afectado": "1"},
                    {"id_factura": ajena, "monto_afectado": "1"},
                ],
                "sustento_multiple": "Prueba",
            },
            "FACTURAS_INCOMPATIBLES",
        ),
        (
            {
                "codigo_tipo_nota": "01",
                "facturas": [{"id_factura": id_factura}, {"id_factura": sin_lineas}],
            },
            "ANULACION_MULTIPLE",
        ),
        (
            {
                "facturas": [{"id_factura": id_factura}, {"id_factura": sin_lineas}],
                "sustento_multiple": "Prueba",
            },
            "MONTO_AFECTADO_REQUERIDO",
        ),
        ({"conceptos": []}, "CONCEPTOS_REQUERIDOS"),
        (
            {"codigo_tipo_nota": "01", "facturas": [{"id_factura": sin_lineas}], "conceptos": []},
            "CONCEPTOS_REQUERIDOS",
        ),
    ]
    for cambios, codigo in casos:
        respuesta = _enviar(cliente_http, "POST", BORRADORES, ventas, _nota(factura, **cambios))
        assert respuesta.status_code == 422, cambios
        assert respuesta.json()["codigo"] == codigo, cambios


def test_reemplazar_un_borrador_de_nota(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    borrador = _borrador(cliente_http, ventas, _nota(factura))

    nuevo = _nota(
        factura,
        motivo="Descuento corregido",
        conceptos=[{"descripcion": "Descuento", "valor_unitario": "500"}],
    )
    respuesta = _enviar(
        cliente_http, "PUT", f"{BORRADORES}/{borrador['id_borrador']}", ventas, nuevo
    )

    assert respuesta.json()["motivo"] == "Descuento corregido"
    assert Decimal(respuesta.json()["calculo"]["total"]) == Decimal("590.00")
    assert respuesta.json()["calculo"]["detraccion"] is None


def test_nota_no_anterior_a_la_factura(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    borrador = _borrador(cliente_http, ventas, _nota(factura))

    ayer = (HOY - timedelta(days=1)).isoformat()
    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"], fecha_emision=ayer)

    assert respuesta.json()["codigo"] == "FECHA_ANTERIOR"


def test_dos_anulaciones_preparadas_a_la_vez(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    contado = _factura(
        escenario,
        codigo_detraccion=None,
        condicion_pago="CONTADO",
        cuotas=[],
    )
    factura = _factura_emitida(cliente_http, ventas, contabilidad, contado)
    anulacion = _nota(factura, codigo_tipo_nota="01", conceptos=[])
    primera = _borrador(cliente_http, ventas, anulacion)
    segunda = _borrador(cliente_http, ventas, anulacion)

    emitida = _emitir(cliente_http, contabilidad, primera["id_borrador"])
    repetida = _emitir(cliente_http, contabilidad, segunda["id_borrador"])

    assert emitida.status_code == 201, emitida.text
    assert repetida.json()["codigo"] == "FACTURA_ANULADA"
    # La factura no tenía detracción pendiente: sigue como NO_APLICA.
    anulada = _enviar(
        cliente_http, "GET", f"{COMPROBANTES}/{factura['id_comprobante']}", ventas
    ).json()
    assert anulada["detraccion"]["estado"] == "NO_APLICA"


# --------------------------------------------------------------------- validaciones de facturas


def test_validaciones_de_maestros_al_emitir(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    contrato = db.execute(
        text(
            "INSERT INTO contratosdeproyectos (IdProyecto, NroDocumentoProyecto, IdContratante1, "
            "ImporteTotal, TipoContrato) VALUES (:p, 'CONTRATO 1', :c, 100000, 'PRINCIPAL')"
        ),
        {"p": escenario["proyecto"], "c": escenario["cliente"]},
    ).lastrowid  # type: ignore[attr-defined]
    con_contrato = _borrador(
        cliente_http, ventas, _factura(escenario, id_contrato=contrato, id_direccion=None)
    )
    con_direccion = _borrador(cliente_http, ventas, _factura(escenario))
    db.execute(
        text("UPDATE contratosdeproyectos SET Estado = 'I' WHERE IdContratoProyecto = :c"),
        {"c": contrato},
    )
    db.execute(
        text(
            "UPDATE contratantedirecciones SET EsPrincipal = 0, Activa = 0 WHERE IdDireccion = :d"
        ),
        {"d": escenario["direccion"]},
    )
    db.commit()

    assert _emitir(cliente_http, contabilidad, con_contrato["id_borrador"]).json()["codigo"] == (
        "CONTRATO_INACTIVO"
    )
    assert _emitir(cliente_http, contabilidad, con_direccion["id_borrador"]).json()["codigo"] == (
        "DIRECCION_INACTIVA"
    )
    inexistente = _enviar(
        cliente_http, "POST", BORRADORES, ventas, _factura(escenario, id_contratante=999999)
    )
    assert inexistente.json()["codigo"] == "CLIENTE_INEXISTENTE"
    assert _enviar(cliente_http, "GET", f"{BORRADORES}/999999", ventas).status_code == 404


def test_codigo_de_detraccion_sin_tasa_vigente(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario, codigo_detraccion="999"))

    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert borrador["calculo"] is None  # sin tasa no hay vista previa
    assert respuesta.json()["codigo"] == "TASA_NO_VIGENTE"


def test_listado_de_borradores_por_tipo_y_cliente(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    _borrador(cliente_http, ventas, _nota(factura))
    _borrador(cliente_http, ventas, _factura(escenario))

    def contar(**filtros: object) -> int:
        datos = cliente_http.get(BORRADORES, params=filtros, headers=ventas.cabeceras).json()
        return int(datos["total"])

    assert contar(tipo="NOTA_CREDITO") == 1
    assert contar(tipo="FACTURA") == 1
    assert contar(id_contratante=escenario["cliente"]) == 2
    assert contar(id_contratante=f.crear_cliente(db)) == 0


def test_listado_de_borradores_por_lote_igual_al_detalle(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    """El listado arma los borradores por lote: mismos datos que el detalle, sin N+1."""
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    otra = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    _borrador(cliente_http, ventas, _factura(escenario))
    _borrador(cliente_http, ventas, _nota(factura))
    correccion = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/correcciones",
        contabilidad,
        {"id_comprobante": otra["id_comprobante"], "motivo": "Dirección equivocada"},
    )
    assert correccion.status_code == 201, correccion.text

    listado = _enviar(cliente_http, "GET", BORRADORES, ventas).json()
    assert listado["total"] == 3
    for item in listado["items"]:
        detalle = _enviar(cliente_http, "GET", f"{BORRADORES}/{item['id_borrador']}", ventas)
        datos = detalle.json()
        comunes = item.keys() & datos.keys()
        assert len(comunes) >= 7
        assert {k: datos[k] for k in comunes} == {k: item[k] for k in comunes}
    por_tipo = {(b["tipo"], b["correccion_de"]): b for b in listado["items"]}
    assert por_tipo[("FACTURA", otra["numero_comprobante"])]["total_estimado"] == "17700.00"
    assert por_tipo[("FACTURA", None)]["total_estimado"] == "17700.00"
    assert por_tipo[("NOTA_CREDITO", None)]["total_estimado"] == "1180.00"

    def consultas_del_listado(limite: int) -> int:
        with consultas_ejecutadas(db) as sentencias:
            respuesta = cliente_http.get(
                BORRADORES, params={"limite": limite}, headers=ventas.cabeceras
            )
        assert len(respuesta.json()["items"]) == limite
        return len(sentencias)

    assert consultas_del_listado(3) == consultas_del_listado(1)


# ---------------------------------------------------------------- nota tipo 13 (ajuste de cuotas)


def _ajuste(
    factura: dict[str, Any], cuotas: list[dict[str, Any]], **cambios: Any
) -> dict[str, Any]:
    return {
        "tipo": "NOTA_CREDITO",
        "codigo_tipo_nota": "13",
        "motivo": "Reprogramación acordada con el cliente",
        "facturas": [{"id_factura": factura["id_comprobante"]}],
        "cuotas": cuotas,
        **cambios,
    }


EN_60_DIAS = (HOY + timedelta(days=60)).isoformat()
EN_90_DIAS = (HOY + timedelta(days=90)).isoformat()
DOS_CUOTAS = [
    {"numero": 1, "vencimiento": EN_60_DIAS, "monto": "7788.00"},
    {"numero": 2, "vencimiento": EN_90_DIAS, "monto": "7788.00"},
]


def test_nota_13_reprograma_el_cronograma(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    borrador = _borrador(cliente_http, ventas, _ajuste(factura, DOS_CUOTAS))

    assert Decimal(borrador["calculo"]["total"]) == Decimal("0.00")
    assert borrador["conceptos"][0]["descripcion"] == "Ajuste de montos y/o fechas de pago"

    nota = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert nota.status_code == 201, nota.text
    datos = nota.json()
    assert Decimal(datos["total"]) == Decimal("0.00")
    assert datos["nota_credito"]["codigo_tipo_nota"] == "13"
    assert datos["nota_credito"]["tipo_afectacion"] == "AJUSTE"
    assert datos["nota_credito"]["afecta_saldo"] is False
    assert [c["vencimiento"] for c in datos["cuotas"]] == [EN_60_DIAS, EN_90_DIAS]
    original = _enviar(
        cliente_http, "GET", f"{COMPROBANTES}/{factura['id_comprobante']}", ventas
    ).json()
    # La factura conserva las cuotas con que se emitió; el cronograma vigente es el de la nota.
    assert [c["monto"] for c in original["cuotas"]] == ["15576.00"]
    vigente = original["cronograma_vigente"]
    assert vigente["origen_id_comprobante"] == datos["id_comprobante"]
    assert vigente["origen_numero"] == datos["numero_comprobante"]
    assert [c["monto"] for c in vigente["cuotas"]] == ["7788.00", "7788.00"]


def test_nota_13_cubre_solo_el_saldo_pendiente(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    f.registrar_pago(db, factura["id_comprobante"], monto=Decimal("5576.00"), fecha=HOY)
    excesiva = _borrador(cliente_http, ventas, _ajuste(factura, DOS_CUOTAS))
    correcta = _borrador(
        cliente_http,
        ventas,
        _ajuste(factura, [{"numero": 1, "vencimiento": EN_60_DIAS, "monto": "10000.00"}]),
    )

    rechazo = _emitir(cliente_http, contabilidad, excesiva["id_borrador"])
    emitida = _emitir(cliente_http, contabilidad, correcta["id_borrador"])

    assert rechazo.json()["codigo"] == "CUOTAS_NO_CUADRAN"
    assert "10000.00" in rechazo.json()["detail"]  # 15 576 - 5 576 pagados
    assert emitida.status_code == 201, emitida.text


def test_validaciones_de_la_nota_13(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    credito = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    contado = _factura_emitida(
        cliente_http,
        ventas,
        contabilidad,
        _factura(escenario, condicion_pago="CONTADO", cuotas=[], codigo_detraccion=None),
    )
    casos: list[tuple[dict[str, Any], str]] = [
        (_ajuste(contado, DOS_CUOTAS), "FACTURA_AL_CONTADO"),
        (_ajuste(credito, []), "CUOTAS_REQUERIDAS"),
        (
            _ajuste(
                credito, DOS_CUOTAS, conceptos=[{"descripcion": "Ajuste", "valor_unitario": "10"}]
            ),
            "IMPORTE_EN_AJUSTE",
        ),
        (
            _ajuste(
                credito,
                DOS_CUOTAS,
                facturas=[
                    {"id_factura": credito["id_comprobante"], "monto_afectado": "0"},
                    {"id_factura": contado["id_comprobante"], "monto_afectado": "0"},
                ],
                sustento_multiple="Prueba",
            ),
            "AJUSTE_MULTIPLE",
        ),
        (_nota(credito, cuotas=DOS_CUOTAS), "CUOTAS_EN_NOTA"),
    ]
    for cuerpo, codigo in casos:
        respuesta = _enviar(cliente_http, "POST", BORRADORES, ventas, cuerpo)
        assert respuesta.status_code == 422, cuerpo
        assert respuesta.json()["codigo"] == codigo, cuerpo


def test_nota_13_sin_saldo_pendiente(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    f.registrar_pago(db, factura["id_comprobante"], monto=Decimal("15576.00"), fecha=HOY)
    borrador = _borrador(cliente_http, ventas, _ajuste(factura, DOS_CUOTAS))

    respuesta = _emitir(cliente_http, contabilidad, borrador["id_borrador"])

    assert respuesta.json()["codigo"] == "SIN_SALDO_PENDIENTE"


# ----------------------------------------------------------------------------- registro


def _evento(db: Session, accion: str, id_entidad: object) -> EventoAuditoriaDB:
    evento = db.scalars(
        select(EventoAuditoriaDB)
        .where(
            EventoAuditoriaDB.accion == accion,
            EventoAuditoriaDB.entidad == "comprobante",
            EventoAuditoriaDB.id_entidad == str(id_entidad),
        )
        .order_by(EventoAuditoriaDB.id_evento.desc())
    ).first()
    assert evento is not None
    return evento


def test_listado_con_descripcion_y_estado_de_cobranza(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))

    respuesta = _enviar(cliente_http, "GET", f"{COMPROBANTES}?tipo=01", ventas)

    assert respuesta.status_code == 200, respuesta.text
    fila = next(
        i for i in respuesta.json()["items"] if i["id_comprobante"] == factura["id_comprobante"]
    )
    assert fila["descripcion"] == "PAGO 1: Plan de trabajo (+1)"
    assert fila["estado_cobranza"] == "SIN_PAGO"
    assert factura["descripcion"] == "PAGO 1: Plan de trabajo (+1)"
    assert factura["bloqueos"] == []
    assert factura["id_borrador_correccion"] is None


def test_editar_datos_internos_del_registro(
    db: Session,
    cliente_http: TestClient,
    sesion_de: CrearSesion,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    url = f"{COMPROBANTES}/{factura['id_comprobante']}"
    contrato = _enviar(
        cliente_http,
        "POST",
        f"/api/v1/proyectos/{escenario['proyecto']}/contratos",
        ventas,
        {
            "id_contratante": escenario["cliente"],
            "numero_documento": "ORDEN DE SERVICIO N.° 245-2026",
            "objeto": "Plan de afectaciones",
            "fecha_suscripcion": HOY.isoformat(),
            "importe_total": "50000.00",
        },
    )
    assert contrato.status_code == 201, contrato.text
    id_contrato = contrato.json()["id_contrato"]

    con_contrato = _enviar(cliente_http, "PATCH", url, ventas, {"id_contrato": id_contrato})
    assert con_contrato.status_code == 200, con_contrato.text
    assert con_contrato.json()["id_contrato"] == id_contrato

    # El proyecto se dividió en dos: la factura pasa al nuevo y el contrato del anterior sale.
    nuevo = f.crear_proyecto(db, escenario["cliente"], nombre="PAC LIMA - CANTA, TRAMO 2")
    movida = _enviar(
        cliente_http, "PATCH", url, ventas, {"id_proyecto": nuevo, "observacion": " Tramo   2 "}
    )

    assert movida.status_code == 200, movida.text
    datos = movida.json()
    assert datos["proyecto"]["id_proyecto"] == nuevo
    assert datos["id_contrato"] is None
    assert datos["observacion"] == "Tramo 2"
    assert datos["total"] == factura["total"]  # lo declarado a SUNAT no cambia
    evento = _evento(db, "ACTUALIZAR", factura["id_comprobante"])
    assert evento.despues == {
        "id_proyecto": nuevo,
        "id_contrato_proyecto": None,
        "observacion": "Tramo 2",
    }

    ajeno = f.crear_proyecto(db, f.crear_cliente(db, nombre="OTRA EMPRESA"))
    rechazo = _enviar(cliente_http, "PATCH", url, ventas, {"id_proyecto": ajeno})
    assert rechazo.json()["codigo"] == "PROYECTO_NO_ASOCIADO"
    sin_proyecto = _enviar(cliente_http, "PATCH", url, ventas, {"id_proyecto": None})
    assert sin_proyecto.json()["codigo"] == "PROYECTO_REQUERIDO"
    lector = sesion_de("PRACTICANTE", permisos=("comprobantes:leer",))
    assert _enviar(cliente_http, "PATCH", url, lector, {"observacion": "x"}).status_code == 403


def test_eliminar_un_registro_hecho_por_error(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador = _borrador(cliente_http, ventas, _factura(escenario))
    factura = _emitir(cliente_http, contabilidad, borrador["id_borrador"]).json()
    url = f"{COMPROBANTES}/{factura['id_comprobante']}"
    motivo = {"motivo": "Se registró dos veces"}
    assert _enviar(cliente_http, "POST", f"{url}/eliminar", ventas, motivo).status_code == 403

    respuesta = _enviar(cliente_http, "POST", f"{url}/eliminar", contabilidad, motivo)

    assert respuesta.status_code == 204, respuesta.text
    assert _enviar(cliente_http, "GET", url, ventas).status_code == 404
    origen = _enviar(cliente_http, "GET", f"{BORRADORES}/{borrador['id_borrador']}", ventas)
    assert origen.json()["estado"] == "DESCARTADO"
    assert origen.json()["motivo_descarte"] == "Registro eliminado: Se registró dos veces"
    evento = _evento(db, "ELIMINAR", factura["id_comprobante"])
    assert evento.antes is not None and evento.antes["numero"] == "E001-00000001"
    assert evento.despues == motivo
    # El número quedó libre: el siguiente registro vuelve a tomarlo.
    otra = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    assert otra["numero_comprobante"] == "E001-00000001"


def test_no_se_corrige_ni_elimina_un_registro_con_pagos(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    f.registrar_pago(db, factura["id_comprobante"], monto=Decimal("1000.00"), fecha=HOY)
    url = f"{COMPROBANTES}/{factura['id_comprobante']}"

    detalle = _enviar(cliente_http, "GET", url, ventas).json()
    eliminar = _enviar(cliente_http, "POST", f"{url}/eliminar", contabilidad, {"motivo": "Error"})
    corregir = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/correcciones",
        contabilidad,
        {"id_comprobante": factura["id_comprobante"], "motivo": "Error"},
    )

    assert detalle["bloqueos"] == ["Tiene 1 pago(s) aplicado(s): reviértalos primero en Cobranzas."]
    assert detalle["estado_cobranza"] == "PARCIAL"
    assert eliminar.status_code == 422
    assert eliminar.json()["codigo"] == "COMPROBANTE_CON_DEPENDENCIAS"
    assert corregir.json()["codigo"] == "COMPROBANTE_CON_DEPENDENCIAS"


def test_corregir_un_registro_conserva_su_numero(
    db: Session,
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    borrador_original = _borrador(cliente_http, ventas, _factura(escenario))
    hace_tres_dias = (HOY - timedelta(days=3)).isoformat()
    original = _emitir(
        cliente_http, contabilidad, borrador_original["id_borrador"], fecha_emision=hace_tres_dias
    ).json()
    url = f"{COMPROBANTES}/{original['id_comprobante']}"
    pedido = {"id_comprobante": original["id_comprobante"], "motivo": "El pago 1 era 12 000"}
    sin_permiso = _enviar(cliente_http, "POST", f"{BORRADORES}/correcciones", ventas, pedido)
    assert sin_permiso.status_code == 403

    abierta = _enviar(cliente_http, "POST", f"{BORRADORES}/correcciones", contabilidad, pedido)

    assert abierta.status_code == 201, abierta.text
    correccion = abierta.json()
    assert correccion["correccion"] == {
        "id_comprobante": original["id_comprobante"],
        "numero_comprobante": "E001-00000001",
        "fecha_emision": hace_tres_dias,
        "motivo": "El pago 1 era 12 000",
    }
    assert [c["descripcion"] for c in correccion["conceptos"]] == [
        "PAGO 1: Plan de trabajo",
        "PAGO 2: Informe de campo",
    ]
    assert Decimal(correccion["cuotas"][0]["monto"]) == Decimal("15576.00")
    en_curso = _enviar(cliente_http, "GET", url, ventas).json()
    assert en_curso["id_borrador_correccion"] == correccion["id_borrador"]
    segunda = _enviar(cliente_http, "POST", f"{BORRADORES}/correcciones", contabilidad, pedido)
    assert segunda.json()["codigo"] == "COMPROBANTE_CON_DEPENDENCIAS"  # una a la vez

    # Base 17 000, IGV 3 060, total 20 060, detracción 2 407, neto 17 653.
    cuerpo = _factura(
        escenario,
        conceptos=[
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "PAGO 1: Plan de trabajo",
                "valor_unitario": "12000",
            },
            {
                "id_tipo_entregable": escenario["entregable"],
                "descripcion": "PAGO 2: Informe de campo",
                "cantidad": "2",
                "valor_unitario": "2500",
            },
        ],
        cuotas=[{"numero": 1, "vencimiento": EN_30_DIAS, "monto": "17653.00"}],
    )
    url_borrador = f"{BORRADORES}/{correccion['id_borrador']}"
    assert _enviar(cliente_http, "PUT", url_borrador, ventas, cuerpo).status_code == 200
    otro_numero = _emitir(cliente_http, contabilidad, correccion["id_borrador"], correlativo=2)
    assert otro_numero.json()["codigo"] == "NUMERO_DE_CORRECCION"

    emitida = _emitir(cliente_http, contabilidad, correccion["id_borrador"])

    assert emitida.status_code == 201, emitida.text
    nueva = emitida.json()
    assert nueva["numero_comprobante"] == "E001-00000001"
    assert nueva["fecha_emision"] == hace_tres_dias
    assert Decimal(nueva["total"]) == Decimal("20060.00")
    assert Decimal(nueva["detraccion"]["monto"]) == Decimal("2407")
    assert _enviar(cliente_http, "GET", url, ventas).status_code == 404
    evento = _evento(db, "CORREGIR", nueva["id_comprobante"])
    assert evento.antes is not None and Decimal(evento.antes["total"]) == Decimal("17700.00")
    assert evento.despues is not None
    assert evento.despues["motivo_correccion"] == "El pago 1 era 12 000"
    reemplazado = _enviar(
        cliente_http, "GET", f"{BORRADORES}/{borrador_original['id_borrador']}", ventas
    ).json()
    assert reemplazado["estado"] == "DESCARTADO"
    cerrada = _enviar(cliente_http, "GET", url_borrador, ventas).json()
    assert cerrada["estado"] == "EMITIDO"
    assert cerrada["correccion"]["id_comprobante"] is None
    assert cerrada["correccion"]["motivo"] == "El pago 1 era 12 000"


def test_corregir_una_nota_de_credito(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    nota = _emitir(
        cliente_http, contabilidad, _borrador(cliente_http, ventas, _nota(factura))["id_borrador"]
    ).json()
    url_factura = f"{COMPROBANTES}/{factura['id_comprobante']}"
    bloqueada = _enviar(cliente_http, "GET", url_factura, ventas).json()
    assert bloqueada["bloqueos"] == ["La modifican las notas de crédito E001-00000001."]

    correccion = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/correcciones",
        contabilidad,
        {"id_comprobante": nota["id_comprobante"], "motivo": "El descuento era 500"},
    ).json()
    assert correccion["tipo"] == "NOTA_CREDITO"
    assert correccion["facturas"][0]["id_factura"] == factura["id_comprobante"]
    cuerpo = _nota(
        factura, conceptos=[{"descripcion": "Descuento global", "valor_unitario": "500"}]
    )
    url_borrador = f"{BORRADORES}/{correccion['id_borrador']}"
    assert _enviar(cliente_http, "PUT", url_borrador, ventas, cuerpo).status_code == 200

    emitida = _emitir(cliente_http, contabilidad, correccion["id_borrador"])

    assert emitida.status_code == 201, emitida.text
    nueva = emitida.json()
    assert nueva["numero_comprobante"] == nota["numero_comprobante"]
    assert Decimal(nueva["nota_credito"]["facturas"][0]["monto_afectado"]) == Decimal("590.00")


def test_corregir_una_nota_anterior_a_la_anulacion_de_su_factura(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    """Caso E001-16: una NC 03 registrada por error con importe, antes de que otra NC anulara
    la factura. Se corrige a S/ 0.00: la anulación posterior no lo impide."""
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    anterior = _emitir(
        cliente_http, contabilidad, _borrador(cliente_http, ventas, _nota(factura))["id_borrador"]
    ).json()  # 1 180.00
    anulacion = _nota(
        factura,
        codigo_tipo_nota="01",
        motivo="Anulación de la operación",
        conceptos=[{"descripcion": "Anulación de la operación", "valor_unitario": "14000"}],
    )  # lo que queda: 17 700.00 - 1 180.00 = 16 520.00
    anulada = _emitir(
        cliente_http, contabilidad, _borrador(cliente_http, ventas, anulacion)["id_borrador"]
    )
    assert anulada.status_code == 201, anulada.text

    correccion = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/correcciones",
        contabilidad,
        {"id_comprobante": anterior["id_comprobante"], "motivo": "La NC solo corrige el texto"},
    ).json()
    cuerpo = _nota(
        factura,
        codigo_tipo_nota="03",
        motivo="ERROR EN LA DESCRIPCION",
        conceptos=[{"descripcion": "Corrige la descripción", "valor_unitario": "0"}],
    )
    url_borrador = f"{BORRADORES}/{correccion['id_borrador']}"
    actualizado = _enviar(cliente_http, "PUT", url_borrador, ventas, cuerpo)
    assert actualizado.status_code == 200, actualizado.text

    emitida = _emitir(cliente_http, contabilidad, correccion["id_borrador"])

    assert emitida.status_code == 201, emitida.text
    nueva = emitida.json()
    assert nueva["numero_comprobante"] == anterior["numero_comprobante"]
    assert nueva["fecha_emision"] == anterior["fecha_emision"]
    assert Decimal(nueva["total"]) == Decimal("0.00")
    assert nueva["nota_credito"]["codigo_tipo_nota"] == "03"
    assert Decimal(nueva["nota_credito"]["facturas"][0]["monto_afectado"]) == Decimal("0.00")


def test_descartar_la_correccion_libera_el_registro(
    cliente_http: TestClient,
    ventas: SesionPrueba,
    contabilidad: SesionPrueba,
    escenario: dict[str, int],
) -> None:
    factura = _factura_emitida(cliente_http, ventas, contabilidad, _factura(escenario))
    url = f"{COMPROBANTES}/{factura['id_comprobante']}"
    correccion = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/correcciones",
        contabilidad,
        {"id_comprobante": factura["id_comprobante"], "motivo": "Revisar el cliente"},
    ).json()
    pendientes = _enviar(cliente_http, "GET", f"{BORRADORES}?estado=BORRADOR", ventas).json()
    assert [b["correccion_de"] for b in pendientes["items"]] == ["E001-00000001"]
    con_bloqueo = _enviar(cliente_http, "GET", url, ventas).json()
    assert con_bloqueo["bloqueos"] == [
        f"Hay borradores en curso que lo usan (n.° {correccion['id_borrador']}): emítalos o "
        "descártelos primero."
    ]

    descartada = _enviar(
        cliente_http,
        "POST",
        f"{BORRADORES}/{correccion['id_borrador']}/descartar",
        ventas,
        {"motivo": "No hacía falta"},
    )

    assert descartada.status_code == 200, descartada.text
    assert _enviar(cliente_http, "GET", url, ventas).json()["bloqueos"] == []
    eliminar = _enviar(cliente_http, "POST", f"{url}/eliminar", contabilidad, {"motivo": "Error"})
    assert eliminar.status_code == 204, eliminar.text
