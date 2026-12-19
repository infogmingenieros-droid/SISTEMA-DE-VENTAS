"""Cobranzas: depósitos, aplicación de pagos a facturas y estado de cobranza."""

from datetime import date, timedelta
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
from tests.integracion.conftest import CrearSesion, SesionPrueba

URL = "/api/v1/cobranzas"
HOY = hoy_peru()
VOUCHER = "https://drive.google.com/file/d/voucher/view"


@pytest.fixture
def contabilidad(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("CONTABILIDAD")


@pytest.fixture
def cuenta(db: Session) -> int:
    return f.crear_cuenta_empresa(db)


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: Any = None
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _factura(
    db: Session,
    *,
    cliente: int | None = None,
    detraccion: str | None = "PENDIENTE",
    moneda: str = "PEN",
) -> tuple[int, int]:
    """Factura de 1 180 (por defecto con detracción de 142 por depositar: neto 1 038)."""
    id_cliente = cliente or f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=id_cliente, moneda=moneda)
    if detraccion is not None:
        f.crear_detraccion(db, factura, estado=detraccion)
    return id_cliente, factura


def _deposito(cuenta: int, **cambios: Any) -> dict[str, Any]:
    return {
        "id_cuenta_empresa": cuenta,
        "fecha_abono": "2026-02-02",
        "monto": "1038.00",
        "numero_operacion": f"OP-{f.ruc_valido()}",
        "canal": "TRANSFERENCIA",
        "hipervinculo_voucher": VOUCHER,
        **cambios,
    }


def _pago(factura: int, monto: str, **extra: Any) -> dict[str, Any]:
    return {"id_comprobante": factura, "monto_aplicado": monto, **extra}


def _registrar(
    cliente: TestClient, sesion: SesionPrueba, cuenta: int, *pagos: dict[str, Any], **cambios: Any
) -> httpx.Response:
    return _enviar(
        cliente,
        "POST",
        f"{URL}/depositos",
        sesion,
        {**_deposito(cuenta, **cambios), "aplicaciones": list(pagos)},
    )


def _cobranza(cliente: TestClient, sesion: SesionPrueba, factura: int) -> dict[str, Any]:
    datos: dict[str, Any] = _enviar(cliente, "GET", f"{URL}/facturas/{factura}", sesion).json()
    return datos


# ----------------------------------------------------------------------------- registro


def test_un_deposito_paga_varias_facturas(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    cliente, primera = _factura(db)
    _, segunda = _factura(db, cliente=cliente)

    respuesta = _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        _pago(primera, "1038.00"),
        _pago(segunda, "1038.00"),
        monto="2076.00",
    )

    assert respuesta.status_code == 201, respuesta.text
    deposito = respuesta.json()
    assert (deposito["banco"], deposito["moneda"], deposito["estado"]) == ("BCP", "PEN", "VIGENTE")
    assert (deposito["aplicado"], deposito["disponible"]) == ("2076.00", "0.00")
    assert deposito["estado_aplicacion"] == "APLICADO"
    assert deposito["registrado_por"] == contabilidad.usuario
    assert [a["id_comprobante"] for a in deposito["aplicaciones"]] == [primera, segunda]
    for factura in (primera, segunda):
        estado = _cobranza(cliente_http, contabilidad, factura)
        assert (estado["estado"], estado["saldo"]) == ("PAGADA", "0.00")
        assert estado["detraccion_a_cargo"] == "CLIENTE"
    acciones = db.scalars(
        select(EventoAuditoriaDB.accion).where(
            EventoAuditoriaDB.entidad.in_(("deposito", "aplicacion_pago"))
        )
    ).all()
    assert sorted(acciones) == ["APLICAR", "APLICAR", "CREAR"]


def test_varios_depositos_pagan_una_factura(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)

    _registrar(cliente_http, contabilidad, cuenta, _pago(factura, "500.00"), monto="500.00")
    parcial = _cobranza(cliente_http, contabilidad, factura)
    _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        _pago(factura, "538.00"),
        monto="538.00",
        fecha_abono="2026-02-10",
    )
    final = _cobranza(cliente_http, contabilidad, factura)

    assert (parcial["estado"], parcial["saldo"]) == ("PARCIAL", "538.00")
    assert (final["estado"], final["pagado"]) == ("PAGADA", "1038.00")
    assert [p["monto_aplicado"] for p in final["pagos"]] == ["500.00", "538.00"]


