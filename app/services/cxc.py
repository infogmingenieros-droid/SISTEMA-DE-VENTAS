"""Cuentas por cobrar: antigüedad de la cartera y estado de cuenta de cada cliente.

Ambos reportes parten del mismo saldo único (`app.services.saldos`) a la fecha de corte.
Los vencimientos se calculan en `app.dominio.cxc`.

Estado de cuenta (cuenta corriente del cliente, en una moneda):
- Cargos: el total de cada factura y los ajustes EXCEDENTE.
- Abonos: las notas de crédito, la detracción que el cliente depositó en la cuenta de
  detracciones de GM, los pagos y los ajustes FALTANTE.
- El saldo final es lo que el cliente aún debe en total, incluida la detracción que todavía
  debe depositar en el Banco de la Nación (se informa aparte). Cuando GM asume la detracción
  (autodetracción), el cliente paga el total y esa detracción no figura en su cuenta.
"""

from collections import defaultdict
from collections.abc import Sequence
from dataclasses import dataclass, field
from datetime import date
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session, aliased

from app.core.errores import NoEncontrado, ReglaNegocio
from app.dominio.cobranza import EstadoCobranza
from app.dominio.cxc import CERO, Antiguedad, Obligacion, antiguedad, pendientes, sumar
from app.models.cobranza import AjusteSaldoDB, DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante, ComprobanteCuota
from app.models.contratante import Contratante
from app.models.detraccion import Detraccion
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.referencia import BancoDB
from app.schemas.comprobante import numero_comprobante
from app.services import saldos
from app.services.saldos import CobranzaFactura

# ----------------------------------------------------------------------------- cronogramas


def cronogramas(
    db: Session, facturas: Sequence[Comprobante], corte: date | None
) -> dict[int, list[Obligacion]]:
    """Cronograma vigente de las facturas al crédito, a la fecha de corte."""
    credito = [f.id_comprobante for f in facturas if f.condicion_pago == "CREDITO"]
    if not credito:
        return {}
    nota = aliased(Comprobante)
    reprogramaciones = db.execute(
        select(NotaCreditoReferencia.id_comprobante_factura, nota.id_comprobante)
        .join(nota, nota.id_comprobante == NotaCreditoReferencia.id_comprobante_nc)
        .join(NotaCredito, NotaCredito.id_comprobante_nc == nota.id_comprobante)
        .where(
            NotaCreditoReferencia.id_comprobante_factura.in_(credito),
            NotaCredito.codigo_tipo_nota == "13",
            *([nota.fecha_emision <= corte] if corte is not None else []),
        )
        .order_by(nota.fecha_emision, nota.id_comprobante)
    ).tuples()
    origen = {id_factura: id_factura for id_factura in credito}
    for id_factura, id_nota in reprogramaciones:  # la última nota tipo 13 manda
        origen[id_factura] = id_nota
    cuotas: dict[int, list[Obligacion]] = defaultdict(list)
    for cuota in db.scalars(
        select(ComprobanteCuota).where(ComprobanteCuota.id_comprobante.in_(set(origen.values())))
    ):
        cuotas[cuota.id_comprobante].append(
            Obligacion(vencimiento=cuota.vencimiento, monto=cuota.monto)
        )
    return {id_factura: cuotas.get(id_origen, []) for id_factura, id_origen in origen.items()}


# ----------------------------------------------------------------------------- antigüedad


@dataclass(frozen=True)
class FilaCartera:
    cobranza: CobranzaFactura
    antiguedad: Antiguedad


@dataclass(frozen=True)
class TotalCartera:
    moneda: str
    facturas: int
    saldo: Decimal
    vencido: Decimal
    por_tramo: dict[str, Decimal]
    a_favor: Decimal  # pagos de más que habría que devolver o aplicar
    facturas_a_favor: int


@dataclass(frozen=True)
class FilaCliente:
    id_contratante: int
    razon_social: str
    numero_documento: str
    moneda: str
    facturas: int
    saldo: Decimal
    vencido: Decimal
    dias_de_atraso: int
    por_tramo: dict[str, Decimal]


