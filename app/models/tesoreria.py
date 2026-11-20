"""Cuentas bancarias de la empresa que reciben cobros (migración 005)."""

from datetime import datetime

from sqlalchemy import CHAR, Boolean, DateTime, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class CuentaEmpresaDB(Base):
    __tablename__ = "tes_cuenta_empresa"

    id_cuenta_empresa: Mapped[int] = mapped_column("IdCuentaEmpresa", Integer, primary_key=True)
    id_banco: Mapped[int] = mapped_column("IdBanco", Integer)
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3))
    tipo_cuenta: Mapped[str] = mapped_column("TipoCuenta", String(15))
    numero_cuenta: Mapped[str] = mapped_column("NumeroCuenta", String(30))
    cci: Mapped[str | None] = mapped_column("CCI", CHAR(20))
    descripcion: Mapped[str | None] = mapped_column("Descripcion", String(150))
    activa: Mapped[bool] = mapped_column("Activa", Boolean, default=True)
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)