def test_abono_anterior_a_la_emision_se_aplica_con_aviso(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)  # emitida el 15/01/2026

    adelanto = _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        _pago(factura, "500.00"),
        monto="500.00",
        fecha_abono="2026-01-10",
    )
    _registrar(cliente_http, contabilidad, cuenta, _pago(factura, "538.00"), monto="538.00")
    cobranza = _cobranza(cliente_http, contabilidad, factura)

    assert adelanto.status_code == 201, adelanto.text
    aviso = (
        "Pago anterior a la emisión: el abono del 10/01/2026 es previo a la factura del "
        "15/01/2026. Si no es un adelanto, corrija la fecha del depósito."
    )
    assert [a["aviso"] for a in adelanto.json()["aplicaciones"]] == [aviso]
    assert cobranza["estado"] == "PAGADA"
    assert [(p["fecha_abono"], p["aviso"]) for p in cobranza["pagos"]] == [
        ("2026-01-10", aviso),
        ("2026-02-02", None),
    ]


def test_pago_en_efectivo_exige_quien_deposito(
    cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    sin_depositante = _registrar(cliente_http, contabilidad, cuenta, canal="EFECTIVO")
    con_depositante = _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        canal="EFECTIVO",
        depositado_por="María Quispe (asistente administrativa)",
    )

    assert sin_depositante.status_code == 422
    assert con_depositante.status_code == 201
    datos = con_depositante.json()
    assert (datos["canal"], datos["estado_aplicacion"]) == ("EFECTIVO", "SIN_APLICAR")


@pytest.mark.parametrize(
    ("tipo", "activa", "codigo"),
    [("DETRACCIONES", True, "CUENTA_INVALIDA"), ("CORRIENTE", False, "CUENTA_INACTIVA")],
)
def test_cuenta_de_cobro_valida(
    db: Session,
    cliente_http: TestClient,
    contabilidad: SesionPrueba,
    tipo: str,
    activa: bool,
    codigo: str,
) -> None:
    banco = 4 if tipo == "DETRACCIONES" else 1
    cuenta = f.crear_cuenta_empresa(db, banco=banco, tipo=tipo, activa=activa)

    respuesta = _registrar(cliente_http, contabilidad, cuenta)

    assert (respuesta.status_code, respuesta.json()["codigo"]) == (422, codigo)


