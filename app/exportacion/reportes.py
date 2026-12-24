"""Definición exportable (Excel y PDF) de cada reporte.

Solo presenta lo que calculan los servicios (cxc, experiencia, gerencial): no recalcula
saldos ni importes. Los indicadores son totales o cocientes de esos mismos importes.
"""

from collections.abc import Sequence
from datetime import date
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.tiempo import ahora_utc
from app.dominio.cxc import TRAMOS
from app.exportacion.tabla import (
    Columna,
    Emisor,
    Indicador,
    Reporte,
    Seccion,
    Valor,
    monto,
)
from app.models.referencia import EmpresaEmisoraDB
from app.schemas.comprobante import numero_comprobante
from app.services.cxc import Cartera, EstadoDeCuenta, TotalCartera
from app.services.experiencia import Experiencia, FilaExperiencia
from app.services.gerencial import Monto, ResumenGerencial

MESES = (
    "Enero",
    "Febrero",
    "Marzo",
    "Abril",
    "Mayo",
    "Junio",
    "Julio",
    "Agosto",
    "Septiembre",
    "Octubre",
    "Noviembre",
    "Diciembre",
)
CERO = Decimal("0.00")
MONEDAS = {"PEN": "soles (PEN)", "USD": "dólares (USD)"}
NOMBRES_DE_MONEDA = {"PEN": "Soles (PEN)", "USD": "Dólares (USD)"}
TIPOS_DE_MOVIMIENTO = {
    "FACTURA": "Factura",
    "NOTA_CREDITO": "Nota de crédito",
    "DETRACCION": "Detracción",
    "PAGO": "Pago",
    "AJUSTE": "Ajuste",
}
CONDICIONES = {"CONTADO": "Contado", "CREDITO": "Crédito"}  # catálogo SUNAT, con tilde
SIN_PENDIENTES = "Al cierre del período no registra comprobantes pendientes de pago."


def emisor(db: Session) -> Emisor:
    """Empresa emisora actual (GM Ingenieros); si no está registrada, la de siempre."""
    actual = db.scalars(
        select(EmpresaEmisoraDB).where(EmpresaEmisoraDB.es_actual.is_(True))
    ).first()
    return Emisor(actual.razon_social, actual.ruc) if actual else Emisor()


def _f(fecha: date) -> str:
    return f"{fecha:%d/%m/%Y}"


def _periodo(desde: date, hasta: date) -> str:
    return f"{_f(desde)} al {_f(hasta)}"


def _columnas_tramos() -> list[Columna]:
    return [
        Columna(
            t.codigo.lower(),
            t.nombre.removesuffix(" días"),
            "dinero",
            11,
            grupo="Saldo por días de atraso",
        )
        for t in TRAMOS
    ]


def _tramos(por_tramo: dict[str, Decimal]) -> dict[str, Valor]:
    return {codigo.lower(): monto for codigo, monto in por_tramo.items()}


def _por_moneda(
    totales: Sequence[TotalCartera], valor: str, titulo: str, *, destacado: bool = False
) -> Indicador:
    """Tarjeta de un importe por moneda: el de soles como cifra y el de dólares de detalle."""
    principal = next((t for t in totales if t.moneda == "PEN"), totales[0] if totales else None)
    otros = [t for t in totales if t is not principal]
    return Indicador(
        titulo,
        getattr(principal, valor) if principal else CERO,
        moneda=principal.moneda if principal else "PEN",
        detalle=" · ".join(f"y {monto(getattr(t, valor), t.moneda)}" for t in otros) or None,
        destacado=destacado,
    )


# ----------------------------------------------------------------------------- cartera


