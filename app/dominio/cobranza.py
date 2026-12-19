"""Cobranzas: saldo de una factura, tope de un pago, ajustes de saldo y tolerancias.

Reglas puras, sin base de datos. Los importes están en la moneda de la factura.

Saldo (neto pendiente confirmado por Contabilidad, R.S. 193-2020/SUNAT):

    importe neto = total - notas de crédito - detracción a cargo del cliente
    saldo        = importe neto - pagos - ajustes FALTANTE + ajustes EXCEDENTE

La detracción se descuenta cuando la deposita el cliente en la cuenta de detracciones de GM:

- Depositada por el CLIENTE: se descuenta lo depositado según la constancia.
- Depositada por GM (PROVEEDOR, autodetracción): no se descuenta; el cliente paga el total
  a las cuentas de GM.
- Aún sin depositar: lo pagado se interpreta como el neto o como el total, según a cuál se
  acerque más. Si se acerca al neto, la detracción se descuenta, porque la debe depositar el
  cliente. Si se acerca al total, el cliente pagó la detracción a las cuentas de GM y la
  debe depositar GM (autodetracción, R.S. 183-2004/SUNAT, art. 16). Así, un pago total
  menos una comisión bancaria queda como un faltante pequeño, no como un sobrepago.

Estados: ANULADA (nota de crédito de anulación total), PAGADA (saldo cero), SOBREPAGADA
(saldo negativo), SIN_PAGO (sin pagos ni ajustes) o PARCIAL.

Un pago nuevo admite como máximo el saldo más la tolerancia de Contabilidad; esa diferencia
se cierra con un ajuste EXCEDENTE. Si la detracción aún no se depositó, el cliente también
puede pagar el total (autodetracción).

Los ajustes llevan el saldo hacia cero sin cambiarle el signo: FALTANTE si el saldo es
positivo y EXCEDENTE si es negativo. Contabilidad los aprueba mientras la suma de los
ajustes aprobados de la factura no supere su tolerancia (S/ 5.00 o US$ 2.00), de modo que un
ajuste mayor no se puede fraccionar. Por encima de la tolerancia aprueba Gerencia.

Un pago con fecha anterior a la emisión de su factura no se rechaza (hay adelantos reales que
el cliente paga antes de que se emita el comprobante), pero se advierte: también puede ser
una fecha mal registrada.
"""

import re
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from enum import StrEnum
from typing import Literal

from app.core.errores import ReglaNegocio
from app.dominio.facturacion import redondear

CERO = Decimal("0.00")

ACargo = Literal["CLIENTE", "PROVEEDOR"]


class EstadoCobranza(StrEnum):
    SIN_PAGO = "SIN_PAGO"
    PARCIAL = "PARCIAL"
    PAGADA = "PAGADA"
    SOBREPAGADA = "SOBREPAGADA"
    ANULADA = "ANULADA"


class Naturaleza(StrEnum):
    FALTANTE = "FALTANTE"  # el cliente pagó de menos: el ajuste reduce el saldo
    EXCEDENTE = "EXCEDENTE"  # el cliente pagó de más: el ajuste reconoce la diferencia


class NivelAprobacion(StrEnum):
    CONTABILIDAD = "CONTABILIDAD"  # dentro de la tolerancia (ajustes:aprobar_menor)
    GERENCIA = "GERENCIA"  # por encima de la tolerancia (ajustes:aprobar_mayor)


@dataclass(frozen=True)
class DetraccionFactura:
    monto: Decimal  # calculada, en la moneda de la factura (cero si no aplica)
    depositado_por: str | None  # CLIENTE, PROVEEDOR o None (sin depositar o sin el dato)
    monto_depositado: Decimal | None  # según la constancia, en la moneda de la factura


SIN_DETRACCION = DetraccionFactura(monto=CERO, depositado_por=None, monto_depositado=None)


@dataclass(frozen=True)
class MovimientosFactura:
    total: Decimal
    creditos: Decimal  # notas de crédito aplicadas
    detraccion: DetraccionFactura
    pagado: Decimal
    ajustes_faltante: Decimal
    ajustes_excedente: Decimal
    anulada: bool

    @property
    def cubierto(self) -> Decimal:
        """Lo que el cliente ya canceló a las cuentas de GM, ajustes incluidos."""
        return self.pagado + self.ajustes_faltante - self.ajustes_excedente


@dataclass(frozen=True)
class SaldoFactura:
    detraccion_a_cargo: ACargo | None
    detraccion_descontada: Decimal
    importe_neto: Decimal
    saldo: Decimal
    estado: EstadoCobranza
    tope_pago: Decimal  # máximo que admite un pago nuevo (cero si no admite)


def _detraccion_a_cargo(m: MovimientosFactura) -> tuple[ACargo | None, Decimal]:
    """Quién asume la detracción y cuánto se descuenta del importe a cobrar."""
    detraccion = m.detraccion
    depositada = (
        detraccion.monto_depositado if detraccion.monto_depositado is not None else detraccion.monto
    )
    if detraccion.depositado_por == "PROVEEDOR":
        return "PROVEEDOR", CERO
    if detraccion.depositado_por == "CLIENTE":
        return "CLIENTE", depositada
    if depositada <= 0:
        return None, CERO
    # Sin depositar: lo pagado está más cerca del total (incluye la detracción) que del neto.
    if 2 * m.cubierto > 2 * (m.total - m.creditos) - depositada:
        return "PROVEEDOR", CERO
    return "CLIENTE", depositada


