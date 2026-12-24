"""Reportes: cuentas por cobrar, estado de cuenta, experiencia y resumen gerencial."""

from datetime import date, timedelta
from decimal import Decimal
from io import BytesIO
from typing import Any
from urllib.parse import quote

import httpx
import pytest
from fastapi.testclient import TestClient
from openpyxl import load_workbook
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba

URL = "/api/v1/reportes"
D = Decimal
XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"


@pytest.fixture
def gerencia(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("GERENCIA")


def _get(cliente: TestClient, sesion: SesionPrueba, ruta: str, **params: Any) -> httpx.Response:
    respuesta: httpx.Response = cliente.get(
        f"{URL}/{ruta}", params=params, headers=sesion.cabeceras
    )
    return respuesta


def _json(cliente: TestClient, sesion: SesionPrueba, ruta: str, **params: Any) -> Any:
    respuesta = _get(cliente, sesion, ruta, **params)
    assert respuesta.status_code == 200, respuesta.text
    return respuesta.json()


def _al_credito(db: Session, factura: int, *cuotas: tuple[date, str]) -> None:
    db.execute(
        text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :f"),
        {"f": factura},
    )
    _cuotas(db, factura, *cuotas)


def _cuotas(db: Session, comprobante: int, *cuotas: tuple[date, str]) -> None:
    for numero, (vencimiento, monto) in enumerate(cuotas, start=1):
        db.execute(
            text(
                "INSERT INTO comprobante_cuota "
                "(IdComprobante, NumeroCuota, FechaVencimiento, Monto) VALUES (:c, :n, :v, :m)"
            ),
            {"c": comprobante, "n": numero, "v": vencimiento, "m": D(monto)},
        )


def _nota(db: Session, cliente: int, factura: int, *, fecha: date, monto: str, codigo: str) -> int:
    nota = f.crear_comprobante(
        db,
        id_cliente=cliente,
        codigo_sunat="07",
        fecha=fecha,
        valor_venta=(D(monto) / D("1.18")).quantize(D("0.01")),
    )
    db.execute(
        text(
            "INSERT INTO notascredito (IdComprobanteNC, CodigoTipoNota, TipoAfectacion, "
            "AfectaSaldo) VALUES (:nc, :c, :t, :a)"
        ),
        {
            "nc": nota,
            "c": codigo,
            "t": "AJUSTE" if codigo == "13" else "DESCUENTO",
            "a": codigo != "13",
        },
    )
    db.execute(
        text(
            "INSERT INTO notacredito_referencia "
            "(IdComprobanteNC, IdComprobanteFactura, MontoAfectado) VALUES (:nc, :f, :m)"
        ),
        {"nc": nota, "f": factura, "m": D("0") if codigo == "13" else D(monto)},
    )
    return nota


def _tramos(fila: dict[str, Any]) -> dict[str, str]:
    return {k: v for k, v in fila["tramos"].items() if v != "0.00"}


# ----------------------------------------------------------------------------- cartera


def test_antiguedad_con_cronograma_y_fecha_de_corte(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    credito = f.crear_comprobante(db, id_cliente=cliente)  # 1 180, neto 1 038
    f.crear_detraccion(db, credito)
    _al_credito(db, credito, (date(2026, 2, 15), "519.00"), (date(2026, 4, 15), "519.00"))
    f.registrar_pago(db, credito, monto=D("300.00"), fecha=date(2026, 2, 20))
    contado = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, contado, estado="NO_APLICA")
    f.registrar_pago(db, contado, monto=D("1180.00"), fecha=date(2026, 4, 5))  # después del corte

    datos = _json(
        cliente_http, gerencia, "cuentas-por-cobrar", corte="2026-03-31", id_contratante=cliente
    )

    facturas = {c["id_comprobante"]: c for c in datos["facturas"]}
    # Al crédito: los 300 cubren parte de la primera cuota; la segunda aún no vence.
    assert _tramos(facturas[credito]) == {"de_31_a_60": "219.00", "por_vencer": "519.00"}
    assert (facturas[credito]["proximo_vencimiento"], facturas[credito]["dias_de_atraso"]) == (
        "2026-02-15",
        44,
    )
    # Al contado: vence en la emisión; el pago del 5 de abril aún no cuenta.
    assert _tramos(facturas[contado]) == {"de_61_a_90": "1180.00"}
    assert datos["clientes"][0]["saldo"] == "1918.00"
    assert datos["clientes"][0]["vencido"] == "1399.00"
    assert datos["totales"] == [
        {
            "moneda": "PEN",
            "facturas": 2,
            "saldo": "1918.00",
            "vencido": "1399.00",
            "tramos": {
                "por_vencer": "519.00",
                "de_1_a_30": "0.00",
                "de_31_a_60": "219.00",
                "de_61_a_90": "1180.00",
                "de_91_a_180": "0.00",
                "de_181_a_360": "0.00",
                "mas_de_360": "0.00",
            },
            "a_favor": "0.00",
            "facturas_a_favor": 0,
        }
    ]
    hoy = _json(cliente_http, gerencia, "cuentas-por-cobrar", id_contratante=cliente)
    assert [c["id_comprobante"] for c in hoy["facturas"]] == [credito]


def test_la_nota_13_reprograma_la_antiguedad(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, factura)
    _al_credito(db, factura, (date(2026, 2, 15), "1038.00"))
    nota = _nota(db, cliente, factura, fecha=date(2026, 2, 10), monto="0", codigo="13")
    _cuotas(db, nota, (date(2026, 5, 15), "1038.00"))

    antes = _json(cliente_http, gerencia, "cuentas-por-cobrar", corte="2026-02-09")
    despues = _json(cliente_http, gerencia, "cuentas-por-cobrar", corte="2026-03-31")

    # Antes de la nota rige la cuota original; después, la reprogramada.
    assert antes["facturas"][0]["proximo_vencimiento"] == "2026-02-15"
    assert despues["facturas"][0]["proximo_vencimiento"] == "2026-05-15"
    assert _tramos(despues["facturas"][0]) == {"por_vencer": "1038.00"}


def test_el_corte_solo_cuenta_lo_ocurrido_hasta_esa_fecha(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    # Pagó el total y además depositó la detracción el 10 de marzo: pagó 142 de más.
    doble = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, doble, fecha_deposito=date(2026, 3, 10))
    f.registrar_pago(db, doble, monto=D("1180.00"), fecha=date(2026, 2, 1))
    # Nota de crédito del 1 de abril.
    con_nota = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, con_nota, estado="NO_APLICA")
    f.registrar_pago(db, con_nota, monto=D("1000.00"), fecha=date(2026, 2, 1))
    _nota(db, cliente, con_nota, fecha=date(2026, 4, 1), monto="180.00", codigo="04")
    # Ajuste fechado el 2 de abril y ajuste anulado el 1 de mayo.
    con_ajuste = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, con_ajuste, estado="NO_APLICA")
    f.registrar_pago(db, con_ajuste, monto=D("1179.60"), fecha=date(2026, 2, 1))
    f.crear_ajuste(db, con_ajuste, monto=D("0.40"), fecha=date(2026, 4, 2))
    anulado = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, anulado, estado="NO_APLICA")
    f.registrar_pago(db, anulado, monto=D("1179.70"), fecha=date(2026, 2, 1))
    ajuste = f.crear_ajuste(db, anulado, monto=D("0.30"), fecha=date(2026, 2, 5))
    db.execute(
        text(
            "UPDATE regularizacionesfactura SET Estado = 'ANULADA', MotivoAnulacion = 'x', "
            "AnuladoEn = '2026-05-01 12:00:00' WHERE IdRegularizacion = :a"
        ),
        {"a": ajuste},
    )

    def saldos(corte: str) -> dict[int, str]:
        datos = _json(
            cliente_http, gerencia, "cuentas-por-cobrar", corte=corte, id_contratante=cliente
        )
        return {c["id_comprobante"]: c["saldo"] for c in datos["facturas"]}

    def a_favor(corte: str) -> str:
        datos = _json(
            cliente_http, gerencia, "cuentas-por-cobrar", corte=corte, id_contratante=cliente
        )
        return str(datos["totales"][0]["a_favor"])

    assert saldos("2026-03-31") == {con_nota: "180.00", con_ajuste: "0.40"}
    assert saldos(str(hoy_peru())) == {anulado: "0.30"}
    assert a_favor("2026-02-28") == "0.00"  # sin depositar, GM asumía la detracción
    assert a_favor(str(hoy_peru())) == "142.00"