@dataclass(frozen=True)
class Cartera:
    corte: date
    filas: list[FilaCartera]
    totales: list[TotalCartera]

    def por_cliente(self) -> list[FilaCliente]:
        grupos: dict[tuple[int, str], list[FilaCartera]] = defaultdict(list)
        for fila in self.filas:
            factura = fila.cobranza.factura
            grupos[(factura.id_contratante, factura.moneda)].append(fila)
        clientes = [
            FilaCliente(
                id_contratante=id_contratante,
                razon_social=filas[0].cobranza.razon_social,
                numero_documento=filas[0].cobranza.numero_documento,
                moneda=moneda,
                facturas=len(filas),
                saldo=sum((f.cobranza.saldo.saldo for f in filas), CERO),
                vencido=sum((f.antiguedad.vencido for f in filas), CERO),
                dias_de_atraso=max(f.antiguedad.dias_de_atraso for f in filas),
                por_tramo=sumar([f.antiguedad.por_tramo for f in filas]),
            )
            for (id_contratante, moneda), filas in grupos.items()
        ]
        return sorted(clientes, key=lambda c: (c.moneda, -c.saldo, c.razon_social))


def cartera(
    db: Session,
    *,
    corte: date,
    id_contratante: int | None = None,
    moneda: str | None = None,
) -> Cartera:
    """Facturas con saldo por cobrar a la fecha de corte, con la antigüedad de su deuda."""
    cobranzas = saldos.cobranzas(db, id_contratante=id_contratante, moneda=moneda, corte=corte)
    calendario = cronogramas(db, [c.factura for c in cobranzas], corte)
    filas: list[FilaCartera] = []
    a_favor: dict[str, list[Decimal]] = defaultdict(list)
    for cobranza in cobranzas:
        saldo = cobranza.saldo.saldo
        if saldo < 0:
            a_favor[cobranza.factura.moneda].append(-saldo)
        if saldo <= 0 or cobranza.saldo.estado == EstadoCobranza.ANULADA:
            continue
        factura = cobranza.factura
        obligaciones = pendientes(
            saldo, calendario.get(factura.id_comprobante, []), factura.fecha_emision
        )
        filas.append(FilaCartera(cobranza=cobranza, antiguedad=antiguedad(obligaciones, corte)))
    filas.sort(
        key=lambda f: (
            f.cobranza.razon_social,
            f.cobranza.factura.fecha_emision,
            f.cobranza.factura.id_comprobante,
        )
    )
    monedas = sorted({f.cobranza.factura.moneda for f in filas} | set(a_favor))
    totales = []
    for codigo in monedas:
        de_la_moneda = [f for f in filas if f.cobranza.factura.moneda == codigo]
        totales.append(
            TotalCartera(
                moneda=codigo,
                facturas=len(de_la_moneda),
                saldo=sum((f.cobranza.saldo.saldo for f in de_la_moneda), CERO),
                vencido=sum((f.antiguedad.vencido for f in de_la_moneda), CERO),
                por_tramo=sumar([f.antiguedad.por_tramo for f in de_la_moneda]),
                a_favor=sum(a_favor.get(codigo, []), CERO),
                facturas_a_favor=len(a_favor.get(codigo, [])),
            )
        )
    return Cartera(corte=corte, filas=filas, totales=totales)


# ----------------------------------------------------------------------------- estado de cuenta

ORDEN_DE_TIPO = {
    "FACTURA": 0,
    "AJUSTE_EXCEDENTE": 1,
    "NOTA_CREDITO": 2,
    "DETRACCION": 3,
    "PAGO": 4,
    "AJUSTE": 5,
}


