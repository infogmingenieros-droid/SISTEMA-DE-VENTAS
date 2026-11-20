"""Roles y catálogo de permisos (requiere `usuarios:gestionar`)."""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.identidad import PermisoSalida, PermisosRol, RolCrear, RolSalida
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import usuarios as servicio

router = APIRouter(tags=["Roles y permisos"], responses=respuestas_error(401, 403, 422, 503))

Administrador = Annotated[UsuarioActual, Depends(requiere(Permiso.USUARIOS_GESTIONAR))]
BaseDatos = Annotated[Session, Depends(get_db)]
Codigo = Annotated[str, Path(pattern=r"^[A-Z][A-Z0-9_]{1,29}$")]


def _salida(detalle: servicio.DetalleRol) -> RolSalida:
    return RolSalida(
        codigo=detalle.rol.codigo,
        nombre=detalle.rol.nombre,
        descripcion=detalle.rol.descripcion,
        es_sistema=detalle.rol.es_sistema,
        permisos=detalle.permisos,
    )


@router.get("/permisos", response_model=list[PermisoSalida], summary="Catálogo de permisos")
def listar_permisos(_: Administrador, db: BaseDatos) -> list[PermisoSalida]:
    return [PermisoSalida.model_validate(p) for p in servicio.listar_permisos(db)]


@router.get("/roles", response_model=list[RolSalida], summary="Listar roles y sus permisos")
def listar_roles(_: Administrador, db: BaseDatos) -> list[RolSalida]:
    return [_salida(d) for d in servicio.listar_roles(db)]


@router.get(
    "/roles/{codigo}",
    response_model=RolSalida,
    summary="Obtener un rol",
    responses=respuestas_error(404),
)
def obtener_rol(codigo: Codigo, _: Administrador, db: BaseDatos) -> RolSalida:
    return _salida(servicio.obtener_rol(db, codigo))


@router.post(
    "/roles",
    response_model=RolSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Crear un rol",
    responses=respuestas_error(409),
)
def crear_rol(datos: RolCrear, actual: Administrador, db: BaseDatos) -> RolSalida:
    return _salida(
        servicio.crear_rol(
            db,
            actual.actor,
            codigo=datos.codigo,
            nombre=datos.nombre,
            descripcion=datos.descripcion,
            permisos=[p.value for p in datos.permisos],
        )
    )


@router.put(
    "/roles/{codigo}/permisos",
    response_model=RolSalida,
    summary="Reemplazar los permisos de un rol",
    responses=respuestas_error(404),
)
def asignar_permisos_rol(
    codigo: Codigo, datos: PermisosRol, actual: Administrador, db: BaseDatos
) -> RolSalida:
    """El rol Administrador no se modifica; el rol Practicante solo admite lectura operativa."""
    return _salida(
        servicio.asignar_permisos_rol(db, actual.actor, codigo, [p.value for p in datos.permisos])
    )
