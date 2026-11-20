"""Catálogo de servicios en dos niveles (migración 003). Espejo de la migración."""

from datetime import datetime

from sqlalchemy import Boolean, DateTime, ForeignKey, SmallInteger, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class LineaServicioDB(Base):
    __tablename__ = "cat_linea_servicio"

    id_linea_servicio: Mapped[int] = mapped_column(
        "IdLineaServicio", SmallInteger, primary_key=True
    )
    codigo: Mapped[str] = mapped_column("Codigo", String(20))
    nombre: Mapped[str] = mapped_column("Nombre", String(100))
    descripcion: Mapped[str | None] = mapped_column("Descripcion", String(255))
    activo: Mapped[bool] = mapped_column("Activo", Boolean, default=True)
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)


class TipoEntregableDB(Base):
    __tablename__ = "cat_tipo_entregable"

    id_tipo_entregable: Mapped[int] = mapped_column(
        "IdTipoEntregable", SmallInteger, primary_key=True
    )
    id_linea_servicio: Mapped[int] = mapped_column(
        "IdLineaServicio", ForeignKey("cat_linea_servicio.IdLineaServicio")
    )
    codigo: Mapped[str] = mapped_column("Codigo", String(30))
    nombre: Mapped[str] = mapped_column("Nombre", String(150))
    activo: Mapped[bool] = mapped_column("Activo", Boolean, default=True)
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)