@dataclass
class Movimiento:
    fecha: date
    tipo: str  # FACTURA, NOTA_CREDITO, DETRACCION, PAGO, AJUSTE
    documento: str
    referencia: str | None
    detalle: str
    cargo: Decimal = CERO
    abono: Decimal = CERO
    saldo: Decimal = CERO

    @property
    def orden(self) -> tuple[date, int, str]:
        clave = "AJUSTE_EXCEDENTE" if self.tipo == "AJUSTE" and self.cargo > 0 else self.tipo
        return (self.fecha, ORDEN_DE_TIPO[clave], self.documento)


@dataclass(frozen=True)
class FacturaPendiente:
    numero: str
    fecha_emision: date
    saldo: Decimal
    detraccion_por_depositar: Decimal


@dataclass
class EstadoDeCuenta:
    id_contratante: int
    razon_social: str
    numero_documento: str
    moneda: str
    desde: date
    hasta: date
    saldo_inicial: Decimal = CERO
    movimientos: list[Movimiento] = field(default_factory=list)
    pendientes: list[FacturaPendiente] = field(default_factory=list)

    @property
    def cargos(self) -> Decimal:
        return sum((m.cargo for m in self.movimientos), CERO)

    @property
    def abonos(self) -> Decimal:
        return sum((m.abono for m in self.movimientos), CERO)

    @property
    def saldo_final(self) -> Decimal:
        return self.saldo_inicial + self.cargos - self.abonos

    @property
    def detraccion_por_depositar(self) -> Decimal:
        return sum((p.detraccion_por_depositar for p in self.pendientes), CERO)


def _movimientos(
    db: Session, cobranzas: Sequence[CobranzaFactura], hasta: date
) -> list[Movimiento]:
    numeros = {
        c.factura.id_comprobante: numero_comprobante(c.factura.serie, c.factura.correlativo)
        for c in cobranzas
    }
    ids = list(numeros)
    movimientos = [
        Movimiento(
            fecha=c.factura.fecha_emision,
            tipo="FACTURA",
            documento=numeros[c.factura.id_comprobante],
            referencia=None,
            detalle="Factura emitida",
            cargo=c.movimientos.total,
        )
        for c in cobranzas
    ]
    nota = aliased(Comprobante)
    for id_factura, serie, correlativo, fecha, monto, codigo in db.execute(
        select(
            NotaCreditoReferencia.id_comprobante_factura,
            nota.serie,
            nota.correlativo,
            nota.fecha_emision,
            NotaCreditoReferencia.monto_afectado,
            NotaCredito.codigo_tipo_nota,
        )
        .join(nota, nota.id_comprobante == NotaCreditoReferencia.id_comprobante_nc)
        .join(NotaCredito, NotaCredito.id_comprobante_nc == nota.id_comprobante)
        .where(
            NotaCreditoReferencia.id_comprobante_factura.in_(ids),
            NotaCreditoReferencia.monto_afectado > 0,
            nota.fecha_emision <= hasta,
        )
    ).tuples():
        movimientos.append(
            Movimiento(
                fecha=fecha,
                tipo="NOTA_CREDITO",
                documento=numero_comprobante(serie, correlativo),
                referencia=numeros[id_factura],
                detalle=f"Nota de crédito (tipo {codigo})" if codigo else "Nota de crédito",
                abono=monto,
            )
        )
    fechas_de_deposito = dict(
        db.execute(
            select(Detraccion.id_comprobante, Detraccion.fecha_detraccion).where(
                Detraccion.id_comprobante.in_(ids)
            )
        )
        .tuples()
        .all()
    )
    for c in cobranzas:
        depositada = c.movimientos.detraccion.monto_depositado is not None
        if c.saldo.detraccion_a_cargo == "CLIENTE" and depositada:
            fecha_deposito = fechas_de_deposito.get(c.factura.id_comprobante)
            if fecha_deposito is not None:
                movimientos.append(
                    Movimiento(
                        fecha=fecha_deposito,
                        tipo="DETRACCION",
                        documento="Banco de la Nación",
                        referencia=numeros[c.factura.id_comprobante],
                        detalle="Detracción depositada por el cliente",
                        abono=c.saldo.detraccion_descontada,
                    )
                )
    for id_factura, fecha, banco, operacion, monto in db.execute(
        select(
            PagoFacturaDB.id_comprobante,
            DepositoBancoDB.fecha_abono,
            BancoDB.descripcion,
            DepositoBancoDB.numero_operacion,
            PagoFacturaDB.monto_aplicado,
        )
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .join(BancoDB, BancoDB.id_banco == DepositoBancoDB.id_banco)
        .where(PagoFacturaDB.id_comprobante.in_(ids), DepositoBancoDB.fecha_abono <= hasta)
    ).tuples():
        movimientos.append(
            Movimiento(
                fecha=fecha,
                tipo="PAGO",
                documento=f"{banco} {operacion}" if operacion else banco,
                referencia=numeros[id_factura],
                detalle="Pago",
                abono=monto,
            )
        )
    emision = {c.factura.id_comprobante: c.factura.fecha_emision for c in cobranzas}
    for ajuste in db.scalars(
        select(AjusteSaldoDB).where(
            AjusteSaldoDB.id_comprobante.in_(ids),
            (AjusteSaldoDB.estado == "APROBADA")
            | (
                (AjusteSaldoDB.estado == "ANULADA")
                & (AjusteSaldoDB.anulado_en >= saldos.fin_del_dia_utc(hasta))
            ),
        )
    ):
        fecha = ajuste.fecha or emision[ajuste.id_comprobante]
        if fecha > hasta:
            continue
        excedente = ajuste.naturaleza == "EXCEDENTE"
        movimientos.append(
            Movimiento(
                fecha=fecha,
                tipo="AJUSTE",
                documento=f"Ajuste {ajuste.id_ajuste}",
                referencia=numeros[ajuste.id_comprobante],
                detalle=f"Ajuste de saldo ({ajuste.tipo.lower().replace('_', ' ')})",
                cargo=ajuste.monto if excedente else CERO,
                abono=CERO if excedente else ajuste.monto,
            )
        )
    return sorted(movimientos, key=lambda m: m.orden)


