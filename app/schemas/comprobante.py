"""Contratos de consulta de comprobantes (facturas 01 y notas de crédito 07)."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, computed_field

from app.schemas.comun import CambiosParciales, Enlace, FechaHoraUTC, Texto500

EstadoCobranza = Literal["SIN_PAGO", "PARCIAL", "PAGADA", "SOBREPAGADA", "ANULADA"]


def numero_comprobante(serie: str, correlativo: int) -> str:
    """Número del comprobante con el correlativo a 8 dígitos (p. ej. E001-00000324)."""
    return f"{serie}-{correlativo:08d}"


class _ConNumero(BaseModel):
    serie: str
    correlativo: int

    @computed_field  # type: ignore[prop-decorator]  # limitación conocida de mypy con Pydantic
    @property
    def numero_comprobante(self) -> str:
        return numero_comprobante(self.serie, self.correlativo)


class ComprobanteResumen(_ConNumero):
    id_comprobante: int
    codigo_sunat: Literal["01", "07"]
    tipo_comprobante: Literal["FACTURA", "NC"]
    fecha_emision: date
    cliente_razon_social: str
    cliente_numero_documento: str
    valor_venta: Decimal
    tasa_igv: Decimal
    igv: Decimal | None
    total: Decimal | None
    moneda: str
    id_proyecto: int | None = None
    id_contrato: int | None = Field(
        default=None, description="Solo facturas: contrato o adenda al que se vincula."
    )
    descripcion: str | None = Field(
        default=None, description="Primera línea del comprobante; «(+N)» si tiene más."
    )
    estado_cobranza: EstadoCobranza | None = Field(
        default=None, description="Solo facturas: estado según su saldo único (Cobranzas)."
    )


class TipoComprobanteResumen(BaseModel):
    id_tipo_comprobante: int
    codigo_sunat: str
    descripcion: str


class ClienteEnComprobante(BaseModel):
    id_contratante: int
    nombre_empresa: str
    tipo_documento: str = Field(description="Catálogo SUNAT 06 (6 = RUC, 1 = DNI, ...).")
    nro_documento: str
    fuente: Literal["EMISION", "MAESTRO"] = Field(
        description="EMISION: datos copiados al emitir. MAESTRO: comprobante histórico, se "
        "muestran los datos actuales del cliente."
    )


class DireccionEnComprobante(BaseModel):
    id_direccion: int | None
    direccion: str


class ProyectoEnComprobante(BaseModel):
    id_proyecto: int
    nombre: str
    id_linea_servicio: int | None


class ConceptoEnComprobante(BaseModel):
    id_comprobante_concepto: int
    orden_detalle: int
    clasificacion_servicio: str | None = Field(description="Texto libre histórico (obsoleto).")
    id_tipo_entregable: int | None
    descripcion: str
    cantidad: Decimal | None
    unidad_medida: str | None
    valor_unitario: Decimal | None
    importe: Decimal | None


class CuotaEnComprobante(BaseModel):
    numero: int
    vencimiento: date
    monto: Decimal


class DetraccionEnComprobante(BaseModel):
    estado: str
    codigo_bien_servicio: str | None
    porcentaje: Decimal | None
    monto: Decimal | None = Field(description="En soles, redondeado a soles enteros.")
    numero_constancia: str | None
    fecha: date | None


class CronogramaVigente(BaseModel):
    origen_id_comprobante: int = Field(
        description="La factura o la última nota tipo 13 que reprogramó sus cuotas."
    )
    origen_numero: str
    cuotas: list[CuotaEnComprobante]


class Enlaces(BaseModel):
    pdf: str | None
    xml: str | None
    cdr: str | None


class ComprobanteVinculado(_ConNumero):
    """Factura que modifica una NC, o NC que modifica una factura."""

    id_comprobante: int
    fecha_emision: date
    monto_afectado: Decimal


class NotaCreditoEnComprobante(BaseModel):
    codigo_tipo_nota: str | None = Field(description="Catálogo SUNAT 09 (null en histórico).")
    tipo_afectacion: str
    afecta_saldo: bool
    motivo: str | None
    sustento_multiple: str | None
    facturas: list[ComprobanteVinculado]


class ComprobanteDetalle(ComprobanteResumen):
    tipo_operacion: str | None = Field(description="Catálogo SUNAT 51 (1001 sujeta a detracción).")
    tipo_cambio: Decimal | None
    condicion_pago: str | None
    observacion: str | None
    emitido_en: FechaHoraUTC | None
    cliente: ClienteEnComprobante
    direccion: DireccionEnComprobante | None
    proyecto: ProyectoEnComprobante | None
    id_contrato: int | None
    conceptos: list[ConceptoEnComprobante]
    cuotas: list[CuotaEnComprobante] = Field(
        description="Cuotas del comprobante (en una nota tipo 13, el nuevo cronograma)."
    )
    cronograma_vigente: CronogramaVigente | None = Field(
        default=None, description="Facturas al crédito: cronograma de pago vigente."
    )
    detraccion: DetraccionEnComprobante | None
    enlaces: Enlaces
    nota_credito: NotaCreditoEnComprobante | None = None
    notas_credito: list[ComprobanteVinculado] = Field(
        default_factory=list, description="En una factura: las notas de crédito que la modifican."
    )
    bloqueos: list[str] = Field(
        default_factory=list,
        description="Lo que impide corregir o eliminar el registro (pagos, notas, ajustes, "
        "detracción registrada, borradores en curso). Vacío: se puede corregir o eliminar.",
    )
    id_borrador_correccion: int | None = Field(
        default=None, description="Borrador de corrección en curso, si lo hay."
    )


class EnlacesActualizar(CambiosParciales):
    pdf: Enlace | None = None
    xml: Enlace | None = None
    cdr: Enlace | None = None


class ComprobanteCambios(CambiosParciales):
    """Datos internos del registro: no alteran lo declarado a SUNAT."""

    id_proyecto: int | None = Field(default=None, ge=1)
    id_contrato: int | None = Field(
        default=None,
        ge=1,
        description="Si cambia el proyecto y no se indica, el contrato del proyecto anterior "
        "se quita.",
    )
    observacion: (
        Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]
        | None
    ) = None


class Motivo(BaseModel):
    model_config = ConfigDict(extra="forbid")

    motivo: Texto500
