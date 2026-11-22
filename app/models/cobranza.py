"""Depósitos bancarios recibidos y su aplicación a facturas (tablas heredadas de ventas).

Mapeo para consulta: el registro de cobranzas llega con la fase de cobranzas.
"""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import CHAR, Date, DateTime, ForeignKey, Integer, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class DepositoBancoDB(Base):
    __tablename__ = "depositosbanco"

    id_deposito: Mapped[int] = mapped_column("IdDepositoBancario", Integer, primary_key=True)
    id_banco: Mapped[int | None] = mapped_column("IdBanco", Integer)
    id_cuenta_empresa: Mapped[int | None] = mapped_column(
        "IdCuentaEmpresa", ForeignKey("tes_cuenta_empresa.IdCuentaEmpresa")
    )
    fecha_abono: Mapped[date | None] = mapped_column("FechaAbono", Date)
    monto_total: Mapped[Decimal] = mapped_column("MontoTotalDepositado", Numeric(18, 2))
    moneda: Mapped[str] = mapped_column("Moneda", CHAR(3))
    tipo_cambio: Mapped[Decimal | None] = mapped_column("TipoCambio", Numeric(12, 6))
    numero_operacion: Mapped[str | None] = mapped_column("NumeroOperacion", String(100))
    canal: Mapped[str | None] = mapped_column("Canal", String(20))
    depositado_por: Mapped[str | None] = mapped_column("DepositadoPor", String(150))
    hipervinculo_voucher: Mapped[str | None] = mapped_column("HipervinculoVoucher", String(1000))
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    registrado_por: Mapped[int | None] = mapped_column(
        "RegistradoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    registrado_en: Mapped[datetime | None] = mapped_column("RegistradoEn", DateTime())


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
        "MontoConsumidoDeposito", Numeric(18, 2)
    )
    tipo_cambio_aplicado: Mapped[Decimal | None] = mapped_column(
        "TipoCambioAplicado", Numeric(12, 6)
    )
