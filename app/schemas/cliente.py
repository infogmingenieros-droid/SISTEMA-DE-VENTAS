"""Contratos de clientes (contratantes) y sus direcciones."""

from typing import Annotated, ClassVar

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.dominio.documentos import TipoDocumento
from app.schemas.comun import CambiosParciales

NombreCliente = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=2, max_length=200)
]
NumeroDocumento = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=4, max_length=20)
]
TextoDireccion = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=5, max_length=300)
]


class DireccionResumen(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_direccion: int
    direccion: str
    es_principal: bool
    activa: bool


class ClienteResumen(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_contratante: int
    nombre_empresa: str = Field(description="Razón social o nombre completo.")
    tipo_documento: TipoDocumento = Field(description="Catálogo SUNAT 06 (6 = RUC, 1 = DNI).")
    nro_documento: str
    activo: bool


class ClienteDetalle(ClienteResumen):
    direcciones: list[DireccionResumen]
    total_proyectos: int
    total_comprobantes: int = Field(
        description="Si es mayor que cero, el tipo y número de documento ya no se modifican."
    )


class ClienteCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    nombre_empresa: NombreCliente
    tipo_documento: TipoDocumento = TipoDocumento.RUC
    nro_documento: NumeroDocumento
    direccion: TextoDireccion | None = Field(
        default=None, description="Dirección fiscal; se registra como principal."
    )


class ClienteActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset(
        {"nombre_empresa", "tipo_documento", "nro_documento", "activo"}
    )

    nombre_empresa: NombreCliente | None = None
    tipo_documento: TipoDocumento | None = None
    nro_documento: NumeroDocumento | None = None
    activo: bool | None = Field(
        default=None, description="Un cliente inactivo no recibe comprobantes nuevos."
    )


class DireccionCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    direccion: TextoDireccion
    es_principal: bool = False


class DireccionActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"direccion", "es_principal", "activa"})

    direccion: TextoDireccion | None = Field(
        default=None,
        description="Solo si la dirección no figura en comprobantes; si figura, registre otra.",
    )
    es_principal: bool | None = None
    activa: bool | None = None
