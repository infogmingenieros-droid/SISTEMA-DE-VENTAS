"""Dependencias de FastAPI para autenticar y autorizar cada solicitud.

Uso en un router:

    @router.get("", dependencies=[Depends(requiere(Permiso.CLIENTES_LEER))])

o, si el endpoint necesita saber quién es el usuario:

    actual: Annotated[UsuarioActual, Depends(requiere(Permiso.USUARIOS_GESTIONAR))]

En cada solicitud se valida el JWT y además, en la base, que el usuario siga activo y que
su sesión no haya sido cerrada. Los permisos se leen de la base en cada solicitud: un
cambio de rol surte efecto de inmediato, sin esperar a que expire el token.
"""

from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from app.core.errores import NoAutenticado, Prohibido
from app.core.tiempo import ahora_utc
from app.crud import identidad as consultas
from app.models.identidad import UsuarioDB
from app.seguridad.permisos import Permiso
from app.seguridad.tokens import leer_acceso
from app.services.auditoria import Actor, OrigenSolicitud

_bearer = HTTPBearer(
    auto_error=False,
    scheme_name="TokenAcceso",
    description="Token de acceso obtenido en POST /api/v1/auth/login.",
)


def origen_solicitud(request: Request) -> OrigenSolicitud:
    return OrigenSolicitud(
        ip=request.client.host if request.client else None,
        agente_usuario=request.headers.get("user-agent"),
    )


@dataclass(frozen=True)
class UsuarioActual:
    id_usuario: int
    usuario: str
    nombre_completo: str
    correo: str
    debe_cambiar_clave: bool
    familia: str
    roles: frozenset[str]
    permisos: frozenset[str]
    origen: OrigenSolicitud = field(default_factory=OrigenSolicitud)

    @property
    def actor(self) -> Actor:
        return Actor(id_usuario=self.id_usuario, usuario=self.usuario, origen=self.origen)

    def tiene(self, permiso: Permiso) -> bool:
        return permiso.value in self.permisos


def usuario_autenticado(
    credenciales: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
    origen: Annotated[OrigenSolicitud, Depends(origen_solicitud)],
    db: Annotated[Session, Depends(get_db)],
) -> UsuarioActual:
    """Usuario con sesión válida, aunque aún deba cambiar su clave temporal."""
    if credenciales is None:
        raise NoAutenticado("Debe iniciar sesión.", codigo="NO_AUTENTICADO")
    reclamos = leer_acceso(settings, credenciales.credentials)

    usuario = db.get(UsuarioDB, reclamos.id_usuario)
    vigente = usuario is not None and consultas.sesion_vigente(
        db, id_usuario=reclamos.id_usuario, familia=reclamos.familia, ahora=ahora_utc()
    )
    if usuario is None or not vigente or not usuario.activo:
        raise NoAutenticado("La sesión fue cerrada o ya no es válida.", codigo="SESION_INVALIDA")

    return UsuarioActual(
        id_usuario=usuario.id_usuario,
        usuario=usuario.usuario,
        nombre_completo=usuario.nombre_completo,
        correo=usuario.correo,
        debe_cambiar_clave=usuario.debe_cambiar_clave,
        familia=reclamos.familia,
        roles=frozenset(consultas.roles_de(db, usuario.id_usuario)),
        permisos=frozenset(consultas.permisos_efectivos_de(db, usuario.id_usuario)),
        origen=origen,
    )


def _autorizar(
    actual: UsuarioActual, permisos: tuple[Permiso, ...], *, todos: bool
) -> UsuarioActual:
    if actual.debe_cambiar_clave:
        raise Prohibido(
            "Debe cambiar su contraseña temporal antes de continuar.",
            codigo="CAMBIO_CLAVE_REQUERIDO",
        )
    cumple = all if todos else any
    if not cumple(actual.tiene(p) for p in permisos):
        raise Prohibido("No tiene permiso para realizar esta operación.", codigo="PERMISO_DENEGADO")
    return actual


def requiere(*permisos: Permiso) -> Callable[..., UsuarioActual]:
    """Exige sesión válida, clave definitiva y TODOS los permisos indicados."""

    def dependencia(
        actual: Annotated[UsuarioActual, Depends(usuario_autenticado)],
    ) -> UsuarioActual:
        return _autorizar(actual, permisos, todos=True)

    return dependencia


def requiere_alguno(*permisos: Permiso) -> Callable[..., UsuarioActual]:
    """Exige sesión válida, clave definitiva y AL MENOS UNO de los permisos indicados."""

    def dependencia(
        actual: Annotated[UsuarioActual, Depends(usuario_autenticado)],
    ) -> UsuarioActual:
        return _autorizar(actual, permisos, todos=False)

    return dependencia