def test_cartera_en_excel_y_pdf(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, factura, estado="NO_APLICA")
    pagada_de_mas = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 2, 1))
    f.crear_detraccion(db, pagada_de_mas, estado="NO_APLICA")
    f.registrar_pago(db, pagada_de_mas, monto=D("1200.00"), fecha=date(2026, 2, 5))
    dolares = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1), moneda="USD")
    f.crear_detraccion(db, dolares, estado="NO_APLICA")

    por_factura = _get(
        cliente_http, gerencia, "cuentas-por-cobrar", formato="xlsx", agrupar="FACTURA"
    )
    por_cliente = _get(cliente_http, gerencia, "cuentas-por-cobrar", formato="xlsx")
    pdf = _get(cliente_http, gerencia, "cuentas-por-cobrar", formato="pdf", moneda="PEN")
    futura = _get(
        cliente_http, gerencia, "cuentas-por-cobrar", corte=str(hoy_peru() + timedelta(days=1))
    )

    assert por_factura.headers["content-type"] == XLSX
    disposicion = por_factura.headers["content-disposition"]
    nombre = f"Cuentas por cobrar - {hoy_peru():%d-%m-%Y}.xlsx"
    assert disposicion == (
        f"attachment; filename*=UTF-8''{quote(nombre, safe='')}; filename=\"{nombre}\""
    )
    libro = load_workbook(BytesIO(por_factura.content))
    assert libro.sheetnames == ["Saldos en soles (PEN)", "Saldos en dólares (USD)"]
    soles, dolares_ = ([str(c.value) for fila in h.iter_rows() for c in fila] for h in libro)
    nota = "Pagos de más por devolver o aplicar (PEN): S/ 20.00 en 1 factura."
    # Cada hoja muestra solo la nota de su moneda.
    assert nota in soles and not any("Pagos de más por" in v for v in dolares_)
    # El pie y las propiedades llevan el nombre completo de quien lo generó, no su usuario.
    assert libro.properties.creator.startswith("Usuario de Prueba")
    pie = [c.value for fila in libro.worksheets[0].iter_rows() for c in fila if c.value]
    assert any(str(v).startswith("Generado el ") and "Usuario de Prueba" in str(v) for v in pie)
    valores = [c.value for fila in libro.worksheets[0].iter_rows() for c in fila]
    assert "Comprobante" in valores and "Días de atraso" in valores
    assert "Facturas" in [
        c.value
        for fila in load_workbook(BytesIO(por_cliente.content)).worksheets[0].iter_rows()
        for c in fila
    ]
    assert pdf.headers["content-type"] == "application/pdf" and pdf.content.startswith(b"%PDF-")
    assert futura.json()["codigo"] == "FECHA_FUTURA"


