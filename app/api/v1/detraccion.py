"""Endpoints de consulta de detracciones. Solo lectura."""

import logging
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Path, Query
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.crud.detraccion import (
    listar_detracciones,
    obtener_detraccion_por_comprobante,
)
from app.schemas.detraccion import DetraccionResumen


router = APIRouter(
    prefix="/detracciones",
    tags=["Detracciones"],
)

logger = logging.getLogger(__name__)


# ============================================================
# LISTAR DETRACCIONES
# ============================================================

@router.get(
    "",
    response_model=list[DetraccionResumen],
)
def obtener_detracciones(
    db: Annotated[Session, Depends(get_db)],
    estado: str | None = Query(
        default=None,
        max_length=20,
    ),
    id_comprobante: Annotated[
        int | None,
        Query(ge=1),
    ] = None,
    limite: Annotated[
        int,
        Query(ge=1, le=100),
    ] = 20,
    desplazamiento: Annotated[
        int,
        Query(ge=0),
    ] = 0,
) -> list[DetraccionResumen]:

    try:
        filas = listar_detracciones(
            db=db,
            estado=estado,
            id_comprobante=id_comprobante,
            limite=limite,
            desplazamiento=desplazamiento,
        )

    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al listar detracciones: %s",
            type(exc).__name__,
        )

        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar la base de datos.",
        ) from None

    return [
        DetraccionResumen.model_validate(fila)
        for fila in filas
    ]


# ============================================================
# OBTENER DETRACCIÓN DE UNA FACTURA
# ============================================================

@router.get(
    "/{id_comprobante}",
    response_model=DetraccionResumen,
)
def obtener_detraccion(
    id_comprobante: Annotated[
        int,
        Path(ge=1),
    ],
    db: Annotated[Session, Depends(get_db)],
) -> DetraccionResumen:

    try:
        fila = obtener_detraccion_por_comprobante(
            db,
            id_comprobante,
        )

    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al obtener detracción del comprobante %s: %s",
            id_comprobante,
            type(exc).__name__,
        )

        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar la base de datos.",
        ) from None

    if fila is None:
        raise HTTPException(
            status_code=404,
            detail="No existe una detracción para la factura indicada.",
        )

    return DetraccionResumen.model_validate(fila)