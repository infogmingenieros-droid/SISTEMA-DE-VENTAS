"""Cobranzas: depósitos bancarios, su aplicación a facturas y los ajustes de saldo.

Tablas heredadas de ventas, ampliadas por las migraciones 005 y 014.
"""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CHAR,
    BigInteger,
    Computed,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class DepositoBancoDB(Base):
    __tablename__ = "depositosbanco"

    id_deposito: Mapped[int] = mapped_column("IdDepositoBancario", Integer, primary_key=True)
    id_banco: Mapped[int] = mapped_column("IdBanco", ForeignKey("bancos.IdBanco"))
    id_cuenta_empresa: Mapped[int | None] = mapped_column(
        "IdCuentaEmpresa", ForeignKey("tes_cuenta_empresa.IdCuentaEmpresa")
    )
    fecha_abono: Mapped[date] = mapped_column("FechaAbono", Date)
    monto_total: Mapped[Decimal] = mapped_column("MontoTotalDepositado", Numeric(18, 2))
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3))
    tipo_cambio: Mapped[Decimal | None] = mapped_column("TipoCambio", Numeric(12, 6))
    numero_operacion: Mapped[str | None] = mapped_column("NumeroOperacion", String(100))
    canal: Mapped[str | None] = mapped_column("Canal", String(20))
    depositado_por: Mapped[str | None] = mapped_column("DepositadoPor", String(150))
    hipervinculo_voucher: Mapped[str | None] = mapped_column("HipervinculoVoucher", String(1000))
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    estado: Mapped[str] = mapped_column("Estado", String(10), default="VIGENTE")
    motivo_anulacion: Mapped[str | None] = mapped_column("MotivoAnulacion", String(500))
    registrado_por: Mapped[int | None] = mapped_column(
        "RegistradoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    registrado_en: Mapped[datetime | None] = mapped_column("RegistradoEn", DateTime())
    anulado_por: Mapped[int | None] = mapped_column(
        "AnuladoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    anulado_en: Mapped[datetime | None] = mapped_column("AnuladoEn", DateTime())
    operacion_vigente: Mapped[str | None] = mapped_column(
        "OperacionVigente",
        String(100),
        Computed("CASE WHEN Estado = 'VIGENTE' THEN NumeroOperacion END", persisted=True),
    )


class PagoFacturaDB(Base):
    __tablename__ = "pagosfactura"

    id_pago: Mapped[int] = mapped_column("IdPagoFactura", Integer, primary_key=True)
    id_deposito: Mapped[int] = mapped_column(
        "IdDepositoBancario", ForeignKey("depositosbanco.IdDepositoBancario")
    )
    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante", ForeignKey("comprobantespago.IdComprobante")
    )
    monto_aplicado: Mapped[Decimal] = mapped_column(
        "MontoAplicado", Numeric(18, 2), comment="En la moneda del comprobante"
    )
    monto_consumido: Mapped[Decimal | None] = mapped_column(
        "MontoConsumidoDeposito", Numeric(18, 2), comment="En la moneda del depósito"
    )
    tipo_cambio_aplicado: Mapped[Decimal | None] = mapped_column(
        "TipoCambioAplicado", Numeric(12, 6)
    )
    aplicado_por: Mapped[int | None] = mapped_column(
        "AplicadoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    aplicado_en: Mapped[datetime | None] = mapped_column("AplicadoEn", DateTime())


class AjusteSaldoDB(Base):
    """Ajuste de saldo de una factura (tabla heredada `regularizacionesfactura`)."""

    __tablename__ = "regularizacionesfactura"

    id_ajuste: Mapped[int] = mapped_column("IdRegularizacion", BigInteger, primary_key=True)
    id_comprobante: Mapped[int] = mapped_column(
        "IdComprobante", ForeignKey("comprobantespago.IdComprobante")
    )
    tipo: Mapped[str] = mapped_column("TipoRegularizacion", String(30))
    naturaleza: Mapped[str] = mapped_column("Naturaleza", String(10))
    monto: Mapped[Decimal] = mapped_column("MontoRegularizado", Numeric(18, 2))
    fecha: Mapped[date | None] = mapped_column("FechaRegularizacion", Date)
    hipervinculo_documento: Mapped[str | None] = mapped_column(
        "HipervinculoDocumento", String(1000)
    )
    observacion: Mapped[str | None] = mapped_column("Observacion", String(1000))
    estado: Mapped[str] = mapped_column("Estado", String(20))
    solicitado_por: Mapped[int | None] = mapped_column(
        "SolicitadoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    solicitado_en: Mapped[datetime | None] = mapped_column("SolicitadoEn", DateTime())
    resuelto_por: Mapped[int | None] = mapped_column(
        "ResueltoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    resuelto_en: Mapped[datetime | None] = mapped_column("ResueltoEn", DateTime())
    motivo_rechazo: Mapped[str | None] = mapped_column("MotivoRechazo", String(500))
    anulado_por: Mapped[int | None] = mapped_column(
        "AnuladoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    anulado_en: Mapped[datetime | None] = mapped_column("AnuladoEn", DateTime())
    motivo_anulacion: Mapped[str | None] = mapped_column("MotivoAnulacion", String(500))