def calcular_saldo(m: MovimientosFactura, *, tolerancia: Decimal) -> SaldoFactura:
    if m.anulada:
        saldo = -m.cubierto
        return SaldoFactura(
            detraccion_a_cargo=None,
            detraccion_descontada=CERO,
            importe_neto=CERO,
            saldo=saldo,
            estado=EstadoCobranza.ANULADA,
            tope_pago=CERO,
        )
    a_cargo, descontada = _detraccion_a_cargo(m)
    importe_neto = m.total - m.creditos - descontada
    saldo = importe_neto - m.cubierto
    if saldo == 0:
        estado = EstadoCobranza.PAGADA
    elif saldo < 0:
        estado = EstadoCobranza.SOBREPAGADA
    elif m.pagado == 0 and m.ajustes_faltante == 0 and m.ajustes_excedente == 0:
        estado = EstadoCobranza.SIN_PAGO
    else:
        estado = EstadoCobranza.PARCIAL
    # Sin depositar la detracción, el cliente puede pagar el total (autodetracción).
    hasta = m.total - m.creditos if m.detraccion.depositado_por is None else importe_neto
    tope = max(CERO, hasta - m.cubierto + tolerancia)
    return SaldoFactura(
        detraccion_a_cargo=a_cargo,
        detraccion_descontada=descontada,
        importe_neto=importe_neto,
        saldo=saldo,
        estado=estado,
        tope_pago=tope,
    )


# ----------------------------------------------------------------------------- ajustes


@dataclass(frozen=True)
class Ajuste:
    naturaleza: Naturaleza
    monto: Decimal


def ajuste_para(saldo: Decimal, monto: Decimal | None = None) -> Ajuste:
    """Ajuste que lleva el saldo hacia cero (todo el saldo si no se indica el monto)."""
    if saldo == 0:
        raise ReglaNegocio("La factura no tiene diferencia que ajustar.", codigo="SIN_DIFERENCIA")
    naturaleza = Naturaleza.FALTANTE if saldo > 0 else Naturaleza.EXCEDENTE
    pendiente = abs(saldo)
    importe = pendiente if monto is None else monto
    if importe <= 0:
        raise ReglaNegocio("El importe del ajuste debe ser positivo.", codigo="AJUSTE_INVALIDO")
    if importe > pendiente:
        raise ReglaNegocio(
            f"El ajuste ({importe}) supera la diferencia de la factura ({pendiente}).",
            codigo="AJUSTE_EXCEDE_SALDO",
        )
    return Ajuste(naturaleza=naturaleza, monto=importe)


def validar_vigencia_ajuste(saldo: Decimal, ajuste: Ajuste) -> None:
    """Al aprobar: el ajuste solicitado debe seguir cabiendo en el saldo actual."""
    esperada = Naturaleza.FALTANTE if saldo > 0 else Naturaleza.EXCEDENTE
    if saldo == 0 or ajuste.naturaleza != esperada or ajuste.monto > abs(saldo):
        raise ReglaNegocio(
            "El saldo de la factura cambió desde la solicitud: rechace el ajuste y solicite "
            "uno nuevo.",
            codigo="AJUSTE_DESACTUALIZADO",
        )


def nivel_de_aprobacion(
    *, aprobados: Decimal, monto: Decimal, tolerancia: Decimal
) -> NivelAprobacion:
    """Contabilidad aprueba mientras la suma de ajustes aprobados no supere la tolerancia."""
    if aprobados + monto <= tolerancia:
        return NivelAprobacion.CONTABILIDAD
    return NivelAprobacion.GERENCIA


# ----------------------------------------------------------------------------- monedas


def monto_consumido(
    monto_aplicado: Decimal,
    *,
    moneda_factura: str,
    moneda_deposito: str,
    tipo_cambio: Decimal | None,
) -> Decimal:
    """Lo que un pago consume del depósito (en la moneda del depósito).

    `tipo_cambio` = soles por dólar; solo para monedas distintas.
    """
    if moneda_factura == moneda_deposito:
        if tipo_cambio is not None:
            raise ReglaNegocio(
                "El tipo de cambio solo se indica si el depósito y la factura tienen monedas "
                "distintas.",
                codigo="TIPO_CAMBIO_INNECESARIO",
            )
        return monto_aplicado
    if tipo_cambio is None or tipo_cambio <= 0:
        raise ReglaNegocio(
            "El depósito y la factura tienen monedas distintas: indique el tipo de cambio.",
            codigo="TIPO_CAMBIO_REQUERIDO",
        )
    if moneda_deposito == "PEN":  # factura en dólares pagada con soles
        return redondear(monto_aplicado * tipo_cambio)
    return redondear(monto_aplicado / tipo_cambio)  # factura en soles pagada con dólares


# ----------------------------------------------------------------------------- conciliación


def normalizar_operacion(numero: str | None) -> str | None:
    """Número de operación comparable: sin espacios ni signos y sin ceros a la izquierda."""
    if numero is None:
        return None
    limpio = re.sub(r"[^0-9A-Z]", "", numero.upper()).lstrip("0")
    return limpio or None


# ----------------------------------------------------------------------------- avisos


def aviso_pago_anterior(fecha_pago: date | None, fecha_emision: date) -> str | None:
    """Advertencia, que no bloquea, si el pago es anterior a la emisión de la factura."""
    if fecha_pago is None or fecha_pago >= fecha_emision:
        return None
    return (
        f"Pago anterior a la emisión: el abono del {fecha_pago:%d/%m/%Y} es previo a la factura "
        f"del {fecha_emision:%d/%m/%Y}. Si no es un adelanto, corrija la fecha del depósito."
    )