# ----------------------------------------------------------------------------- estado de cuenta


def test_estado_de_cuenta_del_cliente(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    enero = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, enero, fecha_deposito=date(2026, 1, 20))
    f.registrar_pago(db, enero, monto=D("1000.00"), fecha=date(2026, 1, 25))
    febrero = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 2, 10))
    f.crear_detraccion(db, febrero, estado="PENDIENTE")
    f.registrar_pago(db, febrero, monto=D("1000.00"), fecha=date(2026, 2, 20), banco=2)
    marzo = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1))
    f.crear_detraccion(db, marzo, estado="NO_APLICA")
    f.registrar_pago(db, marzo, monto=D("1179.60"), fecha=date(2026, 3, 5))
    f.crear_ajuste(db, marzo, monto=D("0.40"), fecha=date(2026, 3, 6))
    _nota(db, cliente, enero, fecha=date(2026, 2, 25), monto="118.00", codigo="04")

    datos = _json(
        cliente_http,
        gerencia,
        "estado-de-cuenta",
        id_contratante=cliente,
        desde="2026-02-01",
        hasta="2026-03-31",
    )

    # Enero: 1 180 - 142 de detracción depositada - 1 000 pagados = 38 pendientes.
    assert datos["saldo_inicial"] == "38.00"
    movimientos = [
        (m["fecha"], m["tipo"], m["cargo"], m["abono"], m["saldo"]) for m in datos["movimientos"]
    ]
    assert movimientos == [
        ("2026-02-10", "FACTURA", "1180.00", "0.00", "1218.00"),
        ("2026-02-20", "PAGO", "0.00", "1000.00", "218.00"),
        ("2026-02-25", "NOTA_CREDITO", "0.00", "118.00", "100.00"),
        ("2026-03-01", "FACTURA", "1180.00", "0.00", "1280.00"),
        ("2026-03-05", "PAGO", "0.00", "1179.60", "100.40"),
        ("2026-03-06", "AJUSTE", "0.00", "0.40", "100.00"),
    ]
    assert datos["movimientos"][1]["documento"] == "BBVA"
    assert (datos["total_cargos"], datos["total_abonos"], datos["saldo_final"]) == (
        "2360.00",
        "2298.00",
        "100.00",
    )
    # El saldo final suma lo que el cliente debe a GM y la detracción de febrero que aún debe
    # depositar: enero quedó pagado de más (-80) y febrero debe 38 más 142 de detracción.
    assert datos["detraccion_por_depositar"] == "142.00"
    assert [(p["saldo"], p["detraccion_por_depositar"]) for p in datos["pendientes"]] == [
        ("-80.00", "0.00"),
        ("38.00", "142.00"),
    ]
    completo = _json(
        cliente_http,
        gerencia,
        "estado-de-cuenta",
        id_contratante=cliente,
        desde="2026-01-01",
        hasta="2026-03-31",
    )
    tipos = [m["tipo"] for m in completo["movimientos"] if m["fecha"] < "2026-02-01"]
    assert tipos == ["FACTURA", "DETRACCION", "PAGO"]
    assert completo["saldo_final"] == datos["saldo_final"]


