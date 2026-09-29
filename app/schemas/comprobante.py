from datetime import date
from decimal import Decimal
from typing import Literal
from pydantic import BaseModel, computed_field


class ComprobanteResumen(BaseModel):
    id_comprobante: int
    codigo_sunat: Literal["01", "07"]
    tipo_comprobante: Literal["FACTURA", "NC"]
    serie: str
    correlativo: str
    fecha_emision: date
    valor_venta: Decimal
    tasa_igv: Decimal
    igv: Decimal | None
    total: Decimal | None
    moneda: str

    @computed_field
    @property
    def numero_comprobante(self) -> str:
        return f"{self.serie}-{self.correlativo.zfill(8)}"


class TipoComprobanteResumen(BaseModel):
    id_tipo_comprobante: int
    codigo_sunat: str
    descripcion: str

# CLIENTE DENTRO DEL COMPROBANTE

class ClienteEnComprobante(BaseModel):
    id_contratante: int
    nombre_empresa: str
    tipo: str | None
    nro_documento: str | None

# DIRECCIÓN HISTÓRICA UTILIZADA EN EL COMPROBANTE

class DireccionEnComprobante(BaseModel):
    id_direccion: int
    direccion: str

# PROYECTO DEL COMPROBANTE

class ProyectoEnComprobante(BaseModel):
    id_proyecto: int
    nombre: str
    servicio: str | None


# LÍNEA / CONCEPTO DEL COMPROBANTE

class ConceptoEnComprobante(BaseModel):
    id_comprobante_concepto: int
    orden_detalle: int
    clasificacion_servicio: str | None
    descripcion: str
    cantidad: Decimal | None
    unidad_medida: str | None
    valor_unitario: Decimal | None
    importe: Decimal | None

# RESPUESTA COMPLETA DEL COMPROBANTE

class ComprobanteDetalle(ComprobanteResumen):
    cliente: ClienteEnComprobante | None
    direccion: DireccionEnComprobante | None
    proyecto: ProyectoEnComprobante | None
    conceptos: list[ConceptoEnComprobante]