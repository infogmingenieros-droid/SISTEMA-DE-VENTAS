"""Endpoints de salud para el orquestador de despliegue (Railway/Render) y el monitoreo.

- `/salud`       : el proceso está vivo (no toca la base de datos).
- `/salud/listo` : la API puede atender solicitudes (la base de datos responde).
"""

import logging
from typing import Annotated

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.config import VERSION, settings
from app.core.database import get_db
from app.core.errores import ServicioNoDisponible, respuestas_error

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/salud", tags=["Salud"])


class EstadoSalud(BaseModel):
    estado: str
    version: str
    entorno: str


class EstadoListo(EstadoSalud):
    base_datos: str


@router.get("", response_model=EstadoSalud, summary="El proceso está vivo")
def vivo() -> EstadoSalud:
    return EstadoSalud(estado="ok", version=VERSION, entorno=settings.ENTORNO)


@router.get(
    "/listo",
    response_model=EstadoListo,
    summary="La API está lista (base de datos disponible)",
    responses=respuestas_error(503),
)
def listo(db: Annotated[Session, Depends(get_db)]) -> EstadoListo:
    try:
        db.execute(text("SELECT 1"))
    except SQLAlchemyError as exc:
        logger.error("Base de datos no disponible: %s", type(exc).__name__)
        raise ServicioNoDisponible("La base de datos no está disponible.") from None
    return EstadoListo(estado="ok", version=VERSION, entorno=settings.ENTORNO, base_datos="ok")
