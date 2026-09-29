import logging
from typing import Annotated, Literal
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.crud.comprobante import listar_comprobantes, listar_tipos_comprobante, obtener_comprobante_por_id
from app.schemas.comprobante import ComprobanteDetalle, ComprobanteResumen, TipoComprobanteResumen

router = APIRouter(prefix="/comprobante", tags=["Comprobante"],)
logger = logging.getLogger(__name__)

# 1. LISTAR COMPROBANTES

@router.get(
    "",
    response_model=list[ComprobanteResumen],
)
def obtener_comprobantes(
    db: Annotated[Session, Depends(get_db)],
    tipo: Literal["01", "07"] = "01",
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> list[ComprobanteResumen]:
    try:
        filas = listar_comprobantes(
            db,
            tipo,
            limite,
            desplazamiento,
        )

    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al listar comprobantes: %s",
            type(exc).__name__,
        )

        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar la base de datos.",
        ) from None

    return [
        ComprobanteResumen.model_validate(fila)
        for fila in filas
    ]

# 2. LISTAR TIPOS DE COMPROBANTE

@router.get(
    "/tipos",
    response_model=list[TipoComprobanteResumen],
)
def obtener_tipos_comprobante(
    db: Annotated[Session, Depends(get_db)],
) -> list[TipoComprobanteResumen]:
    try:
        filas = listar_tipos_comprobante(db)

    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al listar tipos de comprobante: %s",
            type(exc).__name__,
        )

        raise HTTPException(
            status_code=503,
            detail="No se pudo consultar la base de datos.",
        ) from None

    return [
        TipoComprobanteResumen.model_validate(fila)
        for fila in filas
    ]

# 3. OBTENER UN COMPROBANTE POR ID

@router.get(
    "/{id_comprobante}",
    response_model=ComprobanteDetalle,
)
def obtener_comprobante(
    id_comprobante: int,
    db: Annotated[Session, Depends(get_db)],
) -> ComprobanteDetalle:
    try:
        fila = obtener_comprobante_por_id(
            db,
            id_comprobante,
        )

    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al obtener comprobante %s: %s",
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
            detail="Comprobante no encontrado.",
        )

    return ComprobanteDetalle.model_validate(fila)