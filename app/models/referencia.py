"""Catálogos de referencia compartidos (solo lectura): bancos, monedas y ubigeo INEI."""

from sqlalchemy import CHAR, Boolean, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class BancoDB(Base):
    __tablename__ = "bancos"

    id_banco: Mapped[int] = mapped_column("IdBanco", Integer, primary_key=True)
    descripcion: Mapped[str] = mapped_column("descripcion", String(50))


class MonedaDB(Base):
    __tablename__ = "monedas"

    codigo: Mapped[str] = mapped_column("CodigoMoneda", CHAR(3), primary_key=True)
    nombre: Mapped[str] = mapped_column("Nombre", String(60))
    simbolo: Mapped[str | None] = mapped_column("Simbolo", String(10))
    activo: Mapped[bool] = mapped_column("Activo", Boolean)


class UbigeoDB(Base):
    __tablename__ = "ubigeo"

    codigo: Mapped[str] = mapped_column("idubigeo", String(6), primary_key=True)
    departamento: Mapped[str | None] = mapped_column("nomdep", String(250))
    provincia: Mapped[str | None] = mapped_column("nomprov", String(250))
    distrito: Mapped[str | None] = mapped_column("nomdist", String(250))


class EmpresaEmisoraDB(Base):
    __tablename__ = "empresaemisora"

    id_empresa_emisora: Mapped[int] = mapped_column("IdEmpresaEmisora", Integer, primary_key=True)
    ruc: Mapped[str] = mapped_column("RUC", String(11))
    razon_social: Mapped[str] = mapped_column("RazonSocial", String(200))
    es_actual: Mapped[bool] = mapped_column("EsActual", Boolean)
