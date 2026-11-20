"""Consulta del registro de auditoría (requiere `auditoria:leer`)."""

from datetime import datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.auditoria import EventoAuditoria
from app.schemas.comun import Pagina, a_utc_sin_zona
from app.seguridad.dependencias import requiere
from app.seguridad.permisos import Permiso
from app.services import auditoria as servicio

router = APIRouter(
    prefix="/auditoria",
    tags=["Auditoría"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.AUDITORIA_LEER))],
)


@router.get("", response_model=Pagina[EventoAuditoria], summary="Consultar eventos")
def consultar(
    db: Annotated[Session, Depends(get_db)],
    entidad: Annotated[str | None, Query(max_length=60)] = None,
    id_entidad: Annotated[str | None, Query(max_length=64)] = None,
    id_usuario: Annotated[int | None, Query(ge=1)] = None,
    accion: Annotated[str | None, Query(max_length=40)] = None,
    desde: Annotated[
        datetime | None, Query(description="Inclusive (UTC si no tiene zona).")
    ] = None,
    hasta: Annotated[
        datetime | None, Query(description="Exclusive (UTC si no tiene zona).")
    ] = None,
    limite: Annotated[int, Query(ge=1, le=200)] = 50,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[EventoAuditoria]:
    """Eventos más recientes primero."""
    eventos, total = servicio.consultar(
        db,
        servicio.FiltroAuditoria(
            entidad=entidad,
            id_entidad=id_entidad,
            id_usuario=id_usuario,
            accion=accion,
            desde=a_utc_sin_zona(desde),
            hasta=a_utc_sin_zona(hasta),
        ),
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[EventoAuditoria.model_validate(e) for e in eventos],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )
