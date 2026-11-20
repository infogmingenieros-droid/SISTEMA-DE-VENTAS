"""Consulta de comprobantes de pago (facturas 01 y notas de crédito 07)."""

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
from app.schemas.comprobante import ComprobanteDetalle, ComprobanteResumen, TipoComprobanteResumen
from app.seguridad.dependencias import requiere
from app.seguridad.permisos import Permiso

router = APIRouter(
    prefix="/comprobante",
    tags=["Comprobante"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COMPROBANTES_LEER))],
)


@router.get("", response_model=list[ComprobanteResumen], summary="Listar comprobantes")
def obtener_comprobantes(
    db: Annotated[Session, Depends(get_db)],
    tipo: Literal["01", "07"] = "01",
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> list[ComprobanteResumen]:
    filas = listar_comprobantes(db, tipo, limite, desplazamiento)
    return [ComprobanteResumen.model_validate(fila) for fila in filas]


@router.get(
    "/tipos", response_model=list[TipoComprobanteResumen], summary="Listar tipos de comprobante"
)
def obtener_tipos_comprobante(
    db: Annotated[Session, Depends(get_db)],
) -> list[TipoComprobanteResumen]:
    return [TipoComprobanteResumen.model_validate(fila) for fila in listar_tipos_comprobante(db)]


@router.get(
    "/{id_comprobante}",
    response_model=ComprobanteDetalle,
    summary="Obtener el detalle de un comprobante",
    responses=respuestas_error(404),
)
def obtener_comprobante(
    id_comprobante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)],
) -> ComprobanteDetalle:
    fila = obtener_comprobante_por_id(db, id_comprobante)
    if fila is None:
        raise NoEncontrado("Comprobante no encontrado.")
    return ComprobanteDetalle.model_validate(fila)
