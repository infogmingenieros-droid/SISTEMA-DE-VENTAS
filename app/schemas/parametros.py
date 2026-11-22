"""Contratos de parámetros del negocio, tasas por vigencia y series de comprobantes."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, computed_field

from app.schemas.comun import EnMayusculas, FechaHoraUTC

Tributo = Literal["IGV", "DETRACCION"]
CodigoTasa = Annotated[str, StringConstraints(pattern=r"^\d{3,4}$")]
Porcentaje = Annotated[Decimal, Field(gt=0, le=100, max_digits=5, decimal_places=2)]


class ParametroSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    codigo: str
    valor: Decimal
    moneda: str | None
    descripcion: str
    actualizado_en: FechaHoraUTC


class ParametroActualizar(BaseModel):
    model_config = ConfigDict(extra="forbid")

    valor: Annotated[Decimal, Field(ge=0, max_digits=18, decimal_places=4)]


class TasaSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_tasa: int
    tributo: Tributo
    codigo: str
    descripcion: str
    porcentaje: Decimal
    vigente_desde: date
    vigente_hasta: date | None = Field(description="null = vigente sin fecha de término.")
    base_legal: str | None


class TasaCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    tributo: Tributo
    codigo: CodigoTasa = Field(
        description="IGV: 1000 (código de tributo). Detracción: código del bien o servicio."
    )
    descripcion: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=3, max_length=150)
    ]
    porcentaje: Porcentaje
    vigente_desde: date
    base_legal: (
        Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=150)]
        | None
    ) = None


class SerieSalida(BaseModel):
    id_serie: int
    codigo_sunat: str
    tipo_comprobante: str
    serie: str
    ultimo_correlativo: int
    activa: bool

    @computed_field  # type: ignore[prop-decorator]  # limitación conocida de mypy con Pydantic
    @property
    def siguiente_correlativo(self) -> int:
        return self.ultimo_correlativo + 1


class SerieCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    codigo_sunat: Literal["01", "07"]
    serie: Annotated[str, EnMayusculas, StringConstraints(pattern=r"^[A-Z][A-Z0-9]{3}$")]


class SerieActualizar(BaseModel):
    model_config = ConfigDict(extra="forbid")

    activa: bool


class FeriadoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    fecha: date
    descripcion: str
    tipo: Literal["FERIADO", "NO_LABORABLE"]


class FeriadoCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    fecha: date
    descripcion: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=3, max_length=100)
    ]
    tipo: Literal["FERIADO", "NO_LABORABLE"] = "FERIADO"
