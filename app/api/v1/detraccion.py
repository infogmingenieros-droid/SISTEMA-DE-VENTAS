"""Consulta de detracciones (SPOT). Solo lectura."""

from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Path, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import NoEncontrado, respuestas_error
from app.crud.detraccion import listar_detracciones, obtener_detraccion_por_comprobante
from app.schemas.detraccion import DetraccionResumen
from app.seguridad.dependencias import requiere
from app.seguridad.permisos import Permiso

EstadoDetraccion = Literal["REGISTRADA", "NO_UBICADA", "NO_APLICA", "PENDIENTE"]

router = APIRouter(
    prefix="/detracciones",
    tags=["Detracciones"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.DETRACCIONES_LEER))],
)


@router.get("", response_model=list[DetraccionResumen], summary="Listar detracciones")
def obtener_detracciones(
    db: Annotated[Session, Depends(get_db)],
    estado: EstadoDetraccion | None = None,
    id_comprobante: Annotated[int | None, Query(ge=1)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> list[DetraccionResumen]:
    filas = listar_detracciones(
        db=db,
        estado=estado,
        id_comprobante=id_comprobante,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return [DetraccionResumen.model_validate(fila) for fila in filas]


@router.get(
    "/{id_comprobante}",
    response_model=DetraccionResumen,
    summary="Obtener la detracción de una factura",
    responses=respuestas_error(404),
)
def obtener_detraccion(
    id_comprobante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)],
) -> DetraccionResumen:
    fila = obtener_detraccion_por_comprobante(db, id_comprobante)
    if fila is None:
        raise NoEncontrado("No existe una detracción para la factura indicada.")
    return DetraccionResumen.model_validate(fila)
