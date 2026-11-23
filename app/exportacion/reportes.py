"""Definición exportable (Excel y PDF) de cada reporte."""

from collections.abc import Sequence
from datetime import date
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.tiempo import ahora_utc
from app.dominio.cxc import TRAMOS
from app.exportacion.tabla import Columna, Reporte, Seccion, Valor
from app.models.referencia import EmpresaEmisoraDB
from app.schemas.comprobante import numero_comprobante
from app.services.cxc import Cartera, EstadoDeCuenta
from app.services.experiencia import Experiencia, FilaExperiencia
from app.services.gerencial import Monto, ResumenGerencial

MESES = (
    "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio",
    "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre",
)  # fmt: skip
CERO = Decimal("0.00")


def empresa(db: Session) -> str:
    emisora = db.scalars(
        select(EmpresaEmisoraDB).where(EmpresaEmisoraDB.es_actual.is_(True))
    ).first()
    return f"{emisora.razon_social} - RUC {emisora.ruc}" if emisora else ""


def _f(fecha: date) -> str:
    return f"{fecha:%d/%m/%Y}"


def _columnas_tramos() -> list[Columna]:
    return [Columna(t.codigo.lower(), t.nombre, "dinero", 12) for t in TRAMOS]


def _tramos(por_tramo: dict[str, Decimal]) -> dict[str, Valor]:
    return {codigo.lower(): monto for codigo, monto in por_tramo.items()}


# ----------------------------------------------------------------------------- cartera


def cartera(datos: Cartera, *, agrupar: str, encabezado: Sequence[str], usuario: str) -> Reporte:
    secciones: list[Seccion] = []
    for total in datos.totales:
        moneda = total.moneda
        totales: dict[str, Valor] = {
            "saldo": total.saldo,
            "vencido": total.vencido,
            **_tramos(total.por_tramo),
        }
        if agrupar == "FACTURA":
            columnas = [
                Columna("comprobante", "Comprobante", ancho=14),
                Columna("emision", "Emisión", "fecha", 11),
                Columna("cliente", "Cliente", ancho=34),
                Columna("ruc", "RUC", ancho=12),
                Columna("condicion", "Condición", ancho=10),
                Columna("total", "Total", "dinero", 13),
                Columna("saldo", "Saldo", "dinero", 13),
                Columna("vencido", "Vencido", "dinero", 13),
                Columna("vencimiento", "Vencimiento pendiente", "fecha", 12),
                Columna("dias", "Días de atraso", "entero", 9),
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
                    "condicion": f.cobranza.factura.condicion_pago or "",
                    "total": f.cobranza.movimientos.total,
                    "saldo": f.cobranza.saldo.saldo,
                    "vencido": f.antiguedad.vencido,
                    "vencimiento": f.antiguedad.proximo_vencimiento,
                    "dias": f.antiguedad.dias_de_atraso,
                    **_tramos(f.antiguedad.por_tramo),
                }
                for f in datos.filas
                if f.cobranza.factura.moneda == moneda
            ]
            totales["comprobante"] = f"TOTAL ({total.facturas})"
        else:
            columnas = [
                Columna("cliente", "Cliente", ancho=36),
                Columna("ruc", "RUC", ancho=12),
                Columna("facturas", "Facturas", "entero", 8),
                Columna("saldo", "Saldo", "dinero", 13),
                Columna("vencido", "Vencido", "dinero", 13),
                Columna("dias", "Días de atraso", "entero", 9),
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
                if c.moneda == moneda
            ]
            totales.update(cliente="TOTAL", facturas=total.facturas)
        secciones.append(Seccion(f"Saldos en {moneda}", columnas, filas, totales))
    notas = [
        "Los pagos cubren primero las cuotas más antiguas. Las facturas al contado, o sin "
        "condición de pago, vencen el día de su emisión.",
        *(
            f"Pagos de más por devolver o aplicar ({t.moneda}): {t.a_favor:,.2f} en "
            f"{t.facturas_a_favor} facturas."
            for t in datos.totales
            if t.a_favor
        ),
    ]
    return Reporte(
        titulo="Cuentas por cobrar: antigüedad de saldos",
        nombre_archivo=f"cuentas_por_cobrar_{datos.corte:%Y-%m-%d}",
        encabezado=[*encabezado, f"Saldos al {_f(datos.corte)}"],
        secciones=secciones
        or [Seccion("Sin saldos por cobrar", [Columna("cliente", "Cliente")], [])],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=notas,
    )


# ----------------------------------------------------------------------------- estado de cuenta


