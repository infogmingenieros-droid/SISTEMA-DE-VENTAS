"""Cuentas por cobrar: vencimientos pendientes y antigüedad de la deuda.

Reglas puras, sin base de datos.

- Una factura al crédito vence según su cronograma vigente: las cuotas de la última nota de
  crédito tipo 13 que la reprogramó o, si no hay, las suyas. Una factura al contado, o sin
  condición de pago (histórico, H-18), vence el día de su emisión.
- Los pagos cubren primero las cuotas más antiguas, así que lo pendiente corresponde a las
  últimas. Si el saldo supera el cronograma (por ejemplo, cuando el cliente debe pagar el
  total porque GM asume la detracción), el exceso vence con la última cuota.
- Antigüedad: días transcurridos desde cada vencimiento hasta la fecha de corte, en los
  tramos habituales de una cartera (por vencer, 1-30, 31-60, 61-90, 91-180, 181-360 y más
  de 360 días).
"""

from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

CERO = Decimal("0.00")


@dataclass(frozen=True)
class Tramo:
    codigo: str
    nombre: str
    desde: int | None  # días de atraso, inclusive (None: sin atraso)
    hasta: int | None  # inclusive (None: sin límite)


TRAMOS: tuple[Tramo, ...] = (
    Tramo("POR_VENCER", "Por vencer", None, 0),
    Tramo("DE_1_A_30", "1 a 30 días", 1, 30),
    Tramo("DE_31_A_60", "31 a 60 días", 31, 60),
    Tramo("DE_61_A_90", "61 a 90 días", 61, 90),
    Tramo("DE_91_A_180", "91 a 180 días", 91, 180),
    Tramo("DE_181_A_360", "181 a 360 días", 181, 360),
    Tramo("MAS_DE_360", "Más de 360 días", 361, None),
)


def tramo_de(dias_de_atraso: int) -> Tramo:
    for tramo in TRAMOS:
        if (tramo.desde is None or dias_de_atraso >= tramo.desde) and (
            tramo.hasta is None or dias_de_atraso <= tramo.hasta
        ):
            return tramo
    raise AssertionError("Los tramos cubren todos los días")  # pragma: no cover


@dataclass(frozen=True)
class Obligacion:
    vencimiento: date
    monto: Decimal


def pendientes(
    saldo: Decimal, cronograma: Sequence[Obligacion], fecha_emision: date
) -> list[Obligacion]:
    """Lo que falta pagar de cada vencimiento, del más antiguo al más reciente."""
    if saldo <= 0:
        return []
    if not cronograma:
        return [Obligacion(vencimiento=fecha_emision, monto=saldo)]
    restante = saldo
    resultado: list[Obligacion] = []
    for cuota in sorted(cronograma, key=lambda c: c.vencimiento, reverse=True):
        if restante <= 0:
            break
        parte = min(cuota.monto, restante)
        resultado.append(Obligacion(vencimiento=cuota.vencimiento, monto=parte))
        restante -= parte
    if restante > 0:  # el saldo supera el cronograma: el exceso vence con la última cuota
        ultima = resultado[0]
        resultado[0] = Obligacion(vencimiento=ultima.vencimiento, monto=ultima.monto + restante)
    return sorted(resultado, key=lambda o: o.vencimiento)


@dataclass(frozen=True)
class Antiguedad:
    por_tramo: dict[str, Decimal]
    vencido: Decimal
    dias_de_atraso: int  # del vencimiento pendiente más antiguo (0 si nada venció)
    proximo_vencimiento: date | None  # el pendiente más antiguo


def antiguedad(obligaciones: Sequence[Obligacion], corte: date) -> Antiguedad:
    por_tramo = {tramo.codigo: CERO for tramo in TRAMOS}
    for obligacion in obligaciones:
        por_tramo[tramo_de((corte - obligacion.vencimiento).days).codigo] += obligacion.monto
    mas_antigua = min((o.vencimiento for o in obligaciones), default=None)
    return Antiguedad(
        por_tramo=por_tramo,
        vencido=sum((m for c, m in por_tramo.items() if c != "POR_VENCER"), CERO),
        dias_de_atraso=max(0, (corte - mas_antigua).days) if mas_antigua else 0,
        proximo_vencimiento=mas_antigua,
    )


def sumar(antiguedades: Sequence[dict[str, Decimal]]) -> dict[str, Decimal]:
    total = {tramo.codigo: CERO for tramo in TRAMOS}
    for por_tramo in antiguedades:
        for codigo, monto in por_tramo.items():
            total[codigo] += monto
    return total
