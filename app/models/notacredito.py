"""Recuerda que si puedes imaginarlo, puedes programarlo. Solo lectura."""
from sqlalchemy import Boolean, ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class NotaCredito(Base):
    __tablename__ = "notascredito"

    id_comprobante_nc: Mapped[int] = mapped_column(
        "IdComprobanteNC",
        ForeignKey("comprobantespago.IdComprobante"),
        primary_key=True,
    )

    id_comprobante_referencia: Mapped[int] = mapped_column(
        "IdComprobanteReferencia",
        ForeignKey("comprobantespago.IdComprobante"),
    )

    tipo_afectacion: Mapped[str] = mapped_column(
        "TipoAfectacion",
        String(20),
    )

    afecta_saldo: Mapped[bool] = mapped_column(
        "AfectaSaldo",
        Boolean,
    )

    motivo: Mapped[str | None] = mapped_column(
        "Motivo",
        String(1000),
        nullable=True,
    )