"""Administración de usuarios del sistema (requiere `usuarios:gestionar`)."""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, Response, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.comun import Pagina
from app.schemas.identidad import (
    AsignacionPermisos,
    AsignacionRoles,
    CodigoRol,
    RestablecimientoClave,
    SesionesCerradas,
    UsuarioActualizar,
    UsuarioCrear,
    UsuarioDetalle,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import usuarios as servicio

router = APIRouter(
    prefix="/usuarios",
    tags=["Usuarios"],
    responses=respuestas_error(401, 403, 422, 503),
)

Administrador = Annotated[UsuarioActual, Depends(requiere(Permiso.USUARIOS_GESTIONAR))]
BaseDatos = Annotated[Session, Depends(get_db)]
IdUsuario = Annotated[int, Path(ge=1)]


def _salida(detalle: servicio.DetalleUsuario) -> UsuarioDetalle:
    u = detalle.usuario
    return UsuarioDetalle(
        id_usuario=u.id_usuario,
        usuario=u.usuario,
        correo=u.correo,
        nombre_completo=u.nombre_completo,
        activo=u.activo,
        debe_cambiar_clave=u.debe_cambiar_clave,
        bloqueado=detalle.bloqueado,
        bloqueado_hasta=u.bloqueado_hasta if detalle.bloqueado else None,
        ultimo_acceso_en=u.ultimo_acceso_en,
        clave_cambiada_en=u.clave_cambiada_en,
        creado_en=u.creado_en,
        roles=detalle.roles,
        permisos_directos=detalle.permisos_directos,
        permisos_efectivos=detalle.permisos_efectivos,
        sesiones_activas=detalle.sesiones_activas,
    )


@router.get("", response_model=Pagina[UsuarioDetalle], summary="Listar usuarios")
def listar(
    _: Administrador,
    db: BaseDatos,
    texto: Annotated[
        str | None, Query(max_length=100, description="Busca en usuario, correo o nombre.")
    ] = None,
    activo: bool | None = None,
    rol: CodigoRol | None = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[UsuarioDetalle]:
    detalles, total = servicio.listar(
        db, texto=texto, activo=activo, rol=rol, limite=limite, desplazamiento=desplazamiento
    )
    return Pagina(
        items=[_salida(d) for d in detalles],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "",
    response_model=UsuarioDetalle,
    status_code=status.HTTP_201_CREATED,
    summary="Crear un usuario",
    responses=respuestas_error(409),
)
def crear(
    datos: UsuarioCrear, actual: Administrador, db: BaseDatos, respuesta: Response
) -> UsuarioDetalle:
    """Crea el usuario con una clave temporal que deberá cambiar en su primer ingreso."""
    usuario = servicio.crear(
        db,
        actual.actor,
        servicio.DatosNuevoUsuario(
            usuario=datos.usuario,
            correo=datos.correo,
            nombre_completo=datos.nombre_completo,
            clave_temporal=datos.clave_temporal,
            roles=datos.roles,
            permisos=[p.value for p in datos.permisos],
        ),
    )
    respuesta.headers["Location"] = f"/api/v1/usuarios/{usuario.id_usuario}"
    return _salida(servicio.detalle(db, usuario.id_usuario))


@router.get(
    "/{id_usuario}",
    response_model=UsuarioDetalle,
    summary="Obtener un usuario",
    responses=respuestas_error(404),
)
def obtener(id_usuario: IdUsuario, _: Administrador, db: BaseDatos) -> UsuarioDetalle:
    return _salida(servicio.detalle(db, id_usuario))


@router.patch(
    "/{id_usuario}",
    response_model=UsuarioDetalle,
    summary="Actualizar datos o activar/desactivar",
    responses=respuestas_error(404, 409),
)
def actualizar(
    id_usuario: IdUsuario, datos: UsuarioActualizar, actual: Administrador, db: BaseDatos
) -> UsuarioDetalle:
    """Desactivar a un usuario cierra todas sus sesiones de inmediato."""
    servicio.actualizar(
        db,
        actual.actor,
        id_usuario,
        servicio.CambiosUsuario(
            correo=datos.correo, nombre_completo=datos.nombre_completo, activo=datos.activo
        ),
    )
    return _salida(servicio.detalle(db, id_usuario))


@router.put(
    "/{id_usuario}/roles",
    response_model=UsuarioDetalle,
    summary="Reemplazar los roles",
    responses=respuestas_error(404),
)
def asignar_roles(
    id_usuario: IdUsuario, datos: AsignacionRoles, actual: Administrador, db: BaseDatos
) -> UsuarioDetalle:
    servicio.asignar_roles(db, actual.actor, id_usuario, datos.roles)
    return _salida(servicio.detalle(db, id_usuario))


@router.put(
    "/{id_usuario}/permisos",
    response_model=UsuarioDetalle,
    summary="Reemplazar los permisos individuales",
    responses=respuestas_error(404),
)
def asignar_permisos(
    id_usuario: IdUsuario, datos: AsignacionPermisos, actual: Administrador, db: BaseDatos
) -> UsuarioDetalle:
    """Solo permisos de lectura de módulos operativos (p. ej. los de un practicante)."""
    servicio.asignar_permisos(db, actual.actor, id_usuario, [p.value for p in datos.permisos])
    return _salida(servicio.detalle(db, id_usuario))


@router.post(
    "/{id_usuario}/restablecer-clave",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Asignar una clave temporal",
    responses=respuestas_error(404),
)
def restablecer_clave(
    id_usuario: IdUsuario, datos: RestablecimientoClave, actual: Administrador, db: BaseDatos
) -> None:
    """Cierra las sesiones del usuario y lo obliga a cambiar la clave al ingresar."""
    servicio.restablecer_clave(db, actual.actor, id_usuario, datos.clave_temporal)


@router.post(
    "/{id_usuario}/desbloquear",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Desbloquear tras intentos fallidos",
    responses=respuestas_error(404),
)
def desbloquear(id_usuario: IdUsuario, actual: Administrador, db: BaseDatos) -> None:
    servicio.desbloquear(db, actual.actor, id_usuario)


@router.post(
    "/{id_usuario}/cerrar-sesiones",
    response_model=SesionesCerradas,
    summary="Cerrar todas las sesiones del usuario",
    responses=respuestas_error(404),
)
def cerrar_sesiones(
    id_usuario: IdUsuario, actual: Administrador, db: BaseDatos
) -> SesionesCerradas:
    return SesionesCerradas(
        sesiones_cerradas=servicio.cerrar_sesiones(db, actual.actor, id_usuario)
    )