def test_operacion_duplicada_y_fecha_futura(
    cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    primera = _registrar(cliente_http, contabilidad, cuenta, numero_operacion="00777")
    repetida = _registrar(cliente_http, contabilidad, cuenta, numero_operacion="00777")
    otro_dia = _registrar(
        cliente_http, contabilidad, cuenta, numero_operacion="00777", fecha_abono="2026-02-03"
    )
    futura = _registrar(
        cliente_http, contabilidad, cuenta, fecha_abono=str(HOY + timedelta(days=1))
    )
    inexistente = _registrar(cliente_http, contabilidad, 999999)

    assert primera.status_code == otro_dia.status_code == 201
    assert (repetida.status_code, repetida.json()["codigo"]) == (409, "OPERACION_DUPLICADA")
    assert futura.json()["codigo"] == "FECHA_FUTURA"
    assert inexistente.json()["codigo"] == "CUENTA_INEXISTENTE"


# ----------------------------------------------------------------------------- aplicación


def test_tope_del_pago_segun_la_detraccion(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, por_depositar = _factura(db)
    _, depositada = _factura(db, detraccion="REGISTRADA")

    excede_total = _registrar(
        cliente_http, contabilidad, cuenta, _pago(por_depositar, "1185.01"), monto="1185.01"
    )
    paga_total = _registrar(
        cliente_http, contabilidad, cuenta, _pago(por_depositar, "1180.00"), monto="1180.00"
    )
    excede_neto = _registrar(
        cliente_http, contabilidad, cuenta, _pago(depositada, "1043.01"), monto="1043.01"
    )

    assert excede_total.json()["codigo"] == "PAGO_EXCEDE_SALDO"
    assert "1185.00" in excede_total.json()["detail"]
    assert paga_total.status_code == 201
    autodetraccion = _cobranza(cliente_http, contabilidad, por_depositar)
    assert (autodetraccion["estado"], autodetraccion["detraccion_a_cargo"]) == (
        "PAGADA",
        "PROVEEDOR",
    )
    assert excede_neto.json()["codigo"] == "PAGO_EXCEDE_SALDO"
    # Si el depósito no procede, no queda nada registrado.
    consulta = "SELECT COUNT(*) FROM depositosbanco WHERE MontoTotalDepositado = 1043.01"
    assert db.scalar(text(consulta)) == 0


def test_deposito_insuficiente_y_clientes_distintos(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)
    _, de_otro_cliente = _factura(db)
    deposito = _registrar(cliente_http, contabilidad, cuenta, monto="600.00").json()
    url = f"{URL}/depositos/{deposito['id_deposito']}/aplicaciones"

    insuficiente = _enviar(
        cliente_http, "POST", url, contabilidad, {"aplicaciones": [_pago(factura, "600.01")]}
    )
    aplicado = _enviar(
        cliente_http, "POST", url, contabilidad, {"aplicaciones": [_pago(factura, "100.00")]}
    )
    otro_cliente = _enviar(
        cliente_http,
        "POST",
        url,
        contabilidad,
        {"aplicaciones": [_pago(de_otro_cliente, "100.00")]},
    )
    duplicada = _enviar(
        cliente_http, "POST", url, contabilidad, {"aplicaciones": [_pago(factura, "50.00")]}
    )
    repetida_en_cuerpo = _enviar(
        cliente_http,
        "POST",
        url,
        contabilidad,
        {"aplicaciones": [_pago(factura, "1.00"), _pago(factura, "1.00")]},
    )

    assert insuficiente.json()["codigo"] == "DEPOSITO_INSUFICIENTE"
    assert aplicado.status_code == 200
    assert (aplicado.json()["estado_aplicacion"], aplicado.json()["disponible"]) == (
        "PARCIAL",
        "500.00",
    )
    assert otro_cliente.json()["codigo"] == "CLIENTES_DISTINTOS"
    assert (duplicada.status_code, duplicada.json()["codigo"]) == (409, "APLICACION_DUPLICADA")
    assert repetida_en_cuerpo.status_code == 422


def test_solo_facturas_vigentes_reciben_pagos(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    cliente, anulada = _factura(db)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=nota, id_factura=anulada)

    def aplicar(id_comprobante: int) -> str:
        respuesta = _registrar(
            cliente_http, contabilidad, cuenta, _pago(id_comprobante, "10.00"), monto="10.00"
        )
        return str(respuesta.json()["codigo"])

    assert aplicar(anulada) == "FACTURA_ANULADA"
    assert aplicar(nota) == "NO_ES_FACTURA"
    assert aplicar(999999) == "FACTURA_INEXISTENTE"
    assert _cobranza(cliente_http, contabilidad, anulada)["estado"] == "ANULADA"


def test_factura_en_dolares_pagada_en_soles(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db, moneda="USD", detraccion="NO_APLICA")
    cuenta_dolares = f.crear_cuenta_empresa(db, moneda="USD")

    sin_tipo = _registrar(
        cliente_http, contabilidad, cuenta, _pago(factura, "100.00"), monto="380.00"
    )
    con_tipo = _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        _pago(factura, "100.00", tipo_cambio="3.8"),
        monto="380.00",
    )
    misma_moneda = _registrar(
        cliente_http,
        contabilidad,
        cuenta_dolares,
        _pago(factura, "10.00", tipo_cambio="3.8"),
        monto="10.00",
    )

    assert sin_tipo.json()["codigo"] == "TIPO_CAMBIO_REQUERIDO"
    assert con_tipo.status_code == 201, con_tipo.text
    pago = con_tipo.json()["aplicaciones"][0]
    assert (pago["monto_aplicado"], pago["monto_consumido"], pago["moneda_factura"]) == (
        "100.00",
        "380.00",
        "USD",
    )
    assert misma_moneda.json()["codigo"] == "TIPO_CAMBIO_INNECESARIO"
    estado = _cobranza(cliente_http, contabilidad, factura)
    assert (estado["moneda"], estado["saldo"], estado["tolerancia"]) == ("USD", "1080.00", "2.00")


# ----------------------------------------------------------------------------- correcciones


def test_revertir_un_pago(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)
    deposito = _registrar(
        cliente_http, contabilidad, cuenta, _pago(factura, "1037.60"), monto="1037.60"
    ).json()
    id_aplicacion = deposito["aplicaciones"][0]["id_aplicacion"]
    url = f"{URL}/aplicaciones/{id_aplicacion}/revertir"
    ajuste = f.crear_ajuste(db, factura, monto=Decimal("0.40"))

    con_ajuste = _enviar(cliente_http, "POST", url, contabilidad, {"motivo": "Factura equivocada"})
    db.execute(
        text(
            "UPDATE regularizacionesfactura SET Estado = 'ANULADA', MotivoAnulacion = 'Prueba', "
            "AnuladoEn = NOW() WHERE IdRegularizacion = :a"
        ),
        {"a": ajuste},
    )
    revertido = _enviar(cliente_http, "POST", url, contabilidad, {"motivo": "Factura equivocada"})
    inexistente = _enviar(cliente_http, "POST", url, contabilidad, {"motivo": "Otra vez"})

    assert con_ajuste.json()["codigo"] == "AJUSTES_VIGENTES"
    assert revertido.status_code == 200, revertido.text
    assert (revertido.json()["estado"], revertido.json()["pagos"]) == ("SIN_PAGO", [])
    assert inexistente.status_code == 404
    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "REVERTIR",
            EventoAuditoriaDB.id_entidad == str(id_aplicacion),
        )
    ).one()
    assert evento.antes is not None and evento.antes["monto_aplicado"] == "1037.60"