def estado_de_cuenta(
    db: Session, *, id_contratante: int, moneda: str, desde: date, hasta: date
) -> EstadoDeCuenta:
    if desde > hasta:
        raise ReglaNegocio(
            "El periodo es inválido: la fecha inicial es posterior a la final.",
            codigo="PERIODO_INVALIDO",
        )
    cliente = db.get(Contratante, id_contratante)
    if cliente is None:
        raise NoEncontrado("Cliente no encontrado.")
    cobranzas = saldos.cobranzas(db, id_contratante=id_contratante, moneda=moneda, corte=hasta)
    estado = EstadoDeCuenta(
        id_contratante=id_contratante,
        razon_social=cliente.nombre_empresa,
        numero_documento=cliente.nro_documento,
        moneda=moneda,
        desde=desde,
        hasta=hasta,
    )
    acumulado = CERO
    for movimiento in _movimientos(db, cobranzas, hasta):
        acumulado += movimiento.cargo - movimiento.abono
        if movimiento.fecha < desde:
            estado.saldo_inicial = acumulado
        else:
            movimiento.saldo = acumulado
            estado.movimientos.append(movimiento)
    for c in sorted(cobranzas, key=lambda c: (c.factura.fecha_emision, c.factura.id_comprobante)):
        sin_depositar = c.movimientos.detraccion.monto_depositado is None
        por_depositar = (
            c.saldo.detraccion_descontada
            if c.saldo.detraccion_a_cargo == "CLIENTE" and sin_depositar
            else CERO
        )
        if c.saldo.saldo != 0 or por_depositar != 0:
            estado.pendientes.append(
                FacturaPendiente(
                    numero=numero_comprobante(c.factura.serie, c.factura.correlativo),
                    fecha_emision=c.factura.fecha_emision,
                    saldo=c.saldo.saldo,
                    detraccion_por_depositar=por_depositar,
                )
            )
    return estado
