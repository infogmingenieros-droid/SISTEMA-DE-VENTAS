"""Esquemas públicos de detracciones."""

from datetime import date
from decimal import Decimal

from pydantic import BaseModel


class DetraccionResumen(BaseModel):
    id_detraccion: int
    id_comprobante: int
    numero_constancia: str | None
    monto_detraccion: Decimal | None
    fecha_detraccion: date | None
    porcentaje_detraccion: Decimal | None
    hipervinculo_detraccion: str | None
    estado: str
    observacion: str | None
