"""Clientes (contratantes) y sus direcciones (migración 009)."""

from sqlalchemy import CHAR, Boolean, Computed, ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class Contratante(Base):
    __tablename__ = "contratantes"

    id_contratante: Mapped[int] = mapped_column("IdContratante", Integer, primary_key=True)
    nombre_empresa: Mapped[str] = mapped_column("NombreEmpresa", String(200))
    tipo_documento: Mapped[str] = mapped_column("TipoDocumento", CHAR(1))
    nro_documento: Mapped[str] = mapped_column("NroDocumento", String(20))
    activo: Mapped[bool] = mapped_column("Activo", Boolean, default=True)


class ContratanteDireccion(Base):
    __tablename__ = "contratantedirecciones"

    id_direccion: Mapped[int] = mapped_column("IdDireccion", Integer, primary_key=True)
    id_contratante: Mapped[int] = mapped_column(
        "IdContratante", ForeignKey("contratantes.IdContratante")
    )
    direccion: Mapped[str] = mapped_column("Direccion", String(300))
    es_principal: Mapped[bool] = mapped_column("EsPrincipal", Boolean, default=False)
    activa: Mapped[bool] = mapped_column("Activa", Boolean, default=True)
    principal_de: Mapped[int | None] = mapped_column(
        "PrincipalDe",
        Integer,
        Computed("CASE WHEN EsPrincipal = 1 THEN IdContratante END", persisted=True),
    )
