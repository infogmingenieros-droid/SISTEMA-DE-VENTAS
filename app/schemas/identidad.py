"""Contratos de autenticación, usuarios, roles y permisos."""

from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.schemas.comun import FechaHoraUTC
from app.seguridad.permisos import Permiso

NombreUsuario = Annotated[
    str,
    StringConstraints(strip_whitespace=True, pattern=r"^[A-Za-z0-9][A-Za-z0-9._-]{2,59}$"),
]
Correo = Annotated[
    str,
    StringConstraints(strip_whitespace=True, max_length=254, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$"),
]
NombreCompleto = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=3, max_length=150)
]
Clave = Annotated[str, Field(min_length=1, max_length=128)]
CodigoRol = Annotated[
    str, StringConstraints(strip_whitespace=True, pattern=r"^[A-Z][A-Z0-9_]{1,29}$")
]

_SIN_EXTRAS = ConfigDict(extra="forbid")


# ----------------------------------------------------------------------------- autenticación


class Credenciales(BaseModel):
    model_config = _SIN_EXTRAS

    usuario: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=254)
    ] = Field(description="Nombre de usuario o correo.")
    clave: Clave


class PerfilUsuario(BaseModel):
    id_usuario: int
    usuario: str
    nombre_completo: str
    correo: str
    debe_cambiar_clave: bool = Field(
        description="Si es verdadero, solo puede cambiar su clave antes de usar el sistema."
    )
    roles: list[str]
    permisos: list[str]


class TokenEmitido(BaseModel):
    access_token: str
    token_type: Literal["bearer"] = "bearer"  # noqa: S105 - tipo OAuth2, no es una clave
    expires_in: int = Field(description="Vigencia del token de acceso, en segundos.")


class SesionIniciada(TokenEmitido):
    usuario: PerfilUsuario


class CambioClave(BaseModel):
    model_config = _SIN_EXTRAS

    clave_actual: Clave
    clave_nueva: Clave


# ----------------------------------------------------------------------------- usuarios


class UsuarioCrear(BaseModel):
    model_config = _SIN_EXTRAS

    usuario: NombreUsuario
    correo: Correo
    nombre_completo: NombreCompleto
    clave_temporal: Clave = Field(
        description="Clave inicial. El usuario deberá cambiarla en su primer ingreso."
    )
    roles: list[CodigoRol] = Field(min_length=1)
    permisos: list[Permiso] = Field(
        default_factory=list,
        description="Permisos individuales: solo de lectura de módulos operativos.",
    )


class UsuarioActualizar(BaseModel):
    model_config = _SIN_EXTRAS

    correo: Correo | None = None
    nombre_completo: NombreCompleto | None = None
    activo: bool | None = None


class AsignacionRoles(BaseModel):
    model_config = _SIN_EXTRAS

    roles: list[CodigoRol] = Field(min_length=1)


class AsignacionPermisos(BaseModel):
    model_config = _SIN_EXTRAS

    permisos: list[Permiso]


class RestablecimientoClave(BaseModel):
    model_config = _SIN_EXTRAS

    clave_temporal: Clave


class UsuarioDetalle(BaseModel):
    id_usuario: int
    usuario: str
    correo: str
    nombre_completo: str
    activo: bool
    debe_cambiar_clave: bool
    bloqueado: bool
    bloqueado_hasta: FechaHoraUTC | None
    ultimo_acceso_en: FechaHoraUTC | None
    clave_cambiada_en: FechaHoraUTC
    creado_en: FechaHoraUTC
    roles: list[str]
    permisos_directos: list[str]
    permisos_efectivos: list[str]
    sesiones_activas: int


class SesionesCerradas(BaseModel):
    sesiones_cerradas: int


# ----------------------------------------------------------------------------- roles


class PermisoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    codigo: str
    modulo: str
    descripcion: str
    es_lectura_operativa: bool


class RolSalida(BaseModel):
    codigo: str
    nombre: str
    descripcion: str
    es_sistema: bool
    permisos: list[str]


class RolCrear(BaseModel):
    model_config = _SIN_EXTRAS

    codigo: CodigoRol
    nombre: Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=60)]
    descripcion: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=3, max_length=255)
    ]
    permisos: list[Permiso] = Field(default_factory=list)


class PermisosRol(BaseModel):
    model_config = _SIN_EXTRAS

    permisos: list[Permiso]
