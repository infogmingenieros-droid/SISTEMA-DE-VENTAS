"""Migración 014 (cobranzas): reglas protegidas por la base."""

from datetime import date, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from tests.integracion import fabricas as f

MANANA = hoy_peru() + timedelta(days=1)


def _rechazo(db: Session, sql: str, **parametros: object) -> str:
    with pytest.raises(DBAPIError) as error, db.begin_nested():
        db.execute(text(sql), parametros)
    return str(error.value.orig.args[1])  # type: ignore[union-attr]


def _signal(db: Session, sql: str, **parametros: object) -> str:
    with pytest.raises(OperationalError) as error, db.begin_nested():
        db.execute(text(sql), parametros)
    codigo, mensaje = error.value.orig.args  # type: ignore[union-attr]
    assert codigo == 1644
    return str(mensaje)


def _usuario(db: Session) -> int:
    return f.crear_usuario(db)[0]


ANULAR = (
    "UPDATE depositosbanco SET Estado = 'ANULADO', MotivoAnulacion = 'Prueba', "
    "AnuladoPor = :u, AnuladoEn = NOW() WHERE IdDepositoBancario = :d"
)


# ----------------------------------------------------------------------------- depósitos


def test_deposito_nuevo_vigente_y_sin_fecha_futura(db: Session) -> None:
    sql = (
        "INSERT INTO depositosbanco (IdBanco, FechaAbono, MontoTotalDepositado, Moneda, Estado) "
        "VALUES (1, :f, 100, 'PEN', :e)"
    )

    assert "se registra vigente" in _signal(db, sql, f=date(2026, 2, 1), e="ANULADO")
    assert "no puede ser futura" in _signal(db, sql, f=MANANA, e="VIGENTE")
    assert "cannot be null" in _rechazo(db, sql, f=None, e="VIGENTE")


def test_anulacion_de_depositos(db: Session) -> None:
    usuario = _usuario(db)
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    con_pago = f.registrar_pago(db, factura, monto=Decimal("10.00"), fecha=date(2026, 2, 1))
    conciliado = f.crear_deposito_historico(db, monto=Decimal("5.00"), fecha=date(2026, 2, 1))
    cuenta = f.crear_cuenta_empresa(db)
    db.execute(
        text(
            "INSERT INTO tes_movimiento_bancario (IdCuentaEmpresa, FechaOperacion, "
            "NumeroOperacion, Descripcion, Monto, IdDepositoBancario, Estado, ImportadoPor) "
            "VALUES (:c, '2026-02-01', '1', 'ABONO', 5, :d, 'CONCILIADO', :u)"
        ),
        {"c": cuenta, "d": conciliado, "u": usuario},
    )
    libre = f.crear_deposito_historico(db, monto=Decimal("7.00"), fecha=date(2026, 2, 1))

    assert "pagos aplicados" in _signal(db, ANULAR, u=usuario, d=con_pago)
    assert "conciliado" in _signal(db, ANULAR, u=usuario, d=conciliado)
    sin_motivo = "UPDATE depositosbanco SET Estado = 'ANULADO' WHERE IdDepositoBancario = :d"
    assert "chk_depositosbanco_anulacion" in _rechazo(db, sin_motivo, d=libre)
    db.execute(text(ANULAR), {"u": usuario, "d": libre})
    assert "anulado no se modifica" in _signal(
        db, "UPDATE depositosbanco SET Observacion = 'x' WHERE IdDepositoBancario = :d", d=libre
    )
    pago = (
        "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
        "VALUES (:d, :c, 1)"
    )
    assert "depósito anulado" in _signal(db, pago, d=libre, c=factura)


def test_numero_de_operacion_unico_entre_vigentes(db: Session) -> None:
    usuario = _usuario(db)
    sql = (
        "INSERT INTO depositosbanco "
        "(IdBanco, FechaAbono, MontoTotalDepositado, Moneda, NumeroOperacion, HipervinculoVoucher) "
        "VALUES (1, '2026-02-01', 100, 'PEN', '777', :v)"
    )
    db.execute(text(sql), {"v": None})
    primero = db.execute(text("SELECT MAX(IdDepositoBancario) FROM depositosbanco")).scalar_one()

    assert "Duplicate" in _rechazo(db, sql, v=None)
    db.execute(text(ANULAR), {"u": usuario, "d": primero})
    db.execute(text(sql), {"v": "https://drive.google.com/voucher"})
    assert "chk_depositosbanco_voucher" in _rechazo(
        db, sql.replace("'777'", "'778'"), v="http://inseguro"
    )


