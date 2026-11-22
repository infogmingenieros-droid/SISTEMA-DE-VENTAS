"""Cálculos de facturación: importes, IGV, detracción (SPOT), neto pendiente y cuotas.

Reglas puras, sin base de datos. Redondeo "mitad hacia arriba", el mismo que aplica
MySQL a los DECIMAL en las columnas generadas (`Importe`, `IGV`, `Total`).

- Importe de cada línea = cantidad x valor unitario, a 2 decimales.
- Valor de venta = suma de los importes de las líneas.
- IGV = valor de venta x tasa vigente en la fecha de emisión, a 2 decimales.
- Detracción: procede si la operación está sujeta (código de bien o servicio) y el total
  en soles supera el monto mínimo (S/ 700). Se calcula siempre en soles y se redondea a
  soles enteros (regla aprobada por Contabilidad).
- Neto pendiente de pago (facturas al crédito) = total menos la detracción expresada en
  la moneda del comprobante; las cuotas deben sumar exactamente ese neto.
"""

from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date
from decimal import ROUND_HALF_UP, Decimal
from enum import StrEnum
from itertools import pairwise

from app.core.errores import ReglaNegocio

CENTIMO = Decimal("0.01")
SOL = Decimal("1")


def redondear(valor: Decimal, unidad: Decimal = CENTIMO) -> Decimal:
    return valor.quantize(unidad, rounding=ROUND_HALF_UP)


@dataclass(frozen=True)
class Linea:
    cantidad: Decimal
    valor_unitario: Decimal

    @property
    def importe(self) -> Decimal:
        return redondear(self.cantidad * self.valor_unitario)


@dataclass(frozen=True)
class Totales:
    valor_venta: Decimal
    tasa_igv: Decimal
    igv: Decimal
    total: Decimal


def calcular_totales(lineas: Iterable[Linea], tasa_igv: Decimal) -> Totales:
    valor_venta = sum((linea.importe for linea in lineas), Decimal("0.00"))
    igv = redondear(valor_venta * tasa_igv / 100)
    return Totales(valor_venta=valor_venta, tasa_igv=tasa_igv, igv=igv, total=valor_venta + igv)


@dataclass(frozen=True)
class Detraccion:
    aplica: bool
    porcentaje: Decimal | None
    monto_soles: Decimal | None  # entero
    monto_en_moneda: Decimal  # lo que la detracción descuenta del total, en su moneda


def total_en_soles(total: Decimal, moneda: str, tipo_cambio: Decimal | None) -> Decimal:
    if moneda == "PEN":
        return total
    if tipo_cambio is None or tipo_cambio <= 0:
        raise ReglaNegocio(
            "Un comprobante en moneda extranjera requiere el tipo de cambio.",
            codigo="TIPO_CAMBIO_REQUERIDO",
        )
    return redondear(total * tipo_cambio)


def calcular_detraccion(
    *,
    total: Decimal,
    moneda: str,
    tipo_cambio: Decimal | None,
    sujeta: bool,
    porcentaje: Decimal | None,
    monto_minimo_soles: Decimal,
) -> Detraccion:
    """Detracción de una factura. `porcentaje` es la tasa vigente para su código."""
    total_soles = total_en_soles(total, moneda, tipo_cambio)
    if not sujeta or total_soles <= monto_minimo_soles:
        return Detraccion(
            aplica=False, porcentaje=None, monto_soles=None, monto_en_moneda=Decimal("0.00")
        )
    if porcentaje is None:
        raise ReglaNegocio(
            "No hay una tasa de detracción vigente para el código indicado en esa fecha.",
            codigo="TASA_NO_VIGENTE",
        )
    monto_soles = redondear(total_soles * porcentaje / 100, SOL)
    # total_en_soles ya exigió el tipo de cambio en moneda extranjera.
    en_moneda = (
        monto_soles
        if moneda == "PEN" or tipo_cambio is None
        else redondear(monto_soles / tipo_cambio)
    )
    return Detraccion(
        aplica=True, porcentaje=porcentaje, monto_soles=monto_soles, monto_en_moneda=en_moneda
    )


def neto_pendiente(total: Decimal, detraccion: Detraccion) -> Decimal:
    return total - detraccion.monto_en_moneda


