from datetime import date
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field, computed_field


def numero_comprobante(serie: str, correlativo: int) -> str:
    """Número del comprobante con el correlativo a 8 dígitos (p. ej. E001-00000324)."""
    return f"{serie}-{correlativo:08d}"


class ComprobanteResumen(BaseModel):
    id_comprobante: int
    codigo_sunat: Literal["01", "07"]
    tipo_comprobante: Literal["FACTURA", "NC"]
    serie: str
    correlativo: int
    fecha_emision: date
    valor_venta: Decimal
    tasa_igv: Decimal
    igv: Decimal | None
    total: Decimal | None
    moneda: str

    @computed_field  # type: ignore[prop-decorator]  # limitación conocida de mypy con Pydantic
    @property
    def numero_comprobante(self) -> str:
        return numero_comprobante(self.serie, self.correlativo)


# ============================================================
# TIPO DE COMPROBANTE
# ============================================================


class TipoComprobanteResumen(BaseModel):
    id_tipo_comprobante: int
    codigo_sunat: str
    descripcion: str


# ============================================================
# CLIENTE DENTRO DEL COMPROBANTE
# ============================================================


class ClienteEnComprobante(BaseModel):
    id_contratante: int
    nombre_empresa: str
    tipo_documento: str = Field(description="Catálogo SUNAT 06 (6 = RUC, 1 = DNI, ...).")
    nro_documento: str


# ============================================================
# DIRECCIÓN HISTÓRICA UTILIZADA EN EL COMPROBANTE
# ============================================================


class DireccionEnComprobante(BaseModel):
    id_direccion: int
    direccion: str


# ============================================================
# PROYECTO DEL COMPROBANTE
# ============================================================


class ProyectoEnComprobante(BaseModel):
    id_proyecto: int
    nombre: str
    id_linea_servicio: int | None


# ============================================================
# LÍNEA / CONCEPTO DEL COMPROBANTE
# ============================================================


class ConceptoEnComprobante(BaseModel):
    id_comprobante_concepto: int
    orden_detalle: int
    clasificacion_servicio: str | None
    id_tipo_entregable: int | None
    descripcion: str
    cantidad: Decimal | None
    unidad_medida: str | None
    valor_unitario: Decimal | None
    importe: Decimal | None


# ============================================================
# NOTA DE CRÉDITO
# ============================================================


class ComprobanteVinculado(BaseModel):
    """Factura que modifica una NC, o NC que modifica una factura."""

    id_comprobante: int
    serie: str
    correlativo: int
    fecha_emision: date
    monto_afectado: Decimal

    @computed_field  # type: ignore[prop-decorator]  # limitación conocida de mypy con Pydantic
    @property
    def numero_comprobante(self) -> str:
        return numero_comprobante(self.serie, self.correlativo)


class NotaCreditoEnComprobante(BaseModel):
    tipo_afectacion: str
    afecta_saldo: bool
    motivo: str | None
    sustento_multiple: str | None
    facturas: list[ComprobanteVinculado]


# ============================================================
# RESPUESTA COMPLETA DEL COMPROBANTE
# ============================================================


class ComprobanteDetalle(ComprobanteResumen):
    cliente: ClienteEnComprobante | None
    direccion: DireccionEnComprobante | None
    proyecto: ProyectoEnComprobante | None
    conceptos: list[ConceptoEnComprobante]

    nota_credito: NotaCreditoEnComprobante | None = None
    notas_credito: list[ComprobanteVinculado] = []
