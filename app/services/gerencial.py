"""Resumen gerencial de un año: facturación, cobranza, cartera y detracciones.

Los importes en dólares se expresan en soles con el tipo de cambio de cada comprobante. La
facturación por línea de servicio usa el valor de venta de cada concepto, clasificado por su
entregable o, si no tiene, por la línea del proyecto ("Sin clasificar" si no hay ninguna).
"""

from collections import defaultdict
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

from sqlalchemy import and_, extract, select
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from app.dominio.facturacion import redondear
from app.models.catalogo import LineaServicioDB, TipoEntregableDB
from app.models.cobranza import DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante, ComprobanteConcepto, TipoComprobante
from app.models.proyecto import Proyecto
from app.models.referencia import BancoDB
from app.services import cxc, detracciones

CERO = Decimal("0.00")
SIN_CLASIFICAR = "Sin clasificar"


def _en_soles(monto: Decimal, moneda: str, tipo_cambio: Decimal | None) -> Decimal:
    return monto if moneda == "PEN" or not tipo_cambio else redondear(monto * tipo_cambio)


@dataclass
class Mes:
    mes: int
    facturas: int = 0
    valor_venta: Decimal = CERO
    total: Decimal = CERO
    notas_credito: Decimal = CERO
    cobrado: Decimal = CERO

    @property
    def neto(self) -> Decimal:
        return self.total - self.notas_credito


@dataclass(frozen=True)
class Monto:
    nombre: str
    monto: Decimal


@dataclass(frozen=True)
class ResumenGerencial:
    anio: int
    meses: list[Mes]
    por_linea: list[Monto]
    por_banco: list[Monto]
    por_cobrar: list[cxc.TotalCartera]
    detracciones_vencidas: int
    detracciones_monto_vencido: Decimal
    autodetracciones_requeridas: int

    @property
    def total_facturado(self) -> Decimal:
        return sum((m.total for m in self.meses), CERO)

    @property
    def total_neto(self) -> Decimal:
        return sum((m.neto for m in self.meses), CERO)

    @property
    def total_cobrado(self) -> Decimal:
        return sum((m.cobrado for m in self.meses), CERO)


def _comprobantes_del_anio(db: Session, anio: int, codigo_sunat: str) -> list[Comprobante]:
    return list(
        db.scalars(
            select(Comprobante)
            .join(
                TipoComprobante,
                and_(
                    TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante,
                    TipoComprobante.codigo_sunat == codigo_sunat,
                ),
            )
            .where(extract("year", Comprobante.fecha_emision) == anio)
        ).all()
    )


def _por_linea(db: Session, facturas: list[Comprobante]) -> list[Monto]:
    if not facturas:
        return []
    por_id = {f.id_comprobante: f for f in facturas}
    lineas = {ln.id_linea_servicio: ln.nombre for ln in db.scalars(select(LineaServicioDB))}
    de_proyecto = dict(
        db.execute(
            select(Proyecto.id_proyecto, Proyecto.id_linea_servicio).where(
                Proyecto.id_proyecto.in_({f.id_proyecto for f in facturas if f.id_proyecto})
            )
        )
        .tuples()
        .all()
    )
    montos: dict[str, Decimal] = defaultdict(lambda: CERO)
    for id_factura, importe, id_linea in db.execute(
        select(
            ComprobanteConcepto.id_comprobante,
            ComprobanteConcepto.importe,
            TipoEntregableDB.id_linea_servicio,
        )
        .outerjoin(
            TipoEntregableDB,
            TipoEntregableDB.id_tipo_entregable == ComprobanteConcepto.id_tipo_entregable,
        )
        .where(ComprobanteConcepto.id_comprobante.in_(por_id))
    ).tuples():
        factura = por_id[id_factura]
        linea = id_linea or de_proyecto.get(factura.id_proyecto or 0)
        nombre = lineas.get(linea, SIN_CLASIFICAR) if linea else SIN_CLASIFICAR
        montos[nombre] += _en_soles(importe or CERO, factura.moneda, factura.tipo_cambio)
    return sorted((Monto(n, m) for n, m in montos.items()), key=lambda m: -m.monto)


def resumen(db: Session, *, anio: int) -> ResumenGerencial:
    meses = {numero: Mes(mes=numero) for numero in range(1, 13)}
    facturas = _comprobantes_del_anio(db, anio, "01")
    for factura in facturas:
        mes = meses[factura.fecha_emision.month]
        mes.facturas += 1
        mes.valor_venta += _en_soles(factura.valor_venta, factura.moneda, factura.tipo_cambio)
        mes.total += _en_soles(factura.total or CERO, factura.moneda, factura.tipo_cambio)
    for nota in _comprobantes_del_anio(db, anio, "07"):
        meses[nota.fecha_emision.month].notas_credito += _en_soles(
            nota.total or CERO, nota.moneda, nota.tipo_cambio
        )
    bancos: dict[str, Decimal] = defaultdict(lambda: CERO)
    for fecha, banco, monto, moneda, tipo_cambio in db.execute(
        select(
            DepositoBancoDB.fecha_abono,
            BancoDB.descripcion,
            PagoFacturaDB.monto_aplicado,
            Comprobante.moneda,
            Comprobante.tipo_cambio,
        )
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .join(BancoDB, BancoDB.id_banco == DepositoBancoDB.id_banco)
        .join(Comprobante, Comprobante.id_comprobante == PagoFacturaDB.id_comprobante)
        .where(extract("year", DepositoBancoDB.fecha_abono) == anio)
    ).tuples():
        en_soles = _en_soles(monto, moneda, tipo_cambio)
        meses[fecha.month].cobrado += en_soles
        bancos[banco] += en_soles
    hoy = hoy_peru()
    corte = hoy if anio >= hoy.year else date(anio, 12, 31)
    alertas = detracciones.resumen(db)
    return ResumenGerencial(
        anio=anio,
        meses=list(meses.values()),
        por_linea=_por_linea(db, facturas),
        por_banco=sorted((Monto(n, m) for n, m in bancos.items()), key=lambda m: -m.monto),
        por_cobrar=cxc.cartera(db, corte=corte).totales,
        detracciones_vencidas=alertas.vencidas,
        detracciones_monto_vencido=alertas.monto_vencido,
        autodetracciones_requeridas=alertas.autodetracciones_requeridas,
    )