def test_validaciones_del_estado_de_cuenta(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db)
    futuro = str(hoy_peru() + timedelta(days=1))

    assert (
        _get(cliente_http, gerencia, "estado-de-cuenta", id_contratante=999999).status_code == 404
    )
    invalido = _get(
        cliente_http,
        gerencia,
        "estado-de-cuenta",
        id_contratante=cliente,
        desde="2026-03-01",
        hasta="2026-02-01",
    )
    assert invalido.json()["codigo"] == "PERIODO_INVALIDO"
    assert (
        _get(
            cliente_http, gerencia, "estado-de-cuenta", id_contratante=cliente, hasta=futuro
        ).json()["codigo"]
        == "FECHA_FUTURA"
    )
    for formato, tipo in (("xlsx", XLSX), ("pdf", "application/pdf")):
        archivo = _get(
            cliente_http, gerencia, "estado-de-cuenta", id_contratante=cliente, formato=formato
        )
        assert archivo.headers["content-type"] == tipo


def test_estado_de_cuenta_sin_pendientes_con_nombre_natural(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba
) -> None:
    cliente = f.crear_cliente(db, nombre='CONSORCIO VIAL Ñ/2 "NORTE" S.A.C.')

    archivo = _get(
        cliente_http, gerencia, "estado-de-cuenta", id_contratante=cliente, formato="xlsx"
    )

    disposicion = archivo.headers["content-disposition"]
    assert disposicion.startswith(
        "attachment; filename*=UTF-8''"
        + quote("Estado de cuenta - CONSORCIO VIAL Ñ 2 NORTE S.A.C. (PEN) - ", safe="")
    )
    assert 'filename="Estado de cuenta - CONSORCIO VIAL N 2 NORTE S.A.C. (PEN) - ' in disposicion
    assert disposicion.endswith('.xlsx"')
    pendientes = load_workbook(BytesIO(archivo.content))["Facturas con saldo al cierre"]
    textos = [c.value for fila in pendientes.iter_rows() for c in fila if c.value]
    assert "Al cierre del período no registra comprobantes pendientes de pago." in textos
    assert "TOTAL" not in textos and pendientes.auto_filter.ref is None


# ----------------------------------------------------------------------------- experiencia


def _contrato_en_consorcio(
    cliente_http: TestClient, ventas: SesionPrueba, proyecto: int, cliente: int
) -> int:
    contrato = cliente_http.post(
        f"/api/v1/proyectos/{proyecto}/contratos",
        json={
            "id_contratante": cliente,
            "numero_documento": "CONTRATO N.° 015-2026-MTC",
            "objeto": "Elaboración del Plan de Afectaciones y Compensaciones",
            "fecha_suscripcion": "2026-01-10",
            "fecha_inicio": "2026-01-15",
            "fecha_fin": "2026-12-31",
            "importe_total": "350000.00",
            "nombre_consorcio": "CONSORCIO VIAL SUR",
            "porcentaje_participacion": "60.00",
        },
        headers=ventas.cabeceras,
    )
    assert contrato.status_code == 201, contrato.text
    id_contrato = int(contrato.json()["id_contrato"])
    documento = cliente_http.post(
        f"/api/v1/contratos/{id_contrato}/documentos",
        json={
            "tipo_documento": "CONSTANCIA",
            "numero_documento": "CONFORMIDAD 045-2026",
            "fecha_documento": "2026-03-01",
            "hipervinculo": "https://drive.google.com/file/d/conformidad/view",
        },
        headers=ventas.cabeceras,
    )
    assert documento.status_code == 201, documento.text
    return id_contrato


