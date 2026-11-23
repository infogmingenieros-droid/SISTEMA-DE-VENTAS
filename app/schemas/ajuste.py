"""Contratos de los ajustes de saldo de las facturas."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.schemas.comun import Enlace, FechaHoraUTC

TipoAjuste = Literal[
    "REDONDEO",
    "COMISION_BANCARIA",
    "DIFERENCIA_CAMBIO",
    "PENALIDAD",
    "COMPENSACION",
    "LIQUIDACION",
    "OTRO",
]
Naturaleza = Literal["FALTANTE", "EXCEDENTE"]
EstadoAjuste = Literal["PENDIENTE", "APROBADA", "RECHAZADA", "ANULADA"]
NivelAprobacion = Literal["CONTABILIDAD", "GERENCIA"]
Sustento = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]


class AjusteCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_comprobante: int = Field(ge=1, description="Factura cuyo saldo se ajusta.")
    tipo: TipoAjuste
    monto: Annotated[Decimal, Field(gt=0, max_digits=18, decimal_places=2)] | None = Field(
        default=None,
        description="En la moneda de la factura. Si se omite, se ajusta toda la diferencia.",
    )
    fecha: date | None = Field(default=None, description="Por defecto, hoy.")
    observacion: Sustento = Field(description="Sustento del ajuste.")
    hipervinculo_documento: Enlace | None = Field(
        default=None, description="Documento de sustento (resolución de penalidad, etc.)."
    )


class Rechazo(BaseModel):
    model_config = ConfigDict(extra="forbid")

    motivo: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class AjusteSalida(BaseModel):
    id_ajuste: int
    id_comprobante: int
    numero_comprobante: str
    cliente_razon_social: str
    moneda: str
    tipo: TipoAjuste
    naturaleza: Naturaleza = Field(
        description="FALTANTE reduce el saldo; EXCEDENTE reconoce un pago de más."
    )
    monto: Decimal
    fecha: date | None
    observacion: str | None
    hipervinculo_documento: str | None
    estado: EstadoAjuste
    nivel_aprobacion: NivelAprobacion = Field(
        description="Quién debe aprobarlo según la tolerancia de Contabilidad."
    )
    solicitado_por: str | None
    solicitado_en: FechaHoraUTC | None
    resuelto_por: str | None
    resuelto_en: FechaHoraUTC | None
    motivo_rechazo: str | None
    anulado_por: str | None
    anulado_en: FechaHoraUTC | None
    motivo_anulacion: str | None
