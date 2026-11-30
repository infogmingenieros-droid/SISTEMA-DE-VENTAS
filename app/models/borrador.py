"""Borradores de comprobantes (migración 011). Espejo de la migración."""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import CHAR, Date, DateTime, ForeignKey, Integer, Numeric, SmallInteger, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc


class BorradorDB(Base):
    __tablename__ = "fac_borrador"

    id_borrador: Mapped[int] = mapped_column("IdBorrador", Integer, primary_key=True)
    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante", ForeignKey("tiposcomprobante.IdTipoComprobante")
    )
    estado: Mapped[str] = mapped_column("Estado", String(10), default="BORRADOR")
    id_contratante: Mapped[int] = mapped_column(
        "IdContratante", ForeignKey("contratantes.IdContratante")
    )
    id_direccion: Mapped[int | None] = mapped_column("IdDireccion", Integer)
    id_proyecto: Mapped[int | None] = mapped_column("IdProyecto", Integer)
    id_contrato: Mapped[int | None] = mapped_column(
        "IdContratoProyecto", ForeignKey("contratosdeproyectos.IdContratoProyecto")
    )
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3), default="PEN")
    tipo_cambio: Mapped[Decimal | None] = mapped_column("TipoCambio", Numeric(10, 4))
    condicion_pago: Mapped[str | None] = mapped_column("CondicionPago", String(10))
    codigo_detraccion: Mapped[str | None] = mapped_column("CodigoDetraccion", CHAR(3))
    observacion: Mapped[str | None] = mapped_column("Observacion", String(1000))
    codigo_tipo_nota: Mapped[str | None] = mapped_column("CodigoTipoNota", CHAR(2))
    motivo_nota: Mapped[str | None] = mapped_column("MotivoNota", String(1000))
    sustento_multiple: Mapped[str | None] = mapped_column("SustentoMultiple", String(500))
    id_comprobante: Mapped[int | None] = mapped_column(
        "IdComprobante", ForeignKey("comprobantespago.IdComprobante")
    )
    id_comprobante_corregido: Mapped[int | None] = mapped_column(
        "IdComprobanteCorregido", ForeignKey("comprobantespago.IdComprobante")
    )
    motivo_correccion: Mapped[str | None] = mapped_column("MotivoCorreccion", String(500))
    creado_por: Mapped[int] = mapped_column("CreadoPor", ForeignKey("iam_usuario.IdUsuario"))
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", DateTime(), default=ahora_utc)
    actualizado_por: Mapped[int | None] = mapped_column(
        "ActualizadoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    actualizado_en: Mapped[datetime | None] = mapped_column("ActualizadoEn", DateTime())
    cerrado_por: Mapped[int | None] = mapped_column(
        "CerradoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    cerrado_en: Mapped[datetime | None] = mapped_column("CerradoEn", DateTime())
    motivo_descarte: Mapped[str | None] = mapped_column("MotivoDescarte", String(500))


class BorradorConceptoDB(Base):
    __tablename__ = "fac_borrador_concepto"

    id_borrador: Mapped[int] = mapped_column(
        "IdBorrador", ForeignKey("fac_borrador.IdBorrador"), primary_key=True
    )
    orden: Mapped[int] = mapped_column("Orden", SmallInteger, primary_key=True)
    id_tipo_entregable: Mapped[int | None] = mapped_column(
        "IdTipoEntregable", ForeignKey("cat_tipo_entregable.IdTipoEntregable")
    )
    descripcion: Mapped[str] = mapped_column("Descripcion", String(2000))
    cantidad: Mapped[Decimal] = mapped_column("Cantidad", Numeric(18, 6))
    unidad_medida: Mapped[str] = mapped_column("UnidadMedida", String(3), default="ZZ")
    valor_unitario: Mapped[Decimal] = mapped_column("ValorUnitario", Numeric(18, 6))


class BorradorCuotaDB(Base):
    __tablename__ = "fac_borrador_cuota"

    id_borrador: Mapped[int] = mapped_column(
        "IdBorrador", ForeignKey("fac_borrador.IdBorrador"), primary_key=True
    )
    numero: Mapped[int] = mapped_column("NumeroCuota", SmallInteger, primary_key=True)
    vencimiento: Mapped[date] = mapped_column("FechaVencimiento", Date)
    monto: Mapped[Decimal] = mapped_column("Monto", Numeric(18, 2))


class BorradorReferenciaDB(Base):
    __tablename__ = "fac_borrador_referencia"

    id_borrador: Mapped[int] = mapped_column(
        "IdBorrador", ForeignKey("fac_borrador.IdBorrador"), primary_key=True
    )
    id_factura: Mapped[int] = mapped_column(
        "IdComprobanteFactura", ForeignKey("comprobantespago.IdComprobante"), primary_key=True
    )
    monto_afectado: Mapped[Decimal | None] = mapped_column("MontoAfectado", Numeric(18, 2))
