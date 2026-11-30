"""Contratos de borradores de comprobantes y de su emisión."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.dominio.facturacion import TipoNotaCredito
from app.schemas.comun import FechaHoraUTC, Texto500, Texto2000

Moneda = Literal["PEN", "USD"]
UnidadMedida = Literal["ZZ", "NIU"]
CodigoDetraccion = Annotated[str, StringConstraints(pattern=r"^\d{3}$")]
Cantidad = Annotated[Decimal, Field(gt=0, max_digits=18, decimal_places=6)]
ValorUnitario = Annotated[Decimal, Field(ge=0, max_digits=18, decimal_places=6)]
Importe = Annotated[Decimal, Field(ge=0, max_digits=18, decimal_places=2)]
TipoCambio = Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=4)]
Texto1000 = Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=1000)]

_SIN_EXTRAS = ConfigDict(extra="forbid")


# ----------------------------------------------------------------------------- entrada


class ConceptoEntrada(BaseModel):
    model_config = _SIN_EXTRAS

    id_tipo_entregable: int | None = Field(
        default=None, ge=1, description="Obligatorio en facturas: servicio del catálogo."
    )
    descripcion: Texto2000
    cantidad: Cantidad = Decimal("1")
    unidad_medida: UnidadMedida = Field(
        default="ZZ", description="Catálogo SUNAT 03: ZZ servicio, NIU bien."
    )
    valor_unitario: ValorUnitario = Field(description="Sin IGV.")


class CuotaEntrada(BaseModel):
    model_config = _SIN_EXTRAS

    numero: int = Field(ge=1, le=99)
    vencimiento: date
    monto: Annotated[Decimal, Field(gt=0, max_digits=18, decimal_places=2)]


class FacturaModificada(BaseModel):
    model_config = _SIN_EXTRAS

    id_factura: int = Field(ge=1)
    monto_afectado: Importe | None = Field(
        default=None,
        description="Obligatorio con varias facturas; con una sola se usa el total de la nota.",
    )


class FacturaBorrador(BaseModel):
    model_config = _SIN_EXTRAS

    tipo: Literal["FACTURA"] = "FACTURA"
    id_contratante: int = Field(ge=1)
    id_direccion: int | None = Field(default=None, ge=1)
    id_proyecto: int = Field(ge=1)
    id_contrato: int | None = Field(default=None, ge=1)
    moneda: Moneda = "PEN"
    tipo_cambio: TipoCambio | None = Field(
        default=None, description="Obligatorio en dólares (tipo de cambio venta SBS del día)."
    )
    condicion_pago: Literal["CONTADO", "CREDITO"] = "CREDITO"
    codigo_detraccion: CodigoDetraccion | None = Field(
        default="022",
        description="Bien o servicio sujeto a detracción (022 otros servicios empresariales); "
        "null si la operación no está sujeta (p. ej. venta de un activo).",
    )
    observacion: (
        Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None
    ) = None
    conceptos: list[ConceptoEntrada] = Field(min_length=1, max_length=100)
    cuotas: list[CuotaEntrada] = Field(default_factory=list, max_length=99)


class NotaCreditoBorrador(BaseModel):
    model_config = _SIN_EXTRAS

    tipo: Literal["NOTA_CREDITO"] = "NOTA_CREDITO"
    codigo_tipo_nota: TipoNotaCredito = Field(description="Catálogo SUNAT 09.")
    motivo: Texto1000 = Field(description="Sustento de la nota (obligatorio para SUNAT).")
    facturas: list[FacturaModificada] = Field(min_length=1, max_length=50)
    sustento_multiple: Texto500 | None = Field(
        default=None, description="Obligatorio si la nota modifica más de una factura."
    )
    observacion: (
        Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None
    ) = None
    conceptos: list[ConceptoEntrada] = Field(
        default_factory=list,
        max_length=100,
        description="En anulaciones y devoluciones totales, si se omiten se copian de la factura.",
    )
    cuotas: list[CuotaEntrada] = Field(
        default_factory=list,
        max_length=99,
        description="Solo en el tipo 13: nuevo cronograma de las cuotas pendientes.",
    )


ContenidoBorrador = Annotated[FacturaBorrador | NotaCreditoBorrador, Field(discriminator="tipo")]


class Emision(BaseModel):
    model_config = _SIN_EXTRAS

    fecha_emision: date | None = Field(
        default=None, description="Por defecto, la fecha de hoy en Perú. No puede ser futura."
    )
    serie: Annotated[str, StringConstraints(pattern=r"^[A-Z][A-Z0-9]{3}$")] | None = Field(
        default=None, description="Obligatoria solo si hay más de una serie activa para el tipo."
    )
    correlativo: int | None = Field(
        default=None,
        ge=1,
        description="Por defecto, el siguiente. Un número menor solo para registrar uno faltante.",
    )


class Descarte(BaseModel):
    model_config = _SIN_EXTRAS

    motivo: Texto500


# ----------------------------------------------------------------------------- salida


class ConceptoSalida(BaseModel):
    orden: int
    id_tipo_entregable: int | None
    descripcion: str
    cantidad: Decimal
    unidad_medida: str
    valor_unitario: Decimal
    importe: Decimal


class CuotaSalida(BaseModel):
    numero: int
    vencimiento: date
    monto: Decimal


class FacturaModificadaSalida(BaseModel):
    id_factura: int
    numero_comprobante: str
    total_factura: Decimal
    monto_afectado: Decimal | None


class DetraccionCalculada(BaseModel):
    aplica: bool
    codigo_bien_servicio: str | None
    porcentaje: Decimal | None
    monto_soles: Decimal | None


class Calculo(BaseModel):
    fecha_referencia: date = Field(description="Fecha con cuyas tasas se calculó (hoy).")
    valor_venta: Decimal
    tasa_igv: Decimal
    igv: Decimal
    total: Decimal
    detraccion: DetraccionCalculada | None
    neto_pendiente: Decimal | None = Field(
        description="Facturas: total menos detracción; es lo que deben sumar las cuotas."
    )


class CorreccionDelBorrador(BaseModel):
    """El borrador corrige un comprobante registrado: al emitirse lo reemplaza."""

    id_comprobante: int | None = Field(
        description="Registro que se reemplazará (null cuando la corrección ya se emitió)."
    )
    numero_comprobante: str | None = Field(description="Número que conserva la corrección.")
    fecha_emision: date | None = Field(
        description="Fecha del registro original: la de la corrección, salvo que se cambie."
    )
    motivo: str


class CorreccionEntrada(BaseModel):
    model_config = _SIN_EXTRAS

    id_comprobante: int = Field(ge=1)
    motivo: Texto500


class ClienteDelBorrador(BaseModel):
    id_contratante: int
    nombre_empresa: str
    nro_documento: str


class BorradorSalida(BaseModel):
    id_borrador: int
    tipo: Literal["FACTURA", "NOTA_CREDITO"]
    estado: Literal["BORRADOR", "EMITIDO", "DESCARTADO"]
    cliente: ClienteDelBorrador
    id_direccion: int | None
    id_proyecto: int | None
    id_contrato: int | None
    moneda: str
    tipo_cambio: Decimal | None
    condicion_pago: str | None
    codigo_detraccion: str | None
    observacion: str | None
    codigo_tipo_nota: str | None
    motivo: str | None
    sustento_multiple: str | None
    conceptos: list[ConceptoSalida]
    cuotas: list[CuotaSalida]
    facturas: list[FacturaModificadaSalida]
    calculo: Calculo | None = Field(
        description="Vista previa con las tasas de hoy; null si falta una tasa vigente."
    )
    id_comprobante: int | None
    creado_por: int
    creado_en: FechaHoraUTC
    actualizado_en: FechaHoraUTC | None
    cerrado_en: FechaHoraUTC | None
    motivo_descarte: str | None
    correccion: CorreccionDelBorrador | None = Field(
        default=None, description="Solo si el borrador corrige un comprobante registrado."
    )


class BorradorResumen(BaseModel):
    id_borrador: int
    tipo: Literal["FACTURA", "NOTA_CREDITO"]
    estado: Literal["BORRADOR", "EMITIDO", "DESCARTADO"]
    cliente: ClienteDelBorrador
    moneda: str
    total_estimado: Decimal
    id_comprobante: int | None
    creado_en: FechaHoraUTC
    correccion_de: str | None = Field(
        default=None, description="Número del comprobante que corrige, si es una corrección."
    )
