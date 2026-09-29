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