"""Tasas tributarias por vigencia y parámetros del negocio (migración 006)."""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import CHAR, Date, DateTime, ForeignKey, Numeric, SmallInteger, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class TasaDB(Base):
    __tablename__ = "par_tasa"

    id_tasa: Mapped[int] = mapped_column("IdTasa", SmallInteger, primary_key=True)
    tributo: Mapped[str] = mapped_column("Tributo", String(12))
    codigo: Mapped[str] = mapped_column("Codigo", String(4))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(150))
    porcentaje: Mapped[Decimal] = mapped_column("Porcentaje", Numeric(5, 2))
    vigente_desde: Mapped[date] = mapped_column("VigenteDesde", Date)
    vigente_hasta: Mapped[date | None] = mapped_column("VigenteHasta", Date)
    base_legal: Mapped[str | None] = mapped_column("BaseLegal", String(150))
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)


class ParametroDB(Base):
    __tablename__ = "par_parametro"

    codigo: Mapped[str] = mapped_column("Codigo", String(50), primary_key=True)
    valor: Mapped[Decimal] = mapped_column("Valor", Numeric(18, 4))
    moneda: Mapped[str | None] = mapped_column("Moneda", CHAR(3))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(255))
    actualizado_en: Mapped[datetime] = mapped_column("ActualizadoEn", DateTime(), default=ahora_utc)
    actualizado_por: Mapped[int | None] = mapped_column(
        "ActualizadoPor", ForeignKey("iam_usuario.IdUsuario")
    )


class FeriadoDB(Base):
    __tablename__ = "par_feriado"

    fecha: Mapped[date] = mapped_column("Fecha", Date, primary_key=True)
    descripcion: Mapped[str] = mapped_column("Descripcion", String(100))
    tipo: Mapped[str] = mapped_column("Tipo", String(12), default="FERIADO")
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)