def test_corregir_un_deposito(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)
    deposito = _registrar(
        cliente_http, contabilidad, cuenta, _pago(factura, "500.00"), monto="800.00"
    ).json()
    url = f"{URL}/depositos/{deposito['id_deposito']}"
    cuenta_dolares = f.crear_cuenta_empresa(db, moneda="USD")
    otra_cuenta = f.crear_cuenta_empresa(db, banco=2)

    def corregir(**cambios: Any) -> httpx.Response:
        return _enviar(cliente_http, "PATCH", url, contabilidad, cambios)

    assert corregir(monto="499.99").json()["codigo"] == "MONTO_MENOR_A_APLICADO"
    assert corregir(canal="EFECTIVO").json()["codigo"] == "DEPOSITANTE_REQUERIDO"
    assert corregir(id_cuenta_empresa=cuenta_dolares).json()["codigo"] == "MONEDA_CON_APLICACIONES"
    assert corregir(fecha_abono=str(HOY + timedelta(days=1))).json()["codigo"] == "FECHA_FUTURA"
    assert corregir(monto=None).status_code == 422
    corregido = corregir(id_cuenta_empresa=otra_cuenta, monto="900.00", observacion="Voucher")

    assert corregido.status_code == 200, corregido.text
    datos = corregido.json()
    assert (datos["banco"], datos["monto"], datos["disponible"]) == ("BBVA", "900.00", "400.00")
    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "ACTUALIZAR", EventoAuditoriaDB.entidad == "deposito"
        )
    ).one()
    assert evento.despues is not None and evento.despues["monto_total"] == "900.00"


