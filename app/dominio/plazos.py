"""Días hábiles y vencimiento del depósito de la detracción (R.S. 183-2004/SUNAT, art. 16).

Servicios sujetos al SPOT:

- El obligado es el CLIENTE (usuario del servicio): debe depositar hasta la fecha del
  pago (parcial o total) al proveedor o hasta el quinto día hábil del mes siguiente a la
  anotación del comprobante en su Registro de Compras, lo que ocurra primero. GM no conoce
  la fecha de anotación: se asume el mes de emisión (lo usual), por lo que el vencimiento
  es estimado.
- Si el cliente pagó el íntegro de la operación sin depositar, el obligado pasa a ser el
  PROVEEDOR (GM, autodetracción): debe depositar dentro del quinto día hábil siguiente de
  recibido el total.

Día hábil: de lunes a viernes, excepto los feriados y días no laborables registrados.

Si el primer pago es anterior a la emisión (un adelanto o una fecha mal registrada), el plazo
se calcula igual y lleva un aviso, sin bloquear nada.
"""

from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal
from typing import Literal

from app.dominio.cobranza import aviso_pago_anterior

DIAS_PLAZO = 5


def es_habil(dia: date, feriados: frozenset[date]) -> bool:
    return dia.weekday() < 5 and dia not in feriados


def dias_habiles_despues(desde: date, cantidad: int, feriados: frozenset[date]) -> date:
    """El n-ésimo día hábil siguiente a `desde` (sin contar `desde`)."""
    dia, contados = desde, 0
    while contados < cantidad:
        dia += timedelta(days=1)
        if es_habil(dia, feriados):
            contados += 1
    return dia


def dia_habil_del_mes_siguiente(fecha: date, posicion: int, feriados: frozenset[date]) -> date:
    """El n-ésimo día hábil del mes siguiente al de `fecha`."""
    primero = (fecha.replace(day=1) + timedelta(days=32)).replace(day=1)
    return dias_habiles_despues(primero - timedelta(days=1), posicion, feriados)


@dataclass(frozen=True)
class Vencimiento:
    obligado: Literal["CLIENTE", "PROVEEDOR"]
    fecha: date
    fundamento: str
    aviso: str | None = None  # pago anterior a la emisión: no cambia el plazo


def vencimiento_detraccion(
    *,
    fecha_emision: date,
    primer_pago: date | None,
    pago_total: date | None,
    feriados: Iterable[date],
) -> Vencimiento:
    """Quién debe depositar la detracción y hasta cuándo.

    `pago_total` es la fecha en que el cliente completó el pago del íntegro (sin descontar
    la detracción), si ocurrió.
    """
    inhabiles = frozenset(feriados)
    aviso = aviso_pago_anterior(primer_pago or pago_total, fecha_emision)
    if pago_total is not None:
        return Vencimiento(
            obligado="PROVEEDOR",
            fecha=dias_habiles_despues(pago_total, DIAS_PLAZO, inhabiles),
            fundamento="El cliente pagó el íntegro: GM debe depositar (autodetracción) dentro "
            "del quinto día hábil siguiente.",
            aviso=aviso,
        )
    limite = dia_habil_del_mes_siguiente(fecha_emision, DIAS_PLAZO, inhabiles)
    if primer_pago is not None and primer_pago < limite:
        return Vencimiento(
            obligado="CLIENTE",
            fecha=primer_pago,
            fundamento="El cliente debía depositar hasta la fecha de su primer pago.",
            aviso=aviso,
        )
    return Vencimiento(
        obligado="CLIENTE",
        fecha=limite,
        fundamento="Quinto día hábil del mes siguiente a la emisión (anotación estimada).",
        aviso=aviso,
    )


def fecha_de_pago_total(
    pagos: Iterable[tuple[date | None, Decimal]], *, total: Decimal, tolerancia: Decimal
) -> date | None:
    """Fecha en que los pagos acumulados alcanzaron el total (menos la tolerancia)."""
    acumulado = Decimal("0")
    con_fecha = sorted((p for p in pagos if p[0] is not None), key=lambda p: p[0] or date.min)
    for fecha, monto in con_fecha:
        acumulado += monto
        if acumulado >= total - tolerancia:
            return fecha
    return None
