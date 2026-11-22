"""Mapeo de detracciones existentes. Solo lectura."""

from datetime import date
from decimal import Decimal

from sqlalchemy import Date, ForeignKey, Integer, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class Detraccion(Base):
    __tablename__ = "detracciones"

    id_detraccion: Mapped[int] = mapped_column(
        "IdDetraccion",
        Integer,
        primary_key=True,
    )

    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante",
        ForeignKey("comprobantespago.IdComprobante"),
    )

    numero_constancia: Mapped[str | None] = mapped_column(
        "NumeroConstancia",
        String(100),
        nullable=True,
    )

    monto_detraccion: Mapped[Decimal | None] = mapped_column(
        "MontoDetraccion",
        Numeric(18, 2),
        nullable=True,
    )

    fecha_detraccion: Mapped[date | None] = mapped_column(
        "FechaDetraccion",
        Date,
        nullable=True,
    )

    porcentaje_detraccion: Mapped[Decimal | None] = mapped_column(
        "PorcentajeDetraccion",
        Numeric(5, 2),
        nullable=True,
    )

    codigo_bien_servicio: Mapped[str | None] = mapped_column(
        "CodigoBienServicio",
        String(3),
        nullable=True,
    )

    hipervinculo_detraccion: Mapped[str | None] = mapped_column(
        "HipervinculoDetraccion",
        String(1000),
        nullable=True,
    )

    estado: Mapped[str] = mapped_column(
        "Estado",
        String(20),
    )

    observacion: Mapped[str | None] = mapped_column(
        "Observacion",
        String(500),
        nullable=True,
    )
