"""Contratos de la consulta de auditoría."""

from typing import Any

from pydantic import BaseModel, ConfigDict

from app.schemas.comun import FechaHoraUTC


class EventoAuditoria(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_evento: int
    ocurrido_en: FechaHoraUTC
    id_usuario: int | None
    usuario: str | None
    accion: str
    entidad: str
    id_entidad: str | None
    antes: dict[str, Any] | None
    despues: dict[str, Any] | None
    request_id: str | None
    ip: str | None
    agente_usuario: str | None
