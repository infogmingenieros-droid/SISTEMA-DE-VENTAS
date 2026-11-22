"""Migraciones 010 (variación de adendas) y 011 (facturación): reglas en la base."""

from datetime import date

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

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


def test_importe_y_variacion_segun_el_tipo_de_contrato(db: Session) -> None:
    cliente = f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente)
    sql = (
        "INSERT INTO contratosdeproyectos (IdProyecto, NroDocumentoProyecto, IdContratante1, "
        "ImporteTotal, VariacionImporte, TipoContrato, IdContratoPadre) "
        "VALUES (:p, :n, :c, :importe, :variacion, :tipo, :padre)"
    )
    base = {"p": proyecto, "c": cliente}
    principal = {"importe": 1000, "variacion": None, "tipo": "PRINCIPAL", "padre": None}
    db.execute(text(sql), {**base, "n": "P", **principal})
    padre = db.execute(text("SELECT MAX(IdContratoProyecto) FROM contratosdeproyectos")).scalar()

    assert "chk_contrato_variacion_segun_tipo" in _rechazo(
        db, sql, **base, n="P2", importe=10, variacion=5, tipo="PRINCIPAL", padre=None
    )
    assert "chk_contrato_importe_segun_tipo" in _rechazo(
        db, sql, **base, n="A1", importe=10, variacion=None, tipo="ADENDA", padre=padre
    )
    adenda = {"importe": None, "variacion": -300, "tipo": "ADENDA", "padre": padre}
    db.execute(text(sql), {**base, "n": "A2", **adenda})


def test_tipo_de_cambio_segun_la_moneda(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    sql = "UPDATE comprobantespago SET {campo} WHERE IdComprobante = :c"

    for campo in ("TipoCambio = 3.75", "Moneda = 'USD'"):
        assert "chk_comprobante_tipocambio_moneda" in _rechazo(
            db, sql.format(campo=campo), c=factura
        )


def test_datos_del_adquirente_completos_y_enlaces_https(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    sql = "UPDATE comprobantespago SET {campo} WHERE IdComprobante = :c"

    assert "chk_comprobante_cliente_completo" in _rechazo(
        db, sql.format(campo="ClienteTipoDocumento = '6'"), c=factura
    )
    assert "chk_comprobante_enlace_xml" in _rechazo(
        db, sql.format(campo="HipervinculoXml = 'http://x.pe/a.xml'"), c=factura
    )


def test_cuotas_solo_en_facturas_al_credito(db: Session) -> None:
    cliente = f.crear_cliente(db)
    contado = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1))
    credito = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1))
    db.execute(
        text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
        {"c": credito},
    )
    sql = (
        "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
        "VALUES (:c, :n, :v, 100)"
    )

    db.execute(text(sql), {"c": credito, "n": 1, "v": date(2026, 4, 1)})
    assert "factura al crédito" in _signal(db, sql, c=contado, n=1, v=date(2026, 4, 1))
    assert "posterior a la fecha de emisión" in _signal(db, sql, c=credito, n=2, v=date(2026, 3, 1))


def test_estados_del_borrador(db: Session) -> None:
    cliente = f.crear_cliente(db)
    id_usuario, _ = f.crear_usuario(db)
    sql = (
        "INSERT INTO fac_borrador (IdTipoComprobante, Estado, IdContratante, CreadoPor, "
        "CerradoEn, MotivoDescarte) VALUES (1, :e, :c, :u, :cerrado, :motivo)"
    )
    base = {"c": cliente, "u": id_usuario}
    cerrado = date(2026, 1, 1)

    db.execute(text(sql), {**base, "e": "BORRADOR", "cerrado": None, "motivo": None})
    casos = [
        ("ck_fac_borrador_emitido", "EMITIDO"),
        ("ck_fac_borrador_descartado", "DESCARTADO"),
        ("ck_fac_borrador_cerrado", "BORRADOR"),
    ]
    for restriccion, estado in casos:
        mensaje = _rechazo(db, sql, **base, e=estado, cerrado=cerrado, motivo=None)
        assert restriccion in mensaje


def test_tipo_de_nota_del_catalogo_09(db: Session) -> None:
    nc = f.crear_comprobante(db, id_cliente=f.crear_cliente(db), codigo_sunat="07")

    assert "chk_notacredito_codigo_tipo_nota" in _rechazo(
        db,
        "INSERT INTO notascredito (IdComprobanteNC, CodigoTipoNota, TipoAfectacion, AfectaSaldo) "
        "VALUES (:nc, '99', 'OTRO', 1)",
        nc=nc,
    )
