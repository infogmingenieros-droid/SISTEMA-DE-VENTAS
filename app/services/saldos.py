"""Estado de cobranza de las facturas: notas de crédito, detracción, pagos, ajustes y saldo.

El cálculo vive en `app.dominio.cobranza`. Este módulo reúne sus datos con una sola consulta,
la misma para una factura o para un listado, para que ambos den siempre los mismos números.

- La detracción se expresa en la moneda de la factura (en dólares, con su tipo de cambio).
- Algunas detracciones históricas por depositar no tienen monto calculado: se estima con la
  tasa vigente en la emisión, igual que al registrar su constancia, y se marca como estimada.
- Solo los ajustes APROBADOS afectan el saldo.
"""

from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import Select, and_, func, select
from sqlalchemy.orm import Session

from app.core.errores import NoEncontrado
from app.dominio.cobranza import (
    CERO,
    SIN_DETRACCION,
    DetraccionFactura,
    MovimientosFactura,
    SaldoFactura,
    calcular_saldo,
)
from app.dominio.facturacion import SOL, redondear
from app.models.cobranza import AjusteSaldoDB, DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante, TipoComprobante
from app.models.contratante import Contratante
from app.models.detraccion import Detraccion
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.parametros import ParametroDB, TasaDB

CODIGO_DETRACCION_POR_DEFECTO = "022"
POR_DEPOSITAR = ("PENDIENTE", "NO_UBICADA")


@dataclass(frozen=True)
class Pago:
    fecha: date
    monto: Decimal


def pagos(db: Session, id_factura: int) -> list[Pago]:
    """Pagos aplicados a la factura (en su moneda), del más antiguo al más reciente."""
    filas = db.execute(
        select(DepositoBancoDB.fecha_abono, PagoFacturaDB.monto_aplicado)
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .where(PagoFacturaDB.id_comprobante == id_factura)
        .order_by(DepositoBancoDB.fecha_abono, PagoFacturaDB.id_pago)
    ).tuples()
    return [Pago(fecha=fecha, monto=monto) for fecha, monto in filas]


def tolerancias(db: Session) -> dict[str, Decimal]:
    """Diferencia que aprueba Contabilidad, por moneda (`par_parametro`)."""
    resultado: dict[str, Decimal] = {}
    for moneda in ("PEN", "USD"):
        parametro = db.get(ParametroDB, f"TOLERANCIA_CONTABILIDAD_{moneda}")
        resultado[moneda] = redondear(parametro.valor) if parametro is not None else CERO
    return resultado


# ----------------------------------------------------------------------------- estado de cobranza


@dataclass(frozen=True)
class CobranzaFactura:
    factura: Comprobante
    razon_social: str
    numero_documento: str
    estado_detraccion: str | None
    detraccion_estimada: bool
    movimientos: MovimientosFactura
    tolerancia: Decimal
    saldo: SaldoFactura


def _suma(columna: Any, *condiciones: Any) -> Any:
    return (
        select(func.coalesce(func.sum(columna), 0))
        .where(*condiciones)
        .correlate(Comprobante)
        .scalar_subquery()
    )


def _ajustes(naturaleza: str) -> Any:
    return _suma(
        AjusteSaldoDB.monto,
        AjusteSaldoDB.id_comprobante == Comprobante.id_comprobante,
        AjusteSaldoDB.estado == "APROBADA",
        AjusteSaldoDB.naturaleza == naturaleza,
    )


def _consulta() -> Select[Any]:
    anulada = (
        select(NotaCreditoReferencia.id_comprobante_nc)
        .join(NotaCredito, NotaCredito.id_comprobante_nc == NotaCreditoReferencia.id_comprobante_nc)
        .where(
            NotaCreditoReferencia.id_comprobante_factura == Comprobante.id_comprobante,
            NotaCredito.tipo_afectacion == "ANULACION",
        )
        .correlate(Comprobante)
        .exists()
    )
    return (
        select(
            Comprobante,
            Contratante.nombre_empresa,
            Contratante.nro_documento,
            Detraccion,
            _suma(
                NotaCreditoReferencia.monto_afectado,
                NotaCreditoReferencia.id_comprobante_factura == Comprobante.id_comprobante,
            ).label("creditos"),
            anulada.label("anulada"),
            _suma(
                PagoFacturaDB.monto_aplicado,
                PagoFacturaDB.id_comprobante == Comprobante.id_comprobante,
            ).label("pagado"),
            _ajustes("FALTANTE").label("faltante"),
            _ajustes("EXCEDENTE").label("excedente"),
        )
        .join(
            TipoComprobante,
            and_(
                TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante,
                TipoComprobante.codigo_sunat == "01",
            ),
        )
        .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
        .outerjoin(Detraccion, Detraccion.id_comprobante == Comprobante.id_comprobante)
    )


