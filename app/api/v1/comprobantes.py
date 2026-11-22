"""Consulta de comprobantes emitidos y registro de sus enlaces.

Lectura: `comprobantes:leer`. Enlaces a PDF, XML y CDR: `comprobantes:emitir`.
"""

from datetime import date
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Path, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import NoEncontrado, respuestas_error
from app.crud.comprobante import (
    listar_comprobantes,
    listar_tipos_comprobante,
    obtener_comprobante_por_id,
)
from app.schemas.comprobante import (
    ComprobanteDetalle,
    ComprobanteResumen,
    EnlacesActualizar,
    TipoComprobanteResumen,
)
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import comprobantes as servicio

router = APIRouter(
    prefix="/comprobantes",
    tags=["Comprobantes"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COMPROBANTES_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]


def detalle(db: Session, id_comprobante: int) -> ComprobanteDetalle:
    fila = obtener_comprobante_por_id(db, id_comprobante)
    if fila is None:
        raise NoEncontrado("Comprobante no encontrado.")
    return ComprobanteDetalle.model_validate(fila)


@router.get("", response_model=Pagina[ComprobanteResumen], summary="Listar comprobantes")
def listar(
    db: BaseDatos,
    tipo: Literal["01", "07"] | None = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    id_proyecto: Annotated[int | None, Query(ge=1)] = None,
    desde: Annotated[date | None, Query(description="Fecha de emisión inicial.")] = None,
    hasta: Annotated[date | None, Query(description="Fecha de emisión final (inclusive).")] = None,
    correlativo: Annotated[int | None, Query(ge=1)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[ComprobanteResumen]:
    filas, total = listar_comprobantes(
        db,
        tipo=tipo,
        id_contratante=id_contratante,
        id_proyecto=id_proyecto,
        desde=desde,
        hasta=hasta,
        correlativo=correlativo,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[ComprobanteResumen.model_validate(f) for f in filas],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.get("/tipos", response_model=list[TipoComprobanteResumen], summary="Tipos de comprobante")
def tipos(db: BaseDatos) -> list[TipoComprobanteResumen]:
    return [TipoComprobanteResumen.model_validate(f) for f in listar_tipos_comprobante(db)]


@router.get(
    "/{id_comprobante}",
    response_model=ComprobanteDetalle,
    summary="Detalle de un comprobante",
    responses=respuestas_error(404),
)
def obtener(id_comprobante: Annotated[int, Path(ge=1)], db: BaseDatos) -> ComprobanteDetalle:
    return detalle(db, id_comprobante)


@router.patch(
    "/{id_comprobante}/enlaces",
    response_model=ComprobanteDetalle,
    summary="Registrar los enlaces al PDF, XML y CDR",
    responses=respuestas_error(404),
)
def registrar_enlaces(
    id_comprobante: Annotated[int, Path(ge=1)],
    datos: EnlacesActualizar,
    actual: Annotated[UsuarioActual, Depends(requiere(Permiso.COMPROBANTES_EMITIR))],
    db: BaseDatos,
) -> ComprobanteDetalle:
    """El comprobante emitido no se modifica; solo se enlazan sus archivos (https)."""
    servicio.registrar_enlaces(db, actual.actor, id_comprobante, datos.cambios())
    return detalle(db, id_comprobante)
