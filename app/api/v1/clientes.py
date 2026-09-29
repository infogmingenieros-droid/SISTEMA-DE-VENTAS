import logging
from typing import Annotated
from fastapi import APIRouter, Depends, HTTPException, Path, Query
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from app.core.database import get_db
from app.crud.cliente import (
    listar_clientes,
    listar_direcciones,
    obtener_cliente_por_id,
)
from app.schemas.cliente import ClienteResumen, DireccionResumen

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/clientes", tags=["Clientes"])


@router.get("", response_model=list[ClienteResumen])
def listar(
    numero_documento: Annotated[str | None, Query()] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
    db: Annotated[Session, Depends(get_db)] = None,
) -> list[ClienteResumen]:
    try:
        filas = listar_clientes(db, numero_documento, limite, desplazamiento)
    except SQLAlchemyError as exc:
        logger.error("Fallo al listar clientes: %s", type(exc).__name__)
        raise HTTPException(
            status_code=503, detail="No se pudo consultar la base de datos."
        ) from None
    return [ClienteResumen.model_validate(fila) for fila in filas]


@router.get("/{id_contratante}", response_model=ClienteResumen)
def obtener(
    id_contratante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)] = None,
) -> ClienteResumen:
    try:
        fila = obtener_cliente_por_id(db, id_contratante)
    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al obtener cliente %s: %s", id_contratante, type(exc).__name__
        )
        raise HTTPException(
            status_code=503, detail="No se pudo consultar la base de datos."
        ) from None
    if fila is None:
        raise HTTPException(status_code=404, detail="Cliente no encontrado.")
    return ClienteResumen.model_validate(fila)


@router.get("/{id_contratante}/direcciones", response_model=list[DireccionResumen])
def obtener_direcciones(
    id_contratante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)] = None,
) -> list[DireccionResumen]:
    try:
        cliente = obtener_cliente_por_id(db, id_contratante)
        if cliente is None:
            raise HTTPException(
                status_code=404, detail="Cliente no encontrado."
            )
        filas = listar_direcciones(db, id_contratante)
    except HTTPException:
        raise
    except SQLAlchemyError as exc:
        logger.error(
            "Fallo al obtener direcciones de cliente %s: %s",
            id_contratante,
            type(exc).__name__,
        )
        raise HTTPException(
            status_code=503, detail="No se pudo consultar la base de datos."
        ) from None
    return [DireccionResumen.model_validate(fila) for fila in filas]