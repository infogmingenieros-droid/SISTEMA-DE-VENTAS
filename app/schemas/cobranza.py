"""Contratos de cobranzas: depósitos, aplicación de pagos y estado de cobranza de facturas."""

from datetime import date
from decimal import Decimal
from typing import Annotated, ClassVar, Literal, Self

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

from app.schemas.comun import CambiosParciales, Enlace, FechaHoraUTC, Texto150, Texto500

Canal = Literal["TRANSFERENCIA", "DEPOSITO_VENTANILLA", "EFECTIVO", "CHEQUE"]
EstadoDeposito = Literal["VIGENTE", "ANULADO"]
EstadoAplicacion = Literal["SIN_APLICAR", "PARCIAL", "APLICADO"]
EstadoCobranza = Literal["SIN_PAGO", "PARCIAL", "PAGADA", "SOBREPAGADA", "ANULADA"]

Monto = Annotated[Decimal, Field(gt=0, max_digits=18, decimal_places=2)]
TipoCambio = Annotated[Decimal, Field(gt=0, max_digits=12, decimal_places=6)]
NumeroOperacion = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)
]


# ----------------------------------------------------------------------------- entrada


class AplicacionEntrada(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_comprobante: int = Field(ge=1, description="Factura a la que se aplica el pago.")
    monto_aplicado: Monto = Field(description="En la moneda de la factura.")
    tipo_cambio: TipoCambio | None = Field(
        default=None,
        description="Soles por dólar; solo si el depósito y la factura tienen monedas distintas.",
    )


def _sin_facturas_repetidas(aplicaciones: list[AplicacionEntrada]) -> None:
    ids = [a.id_comprobante for a in aplicaciones]
    if len(ids) != len(set(ids)):
        raise ValueError("Cada factura se indica una sola vez.")


def _depositante_si_efectivo(canal: str | None, depositado_por: str | None) -> None:
    if canal == "EFECTIVO" and not depositado_por:
        raise ValueError("En un depósito en efectivo se indica quién lo realizó.")


class DepositoCrear(BaseModel):
    """Depósito recibido en una cuenta de GM; opcionalmente, ya aplicado a facturas."""

    model_config = ConfigDict(extra="forbid")

    id_cuenta_empresa: int = Field(ge=1, description="Cuenta de GM que recibió el abono.")
    fecha_abono: date
    monto: Monto = Field(description="Importe depositado, en la moneda de la cuenta.")
    numero_operacion: NumeroOperacion
    canal: Canal
    depositado_por: Texto150 | None = Field(
        default=None, description="Quién realizó el depósito (obligatorio en efectivo)."
    )
    hipervinculo_voucher: Enlace | None = None
    tipo_cambio: TipoCambio | None = Field(default=None, description="Informativo.")
    observacion: Texto500 | None = None
    aplicaciones: list[AplicacionEntrada] = Field(default_factory=list, max_length=50)

    @model_validator(mode="after")
    def _validar(self) -> Self:
        _depositante_si_efectivo(self.canal, self.depositado_por)
        _sin_facturas_repetidas(self.aplicaciones)
        return self


class DepositoActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset(
        {"id_cuenta_empresa", "fecha_abono", "monto", "numero_operacion", "canal"}
    )

    id_cuenta_empresa: int | None = Field(default=None, ge=1)
    fecha_abono: date | None = None
    monto: Monto | None = None
    numero_operacion: NumeroOperacion | None = None
    canal: Canal | None = None
    depositado_por: Texto150 | None = None
    hipervinculo_voucher: Enlace | None = None
    tipo_cambio: TipoCambio | None = None
    observacion: Texto500 | None = None


class Motivo(BaseModel):
    model_config = ConfigDict(extra="forbid")

    motivo: Texto500


class Aplicaciones(BaseModel):
    model_config = ConfigDict(extra="forbid")

    aplicaciones: list[AplicacionEntrada] = Field(min_length=1, max_length=50)

    @model_validator(mode="after")
    def _validar(self) -> Self:
        _sin_facturas_repetidas(self.aplicaciones)
        return self


# ----------------------------------------------------------------------------- salida


class AplicacionSalida(BaseModel):
    id_aplicacion: int
    id_deposito: int
    id_comprobante: int
    numero_comprobante: str
    cliente_razon_social: str
    moneda_factura: str
    monto_aplicado: Decimal = Field(description="En la moneda de la factura.")
    monto_consumido: Decimal = Field(description="En la moneda del depósito.")
    tipo_cambio: Decimal | None
    fecha_abono: date
    numero_operacion: str | None
    banco: str
    aplicado_por: str | None
    aplicado_en: FechaHoraUTC | None
    aviso: str | None = Field(
        default=None,
        description="Advertencia que no bloquea: el abono es anterior a la emisión de la "
        "factura (un adelanto o una fecha mal registrada).",
    )


class DepositoSalida(BaseModel):
    id_deposito: int
    id_cuenta_empresa: int | None
    id_banco: int
    banco: str
    numero_cuenta: str | None
    moneda: str
    fecha_abono: date
    monto: Decimal
    aplicado: Decimal = Field(description="Consumido por los pagos aplicados.")
    disponible: Decimal = Field(description="Por aplicar.")
    estado_aplicacion: EstadoAplicacion
    numero_operacion: str | None
    canal: Canal | None
    depositado_por: str | None
    hipervinculo_voucher: str | None
    tipo_cambio: Decimal | None
    observacion: str | None
    estado: EstadoDeposito
    motivo_anulacion: str | None
    conciliado: bool = Field(description="Figura en un estado de cuenta conciliado.")
    id_movimiento: int | None = Field(description="Abono del estado de cuenta conciliado.")
    registrado_por: str | None
    registrado_en: FechaHoraUTC | None


class DepositoDetalle(DepositoSalida):
    aplicaciones: list[AplicacionSalida]


class AjusteResumen(BaseModel):
    id_ajuste: int
    tipo: str
    naturaleza: str
    monto: Decimal
    fecha: date | None
    estado: str


class CobranzaSalida(BaseModel):
    """Estado de cobranza de una factura."""

    id_comprobante: int
    numero_comprobante: str
    fecha_emision: date
    id_contratante: int
    cliente_razon_social: str
    cliente_numero_documento: str
    moneda: str
    condicion_pago: str | None
    total: Decimal
    notas_credito: Decimal = Field(description="Importe afectado por notas de crédito.")
    estado_detraccion: str | None
    detraccion: Decimal = Field(description="En la moneda de la factura; 0 si no aplica.")
    detraccion_estimada: bool = Field(
        description="Detracción histórica sin cálculo: estimada con la tasa de la emisión."
    )
    detraccion_a_cargo: Literal["CLIENTE", "PROVEEDOR"] | None = Field(
        description="CLIENTE: la deposita el cliente y se descuenta. PROVEEDOR: el cliente "
        "paga el total y GM la deposita (autodetracción)."
    )
    importe_neto: Decimal = Field(description="Lo que el cliente debe pagar a las cuentas de GM.")
    pagado: Decimal
    ajustes_faltante: Decimal
    ajustes_excedente: Decimal
    saldo: Decimal = Field(description="Positivo: por cobrar. Negativo: pagado de más.")
    estado: EstadoCobranza
    tolerancia: Decimal = Field(description="Diferencia que aprueba Contabilidad.")
    diferencia_en_tolerancia: bool = Field(
        description="El saldo no es cero pero Contabilidad puede cerrarlo con un ajuste."
    )
    tope_pago: Decimal = Field(description="Máximo que admite un pago nuevo.")


class CobranzaDetalle(CobranzaSalida):
    pagos: list[AplicacionSalida]
    ajustes: list[AjusteResumen]