def test_pago_a_factura_anulada(db: Session) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=nota, id_factura=factura)
    deposito = f.crear_deposito_historico(db, monto=Decimal("10.00"), fecha=date(2026, 2, 1))
    pago = (
        "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
        "VALUES (:d, :c, 1)"
    )

    assert "factura anulada" in _signal(db, pago, d=deposito, c=factura)


# ----------------------------------------------------------------------------- ajustes


AJUSTE = (
    "INSERT INTO regularizacionesfactura (IdComprobante, TipoRegularizacion, Naturaleza, "
    "MontoRegularizado, FechaRegularizacion, Estado) VALUES (:c, :t, :n, 1, :f, :e)"
)


def test_ajustes_solo_de_facturas_y_con_fechas_validas(db: Session) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")

    def signal(**cambios: object) -> str:
        parametros = {
            "c": factura,
            "t": "REDONDEO",
            "n": "FALTANTE",
            "f": date(2026, 2, 1),
            "e": "PENDIENTE",
            **cambios,
        }
        return _signal(db, AJUSTE, **parametros)

    assert "Solo una factura" in signal(c=nota)
    assert "anterior a la emisión" in signal(f=date(2026, 1, 14))
    assert "no puede ser futura" in signal(f=MANANA)
    assert "pendiente o aprobado" in signal(e="RECHAZADA")
    for columna, valor in (("t", "AJUSTE"), ("n", "OTRA")):
        parametros = {
            "c": factura,
            "t": "REDONDEO",
            "n": "FALTANTE",
            "f": date(2026, 2, 1),
            "e": "PENDIENTE",
            columna: valor,
        }
        assert "Check constraint" in _rechazo(db, AJUSTE, **parametros)


def test_ciclo_de_vida_del_ajuste(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    pendiente = f.crear_ajuste(db, factura, monto=Decimal("1.00"), estado="PENDIENTE")
    aprobado = f.crear_ajuste(db, factura, monto=Decimal("1.00"))

    monto = "UPDATE regularizacionesfactura SET MontoRegularizado = 2 WHERE IdRegularizacion = :a"
    anular = (
        "UPDATE regularizacionesfactura SET Estado = 'ANULADA', MotivoAnulacion = 'x', "
        "AnuladoEn = NOW() WHERE IdRegularizacion = :a"
    )
    observacion = "UPDATE regularizacionesfactura SET Observacion = 'x' WHERE IdRegularizacion = :a"

    assert "no se modifican" in _signal(db, monto, a=aprobado)
    assert "no permitido" in _signal(db, anular, a=pendiente)
    assert "chk_regularizacion_rechazo" in _rechazo(
        db,
        "UPDATE regularizacionesfactura SET Estado = 'RECHAZADA', ResueltoEn = NOW() "
        "WHERE IdRegularizacion = :a",
        a=pendiente,
    )
    db.execute(
        text(
            "UPDATE regularizacionesfactura SET Estado = 'RECHAZADA', MotivoRechazo = 'No', "
            "ResueltoEn = NOW() WHERE IdRegularizacion = :a"
        ),
        {"a": pendiente},
    )
    assert "rechazado o anulado no se modifica" in _signal(db, observacion, a=pendiente)
    assert "no puede ser futura" in _signal(
        db,
        "UPDATE regularizacionesfactura SET FechaRegularizacion = :f WHERE IdRegularizacion = :a",
        f=MANANA,
        a=aprobado,
    )


# ----------------------------------------------------------------------------- estados de cuenta


def test_reglas_del_estado_de_cuenta(db: Session) -> None:
    usuario = _usuario(db)
    cuenta = f.crear_cuenta_empresa(db)
    sql = (
        "INSERT INTO tes_movimiento_bancario (IdCuentaEmpresa, FechaOperacion, NumeroOperacion, "
        "Descripcion, Monto, IdDepositoBancario, Estado, Observacion, ImportadoPor) "
        "VALUES (:c, '2026-02-01', :op, 'ABONO', :m, NULL, :e, :o, :u)"
    )

    def rechazo(**cambios: object) -> str:
        parametros = {"c": cuenta, "op": "1", "m": 10, "e": "PENDIENTE", "o": None, "u": usuario}
        return _rechazo(db, sql, **{**parametros, **cambios})

    assert "ck_tes_movimiento_bancario_conciliado" in rechazo(e="CONCILIADO")
    assert "ck_tes_movimiento_bancario_no_cobranza" in rechazo(e="NO_COBRANZA")
    assert "ck_tes_movimiento_bancario_monto" in rechazo(m=0)
    assert "ck_tes_movimiento_bancario_textos" in rechazo(op=" ")
    db.execute(
        text(sql), {"c": cuenta, "op": "1", "m": 10, "e": "PENDIENTE", "o": None, "u": usuario}
    )
    assert "Duplicate" in rechazo()