def test_anular_un_deposito(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _, factura = _factura(db)
    deposito = _registrar(
        cliente_http,
        contabilidad,
        cuenta,
        _pago(factura, "100.00"),
        monto="100.00",
        numero_operacion="555",
    ).json()
    url = f"{URL}/depositos/{deposito['id_deposito']}"
    motivo = {"motivo": "Voucher falso: el abono no figura en el estado de cuenta"}

    con_pagos = _enviar(cliente_http, "POST", f"{url}/anular", contabilidad, motivo)
    id_aplicacion = deposito["aplicaciones"][0]["id_aplicacion"]
    _enviar(
        cliente_http, "POST", f"{URL}/aplicaciones/{id_aplicacion}/revertir", contabilidad, motivo
    )
    anulado = _enviar(cliente_http, "POST", f"{url}/anular", contabilidad, motivo)
    otra_vez = _enviar(cliente_http, "POST", f"{url}/anular", contabilidad, motivo)
    aplicar = _enviar(
        cliente_http,
        "POST",
        f"{url}/aplicaciones",
        contabilidad,
        {"aplicaciones": [_pago(factura, "1.00")]},
    )
    corregir = _enviar(cliente_http, "PATCH", url, contabilidad, {"observacion": "x"})
    mismo_numero = _registrar(cliente_http, contabilidad, cuenta, numero_operacion="555")

    assert con_pagos.json()["codigo"] == "DEPOSITO_CON_APLICACIONES"
    assert anulado.status_code == 200
    assert (anulado.json()["estado"], anulado.json()["motivo_anulacion"]) == (
        "ANULADO",
        motivo["motivo"],
    )
    assert otra_vez.json()["codigo"] == aplicar.json()["codigo"] == "DEPOSITO_ANULADO"
    assert corregir.json()["codigo"] == "DEPOSITO_ANULADO"
    assert mismo_numero.status_code == 201  # el número solo es único entre los vigentes


# ----------------------------------------------------------------------------- consulta


def test_listados_de_depositos_y_facturas(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    cliente, pagada = _factura(db)
    _, pendiente = _factura(db, cliente=cliente)
    _registrar(cliente_http, contabilidad, cuenta, _pago(pagada, "1038.00"), monto="1038.00")
    sin_aplicar = _registrar(
        cliente_http, contabilidad, cuenta, monto="50.00", numero_operacion="BUSCADO-1"
    ).json()

    def depositos(**filtros: Any) -> list[int]:
        datos = _enviar(
            cliente_http,
            "GET",
            f"{URL}/depositos?" + "&".join(f"{k}={v}" for k, v in filtros.items()),
            contabilidad,
        ).json()
        return [d["id_deposito"] for d in datos["items"]]

    def facturas(**filtros: Any) -> list[int]:
        datos = cliente_http.get(
            f"{URL}/facturas", params=filtros, headers=contabilidad.cabeceras
        ).json()
        return [c["id_comprobante"] for c in datos["items"]]

    assert depositos(aplicacion="SIN_APLICAR", id_cuenta_empresa=cuenta) == [
        sin_aplicar["id_deposito"]
    ]
    assert depositos(numero_operacion="BUSCADO") == [sin_aplicar["id_deposito"]]
    assert len(depositos(id_contratante=cliente, aplicacion="APLICADO", conciliado="false")) == 1
    assert depositos(aplicacion="PARCIAL", id_cuenta_empresa=cuenta) == []
    assert depositos(estado="ANULADO", id_cuenta_empresa=cuenta) == []
    assert depositos(desde="2026-02-01", hasta="2026-02-28", id_banco=1, id_cuenta_empresa=cuenta)
    assert facturas(id_contratante=cliente) == [pendiente, pagada]
    assert facturas(id_contratante=cliente, con_saldo="true") == [pendiente]
    assert facturas(id_contratante=cliente, estado="PAGADA", moneda="PEN") == [pagada]
    assert facturas(id_contratante=cliente, desde="2027-01-01") == []
    assert facturas(id_contratante=cliente, hasta="2026-01-15", con_saldo="false") == [pagada]


def test_estado_de_cobranza_con_detraccion_estimada(
    db: Session, cliente_lector: TestClient
) -> None:
    _, factura = _factura(db, detraccion=None)
    f.crear_detraccion(db, factura, estado="NO_UBICADA", monto=None, porcentaje=None)
    f.registrar_pago(db, factura, monto=Decimal("1037.60"), fecha=date(2026, 2, 1))

    estado = cliente_lector.get(f"{URL}/facturas/{factura}").json()

    assert (estado["detraccion"], estado["detraccion_estimada"]) == ("142.00", True)
    assert (estado["saldo"], estado["diferencia_en_tolerancia"]) == ("0.40", True)
    assert estado["tope_pago"] == "147.40"  # aún puede pagar hasta el total (autodetracción)
    assert cliente_lector.get(f"{URL}/facturas/999999").status_code == 404
    assert cliente_lector.get(f"{URL}/depositos/999999").status_code == 404


def test_detraccion_de_una_factura_en_dolares(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    calculada = f.crear_comprobante(db, id_cliente=cliente, moneda="USD")  # T. C. 3.75
    f.crear_detraccion(db, calculada, estado="PENDIENTE", monto=Decimal("531.00"))
    estimada = f.crear_comprobante(db, id_cliente=cliente, moneda="USD")
    f.crear_detraccion(db, estimada, estado="NO_UBICADA", monto=None, porcentaje=None)

    def estado(factura: int) -> tuple[str, str, bool]:
        datos = cliente_lector.get(f"{URL}/facturas/{factura}").json()
        return datos["detraccion"], datos["importe_neto"], datos["detraccion_estimada"]

    # 531 soles al tipo de cambio de la factura: 141.60 dólares.
    assert estado(calculada) == ("141.60", "1038.40", False)
    assert estado(estimada) == ("141.60", "1038.40", True)


def test_detraccion_sin_tasa_vigente_no_se_estima(db: Session, cliente_lector: TestClient) -> None:
    # Antes de 2015 no hay tasa registrada en par_tasa.
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db), fecha=date(2014, 6, 2))
    f.crear_detraccion(db, factura, estado="NO_UBICADA", monto=None, porcentaje=None)

    datos = cliente_lector.get(f"{URL}/facturas/{factura}").json()

    assert (datos["detraccion"], datos["detraccion_estimada"]) == ("0.00", False)
    assert datos["importe_neto"] == "1180.00"


def test_permisos_de_cobranzas(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion, cuenta: int
) -> None:
    ventas = sesion_de("VENTAS")
    practicante = sesion_de("PRACTICANTE")

    assert _enviar(cliente_http, "GET", f"{URL}/depositos", ventas).status_code == 200
    assert _registrar(cliente_http, ventas, cuenta).status_code == 403
    assert _enviar(cliente_http, "GET", f"{URL}/facturas", practicante).status_code == 403
