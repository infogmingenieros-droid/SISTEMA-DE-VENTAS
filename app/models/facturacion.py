"""Series y correlativos de comprobantes (migración 007)."""

from datetime import datetime

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, SmallInteger, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class SerieDB(Base):
    __tablename__ = "fac_serie"

    id_serie: Mapped[int] = mapped_column("IdSerie", SmallInteger, primary_key=True)
    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante", ForeignKey("tiposcomprobante.IdTipoComprobante")
    )
    serie: Mapped[str] = mapped_column("Serie", String(4))
    ultimo_correlativo: Mapped[int] = mapped_column("UltimoCorrelativo", Integer, default=0)
    activa: Mapped[bool] = mapped_column("Activa", Boolean, default=True)
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)
