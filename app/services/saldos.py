"""Saldos de una factura: detracción, créditos, pagos y neto pendiente de pago.

Definición (R.S. 193-2020/SUNAT, confirmada por Contabilidad):
    neto pendiente = total - detracción - notas de crédito aplicadas - pagos aplicados

La detracción se descuenta en la moneda de la factura (en dólares, convertida con el tipo
de cambio de la factura); si no aplica, es cero.
"""

from dataclasses import dataclass
from datetime import date
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.dominio.facturacion import redondear
from app.models.cobranza import DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante
from app.models.detraccion import Detraccion
from app.models.notacredito import NotaCreditoReferencia

CERO = Decimal("0.00")


@dataclass(frozen=True)
class Pago:
    fecha: date | None
    monto: Decimal


def detraccion_en_moneda(db: Session, factura: Comprobante) -> Decimal:
    detraccion = db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == factura.id_comprobante)
    ).first()
    if (
        detraccion is None
        or detraccion.estado == "NO_APLICA"
        or detraccion.monto_detraccion is None
    ):
        return CERO
    if factura.moneda == "PEN" or not factura.tipo_cambio:
        return detraccion.monto_detraccion
    return redondear(detraccion.monto_detraccion / factura.tipo_cambio)


def creditos(db: Session, id_factura: int) -> Decimal:
    consulta = select(func.coalesce(func.sum(NotaCreditoReferencia.monto_afectado), 0)).where(
        NotaCreditoReferencia.id_comprobante_factura == id_factura
    )
    return Decimal(db.scalar(consulta) or 0)


def pagos(db: Session, id_factura: int) -> list[Pago]:
    """Pagos aplicados a la factura (en su moneda), del más antiguo al más reciente."""
    filas = db.execute(
        select(DepositoBancoDB.fecha_abono, PagoFacturaDB.monto_aplicado)
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .where(PagoFacturaDB.id_comprobante == id_factura)
        .order_by(DepositoBancoDB.fecha_abono, PagoFacturaDB.id_pago)
    ).tuples()
    return [Pago(fecha=fecha, monto=monto) for fecha, monto in filas]


def saldo_neto_pendiente(db: Session, factura: Comprobante) -> Decimal:
    total = factura.total or CERO
    pagado = sum((p.monto for p in pagos(db, factura.id_comprobante)), CERO)
    return total - detraccion_en_moneda(db, factura) - creditos(db, factura.id_comprobante) - pagado
