"""Catálogo de servicios en dos niveles.

Lectura: cualquier usuario con sesión (se usa al registrar proyectos y comprobantes).
Administración: `parametros:gestionar`.
"""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.catalogo import (
    LineaServicioActualizar,
    LineaServicioCrear,
    LineaServicioSalida,
    TipoEntregableActualizar,
    TipoEntregableCrear,
    TipoEntregableSalida,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import catalogo as servicio

router = APIRouter(
    prefix="/catalogo",
    tags=["Catálogo de servicios"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere())],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Administrador = Annotated[UsuarioActual, Depends(requiere(Permiso.PARAMETROS_GESTIONAR))]


def _salida(datos: servicio.LineaConEntregables) -> LineaServicioSalida:
    linea = datos.linea
    return LineaServicioSalida(
        id_linea_servicio=linea.id_linea_servicio,
        codigo=linea.codigo,
        nombre=linea.nombre,
        descripcion=linea.descripcion,
        activo=linea.activo,
        entregables=[TipoEntregableSalida.model_validate(e) for e in datos.entregables],
    )


@router.get(
    "/lineas-servicio",
    response_model=list[LineaServicioSalida],
    summary="Líneas de servicio con sus tipos de entregable",
)
def listar(db: BaseDatos, incluir_inactivos: bool = False) -> list[LineaServicioSalida]:
    return [_salida(d) for d in servicio.listar(db, incluir_inactivos=incluir_inactivos)]


@router.post(
    "/lineas-servicio",
    response_model=LineaServicioSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Crear una línea de servicio",
    responses=respuestas_error(409),
)
def crear_linea(
    datos: LineaServicioCrear, actual: Administrador, db: BaseDatos
) -> LineaServicioSalida:
    linea = servicio.crear_linea(
        db, actual.actor, codigo=datos.codigo, nombre=datos.nombre, descripcion=datos.descripcion
    )
    return _salida(servicio.con_entregables(db, linea))


@router.patch(
    "/lineas-servicio/{id_linea_servicio}",
    response_model=LineaServicioSalida,
    summary="Actualizar o desactivar una línea de servicio",
    responses=respuestas_error(404),
)
def actualizar_linea(
    id_linea_servicio: Annotated[int, Path(ge=1)],
    datos: LineaServicioActualizar,
    actual: Administrador,
    db: BaseDatos,
) -> LineaServicioSalida:
    linea = servicio.actualizar_linea(db, actual.actor, id_linea_servicio, datos.cambios())
    return _salida(servicio.con_entregables(db, linea))


@router.post(
    "/lineas-servicio/{id_linea_servicio}/entregables",
    response_model=TipoEntregableSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Crear un tipo de entregable en la línea",
    responses=respuestas_error(404, 409),
)
def crear_entregable(
    id_linea_servicio: Annotated[int, Path(ge=1)],
    datos: TipoEntregableCrear,
    actual: Administrador,
    db: BaseDatos,
) -> TipoEntregableSalida:
    entregable = servicio.crear_entregable(
        db, actual.actor, id_linea_servicio, codigo=datos.codigo, nombre=datos.nombre
    )
    return TipoEntregableSalida.model_validate(entregable)


@router.patch(
    "/entregables/{id_tipo_entregable}",
    response_model=TipoEntregableSalida,
    summary="Actualizar o desactivar un tipo de entregable",
    responses=respuestas_error(404),
)
def actualizar_entregable(
    id_tipo_entregable: Annotated[int, Path(ge=1)],
    datos: TipoEntregableActualizar,
    actual: Administrador,
    db: BaseDatos,
) -> TipoEntregableSalida:
    entregable = servicio.actualizar_entregable(
        db, actual.actor, id_tipo_entregable, datos.cambios()
    )
    return TipoEntregableSalida.model_validate(entregable)
