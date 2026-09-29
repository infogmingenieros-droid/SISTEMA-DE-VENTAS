"""Mapeo parcial para consultar las tablas existentes. No usar para altas, 
   es decir no usar para INSERT o registros nuevos."""
from datetime import date
from decimal import Decimal
from sqlalchemy import CHAR, Computed, Date, ForeignKey, Integer, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column
from app.core.database import Base

class TipoComprobante(Base):
    __tablename__ = "tiposcomprobante"

    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante", Integer, primary_key=True
    )
    codigo_sunat: Mapped[str] = mapped_column("CodigoSunat", String(2))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(100))

class Comprobante(Base):
    __tablename__ = "comprobantespago"

    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante", Integer, primary_key=True
    )
    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante", ForeignKey("tiposcomprobante.IdTipoComprobante")
    )
    serie: Mapped[str] = mapped_column("Serie", String(10))
    correlativo: Mapped[str] = mapped_column("Correlativo", String(20))
    fecha_emision: Mapped[date] = mapped_column("FechaEmision", Date)
    valor_venta: Mapped[Decimal] = mapped_column("ValorVenta", Numeric(18, 2))
    tasa_igv: Mapped[Decimal] = mapped_column("TasaIGV", Numeric(5, 2))

    igv: Mapped[Decimal | None] = mapped_column(
        "IGV", Numeric(18, 2),
        Computed("ROUND(ValorVenta * TasaIGV / 100, 2)", persisted=True),
    )
    total: Mapped[Decimal | None] = mapped_column(
        "Total", Numeric(18, 2),
        Computed(
            "ROUND(ValorVenta + ROUND(ValorVenta * TasaIGV / 100, 2), 2)",
            persisted=True,
        ),
    )
    
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3))
