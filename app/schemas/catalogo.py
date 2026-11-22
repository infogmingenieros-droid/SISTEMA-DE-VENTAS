"""Contratos del catálogo de servicios (líneas de servicio y tipos de entregable)."""

from typing import Annotated, ClassVar

from pydantic import BaseModel, ConfigDict, StringConstraints

from app.schemas.comun import CambiosParciales, EnMayusculas

CodigoLinea = Annotated[str, EnMayusculas, StringConstraints(pattern=r"^[A-Z][A-Z0-9_]{1,19}$")]
CodigoEntregable = Annotated[
    str, EnMayusculas, StringConstraints(pattern=r"^[A-Z][A-Z0-9_]{1,29}$")
]
NombreLinea = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=100)]
NombreEntregable = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=2, max_length=150)
]
Descripcion = Annotated[str, StringConstraints(strip_whitespace=True, max_length=255)]


class TipoEntregableSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_tipo_entregable: int
    codigo: str
    nombre: str
    activo: bool


class LineaServicioSalida(BaseModel):
    id_linea_servicio: int
    codigo: str
    nombre: str
    descripcion: str | None
    activo: bool
    entregables: list[TipoEntregableSalida]


class LineaServicioCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    codigo: CodigoLinea
    nombre: NombreLinea
    descripcion: Descripcion | None = None


class LineaServicioActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"nombre", "activo"})

    nombre: NombreLinea | None = None
    descripcion: Descripcion | None = None
    activo: bool | None = None


class TipoEntregableCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    codigo: CodigoEntregable
    nombre: NombreEntregable


class TipoEntregableActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"nombre", "activo"})

    nombre: NombreEntregable | None = None
    activo: bool | None = None