def cartera(
    datos: Cartera,
    *,
    agrupar: str,
    emisor: Emisor,
    usuario: str,
    moneda: str | None = None,
    id_contratante: int | None = None,
) -> Reporte:
    secciones: list[Seccion] = []
    for total in datos.totales:
        codigo = total.moneda
        totales: dict[str, Valor] = {
            "saldo": total.saldo,
            "vencido": total.vencido,
            **_tramos(total.por_tramo),
        }
        if agrupar == "FACTURA":
            columnas = [
                Columna("comprobante", "Comprobante", ancho=10),
                Columna("emision", "Emisión", "fecha", 9),
                Columna("cliente", "Cliente", ancho=30, envolver=True, maximo=42),
                Columna("ruc", "RUC", ancho=10),
                Columna("condicion", "Condición", ancho=9),
                Columna("total", "Total", "dinero", 11),
                Columna("saldo", "Saldo", "dinero", 11),
                Columna("vencido", "Vencido", "dinero", 11),
                Columna("vencimiento", "Vence", "fecha", 9),
                Columna("dias", "Días de atraso", "entero", 7),
                *_columnas_tramos(),
            ]
            filas = [
                {
                    "comprobante": numero_comprobante(
                        f.cobranza.factura.serie, f.cobranza.factura.correlativo
                    ),
                    "emision": f.cobranza.factura.fecha_emision,
                    "cliente": f.cobranza.razon_social,
                    "ruc": f.cobranza.numero_documento,
                    "condicion": CONDICIONES.get(
                        f.cobranza.factura.condicion_pago or "",
                        (f.cobranza.factura.condicion_pago or "").capitalize(),
                    ),
                    "total": f.cobranza.movimientos.total,
                    "saldo": f.cobranza.saldo.saldo,
                    "vencido": f.antiguedad.vencido,
                    "vencimiento": f.antiguedad.proximo_vencimiento,
                    "dias": f.antiguedad.dias_de_atraso,
                    **_tramos(f.antiguedad.por_tramo),
                }
                for f in datos.filas
                if f.cobranza.factura.moneda == codigo
            ]
            totales["comprobante"] = "TOTAL"
            totales["cliente"] = f"{total.facturas} factura{'s' if total.facturas != 1 else ''}"
        else:
            columnas = [
                Columna("cliente", "Cliente", ancho=34, envolver=True, maximo=46),
                Columna("ruc", "RUC", ancho=10),
                Columna("facturas", "Facturas", "entero", 7),
                Columna("saldo", "Saldo", "dinero", 11),
                Columna("vencido", "Vencido", "dinero", 11),
                Columna("dias", "Días de atraso", "entero", 7),
                *_columnas_tramos(),
            ]
            filas = [
                {
                    "cliente": c.razon_social,
                    "ruc": c.numero_documento,
                    "facturas": c.facturas,
                    "saldo": c.saldo,
                    "vencido": c.vencido,
                    "dias": c.dias_de_atraso,
                    **_tramos(c.por_tramo),
                }
                for c in datos.por_cliente()
                if c.moneda == codigo
            ]
            totales.update(cliente="TOTAL", facturas=total.facturas)
        notas = (
            [
                f"Pagos de más por devolver o aplicar ({codigo}): "
                f"{monto(total.a_favor, codigo)} en {total.facturas_a_favor} "
                f"factura{'s' if total.facturas_a_favor != 1 else ''}."
            ]
            if total.a_favor
            else []
        )
        secciones.append(
            Seccion(
                f"Saldos en {MONEDAS.get(codigo, codigo)}",
                columnas,
                filas,
                totales,
                moneda=codigo,
                notas=notas,
            )
        )
    clientes = datos.por_cliente()
    parametros = [
        ("Saldos al", _f(datos.corte)),
        ("Agrupación", "Por factura" if agrupar == "FACTURA" else "Por cliente"),
        ("Moneda", NOMBRES_DE_MONEDA.get(moneda, moneda) if moneda else "Todas"),
    ]
    if id_contratante is not None and clientes:
        parametros.append(
            ("Cliente", f"{clientes[0].razon_social} - {clientes[0].numero_documento}")
        )
    return Reporte(
        titulo="Cuentas por cobrar",
        subtitulo="Antigüedad de saldos",
        nombre_archivo=f"Cuentas por cobrar - {datos.corte:%d-%m-%Y}",
        emisor=emisor,
        parametros=parametros,
        indicadores=[
            _por_moneda(datos.totales, "saldo", "Total por cobrar", destacado=True),
            _por_moneda(datos.totales, "vencido", "Total vencido"),
            Indicador("Clientes", len({c.id_contratante for c in clientes}), "entero"),
            Indicador("Facturas", sum(t.facturas for t in datos.totales), "entero"),
        ],
        secciones=secciones
        or [
            Seccion(
                "Saldos por cobrar",
                [Columna("cliente", "Cliente")],
                [],
                nota_vacia="No hay saldos por cobrar a la fecha de corte.",
            )
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=[
            "Los pagos cubren primero las cuotas más antiguas. Las facturas al contado, o sin "
            "condición de pago, vencen el día de su emisión.",
        ],
    )


# ----------------------------------------------------------------------------- estado de cuenta


def estado_de_cuenta(datos: EstadoDeCuenta, *, emisor: Emisor, usuario: str) -> Reporte:
    codigo = datos.moneda
    columnas = [
        Columna("fecha", "Fecha", "fecha", 8),
        Columna("tipo", "Tipo", ancho=10),
        Columna("documento", "Documento", ancho=11),
        Columna("referencia", "Factura", ancho=10),
        Columna("detalle", "Detalle", ancho=30, envolver=True, maximo=40),
        Columna("cargo", "Cargo", "dinero", 10),
        Columna("abono", "Abono", "dinero", 10),
        Columna("saldo", "Saldo", "dinero", 10),
    ]
    filas: list[dict[str, Valor]] = [
        {"fecha": datos.desde, "detalle": "Saldo inicial", "saldo": datos.saldo_inicial}
    ]
    filas += [
        {
            "fecha": m.fecha,
            "tipo": TIPOS_DE_MOVIMIENTO.get(m.tipo, m.tipo.replace("_", " ").capitalize()),
            "documento": m.documento,
            "referencia": m.referencia,
            "detalle": m.detalle,
            "cargo": m.cargo or None,
            "abono": m.abono or None,
            "saldo": m.saldo,
        }
        for m in datos.movimientos
    ]
    pendientes = Seccion(
        "Facturas con saldo al cierre",
        [
            Columna("comprobante", "Comprobante", ancho=12),
            Columna("emision", "Emisión", "fecha", 10),
            Columna("saldo", "Por cobrar", "dinero", 14),
            Columna("detraccion", "Detracción por depositar", "dinero", 16),
        ],
        [
            {
                "comprobante": p.numero,
                "emision": p.fecha_emision,
                "saldo": p.saldo,
                "detraccion": p.detraccion_por_depositar,
            }
            for p in datos.pendientes
        ],
        {
            "comprobante": "TOTAL",
            "saldo": sum((p.saldo for p in datos.pendientes), CERO),
            "detraccion": datos.detraccion_por_depositar,
        }
        if datos.pendientes
        else None,
        moneda=codigo,
        nota_vacia=SIN_PENDIENTES,
    )
    notas = [
        "Cargos: facturas y ajustes por pagos de más. Abonos: notas de crédito, detracción "
        "depositada por el cliente, pagos y ajustes por diferencias.",
    ]
    if datos.detraccion_por_depositar:
        notas.append(
            f"Del saldo final, {monto(datos.detraccion_por_depositar, codigo)} corresponden a "
            "detracción que el cliente debe depositar en la cuenta de detracciones de GM "
            "(Banco de la Nación)."
        )
    return Reporte(
        titulo="Estado de cuenta",
        subtitulo="Cargos, abonos y saldo del cliente",
        nombre_archivo=(
            f"Estado de cuenta - {datos.razon_social} ({codigo}) - "
            f"{datos.desde:%d-%m-%Y} al {datos.hasta:%d-%m-%Y}"
        ),
        emisor=emisor,
        parametros=[
            ("Cliente", datos.razon_social),
            ("RUC", datos.numero_documento),
            ("Moneda", NOMBRES_DE_MONEDA.get(codigo, codigo)),
            ("Periodo", _periodo(datos.desde, datos.hasta)),
        ],
        titulo_indicadores="Resumen del periodo",
        indicadores=[
            Indicador("Saldo inicial", datos.saldo_inicial, moneda=codigo),
            Indicador("Cargos", datos.cargos, moneda=codigo),
            Indicador("Abonos", datos.abonos, moneda=codigo),
            Indicador("Saldo final", datos.saldo_final, moneda=codigo, destacado=True),
        ],
        secciones=[
            Seccion(
                "Movimientos",
                columnas,
                filas,
                {
                    "detalle": "Saldo final",
                    "cargo": datos.cargos,
                    "abono": datos.abonos,
                    "saldo": datos.saldo_final,
                },
                moneda=codigo,
            ),
            pendientes,
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=notas,
        horizontal=False,
        tamano_fuente=7.5,
    )


# ----------------------------------------------------------------------------- experiencia


def _evidencia(fila: FilaExperiencia) -> str:
    partes = [
        f"{e.banco} {e.fecha:%d/%m/%Y}"
        + (f" op. {e.numero_operacion}" if e.numero_operacion else "")
        for e in fila.evidencia
    ]
    if fila.constancia_detraccion:
        partes.append(f"Detracción: constancia {fila.constancia_detraccion}")
    return "\n".join(partes)


def experiencia(
    datos: Experiencia,
    *,
    especialidad: str,
    emisor: Emisor,
    usuario: str,
    canceladas: bool,
) -> Reporte:
    columnas = [
        Columna("numero", "N.º", "entero", 2),
        Columna("cliente", "Cliente", ancho=18, envolver=True, maximo=34),
        Columna("objeto", "Objeto del contrato", ancho=30, envolver=True, maximo=48),
        # Como en el Anexo oficial: «N.º contrato / O/S / comprobante de pago» en una columna
        # (el contrato, si lo hay, y debajo el comprobante, que nunca se parte).
        Columna("contrato", "N.º contrato / O/S / comprobante", ancho=9, envolver=True, maximo=22),
        Columna("fecha", "F. Emisión", "fecha", 7),
        Columna("cancelacion", "F. Cancelación", "fecha", 7),
        Columna("conformidad", "F. Conformidad", "fecha", 7),
        Columna("proveniente", "Experiencia proveniente de", ancho=9, envolver=True, maximo=22),
        Columna("moneda", "Moneda", ancho=4),
        Columna("importe", "Importe", "dinero", 8),
        Columna("tipo_cambio", "T.C.", "tipo_cambio", 5),
        Columna("soles", "Monto (S/)", "dinero", 8, moneda="PEN"),
        Columna("acumulado", "Acumulado (S/)", "dinero", 8, moneda="PEN"),
        Columna("evidencia", "Acreditación de la cancelación", ancho=15, envolver=True, maximo=36),
    ]
    filas = [
        {
            "numero": f.numero,
            "cliente": f"{f.cliente}\nRUC {f.ruc}",
            "objeto": f.objeto,
            "contrato": "\n".join(x for x in (f.contrato, f.comprobante) if x),
            "fecha": f.fecha_emision,
            "cancelacion": f.fecha_cancelacion,
            "conformidad": f.fecha_conformidad,
            "proveniente": (
                f"{f.experiencia_proveniente_de} ({f.porcentaje_participacion} %)"
                if f.experiencia_proveniente_de and f.porcentaje_participacion is not None
                else f.experiencia_proveniente_de
            ),
            "moneda": f.moneda,
            "importe": f.importe,
            "tipo_cambio": f.tipo_cambio,
            "soles": f.monto_soles,
            "acumulado": f.acumulado_soles,
            "evidencia": _evidencia(f),
        }
        for f in datos.filas
    ]
    cantidad = len(datos.filas)
    return Reporte(
        titulo="Experiencia del postor en la especialidad",
        subtitulo="Anexo de experiencia · Ley N.º 32069 y su Reglamento",
        nombre_archivo=f"Experiencia del postor - {datos.hasta:%d-%m-%Y}",
        emisor=emisor,
        parametros=[
            ("Especialidad", especialidad),
            ("Emitidos", _periodo(datos.desde, datos.hasta)),
            ("Comprobantes", "Solo cancelados" if canceladas else "Incluye comprobantes con saldo"),
        ],
        secciones=[
            Seccion(
                "Detalle de la experiencia",
                columnas,
                filas,
                {
                    "cliente": "TOTAL ACREDITADO",
                    "objeto": f"{cantidad} comprobante{'s' if cantidad != 1 else ''}",
                    "soles": datos.total_soles,
                },
                clave_moneda="moneda",
                nota_vacia="No hay comprobantes que acrediten experiencia con estos filtros.",
            )
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=[
            "Experiencia acreditable con comprobantes de pago cuya cancelación consta en los "
            "depósitos indicados (Ley 32069 y su Reglamento). Las bases de cada convocatoria "
            "fijan el periodo y el número máximo de contrataciones que se evalúan.",
            "En moneda extranjera, verifique el tipo de cambio venta publicado por la SBS en la "
            "fecha que exijan las bases.",
        ],
        tamano_fuente=7.5,
    )


# ----------------------------------------------------------------------------- gerencial


def _porcentaje(parte: Decimal, total: Decimal) -> Decimal | None:
    if not total:
        return None
    return (parte * 100 / total).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def gerencial(datos: ResumenGerencial, *, emisor: Emisor, usuario: str) -> Reporte:
    meses = Seccion(
        "Facturación y cobranza por mes",
        [
            Columna("mes", "Mes", ancho=12),
            Columna("facturas", "Facturas", "entero", 8),
            Columna("valor_venta", "Valor de venta", "dinero", 14),
            Columna("total", "Total facturado", "dinero", 14),
            Columna("notas", "Notas de crédito", "dinero", 14),
            Columna("neto", "Neto", "dinero", 14),
            Columna("cobrado", "Cobrado", "dinero", 14),
        ],
        [
            {
                "mes": MESES[m.mes - 1],
                "facturas": m.facturas,
                "valor_venta": m.valor_venta,
                "total": m.total,
                "notas": m.notas_credito,
                "neto": m.neto,
                "cobrado": m.cobrado,
            }
            for m in datos.meses
        ],
        {
            "mes": "TOTAL",
            "facturas": sum(m.facturas for m in datos.meses),
            "valor_venta": sum((m.valor_venta for m in datos.meses), CERO),
            "total": datos.total_facturado,
            "notas": sum((m.notas_credito for m in datos.meses), CERO),
            "neto": datos.total_neto,
            "cobrado": datos.total_cobrado,
        },
        moneda="PEN",
    )

    def montos(titulo: str, nombre: str, importe: str, filas: Sequence[Monto]) -> Seccion:
        return Seccion(
            titulo,
            [
                Columna("nombre", nombre, ancho=30, envolver=True, maximo=44),
                Columna("monto", importe, "dinero", 14),
            ],
            [{"nombre": f.nombre, "monto": f.monto} for f in filas],
            {"nombre": "TOTAL", "monto": sum((f.monto for f in filas), CERO)},
            moneda="PEN",
            nota_vacia="Sin movimientos en el año.",
            compacta=True,
        )

    cartera = Seccion(
        "Cuentas por cobrar",
        [
            Columna("moneda", "Moneda", ancho=8),
            Columna("facturas", "Facturas", "entero", 8),
            Columna("saldo", "Por cobrar", "dinero", 14),
            Columna("vencido", "Vencido", "dinero", 14),
            Columna("a_favor", "Pagos de más", "dinero", 14),
        ],
        [
            {
                "moneda": t.moneda,
                "facturas": t.facturas,
                "saldo": t.saldo,
                "vencido": t.vencido,
                "a_favor": t.a_favor,
            }
            for t in datos.por_cobrar
        ],
        clave_moneda="moneda",
        nota_vacia="No hay saldos por cobrar.",
        compacta=True,
    )
    return Reporte(
        titulo=f"Resumen gerencial {datos.anio}",
        subtitulo="Facturación, cobranza y cartera del año",
        nombre_archivo=f"Resumen gerencial {datos.anio}",
        emisor=emisor,
        parametros=[
            ("Año", str(datos.anio)),
            ("Importes", "En soles (dólares al tipo de cambio de cada comprobante)"),
        ],
        indicadores=[
            Indicador("Facturado", datos.total_facturado, moneda="PEN"),
            Indicador(
                "Facturado neto", datos.total_neto, moneda="PEN", detalle="Menos notas de crédito"
            ),
            Indicador("Cobrado", datos.total_cobrado, moneda="PEN", destacado=True),
            Indicador(
                "% Cobranza",
                _porcentaje(datos.total_cobrado, datos.total_neto),
                "porcentaje",
                detalle="Cobrado / facturado neto",
            ),
            _por_moneda(datos.por_cobrar, "saldo", "Cartera por cobrar"),
            Indicador(
                "Detracciones vencidas",
                datos.detracciones_vencidas,
                "entero",
                detalle=f"{monto(datos.detracciones_monto_vencido, 'PEN')} · "
                f"autodetracciones requeridas: {datos.autodetracciones_requeridas}",
            ),
        ],
        secciones=[
            meses,
            montos(
                "Valor de venta por línea de servicio",
                "Línea de servicio",
                "Valor de venta",
                datos.por_linea,
            ),
            montos("Cobranza por banco", "Banco", "Cobrado", datos.por_banco),
            cartera,
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
    )