def test_reporte_de_experiencia(
    db: Session, cliente_http: TestClient, gerencia: SesionPrueba, sesion_de: CrearSesion
) -> None:
    cliente = f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente)
    contrato = _contrato_en_consorcio(cliente_http, sesion_de("VENTAS"), proyecto, cliente)
    pac, sst = f.entregable(db, "PAC", "INFORME_CAMPO"), f.entregable(db, "SST", "MONITOREO")
    mixta = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    db.execute(
        text("UPDATE comprobantespago SET IdContratoProyecto = :c WHERE IdComprobante = :f"),
        {"c": contrato, "f": mixta},
    )
    f.agregar_concepto(db, mixta, orden=1, valor_unitario=D("600.00"), entregable=pac)
    f.agregar_concepto(db, mixta, orden=2, valor_unitario=D("400.00"), entregable=sst)
    f.crear_detraccion(db, mixta, constancia="BN-000777")
    f.registrar_pago(db, mixta, monto=D("1038.00"), fecha=date(2026, 2, 5))
    impaga = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 2, 10))
    f.agregar_concepto(db, impaga, orden=1, entregable=pac)
    f.crear_detraccion(db, impaga, estado="PENDIENTE")
    dolares = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1), moneda="USD")
    f.crear_detraccion(db, dolares, estado="NO_APLICA")
    f.registrar_pago(db, dolares, monto=D("1180.00"), fecha=date(2026, 3, 9), moneda="USD")

    def reporte(**params: Any) -> Any:
        return _json(cliente_http, gerencia, "experiencia", desde="2026-01-01", **params)

    todas = reporte()
    assert (todas["cantidad"], todas["total_soles"]) == (2, "5605.00")  # 1 180 + 1 180 x 3.75
    fila = todas["filas"][0]
    assert (fila["numero"], fila["importe"], fila["acumulado_soles"]) == (1, "1180.00", "1180.00")
    assert todas["filas"][1]["acumulado_soles"] == "5605.00"
    assert fila["contrato"] == "CONTRATO N.° 015-2026-MTC"
    assert fila["objeto"] == "Elaboración del Plan de Afectaciones y Compensaciones"
    assert (fila["experiencia_proveniente_de"], fila["porcentaje_participacion"]) == (
        "CONSORCIO VIAL SUR",
        "60.00",
    )
    assert (fila["fecha_cancelacion"], fila["fecha_conformidad"]) == ("2026-02-05", "2026-03-01")
    assert fila["constancia_detraccion"] == "BN-000777"
    assert [(e["banco"], e["fecha"]) for e in fila["evidencia"]] == [("BCP", "2026-02-05")]
    en_dolares = todas["filas"][1]
    assert (en_dolares["moneda"], en_dolares["tipo_cambio"], en_dolares["monto_soles"]) == (
        "USD",
        "3.7500",
        "4425.00",
    )
    # Solo la parte de cada especialidad: 600 y 400 de los 1 000 de valor de venta.
    assert [f_["importe"] for f_ in reporte(id_linea_servicio=1)["filas"]] == ["708.00"]
    assert [f_["importe"] for f_ in reporte(id_tipo_entregable=sst)["filas"]] == ["472.00"]
    con_saldo = reporte(solo_canceladas="false", id_linea_servicio=1)
    assert [(f_["importe"], f_["cancelada"]) for f_ in con_saldo["filas"]] == [
        ("708.00", True),
        ("1180.00", False),
    ]
    mayor = reporte(orden="MONTO", limite=1)
    assert [f_["moneda"] for f_ in mayor["filas"]] == ["USD"]
    assert reporte(hasta="2026-01-31")["cantidad"] == 1
    assert (
        _get(cliente_http, gerencia, "experiencia", id_linea_servicio=999).json()["codigo"]
        == "LINEA_INEXISTENTE"
    )
    assert (
        _get(cliente_http, gerencia, "experiencia", id_tipo_entregable=99999).json()["codigo"]
        == "ENTREGABLE_INEXISTENTE"
    )
    especialidad = _get(
        cliente_http,
        gerencia,
        "experiencia",
        formato="xlsx",
        desde="2026-01-01",
        id_tipo_entregable=sst,
    )
    textos = [
        c.value
        for fila_ in load_workbook(BytesIO(especialidad.content)).worksheets[0].iter_rows()
        for c in fila_
    ]
    assert "Especialidad: Seguridad y Salud en el Trabajo / Monitoreo ocupacional" in textos
    assert "Acumulado (S/)" in textos and "TOTAL ACREDITADO" in textos
    assert especialidad.headers["content-disposition"].endswith(
        f'filename="Experiencia del postor - {hoy_peru():%d-%m-%Y}.xlsx"'
    )
    pdf = _get(cliente_http, gerencia, "experiencia", formato="pdf", desde="2026-01-01")
    assert pdf.content.startswith(b"%PDF-")


