"""Tipos compartidos por los contratos de la API."""

from datetime import UTC, datetime
from typing import Annotated

from pydantic import AfterValidator, BaseModel, Field


def _como_utc(valor: datetime) -> datetime:
    """Las fechas se guardan en UTC sin zona; se publican con zona explícita."""
    return valor.replace(tzinfo=UTC) if valor.tzinfo is None else valor.astimezone(UTC)


FechaHoraUTC = Annotated[datetime, AfterValidator(_como_utc)]


def a_utc_sin_zona(valor: datetime | None) -> datetime | None:
    """Normaliza un filtro de entrada al formato de la base (UTC sin zona)."""
    if valor is None or valor.tzinfo is None:
        return valor
    return valor.astimezone(UTC).replace(tzinfo=None)


class Pagina[T](BaseModel):
    items: list[T]
    total: int = Field(description="Total de registros que cumplen el filtro.")
    limite: int
    desplazamiento: int
