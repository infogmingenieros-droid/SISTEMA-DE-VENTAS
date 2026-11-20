"""Auditoría (tabla `aud_evento` de la migración 001). Solo inserción."""

from datetime import datetime
from typing import Any

from sqlalchemy import JSON, BigInteger, DateTime, ForeignKey, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class EventoAuditoriaDB(Base):
    __tablename__ = "aud_evento"

    id_evento: Mapped[int] = mapped_column("IdEvento", BigInteger, primary_key=True)
    ocurrido_en: Mapped[datetime] = mapped_column("OcurridoEn", DateTime(), default=ahora_utc)
    id_usuario: Mapped[int | None] = mapped_column("IdUsuario", ForeignKey("iam_usuario.IdUsuario"))
    usuario: Mapped[str | None] = mapped_column("Usuario", String(60))
    accion: Mapped[str] = mapped_column("Accion", String(40))
    entidad: Mapped[str] = mapped_column("Entidad", String(60))
    id_entidad: Mapped[str | None] = mapped_column("IdEntidad", String(64))
    antes: Mapped[dict[str, Any] | None] = mapped_column("Antes", JSON)
    despues: Mapped[dict[str, Any] | None] = mapped_column("Despues", JSON)
    request_id: Mapped[str | None] = mapped_column("RequestId", String(64))
    ip: Mapped[str | None] = mapped_column("Ip", String(45))
    agente_usuario: Mapped[str | None] = mapped_column("AgenteUsuario", String(255))