def estado_de_cuenta(datos: EstadoDeCuenta, *, encabezado: Sequence[str], usuario: str) -> Reporte:
    columnas = [
        Columna("fecha", "Fecha", "fecha", 11),
        Columna("tipo", "Tipo", ancho=13),
        Columna("documento", "Documento", ancho=18),
        Columna("referencia", "Factura", ancho=14),
        Columna("detalle", "Detalle", ancho=34),
        Columna("cargo", "Cargo", "dinero", 13),
        Columna("abono", "Abono", "dinero", 13),
        Columna("saldo", "Saldo", "dinero", 13),
    ]
    filas: list[dict[str, Valor]] = [
        {"fecha": datos.desde, "detalle": "Saldo inicial", "saldo": datos.saldo_inicial}
    ]
    filas += [
        {
            "fecha": m.fecha,
            "tipo": m.tipo.replace("_", " ").capitalize(),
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
            Columna("comprobante", "Comprobante", ancho=16),
            Columna("emision", "Emisión", "fecha", 11),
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
        },
    )
    return Reporte(
        titulo="Estado de cuenta del cliente",
        nombre_archivo=f"estado_de_cuenta_{datos.numero_documento}_{datos.hasta:%Y-%m-%d}",
        encabezado=[
            *encabezado,
            f"Cliente: {datos.razon_social} - {datos.numero_documento}",
            f"Moneda: {datos.moneda} | Del {_f(datos.desde)} al {_f(datos.hasta)}",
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
            ),
            pendientes,
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=[
            "Cargos: facturas y ajustes por pagos de más. Abonos: notas de crédito, detracción "
            "depositada por el cliente, pagos y ajustes por diferencias.",
            f"Del saldo final, {datos.detraccion_por_depositar:,.2f} corresponden a detracción "
            "que el cliente debe depositar en la cuenta de detracciones de GM (Banco de la "
            "Nación).",
        ],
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
    return "; ".join(partes)


def experiencia(
    datos: Experiencia,
    *,
    especialidad: str,
    encabezado: Sequence[str],
    usuario: str,
    canceladas: bool,
) -> Reporte:
    columnas = [
        Columna("numero", "N°", "entero", 4),
        Columna("cliente", "Cliente", ancho=24),
        Columna("objeto", "Objeto del contrato", ancho=30),
        Columna("contrato", "N° contrato / O/S", ancho=14),
        Columna("comprobante", "Comprobante de pago", ancho=13),
        Columna("fecha", "Fecha del comprobante", "fecha", 11),
        Columna("cancelacion", "Fecha de cancelación", "fecha", 11),
        Columna("conformidad", "Fecha de conformidad", "fecha", 11),
        Columna("proveniente", "Experiencia proveniente de", ancho=14),
        Columna("moneda", "Moneda", ancho=7),
        Columna("importe", "Importe", "dinero", 12),
        Columna("tipo_cambio", "Tipo de cambio venta", "tipo_cambio", 9),
        Columna("soles", "Monto en soles", "dinero", 12),
        Columna("acumulado", "Monto facturado acumulado", "dinero", 13),
        Columna("evidencia", "Acreditación de la cancelación", ancho=30),
    ]
    filas = [
        {
            "numero": f.numero,
            "cliente": f"{f.cliente} ({f.ruc})",
            "objeto": f.objeto,
            "contrato": f.contrato,
            "comprobante": f.comprobante,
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
    return Reporte(
        titulo="Experiencia del postor en la especialidad",
        nombre_archivo=f"experiencia_{datos.hasta:%Y-%m-%d}",
        encabezado=[
            *encabezado,
            f"Especialidad: {especialidad}",
            f"Comprobantes emitidos del {_f(datos.desde)} al {_f(datos.hasta)}"
            + (" (solo cancelados)" if canceladas else " (incluye comprobantes con saldo)"),
        ],
        secciones=[
            Seccion(
                "Detalle",
                columnas,
                filas,
                {"cliente": f"TOTAL ({len(datos.filas)})", "soles": datos.total_soles},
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
    )


# ----------------------------------------------------------------------------- gerencial


def gerencial(datos: ResumenGerencial, *, encabezado: Sequence[str], usuario: str) -> Reporte:
    meses = Seccion(
        "Facturación y cobranza por mes",
        [
            Columna("mes", "Mes", ancho=12),
            Columna("facturas", "Facturas", "entero", 9),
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
    )

    def montos(titulo: str, encabezado_nombre: str, filas: Sequence[Monto]) -> Seccion:
        return Seccion(
            titulo,
            [
                Columna("nombre", encabezado_nombre, ancho=30),
                Columna("monto", "Soles", "dinero", 16),
            ],
            [{"nombre": f.nombre, "monto": f.monto} for f in filas],
            {"nombre": "TOTAL", "monto": sum((f.monto for f in filas), CERO)},
        )

    cartera = Seccion(
        "Cuentas por cobrar",
        [
            Columna("moneda", "Moneda", ancho=8),
            Columna("facturas", "Facturas", "entero", 9),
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
    )
    return Reporte(
        titulo=f"Resumen gerencial {datos.anio}",
        nombre_archivo=f"resumen_gerencial_{datos.anio}",
        encabezado=[
            *encabezado,
            "Importes en soles (dólares al tipo de cambio de cada comprobante).",
        ],
        secciones=[
            meses,
            montos("Valor de venta por línea de servicio", "Línea de servicio", datos.por_linea),
            montos("Cobranza por banco", "Banco", datos.por_banco),
            cartera,
        ],
        generado_por=usuario,
        generado_en=ahora_utc(),
        notas=[
            f"Detracciones vencidas: {datos.detracciones_vencidas} "
            f"(S/ {datos.detracciones_monto_vencido:,.2f}). Autodetracciones requeridas: "
            f"{datos.autodetracciones_requeridas}.",
        ],
    )