# ----------------------------------------------------------------------------- gerencial


def test_resumen_gerencial(db: Session, cliente_http: TestClient, gerencia: SesionPrueba) -> None:
    cliente = f.crear_cliente(db)
    enero = f.crear_comprobante(db, id_cliente=cliente)
    f.agregar_concepto(db, enero, orden=1, entregable=f.entregable(db, "PAC", "INFORME_CAMPO"))
    f.crear_detraccion(db, enero, estado="NO_APLICA")
    f.registrar_pago(db, enero, monto=D("1000.00"), fecha=date(2026, 2, 3))
    dolares = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 2, 10), moneda="USD")
    f.crear_detraccion(db, dolares, estado="NO_APLICA")
    f.registrar_pago(db, dolares, monto=D("100.00"), fecha=date(2026, 3, 9), banco=2, moneda="USD")
    _nota(db, cliente, enero, fecha=date(2026, 2, 12), monto="118.00", codigo="04")

    datos = _json(cliente_http, gerencia, "resumen-gerencial", anio=2026)

    meses = {m["mes"]: m for m in datos["meses"]}
    assert (meses[1]["facturas"], meses[1]["total"], meses[1]["valor_venta"]) == (
        1,
        "1180.00",
        "1000.00",
    )
    assert (meses[2]["total"], meses[2]["notas_credito"]) == ("4425.00", "118.00")
    assert (meses[2]["cobrado"], meses[3]["cobrado"]) == ("1000.00", "375.00")
    assert (datos["total_facturado"], datos["total_neto"], datos["total_cobrado"]) == (
        "5605.00",
        "5487.00",
        "1375.00",
    )
    assert datos["por_linea_servicio"] == [
        {"nombre": "Plan de Afectaciones y Compensaciones", "monto": "1000.00"}
    ]
    assert datos["por_banco"] == [
        {"nombre": "BCP", "monto": "1000.00"},
        {"nombre": "BBVA", "monto": "375.00"},
    ]
    assert {t["moneda"] for t in datos["por_cobrar"]} == {"PEN", "USD"}
    assert set(datos["detracciones"]) == {
        "vencidas",
        "monto_vencido",
        "autodetracciones_requeridas",
    }
    libro = load_workbook(
        BytesIO(
            _get(cliente_http, gerencia, "resumen-gerencial", anio=2026, formato="xlsx").content
        )
    )
    assert libro.sheetnames == [
        "Facturación y cobranza por mes",
        "Valor de venta por línea de ser",
        "Cobranza por banco",
        "Cuentas por cobrar",
    ]
    pdf = _get(cliente_http, gerencia, "resumen-gerencial", anio=2026, formato="pdf")
    assert pdf.content.startswith(b"%PDF-")
    assert pdf.headers["content-disposition"].endswith('filename="Resumen gerencial 2026.pdf"')


# ----------------------------------------------------------------------------- permisos


def test_permisos_de_reportes(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    ventas, contabilidad, practicante = (
        sesion_de("VENTAS"),
        sesion_de("CONTABILIDAD"),
        sesion_de("PRACTICANTE"),
    )

    assert _get(cliente_http, ventas, "cuentas-por-cobrar").status_code == 200
    assert _get(cliente_http, contabilidad, "cuentas-por-cobrar").status_code == 200
    assert _get(cliente_http, ventas, "experiencia").status_code == 403
    assert _get(cliente_http, contabilidad, "resumen-gerencial").status_code == 403
    assert _get(cliente_http, practicante, "cuentas-por-cobrar").status_code == 403
