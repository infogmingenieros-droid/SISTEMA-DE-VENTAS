"""Notas de crédito: cabecera y facturas que modifica (`notacredito_referencia`)."""

from decimal import Decimal

from sqlalchemy import Boolean, ForeignKey, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class NotaCredito(Base):
    __tablename__ = "notascredito"

    id_comprobante_nc: Mapped[int] = mapped_column(
        "IdComprobanteNC",
        ForeignKey("comprobantespago.IdComprobante"),
        primary_key=True,
    )

    codigo_tipo_nota: Mapped[str | None] = mapped_column(
        "CodigoTipoNota",
        String(2),
        nullable=True,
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

    sustento_multiple: Mapped[str | None] = mapped_column(
        "SustentoMultiple",
        String(500),
        nullable=True,
    )


class NotaCreditoReferencia(Base):
    __tablename__ = "notacredito_referencia"

    id_comprobante_nc: Mapped[int] = mapped_column(
        "IdComprobanteNC",
        ForeignKey("notascredito.IdComprobanteNC"),
        primary_key=True,
    )

    id_comprobante_factura: Mapped[int] = mapped_column(
        "IdComprobanteFactura",
        ForeignKey("comprobantespago.IdComprobante"),
        primary_key=True,
    )

    monto_afectado: Mapped[Decimal] = mapped_column(
        "MontoAfectado",
        Numeric(18, 2),
    )
