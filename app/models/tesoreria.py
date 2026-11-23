"""Cuentas bancarias de la empresa y extractos para conciliar (migraciones 005, 013 y 014)."""

from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CHAR,
    BigInteger,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
)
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


class MovimientoDetraccionDB(Base):
    __tablename__ = "tes_movimiento_detraccion"

    id_movimiento: Mapped[int] = mapped_column("IdMovimiento", BigInteger, primary_key=True)
    id_cuenta_empresa: Mapped[int | None] = mapped_column(
        "IdCuentaEmpresa", ForeignKey("tes_cuenta_empresa.IdCuentaEmpresa")
    )
    numero_constancia: Mapped[str] = mapped_column("NumeroConstancia", String(100))
    fecha_deposito: Mapped[date] = mapped_column("FechaDeposito", Date)
    monto: Mapped[Decimal] = mapped_column("Monto", Numeric(18, 2))
    ruc_depositante: Mapped[str | None] = mapped_column("RucDepositante", CHAR(11))
    codigo_bien_servicio: Mapped[str | None] = mapped_column("CodigoBienServicio", CHAR(3))
    periodo_tributario: Mapped[str | None] = mapped_column("PeriodoTributario", CHAR(6))
    serie_comprobante: Mapped[str | None] = mapped_column("SerieComprobante", String(4))
    numero_comprobante: Mapped[int | None] = mapped_column("NumeroComprobante", Integer)
    id_detraccion: Mapped[int | None] = mapped_column(
        "IdDetraccion", ForeignKey("detracciones.IdDetraccion")
    )
    estado: Mapped[str] = mapped_column("Estado", String(10), default="PENDIENTE")
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    importado_por: Mapped[int] = mapped_column("ImportadoPor", ForeignKey("iam_usuario.IdUsuario"))
    importado_en: Mapped[datetime] = mapped_column("ImportadoEn", DateTime(), default=ahora_utc)
    conciliado_por: Mapped[int | None] = mapped_column(
        "ConciliadoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    conciliado_en: Mapped[datetime | None] = mapped_column("ConciliadoEn", DateTime())


class MovimientoBancarioDB(Base):
    __tablename__ = "tes_movimiento_bancario"

    id_movimiento: Mapped[int] = mapped_column("IdMovimiento", BigInteger, primary_key=True)
    id_cuenta_empresa: Mapped[int] = mapped_column(
        "IdCuentaEmpresa", ForeignKey("tes_cuenta_empresa.IdCuentaEmpresa")
    )
    fecha_operacion: Mapped[date] = mapped_column("FechaOperacion", Date)
    numero_operacion: Mapped[str] = mapped_column("NumeroOperacion", String(100))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(250))
    referencia: Mapped[str | None] = mapped_column("Referencia", String(150))
    monto: Mapped[Decimal] = mapped_column("Monto", Numeric(18, 2))
    id_deposito: Mapped[int | None] = mapped_column(
        "IdDepositoBancario", ForeignKey("depositosbanco.IdDepositoBancario")
    )
    estado: Mapped[str] = mapped_column("Estado", String(12), default="PENDIENTE")
    observacion: Mapped[str | None] = mapped_column("Observacion", String(500))
    importado_por: Mapped[int] = mapped_column("ImportadoPor", ForeignKey("iam_usuario.IdUsuario"))
    importado_en: Mapped[datetime] = mapped_column("ImportadoEn", DateTime(), default=ahora_utc)
    conciliado_por: Mapped[int | None] = mapped_column(
        "ConciliadoPor", ForeignKey("iam_usuario.IdUsuario")
    )
    conciliado_en: Mapped[datetime | None] = mapped_column("ConciliadoEn", DateTime())
