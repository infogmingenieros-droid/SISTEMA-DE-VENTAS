"""Migraciones 012 (nota tipo 13) y 013 (detracciones): reglas protegidas por la base."""

from datetime import date, timedelta

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from tests.integracion import fabricas as f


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


# ----------------------------------------------------------------------------- 012


def _nota(db: Session, cliente: int, codigo: str) -> int:
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=0)  # type: ignore[arg-type]
    db.execute(
        text(
            "INSERT INTO notascredito "
            "(IdComprobanteNC, CodigoTipoNota, TipoAfectacion, AfectaSaldo) "
            "VALUES (:nc, :c, 'AJUSTE', 0)"
        ),
        {"nc": nc, "c": codigo},
    )
    return nc


def test_cuotas_solo_en_notas_tipo_13(db: Session) -> None:
    cliente = f.crear_cliente(db)
    ajuste = _nota(db, cliente, "13")
    descuento = _nota(db, cliente, "04")
    sql = (
        "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
        "VALUES (:c, 1, '2026-12-31', 100)"
    )

    db.execute(text(sql), {"c": ajuste})
    assert "tipo 13" in _signal(db, sql, c=descuento)


def test_nota_13_solo_sobre_facturas_al_credito_y_sin_importe(db: Session) -> None:
    cliente = f.crear_cliente(db)
    contado = f.crear_comprobante(db, id_cliente=cliente)
    credito = f.crear_comprobante(db, id_cliente=cliente)
    db.execute(
        text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
        {"c": credito},
    )
    ajuste = _nota(db, cliente, "13")
    sql = (
        "INSERT INTO notacredito_referencia (IdComprobanteNC, IdComprobanteFactura, MontoAfectado) "
        "VALUES (:nc, :f, :m)"
    )

    assert "al crédito" in _signal(db, sql, nc=ajuste, f=contado, m=0)
    assert "0.00" in _signal(db, sql, nc=ajuste, f=credito, m=10)
    db.execute(text(sql), {"nc": ajuste, "f": credito, "m": 0})


# ----------------------------------------------------------------------------- 013


def test_constancia_unica_y_enlace_https(db: Session) -> None:
    cliente = f.crear_cliente(db)
    f.crear_detraccion(db, f.crear_comprobante(db, id_cliente=cliente), constancia="C-UNICA")
    factura = f.crear_comprobante(db, id_cliente=cliente)

    assert "Duplicate" in _rechazo(
        db,
        "INSERT INTO detracciones (IdComprobante, NumeroConstancia, MontoDetraccion, "
        "MontoDepositado, FechaDetraccion, PorcentajeDetraccion, Estado) "
        "VALUES (:c, 'C-UNICA', 142, 142, '2026-01-20', 12, 'REGISTRADA')",
        c=factura,
    )
    assert "chk_detraccion_enlace" in _rechazo(
        db,
        "INSERT INTO detracciones (IdComprobante, Estado, HipervinculoDetraccion) "
        "VALUES (:c, 'PENDIENTE', 'http://x.pe/c')",
        c=factura,
    )


def test_deposito_coherente_con_el_estado(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))

    assert "chk_detraccion_deposito_segun_estado" in _rechazo(
        db,
        "INSERT INTO detracciones (IdComprobante, NumeroConstancia, MontoDetraccion, "
        "FechaDetraccion, PorcentajeDetraccion, Estado) "
        "VALUES (:c, 'C-1', 142, '2026-01-20', 12, 'REGISTRADA')",
        c=factura,
    )
    assert "chk_detraccion_deposito_segun_estado" in _rechazo(
        db,
        "INSERT INTO detracciones (IdComprobante, MontoDetraccion, MontoDepositado, Estado) "
        "VALUES (:c, 142, 142, 'PENDIENTE')",
        c=factura,
    )


def test_fecha_del_deposito(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db), fecha=date(2026, 3, 1))
    sql = (
        "INSERT INTO detracciones (IdComprobante, NumeroConstancia, MontoDetraccion, "
        "MontoDepositado, FechaDetraccion, PorcentajeDetraccion, Estado) "
        "VALUES (:c, 'C-1', 142, 142, :f, 12, 'REGISTRADA')"
    )

    assert "anterior a la emisión" in _signal(db, sql, c=factura, f=date(2026, 2, 1))
    assert "futura" in _signal(db, sql, c=factura, f=hoy_peru() + timedelta(days=2))


def test_el_historico_con_fecha_erronea_no_bloquea_otras_correcciones(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db), fecha=date(2026, 3, 1))
    f.crear_detraccion(db, factura, fecha_deposito=date(2026, 3, 5))
    # Queda como el histórico: un depósito con fecha anterior a la emisión de su factura.
    db.execute(
        text("UPDATE comprobantespago SET FechaEmision = '2026-03-10' WHERE IdComprobante = :c"),
        {"c": factura},
    )
    sql = "UPDATE detracciones SET {campo} WHERE IdComprobante = :c"

    # Corregir otro dato no exige corregir la fecha...
    db.execute(text(sql.format(campo="Observacion = 'Revisada'")), {"c": factura})
    # ...pero cambiar la fecha sí la valida.
    assert "anterior a la emisión" in _signal(
        db, sql.format(campo="FechaDetraccion = '2026-03-06'"), c=factura
    )


def test_movimientos_del_extracto(db: Session) -> None:
    id_usuario, _ = f.crear_usuario(db)
    sql = (
        "INSERT INTO tes_movimiento_detraccion (NumeroConstancia, FechaDeposito, Monto, "
        "RucDepositante, Estado, IdDetraccion, ImportadoPor, SerieComprobante, NumeroComprobante) "
        "VALUES (:n, '2026-01-20', 142, :ruc, :e, NULL, :u, :serie, :numero)"
    )
    base = {"u": id_usuario, "ruc": None, "serie": None, "numero": None}

    db.execute(text(sql), {**base, "n": "M-1", "e": "PENDIENTE"})
    assert "Duplicate" in _rechazo(db, sql, **base, n="M-1", e="PENDIENTE")
    assert "ck_tes_movimiento_detraccion_conciliado" in _rechazo(
        db, sql, **base, n="M-2", e="CONCILIADO"
    )
    assert "ck_tes_movimiento_detraccion_ruc" in _rechazo(
        db, sql, **{**base, "ruc": "123"}, n="M-3", e="PENDIENTE"
    )
    assert "ck_tes_movimiento_detraccion_comprobante" in _rechazo(
        db, sql, **{**base, "serie": "E001"}, n="M-4", e="PENDIENTE"
    )


def test_feriados_sembrados(db: Session) -> None:
    por_anio = dict(
        db.execute(text("SELECT YEAR(Fecha), COUNT(*) FROM par_feriado GROUP BY YEAR(Fecha)"))
        .tuples()
        .all()
    )

    assert por_anio == {2024: 16, 2025: 16, 2026: 16, 2027: 16}
