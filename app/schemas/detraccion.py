"""Contratos de detracciones (SPOT): constancias, vencimientos y conciliación."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.schemas.comun import Enlace, FechaHoraUTC, Texto500

EstadoDetraccion = Literal["PENDIENTE", "REGISTRADA", "NO_UBICADA", "NO_APLICA"]
Depositante = Literal["CLIENTE", "PROVEEDOR"]
EstadoMovimiento = Literal["PENDIENTE", "CONCILIADO", "OBSERVADO"]
NumeroConstancia = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=4, max_length=100)
]
MontoSoles = Annotated[Decimal, Field(gt=0, max_digits=18, decimal_places=2)]

_SIN_EXTRAS = ConfigDict(extra="forbid")


# ----------------------------------------------------------------------------- salida


class Plazo(BaseModel):
    obligado: Depositante = Field(
        description="CLIENTE (usuario del servicio) o PROVEEDOR (GM, autodetracción)."
    )
    vencimiento: date
    dias_atraso: int = Field(description="0 si aún está en plazo.")
    vencida: bool
    fundamento: str
    aviso: str | None = Field(
        default=None,
        description="Advertencia que no bloquea: el primer pago es anterior a la emisión "
        "(un adelanto o una fecha mal registrada).",
    )


class DetraccionSalida(BaseModel):
    id_detraccion: int
    id_comprobante: int
    numero_comprobante: str
    fecha_emision: date
    cliente_razon_social: str
    cliente_numero_documento: str
    moneda: str
    total_factura: Decimal
    pagado: Decimal = Field(description="Pagos aplicados a la factura, en su moneda.")
    estado: EstadoDetraccion
    codigo_bien_servicio: str | None
    porcentaje: Decimal | None
    monto_detraccion: Decimal | None = Field(description="Calculado, en soles enteros.")
    monto_depositado: Decimal | None
    numero_constancia: str | None
    fecha_deposito: date | None
    depositado_por: Depositante | None
    hipervinculo: str | None
    observacion: str | None
    conciliada: bool = Field(description="La constancia figura en el extracto conciliado.")
    plazo: Plazo | None = Field(description="Solo si el depósito está pendiente.")


class ResumenEstado(BaseModel):
    estado: EstadoDetraccion
    cantidad: int
    monto: Decimal


class ResumenDetracciones(BaseModel):
    por_estado: list[ResumenEstado]
    vencidas: int
    monto_vencido: Decimal
    autodetracciones_requeridas: int = Field(
        description="Pendientes en que el cliente pagó el total: GM debe depositar."
    )
    movimientos_por_estado: dict[str, int]
    registradas_sin_extracto: int = Field(
        description="Constancias registradas que aún no figuran en un extracto conciliado."
    )


class MovimientoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_movimiento: int
    numero_constancia: str
    fecha_deposito: date
    monto: Decimal
    ruc_depositante: str | None
    codigo_bien_servicio: str | None
    periodo_tributario: str | None
    serie_comprobante: str | None
    numero_comprobante: int | None
    id_detraccion: int | None
    estado: EstadoMovimiento
    observacion: str | None
    importado_en: FechaHoraUTC
    conciliado_en: FechaHoraUTC | None


class ResultadoMovimiento(BaseModel):
    numero_constancia: str
    resultado: Literal["DUPLICADO", "PENDIENTE", "CONCILIADO", "OBSERVADO"]
    id_movimiento: int | None
    id_comprobante: int | None
    observacion: str | None


class ResultadoImportacion(BaseModel):
    importados: int
    duplicados: int
    conciliados: int
    observados: int
    pendientes: int
    detalle: list[ResultadoMovimiento]


# ----------------------------------------------------------------------------- entrada


class Constancia(BaseModel):
    model_config = _SIN_EXTRAS

    numero_constancia: NumeroConstancia
    fecha_deposito: date
    monto_depositado: MontoSoles = Field(description="En soles, según la constancia.")
    depositado_por: Depositante
    hipervinculo: Enlace | None = None
    observacion: Texto500 | None = Field(
        default=None, description="Obligatoria si el monto difiere del calculado."
    )


class NoUbicada(BaseModel):
    model_config = _SIN_EXTRAS

    observacion: Texto500


class MovimientoEntrada(BaseModel):
    model_config = _SIN_EXTRAS

    numero_constancia: NumeroConstancia
    fecha_deposito: date
    monto: MontoSoles
    ruc_depositante: Annotated[str, StringConstraints(pattern=r"^\d{11}$")] | None = None
    codigo_bien_servicio: Annotated[str, StringConstraints(pattern=r"^\d{3}$")] | None = None
    periodo_tributario: (
        Annotated[str, StringConstraints(pattern=r"^20\d{2}(0[1-9]|1[0-2])$")] | None
    ) = None
    serie_comprobante: Annotated[str, StringConstraints(pattern=r"^[A-Z0-9]{4}$")] | None = None
    numero_comprobante: int | None = Field(default=None, ge=1)


class ImportacionMovimientos(BaseModel):
    model_config = _SIN_EXTRAS

    id_cuenta_empresa: int | None = Field(
        default=None, ge=1, description="Cuenta de detracciones de GM (Banco de la Nación)."
    )
    movimientos: list[MovimientoEntrada] = Field(min_length=1, max_length=1000)


class Conciliacion(BaseModel):
    model_config = _SIN_EXTRAS

    id_comprobante: int = Field(ge=1, description="Factura cuya detracción se concilia.")
    depositado_por: Depositante | None = Field(
        default=None, description="Si se omite, se deduce del RUC depositante."
    )


class Desconciliacion(BaseModel):
    model_config = _SIN_EXTRAS

    motivo: Texto500
