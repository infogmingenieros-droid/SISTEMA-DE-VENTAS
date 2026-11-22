"""Proyectos, sus clientes y ubicación, contratos y documentos de contrato (migración 009)."""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CHAR,
    Date,
    DateTime,
    FetchedValue,
    ForeignKey,
    Integer,
    Numeric,
    SmallInteger,
    String,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class Proyecto(Base):
    __tablename__ = "proyectos"

    id_proyecto: Mapped[int] = mapped_column("IdProyecto", Integer, primary_key=True)
    nombre: Mapped[str] = mapped_column("Nombre", String(5000))
    id_linea_servicio: Mapped[int | None] = mapped_column(
        "IdLineaServicio",
        SmallInteger,
        ForeignKey("cat_linea_servicio.IdLineaServicio"),
    )
    # OBSOLETA: texto libre heredado (la usan procedimientos de consulta heredados).
    servicio: Mapped[str | None] = mapped_column("Servicio", String(5000))


class ProyectoContratante(Base):
    __tablename__ = "proyectoxcontratante"

    id_proyecto_contratante: Mapped[int] = mapped_column(
        "IdProyectoxContratante", Integer, primary_key=True
    )
    id_proyecto: Mapped[int] = mapped_column("IdProyecto", ForeignKey("proyectos.IdProyecto"))
    id_contratante: Mapped[int] = mapped_column(
        "IdContratante", ForeignKey("contratantes.IdContratante")
    )


class ProyectoUbicacion(Base):
    __tablename__ = "proyecto_ubicacion"

    id_proyecto: Mapped[int] = mapped_column(
        "IdProyecto", ForeignKey("proyectos.IdProyecto"), primary_key=True
    )
    codigo_ubigeo: Mapped[str] = mapped_column("CodigoUbigeo", String(6), primary_key=True)


class Contrato(Base):
    __tablename__ = "contratosdeproyectos"

    id_contrato: Mapped[int] = mapped_column("IdContratoProyecto", Integer, primary_key=True)
    id_proyecto: Mapped[int] = mapped_column("IdProyecto", ForeignKey("proyectos.IdProyecto"))
    numero_documento: Mapped[str | None] = mapped_column("NroDocumentoProyecto", String(150))
    objeto: Mapped[str | None] = mapped_column("ObjetoContrato", String(2000))
    fecha_suscripcion: Mapped[date | None] = mapped_column("FechaSuscripcion", Date)
    id_contratante: Mapped[int] = mapped_column(
        "IdContratante1", ForeignKey("contratantes.IdContratante")
    )
    fecha_inicio: Mapped[date | None] = mapped_column("FechaInicio", Date)
    fecha_fin: Mapped[date | None] = mapped_column("FechaFin", Date)
    importe_total: Mapped[Decimal | None] = mapped_column("ImporteTotal", Numeric(18, 2))
    variacion_importe: Mapped[Decimal | None] = mapped_column("VariacionImporte", Numeric(18, 2))
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3))
    nombre_consorcio: Mapped[str | None] = mapped_column("NombreConsorcio", String(200))
    porcentaje_participacion: Mapped[Decimal | None] = mapped_column(
        "PorcentajeParticipacion", Numeric(5, 2)
    )
    estado: Mapped[str] = mapped_column("Estado", CHAR(1), default="A")
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    id_contrato_padre: Mapped[int | None] = mapped_column(
        "IdContratoPadre", ForeignKey("contratosdeproyectos.IdContratoProyecto")
    )
    tipo_contrato: Mapped[str] = mapped_column("TipoContrato", String(20))
    fecha_registro: Mapped[datetime] = mapped_column(
        "FechaRegistro", DateTime(), server_default=FetchedValue()
    )
    fecha_actualizacion: Mapped[datetime] = mapped_column(
        "FechaActualizacion",
        DateTime(),
        server_default=FetchedValue(),
        server_onupdate=FetchedValue(),
    )


class ContratoDocumento(Base):
    __tablename__ = "contratodocumentos"

    id_documento: Mapped[int] = mapped_column("IdContratoDocumento", Integer, primary_key=True)
    id_contrato: Mapped[int] = mapped_column(
        "IdContratoProyecto", ForeignKey("contratosdeproyectos.IdContratoProyecto")
    )
    tipo_documento: Mapped[str] = mapped_column("TipoDocumento", String(20))
    numero_documento: Mapped[str | None] = mapped_column("NumeroDocumento", String(150))
    fecha_documento: Mapped[date | None] = mapped_column("FechaDocumento", Date)
    hipervinculo: Mapped[str | None] = mapped_column("Hipervinculo", String(1000))
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    estado: Mapped[str] = mapped_column("Estado", CHAR(1), default="A")
    fecha_registro: Mapped[datetime] = mapped_column(
        "FechaRegistro", DateTime(), server_default=FetchedValue()
    )
