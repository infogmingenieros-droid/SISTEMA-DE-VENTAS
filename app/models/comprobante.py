"""Comprobantes, tipos y conceptos.

Mapeo parcial de tablas heredadas para consulta. Las altas de comprobantes llegan con la
fase de facturación (servicios con transacción, numeración y auditoría).
"""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CHAR,
    Computed,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    SmallInteger,
    String,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

# TIPO DE COMPROBANTE


class TipoComprobante(Base):
    __tablename__ = "tiposcomprobante"

    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante",
        Integer,
        primary_key=True,
    )

    codigo_sunat: Mapped[str] = mapped_column(
        "CodigoSunat",
        String(2),
    )

    descripcion: Mapped[str] = mapped_column(
        "Descripcion",
        String(100),
    )


# COMPROBANTE


class Comprobante(Base):
    __tablename__ = "comprobantespago"

    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante",
        Integer,
        primary_key=True,
    )

    id_tipo_comprobante: Mapped[int] = mapped_column(
        "IdTipoComprobante",
        ForeignKey("tiposcomprobante.IdTipoComprobante"),
    )

    id_empresa_emisora: Mapped[int | None] = mapped_column(
        "IdEmpresaEmisora",
        Integer,
        nullable=True,
    )

    id_contratante: Mapped[int] = mapped_column(
        "IdContratante",
        ForeignKey("contratantes.IdContratante"),
    )

    # Copia de los datos del adquirente al emitir (NULL en el histórico).
    cliente_tipo_documento: Mapped[str | None] = mapped_column("ClienteTipoDocumento", CHAR(1))
    cliente_numero_documento: Mapped[str | None] = mapped_column(
        "ClienteNumeroDocumento", String(20)
    )
    cliente_razon_social: Mapped[str | None] = mapped_column("ClienteRazonSocial", String(200))
    cliente_direccion: Mapped[str | None] = mapped_column("ClienteDireccion", String(300))

    id_direccion: Mapped[int | None] = mapped_column(
        "IdDireccion",
        Integer,
        nullable=True,
    )

    id_proyecto: Mapped[int | None] = mapped_column(
        "IdProyecto",
        ForeignKey("proyectos.IdProyecto"),
        nullable=True,
    )

    id_contrato_proyecto: Mapped[int | None] = mapped_column(
        "IdContratoProyecto",
        ForeignKey("contratosdeproyectos.IdContratoProyecto"),
        nullable=True,
    )

    tipo_operacion: Mapped[str | None] = mapped_column(
        "TipoOperacion",
        CHAR(4),
        nullable=True,
    )

    serie: Mapped[str] = mapped_column(
        "Serie",
        String(4),
    )

    correlativo: Mapped[int] = mapped_column(
        "Correlativo",
        Integer,
    )

    fecha_emision: Mapped[date] = mapped_column(
        "FechaEmision",
        Date,
    )

    valor_venta: Mapped[Decimal] = mapped_column(
        "ValorVenta",
        Numeric(18, 2),
    )

    tasa_igv: Mapped[Decimal] = mapped_column(
        "TasaIGV",
        Numeric(5, 2),
    )

    igv: Mapped[Decimal | None] = mapped_column(
        "IGV",
        Numeric(18, 2),
        Computed(
            "ROUND(ValorVenta * TasaIGV / 100, 2)",
            persisted=True,
        ),
    )

    total: Mapped[Decimal | None] = mapped_column(
        "Total",
        Numeric(18, 2),
        Computed(
            "ROUND(ValorVenta + ROUND(ValorVenta * TasaIGV / 100, 2), 2)",
            persisted=True,
        ),
    )

    moneda: Mapped[str] = mapped_column(
        "Moneda",
        CHAR(3),
    )

    tipo_cambio: Mapped[Decimal | None] = mapped_column("TipoCambio", Numeric(10, 4))
    condicion_pago: Mapped[str | None] = mapped_column("CondicionPago", String(10))
    observacion: Mapped[str | None] = mapped_column("Observacion", String(1000))
    hipervinculo_pdf: Mapped[str | None] = mapped_column("HipervinculoComprobante", String(1000))
    hipervinculo_xml: Mapped[str | None] = mapped_column("HipervinculoXml", String(1000))
    hipervinculo_cdr: Mapped[str | None] = mapped_column("HipervinculoCdr", String(1000))
    emitido_por: Mapped[int | None] = mapped_column(
        "EmitidoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    emitido_en: Mapped[datetime | None] = mapped_column("EmitidoEn", DateTime())


class ComprobanteCuota(Base):
    __tablename__ = "comprobante_cuota"

    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante", ForeignKey("comprobantespago.IdComprobante"), primary_key=True
    )
    numero: Mapped[int] = mapped_column("NumeroCuota", SmallInteger, primary_key=True)
    vencimiento: Mapped[date] = mapped_column("FechaVencimiento", Date)
    monto: Mapped[Decimal] = mapped_column("Monto", Numeric(18, 2))


# CONCEPTOS DEL COMPROBANTE


class ComprobanteConcepto(Base):
    __tablename__ = "comprobanteconceptos"

    id_comprobante_concepto: Mapped[int] = mapped_column(
        "IdComprobanteConcepto",
        Integer,
        primary_key=True,
    )

    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante",
        ForeignKey("comprobantespago.IdComprobante"),
    )

    orden_detalle: Mapped[int] = mapped_column(
        "OrdenDetalle",
        SmallInteger,
    )

    id_tipo_entregable: Mapped[int | None] = mapped_column(
        "IdTipoEntregable",
        ForeignKey("cat_tipo_entregable.IdTipoEntregable"),
        nullable=True,
    )

    clasificacion_servicio: Mapped[str | None] = mapped_column(
        "ClasificacionServicio",
        String(150),
        nullable=True,
    )

    descripcion: Mapped[str] = mapped_column(
        "Descripcion",
        String(2000),
    )

    cantidad: Mapped[Decimal | None] = mapped_column(
        "Cantidad",
        Numeric(18, 6),
        nullable=True,
    )

    unidad_medida: Mapped[str | None] = mapped_column(
        "UnidadMedida",
        String(10),
        nullable=True,
    )

    valor_unitario: Mapped[Decimal | None] = mapped_column(
        "ValorUnitario",
        Numeric(18, 6),
        nullable=True,
    )

    importe: Mapped[Decimal | None] = mapped_column(
        "Importe",
        Numeric(18, 2),
        Computed(
            "ROUND(Cantidad * ValorUnitario, 2)",
            persisted=True,
        ),
    )
