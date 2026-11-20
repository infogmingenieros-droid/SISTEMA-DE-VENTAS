"""Inicio y cierre de sesión, renovación del token y cambio de contraseña.

El token de acceso viaja en el cuerpo de la respuesta y el frontend lo envía en la
cabecera `Authorization: Bearer`. El token de refresco viaja SOLO en una cookie
`httpOnly` limitada a /api/v1/auth: el código JavaScript nunca puede leerlo.
"""

from typing import Annotated

from fastapi import APIRouter, Cookie, Depends, Request, Response, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import get_db
from app.core.errores import Prohibido, respuestas_error
from app.core.tiempo import ahora_utc
from app.crud import identidad as consultas
from app.models.identidad import UsuarioDB
from app.schemas.identidad import (
    CambioClave,
    Credenciales,
    PerfilUsuario,
    SesionIniciada,
    TokenEmitido,
)
from app.seguridad.dependencias import UsuarioActual, origen_solicitud, usuario_autenticado
from app.services import autenticacion
from app.services.auditoria import OrigenSolicitud

COOKIE_REFRESCO = "gm_refresco"
RUTA_COOKIE = "/api/v1/auth"

router = APIRouter(prefix="/auth", tags=["Autenticación"], responses=respuestas_error(422, 503))

TokenRefresco = Annotated[str | None, Cookie(alias=COOKIE_REFRESCO, include_in_schema=False)]


def _sin_cache(respuesta: Response) -> None:
    # Las respuestas con credenciales no se guardan en cachés (RFC 6749, sección 5.1).
    respuesta.headers["Cache-Control"] = "no-store"
    respuesta.headers["Pragma"] = "no-cache"


def _fijar_cookie(respuesta: Response, emitida: autenticacion.SesionEmitida) -> None:
    respuesta.set_cookie(
        COOKIE_REFRESCO,
        emitida.refresco,
        max_age=max(0, int((emitida.expira_en - ahora_utc()).total_seconds())),
        path=RUTA_COOKIE,
        httponly=True,
        secure=settings.COOKIE_SEGURA,
        samesite=settings.COOKIE_SAMESITE,
    )


def _borrar_cookie(respuesta: Response) -> None:
    respuesta.delete_cookie(
        COOKIE_REFRESCO,
        path=RUTA_COOKIE,
        httponly=True,
        secure=settings.COOKIE_SEGURA,
        samesite=settings.COOKIE_SAMESITE,
    )


def _verificar_origen(request: Request) -> None:
    """Defensa CSRF: un navegador en otro sitio no puede usar la cookie de refresco."""
    origen = request.headers.get("origin")
    if origen is not None and origen not in settings.CORS_ORIGENES:
        raise Prohibido("Origen no autorizado.", codigo="ORIGEN_NO_AUTORIZADO")


def _perfil(db: Session, usuario: UsuarioDB) -> PerfilUsuario:
    return PerfilUsuario(
        id_usuario=usuario.id_usuario,
        usuario=usuario.usuario,
        nombre_completo=usuario.nombre_completo,
        correo=usuario.correo,
        debe_cambiar_clave=usuario.debe_cambiar_clave,
        roles=consultas.roles_de(db, usuario.id_usuario),
        permisos=sorted(consultas.permisos_efectivos_de(db, usuario.id_usuario)),
    )


@router.post(
    "/login",
    response_model=SesionIniciada,
    summary="Iniciar sesión",
    responses=respuestas_error(401),
)
def iniciar_sesion(
    datos: Credenciales,
    respuesta: Response,
    origen: Annotated[OrigenSolicitud, Depends(origen_solicitud)],
    db: Annotated[Session, Depends(get_db)],
) -> SesionIniciada:
    """Devuelve el token de acceso y fija la cookie del token de refresco.

    Tras varios intentos fallidos consecutivos el usuario se bloquea temporalmente.
    """
    emitida = autenticacion.iniciar_sesion(
        db, settings, login=datos.usuario, clave=datos.clave, origen=origen
    )
    _fijar_cookie(respuesta, emitida)
    _sin_cache(respuesta)
    return SesionIniciada(
        access_token=emitida.acceso.token,
        expires_in=emitida.acceso.expira_en_segundos,
        usuario=_perfil(db, emitida.usuario),
    )


@router.post(
    "/refrescar",
    response_model=TokenEmitido,
    summary="Renovar el token de acceso",
    responses=respuestas_error(401, 403),
)
def refrescar(
    request: Request,
    respuesta: Response,
    origen: Annotated[OrigenSolicitud, Depends(origen_solicitud)],
    db: Annotated[Session, Depends(get_db)],
    token_refresco: TokenRefresco = None,
) -> TokenEmitido:
    """Canjea la cookie de refresco por un token de acceso nuevo y rota la cookie.

    El frontend debe serializar las renovaciones: reutilizar una cookie ya canjeada se
    interpreta como robo y cierra la sesión.
    """
    _verificar_origen(request)
    emitida = autenticacion.refrescar(db, settings, token_refresco=token_refresco, origen=origen)
    _fijar_cookie(respuesta, emitida)
    _sin_cache(respuesta)
    return TokenEmitido(
        access_token=emitida.acceso.token, expires_in=emitida.acceso.expira_en_segundos
    )


@router.post(
    "/logout",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Cerrar sesión",
    responses=respuestas_error(403),
)
def cerrar_sesion(
    request: Request,
    respuesta: Response,
    origen: Annotated[OrigenSolicitud, Depends(origen_solicitud)],
    db: Annotated[Session, Depends(get_db)],
    token_refresco: TokenRefresco = None,
) -> None:
    """Revoca la sesión actual y borra la cookie. Es idempotente."""
    _verificar_origen(request)
    autenticacion.cerrar_sesion(db, token_refresco=token_refresco, origen=origen)
    _borrar_cookie(respuesta)


@router.get(
    "/yo",
    response_model=PerfilUsuario,
    summary="Perfil y permisos del usuario actual",
    responses=respuestas_error(401),
)
def perfil(actual: Annotated[UsuarioActual, Depends(usuario_autenticado)]) -> PerfilUsuario:
    """El frontend usa los `permisos` para mostrar u ocultar opciones del menú."""
    return PerfilUsuario(
        id_usuario=actual.id_usuario,
        usuario=actual.usuario,
        nombre_completo=actual.nombre_completo,
        correo=actual.correo,
        debe_cambiar_clave=actual.debe_cambiar_clave,
        roles=sorted(actual.roles),
        permisos=sorted(actual.permisos),
    )


@router.post(
    "/cambiar-clave",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Cambiar la contraseña propia",
    responses=respuestas_error(401),
)
def cambiar_clave(
    datos: CambioClave,
    actual: Annotated[UsuarioActual, Depends(usuario_autenticado)],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    """Mantiene la sesión actual y cierra todas las demás sesiones del usuario."""
    autenticacion.cambiar_clave(
        db,
        actual.actor,
        familia_actual=actual.familia,
        clave_actual=datos.clave_actual,
        clave_nueva=datos.clave_nueva,
    )