@dataclass(frozen=True)
class Cuota:
    numero: int
    vencimiento: date
    monto: Decimal


def validar_cuotas(
    cuotas: list[Cuota], *, condicion_pago: str, fecha_emision: date, neto: Decimal
) -> None:
    """Contado: sin cuotas. Crédito: al menos una, posteriores a la emisión, que sumen el neto."""
    if condicion_pago == "CONTADO":
        if cuotas:
            raise ReglaNegocio(
                "Una factura al contado no tiene cuotas.", codigo="CUOTAS_EN_CONTADO"
            )
        return
    if not cuotas:
        raise ReglaNegocio(
            "Una factura al crédito requiere al menos una cuota con su vencimiento.",
            codigo="CUOTAS_REQUERIDAS",
        )
    numeros = [c.numero for c in cuotas]
    if sorted(numeros) != list(range(1, len(cuotas) + 1)):
        raise ReglaNegocio(
            "Las cuotas deben numerarse correlativamente desde 1.", codigo="CUOTAS_INVALIDAS"
        )
    ordenadas = sorted(cuotas, key=lambda c: c.numero)
    if any(c.vencimiento <= fecha_emision for c in ordenadas):
        raise ReglaNegocio(
            "Cada cuota debe vencer después de la fecha de emisión.", codigo="CUOTAS_INVALIDAS"
        )
    if any(b.vencimiento <= a.vencimiento for a, b in pairwise(ordenadas)):
        raise ReglaNegocio(
            "Los vencimientos deben ser crecientes según el número de cuota.",
            codigo="CUOTAS_INVALIDAS",
        )
    suma = sum((c.monto for c in cuotas), Decimal("0.00"))
    if suma != neto:
        raise ReglaNegocio(
            f"Las cuotas suman {suma} y deben sumar el neto pendiente de pago ({neto}).",
            codigo="CUOTAS_NO_CUADRAN",
        )


# ----------------------------------------------------------------------------- notas de crédito


class TipoNotaCredito(StrEnum):
    """Catálogo SUNAT 09 (tipos de nota de crédito electrónica) admitidos."""

    ANULACION_OPERACION = "01"
    ANULACION_ERROR_RUC = "02"
    CORRECCION_DESCRIPCION = "03"
    DESCUENTO_GLOBAL = "04"
    DESCUENTO_ITEM = "05"
    DEVOLUCION_TOTAL = "06"
    DEVOLUCION_ITEM = "07"
    BONIFICACION = "08"
    DISMINUCION_VALOR = "09"
    OTROS = "10"
    AJUSTE_CUOTAS = "13"  # ajustes de montos y/o fechas de pago (facturas al crédito)


# Efecto interno de cada tipo (columna notascredito.TipoAfectacion) y si reduce el saldo.
_EFECTO: dict[TipoNotaCredito, tuple[str, bool]] = {
    TipoNotaCredito.ANULACION_OPERACION: ("ANULACION", True),
    TipoNotaCredito.ANULACION_ERROR_RUC: ("ANULACION", True),
    TipoNotaCredito.CORRECCION_DESCRIPCION: ("CORRECCION", False),
    TipoNotaCredito.DESCUENTO_GLOBAL: ("DESCUENTO", True),
    TipoNotaCredito.DESCUENTO_ITEM: ("DESCUENTO", True),
    TipoNotaCredito.DEVOLUCION_TOTAL: ("ANULACION", True),
    TipoNotaCredito.DEVOLUCION_ITEM: ("MODIFICACION", True),
    TipoNotaCredito.BONIFICACION: ("DESCUENTO", True),
    TipoNotaCredito.DISMINUCION_VALOR: ("DESCUENTO", True),
    TipoNotaCredito.OTROS: ("OTRO", True),
    TipoNotaCredito.AJUSTE_CUOTAS: ("AJUSTE", False),
}

ANULAN_TOTALMENTE = frozenset(
    {
        TipoNotaCredito.ANULACION_OPERACION,
        TipoNotaCredito.ANULACION_ERROR_RUC,
        TipoNotaCredito.DEVOLUCION_TOTAL,
    }
)


def efecto_nota(tipo: TipoNotaCredito) -> tuple[str, bool]:
    """(TipoAfectacion interno, afecta el saldo) del tipo de nota."""
    return _EFECTO[tipo]
