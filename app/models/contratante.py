from sqlalchemy import Boolean, ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class Contratante(Base):
    __tablename__ = "contratantes"

    id_contratante: Mapped[int] = mapped_column(
        "IdContratante",
        Integer,
        primary_key=True,
    )

    nombre_empresa: Mapped[str] = mapped_column(
        "NombreEmpresa",
        String(200),
    )

    tipo: Mapped[str | None] = mapped_column(
        "Tipo",
        String(10),
        nullable=True,
    )

    nro_documento: Mapped[str | None] = mapped_column(
        "NroDocumento",
        String(20),
        nullable=True,
    )


class ContratanteDireccion(Base):
    __tablename__ = "contratantedirecciones"

    id_direccion: Mapped[int] = mapped_column(
        "IdDireccion",
        Integer,
        primary_key=True,
    )

    id_contratante: Mapped[int] = mapped_column(
        "IdContratante",
        ForeignKey("contratantes.IdContratante"),
    )

    direccion: Mapped[str] = mapped_column(
        "Direccion",
        String(300),
    )

    es_principal: Mapped[bool | None] = mapped_column(
        "EsPrincipal",
        Boolean,
        nullable=True,
    )
