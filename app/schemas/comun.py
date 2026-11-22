"""Tipos compartidos por los contratos de la API."""

from datetime import UTC, datetime
from typing import Annotated, Any, ClassVar, Self

from pydantic import (
    AfterValidator,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    StringConstraints,
    model_validator,
)


def _como_utc(valor: datetime) -> datetime:
    """Las fechas se guardan en UTC sin zona; se publican con zona explícita."""
    return valor.replace(tzinfo=UTC) if valor.tzinfo is None else valor.astimezone(UTC)


FechaHoraUTC = Annotated[datetime, AfterValidator(_como_utc)]


def _a_mayusculas(valor: object) -> object:
    return valor.strip().upper() if isinstance(valor, str) else valor


# Normaliza a mayúsculas ANTES de validar el patrón (pydantic valida `pattern` antes de
# aplicar `to_upper`).
EnMayusculas = BeforeValidator(_a_mayusculas)

# Texto con espacios extremos recortados.
Texto = Annotated[str, StringConstraints(strip_whitespace=True)]


Texto150 = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]
Texto500 = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]
Texto2000 = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=2000)]
# Enlace a un documento (Google Drive u otro repositorio) siempre por https.
Enlace = Annotated[
    str, StringConstraints(strip_whitespace=True, max_length=1000, pattern=r"^https://\S+$")
]


def a_utc_sin_zona(valor: datetime | None) -> datetime | None:
    """Normaliza un filtro de entrada al formato de la base (UTC sin zona)."""
    if valor is None or valor.tzinfo is None:
        return valor
    return valor.astimezone(UTC).replace(tzinfo=None)


class CambiosParciales(BaseModel):
    """Base de los cuerpos PATCH.

    Solo se modifican los campos enviados. Un campo enviado como `null` se borra, salvo los
    declarados en `no_anulables` (obligatorios), que lo rechazan con 422.
    """

    model_config = ConfigDict(extra="forbid")

    no_anulables: ClassVar[frozenset[str]] = frozenset()

    @model_validator(mode="after")
    def _validar_cambios(self) -> Self:
        if not self.model_fields_set:
            raise ValueError("Debe indicar al menos un campo a modificar.")
        for campo in sorted(self.model_fields_set & self.no_anulables):
            if getattr(self, campo) is None:
                raise ValueError(f"El campo '{campo}' es obligatorio y no admite null.")
        return self

    def cambios(self) -> dict[str, Any]:
        return self.model_dump(exclude_unset=True)


class Pagina[T](BaseModel):
    items: list[T]
    total: int = Field(description="Total de registros que cumplen el filtro.")
    limite: int
    desplazamiento: int