def _en_moneda(monto_soles: Decimal, factura: Comprobante) -> Decimal:
    if factura.moneda == "PEN" or not factura.tipo_cambio:
        return monto_soles
    return redondear(monto_soles / factura.tipo_cambio)


def _estimar(
    factura: Comprobante, detraccion: Detraccion, tasas: Sequence[TasaDB]
) -> Decimal | None:
    """Detracción por depositar sin monto calculado: tasa vigente en la emisión."""
    codigo = detraccion.codigo_bien_servicio or CODIGO_DETRACCION_POR_DEFECTO
    fecha = factura.fecha_emision
    tasa = next(
        (
            t
            for t in tasas
            if t.codigo == codigo
            and t.vigente_desde <= fecha
            and (t.vigente_hasta is None or t.vigente_hasta >= fecha)
        ),
        None,
    )
    total = factura.total or CERO
    if tasa is None:
        return None
    if factura.moneda == "PEN":
        total_soles = total
    elif factura.tipo_cambio:
        total_soles = redondear(total * factura.tipo_cambio)
    else:
        return None
    return redondear(total_soles * tasa.porcentaje / 100, SOL)


def _detraccion(
    factura: Comprobante, detraccion: Detraccion | None, tasas: Sequence[TasaDB]
) -> tuple[DetraccionFactura, bool]:
    if detraccion is None or detraccion.estado == "NO_APLICA":
        return SIN_DETRACCION, False
    monto = detraccion.monto_detraccion
    estimada = False
    if monto is None and detraccion.estado in POR_DEPOSITAR:
        monto = _estimar(factura, detraccion, tasas)
        estimada = monto is not None
    if monto is None:
        return SIN_DETRACCION, False
    depositado = detraccion.monto_depositado
    return (
        DetraccionFactura(
            monto=_en_moneda(redondear(monto), factura),
            depositado_por=detraccion.depositado_por,
            monto_depositado=_en_moneda(depositado, factura) if depositado is not None else None,
        ),
        estimada,
    )


def _dinero(valor: Any) -> Decimal:
    return redondear(Decimal(valor or 0))


def _armar(
    fila: Any, tasas: Sequence[TasaDB], tolerancia_por_moneda: dict[str, Decimal]
) -> CobranzaFactura:
    factura: Comprobante = fila.Comprobante
    detraccion, estimada = _detraccion(factura, fila.Detraccion, tasas)
    movimientos = MovimientosFactura(
        total=factura.total or CERO,
        creditos=_dinero(fila.creditos),
        detraccion=detraccion,
        pagado=_dinero(fila.pagado),
        ajustes_faltante=_dinero(fila.faltante),
        ajustes_excedente=_dinero(fila.excedente),
        anulada=bool(fila.anulada),
    )
    tolerancia = tolerancia_por_moneda.get(factura.moneda, CERO)
    return CobranzaFactura(
        factura=factura,
        razon_social=factura.cliente_razon_social or fila.nombre_empresa,
        numero_documento=factura.cliente_numero_documento or fila.nro_documento,
        estado_detraccion=fila.Detraccion.estado if fila.Detraccion is not None else None,
        detraccion_estimada=estimada,
        movimientos=movimientos,
        tolerancia=tolerancia,
        saldo=calcular_saldo(movimientos, tolerancia=tolerancia),
    )


def _tasas(db: Session) -> list[TasaDB]:
    return list(db.scalars(select(TasaDB).where(TasaDB.tributo == "DETRACCION")).all())


def cobranza_de(db: Session, id_factura: int) -> CobranzaFactura:
    fila = db.execute(_consulta().where(Comprobante.id_comprobante == id_factura)).first()
    if fila is None:
        raise NoEncontrado("Factura no encontrada.")
    return _armar(fila, _tasas(db), tolerancias(db))


def cobranzas(
    db: Session,
    *,
    id_contratante: int | None = None,
    moneda: str | None = None,
    desde: date | None = None,
    hasta: date | None = None,
) -> list[CobranzaFactura]:
    """Facturas con su estado de cobranza, de la más reciente a la más antigua."""
    consulta = _consulta()
    if id_contratante is not None:
        consulta = consulta.where(Comprobante.id_contratante == id_contratante)
    if moneda is not None:
        consulta = consulta.where(Comprobante.moneda == moneda)
    if desde is not None:
        consulta = consulta.where(Comprobante.fecha_emision >= desde)
    if hasta is not None:
        consulta = consulta.where(Comprobante.fecha_emision <= hasta)
    filas = db.execute(
        consulta.order_by(Comprobante.fecha_emision.desc(), Comprobante.id_comprobante.desc())
    ).all()
    tasas, tolerancia = _tasas(db), tolerancias(db)
    return [_armar(fila, tasas, tolerancia) for fila in filas]


def saldo_neto_pendiente(db: Session, factura: Comprobante) -> Decimal:
    """Lo que el cliente aún debe pagar a las cuentas de GM."""
    return cobranza_de(db, factura.id_comprobante).saldo.saldo
