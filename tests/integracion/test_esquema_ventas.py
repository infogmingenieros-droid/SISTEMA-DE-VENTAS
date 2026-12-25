"""Fase 3, saneamiento del esquema de ventas (migraciones 002 a 007, y 043 antes del despliegue).

Cada regla protegida por la base se prueba con datos que la cumplen y con datos que la
violan: los triggers responden con SIGNAL 1644 y su mensaje; los CHECK, con su error.
"""

from datetime import date
from decimal import Decimal

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f


def _valores(db: Session, sql: str, **parametros: object) -> set[str]:
    return {str(fila[0]) for fila in db.execute(text(sql), parametros)}


def _rechazo(db: Session, sql: str, **parametros: object) -> str:
    """Ejecuta en un savepoint y devuelve el mensaje del error de la base."""
    with pytest.raises(DBAPIError) as error, db.begin_nested():
        db.execute(text(sql), parametros)
    return str(error.value.orig.args[1])  # type: ignore[union-attr]


def _signal(db: Session, sql: str, **parametros: object) -> str:
    with pytest.raises(OperationalError) as error, db.begin_nested():
        db.execute(text(sql), parametros)
    codigo, mensaje = error.value.orig.args  # type: ignore[union-attr]
    assert codigo == 1644
    return str(mensaje)


# ----------------------------------------------------------------------------- 002 retiro


def test_objetos_heredados_de_ventas_retirados(db: Session) -> None:
    rutinas = _valores(
        db,
        "SELECT ROUTINE_NAME FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE()",
    )
    vistas = _valores(
        db, "SELECT TABLE_NAME FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE()"
    )
    tablas = _valores(
        db, "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE()"
    )

    retiradas = {"factura_insertar", "nota_credito_insertar", "pago_aplicar", "deposito_insertar"}
    assert not retiradas & rutinas
    assert not {"vistaestadofacturacion", "vista_comprobante_excel"} & vistas
    assert "pagoscuotas" not in tablas
    assert "mig002_verificar_pagoscuotas_vacia" not in rutinas
    # Los procedimientos de otros módulos siguen intactos (los de contratos los retira la 043).
    assert {"listar_bancos", "listar_empleados"} <= rutinas


# ----------------------------------------------------------------------------- 043 saneamiento

PROCEDIMIENTOS_RETIRADOS_043 = {
    "insertar_contratoxproyectos",
    "insertar_contratoxproyectos_v2",
    "actualizar_contratoxproyectos",
    "actualizar_contratoxproyectos_v2",
    "listar_contratosdeproyectos",
    "listar_contratosdeproyectos_v2",
    "listar_proyectoxcontratante",
    "obtener_proyectosxcontratante",
    "insertar_proyectoxobjetoestudio",
    "actualizar_proyectoxobjetoestudio",
    "listar_objetoestudio",
    "listar_objetoestudiosxproyecto",
    "obtener_cantidadobjetoestudioxproyecto",
}


def test_procedimientos_heredados_de_ventas_retirados(db: Session) -> None:
    rutinas = _valores(
        db,
        "SELECT ROUTINE_NAME FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE()",
    )

    assert not PROCEDIMIENTOS_RETIRADOS_043 & rutinas
    # Catálogos compartidos, otros sistemas de GM y los procedimientos propios de ventas.
    compartidos = {"ListaDepartamentosUbigeo", "ListaProvinciaUbigeo", "ListaDistritoUbigeo"}
    assert compartidos | {"listar_bancos", "listar_empleados"} <= rutinas
    assert {"sis_exigir", "sp_validar_cuenta_deposito", "sp_validar_referencia_nc"} <= rutinas


def test_indices_redundantes_retirados(db: Session) -> None:
    indices = {
        (str(t), str(i))
        for t, i in db.execute(
            text(
                "SELECT TABLE_NAME, INDEX_NAME FROM information_schema.STATISTICS "
                "WHERE TABLE_SCHEMA = DATABASE()"
            )
        )
    }

    retirados = {
        ("detracciones", "IdComprobante"),
        ("pagosfactura", "IdDepositoBancario"),
        ("contratantedirecciones", "IdContratante"),
        ("proyectoxcontratante", "IdContratante"),
        ("contratosdeproyectos", "IdContratante1"),
        ("contratosdeproyectos", "IdContratoPadre"),
        ("depositosbanco", "IdBanco"),
        ("comprobanteconceptos", "idx_concepto_comprobante"),
        ("comprobantesrelacionados", "idx_comprobante_rel_origen"),
    }
    assert not retirados & indices
    # Los que los cubren siguen y sostienen sus llaves foráneas.
    assert {
        ("detracciones", "uq_detracciones_comprobante"),
        ("pagosfactura", "uq_pagosfactura_deposito_comprobante"),
        ("contratosdeproyectos", "idx_contrato_empresa_proyecto"),
        ("contratosdeproyectos", "idx_contrato_padre_empresa_proyecto"),
        ("depositosbanco", "idx_depositosbanco_banco_fecha"),
    } <= indices


def test_columna_servicio_del_proyecto_retirada(db: Session) -> None:
    columnas = _valores(
        db,
        "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'proyectos'",
    )

    assert "Servicio" not in columnas
    assert {"IdProyecto", "Nombre", "IdLineaServicio"} <= columnas


# ----------------------------------------------------------------------------- 003 catálogo


def test_catalogo_de_servicios_sembrado(db: Session) -> None:
    lineas = _valores(db, "SELECT Codigo FROM cat_linea_servicio")
    sin_entregables = _valores(
        db,
        "SELECT l.Codigo FROM cat_linea_servicio l LEFT JOIN cat_tipo_entregable e "
        "ON e.IdLineaServicio = l.IdLineaServicio WHERE e.IdTipoEntregable IS NULL",
    )

    assert lineas == {
        "PAC",
        "SST",
        "AMBIENTAL",
        "SOCIAL",
        "PREDIAL",
        "VIAL",
        "SUPERVISION",
        "CAPACITACION",
    }
    assert sin_entregables == set()


def test_concepto_apunta_a_un_entregable_del_catalogo(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    concepto = f.agregar_concepto(db, factura, orden=1)
    entregable = db.execute(
        text(
            "SELECT e.IdTipoEntregable FROM cat_tipo_entregable e JOIN cat_linea_servicio l "
            "ON l.IdLineaServicio = e.IdLineaServicio "
            "WHERE l.Codigo = 'PAC' AND e.Codigo = 'PROPUESTA_TECNICA'"
        )
    ).scalar_one()

    db.execute(
        text(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobanteConcepto = :c"
        ),
        {"e": entregable, "c": concepto},
    )

    assert "foreign key" in _rechazo(
        db,
        "UPDATE comprobanteconceptos SET IdTipoEntregable = 9999 WHERE IdComprobanteConcepto = :c",
        c=concepto,
    )


def test_entregable_unico_por_linea(db: Session) -> None:
    assert "Duplicate" in _rechazo(
        db,
        "INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre) "
        "VALUES (1, 'GENERAL', 'X')",
    )


def test_tipo_de_operacion_sunat(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))

    db.execute(
        text("UPDATE comprobantespago SET TipoOperacion = '1001' WHERE IdComprobante = :c"),
        {"c": factura},
    )
    assert "chk_comprobante_tipo_operacion" in _rechazo(
        db, "UPDATE comprobantespago SET TipoOperacion = 'X1' WHERE IdComprobante = :c", c=factura
    )


# ----------------------------------------------------------------------------- 004 NC


@pytest.fixture
def cliente(db: Session) -> int:
    return f.crear_cliente(db)


def _nc(db: Session, cliente: int, **cambios: object) -> int:
    nc = f.crear_comprobante(
        db,
        id_cliente=cliente,
        codigo_sunat="07",
        valor_venta=cambios.pop("valor", Decimal("100")),  # type: ignore[arg-type]
        **cambios,  # type: ignore[arg-type]
    )
    db.execute(
        text(
            "INSERT INTO notascredito (IdComprobanteNC, TipoAfectacion, AfectaSaldo) "
            "VALUES (:nc, 'DESCUENTO', 1)"
        ),
        {"nc": nc},
    )
    return nc


def _referenciar(db: Session, nc: int, factura: int, monto: str) -> str:
    return _signal(
        db,
        "INSERT INTO notacredito_referencia (IdComprobanteNC, IdComprobanteFactura, MontoAfectado) "
        "VALUES (:nc, :f, :m)",
        nc=nc,
        f=factura,
        m=Decimal(monto),
    )


def test_la_cabecera_de_nc_solo_para_comprobantes_07(db: Session, cliente: int) -> None:
    factura = f.crear_comprobante(db, id_cliente=cliente)

    assert "NOTA DE CREDITO" in _signal(
        db,
        "INSERT INTO notascredito (IdComprobanteNC, TipoAfectacion, AfectaSaldo) "
        "VALUES (:c, 'ANULACION', 1)",
        c=factura,
    )


def test_nc_solo_modifica_facturas_del_mismo_cliente_y_moneda(db: Session, cliente: int) -> None:
    otra_nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    de_otro_cliente = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    en_dolares = f.crear_comprobante(db, id_cliente=cliente, moneda="USD")
    nc = _nc(db, cliente)

    assert "solo puede modificar facturas" in _referenciar(db, nc, otra_nc, "10")
    assert "mismo cliente" in _referenciar(db, nc, de_otro_cliente, "10")
    assert "misma moneda" in _referenciar(db, nc, en_dolares, "10")


def test_nc_no_anterior_a_la_factura(db: Session, cliente: int) -> None:
    factura = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2026, 3, 1))
    nc = _nc(db, cliente, fecha=date(2026, 2, 1))

    assert "anterior a la factura" in _referenciar(db, nc, factura, "10")


def test_importes_afectados_no_superan_los_totales(db: Session, cliente: int) -> None:
    factura = f.crear_comprobante(db, id_cliente=cliente, valor_venta=Decimal("100"))  # 118
    otra = f.crear_comprobante(db, id_cliente=cliente, valor_venta=Decimal("100"))
    primera_nc = _nc(db, cliente, valor=Decimal("100"))  # total 118
    segunda_nc = _nc(db, cliente, valor=Decimal("50"))  # total 59

    f_sql = (
        "INSERT INTO notacredito_referencia (IdComprobanteNC, IdComprobanteFactura, MontoAfectado) "
        "VALUES (:nc, :f, :m)"
    )
    db.execute(text(f_sql), {"nc": primera_nc, "f": factura, "m": Decimal("100.00")})

    # La factura (118) ya tiene 100 afectados: otros 59 la superarían.
    assert "superarían el total de la factura" in _referenciar(db, segunda_nc, factura, "59")
    # La primera NC (118) ya repartió 100: otros 30 superarían su total.
    assert "supera el total de la nota" in _referenciar(db, primera_nc, otra, "30")
    # Dentro de los límites, sí.
    db.execute(text(f_sql), {"nc": primera_nc, "f": otra, "m": Decimal("18.00")})


def test_historico_de_nc_trasladado(db: Session) -> None:
    columnas = _valores(
        db,
        "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'notascredito'",
    )

    assert "IdComprobanteReferencia" not in columnas
    assert "SustentoMultiple" in columnas


# ----------------------------------------------------------------------------- 005 depósitos

_DEPOSITO = (
    "INSERT INTO depositosbanco (IdBanco, IdCuentaEmpresa, FechaAbono, MontoTotalDepositado, "
    "Moneda, NumeroOperacion, Canal, DepositadoPor) "
    "VALUES (:b, :c, :fe, 100, :m, :op, :canal, :por)"
)


def _cuenta(
    db: Session, *, banco: int = 1, moneda: str = "PEN", numero: str = "193-1234567-0-01"
) -> int:
    resultado = db.execute(
        text(
            "INSERT INTO tes_cuenta_empresa (IdBanco, Moneda, TipoCuenta, NumeroCuenta) "
            "VALUES (:b, :m, 'CORRIENTE', :n)"
        ),
        {"b": banco, "m": moneda, "n": numero},
    )
    return int(resultado.lastrowid)  # type: ignore[attr-defined]


def _deposito(db: Session, **cambios: object) -> None:
    parametros: dict[str, object] = {
        "b": 1,
        "c": None,
        "fe": date(2026, 2, 1),
        "m": "PEN",
        "op": None,
        "canal": "TRANSFERENCIA",
        "por": None,
        **cambios,
    }
    db.execute(text(_DEPOSITO), parametros)


def test_efectivo_exige_quien_deposito(db: Session) -> None:
    _deposito(db, canal="EFECTIVO", por="JUAN PEREZ (ASISTENTE)")

    assert "chk_depositosbanco_efectivo" in _rechazo(
        db,
        _DEPOSITO,
        b=1,
        c=None,
        fe=date(2026, 2, 1),
        m="PEN",
        op=None,
        canal="EFECTIVO",
        por=None,
    )
    assert "chk_depositosbanco_canal" in _rechazo(
        db, _DEPOSITO, b=1, c=None, fe=date(2026, 2, 1), m="PEN", op=None, canal="YAPE", por=None
    )


def test_cuenta_de_destino_coherente_con_el_deposito(db: Session) -> None:
    cuenta_bcp_soles = _cuenta(db)
    _deposito(db, c=cuenta_bcp_soles)

    for cambios in ({"b": 2}, {"m": "USD"}):
        parametros = {
            "b": 1,
            "c": cuenta_bcp_soles,
            "fe": date(2026, 2, 1),
            "m": "PEN",
            "op": None,
            "canal": "TRANSFERENCIA",
            "por": None,
            **cambios,
        }
        assert "no corresponde al banco o a la moneda" in _signal(db, _DEPOSITO, **parametros)


def test_numero_de_operacion_sin_duplicados(db: Session) -> None:
    _deposito(db, op="00123456")
    _deposito(db, op="00123456", fe=date(2026, 2, 2))  # mismo número otro día: válido

    assert "Duplicate" in _rechazo(
        db,
        _DEPOSITO,
        b=1,
        c=None,
        fe=date(2026, 2, 1),
        m="PEN",
        op="00123456",
        canal="TRANSFERENCIA",
        por=None,
    )
    assert "chk_depositosbanco_operacion" in _rechazo(
        db,
        _DEPOSITO,
        b=1,
        c=None,
        fe=date(2026, 2, 3),
        m="PEN",
        op="  ",
        canal="TRANSFERENCIA",
        por=None,
    )


def test_cuenta_de_empresa_validada(db: Session) -> None:
    _cuenta(db)

    assert "Duplicate" in _rechazo(
        db,
        "INSERT INTO tes_cuenta_empresa (IdBanco, Moneda, TipoCuenta, NumeroCuenta) "
        "VALUES (1, 'PEN', 'CORRIENTE', '193-1234567-0-01')",
    )
    assert "ck_tes_cuenta_empresa_cci" in _rechazo(
        db,
        "INSERT INTO tes_cuenta_empresa (IdBanco, Moneda, TipoCuenta, NumeroCuenta, CCI) "
        "VALUES (4, 'PEN', 'DETRACCIONES', '00-000-123456', '123')",
    )


# ----------------------------------------------------------------------------- 006 tasas


def _tasa(db: Session, fecha: str, *, tributo: str, codigo: str) -> list[str]:
    """Porcentaje vigente en una fecha, como lo consultará la emisión."""
    consulta = text(
        "SELECT Porcentaje FROM par_tasa WHERE Tributo = :t AND Codigo = :c "
        "AND VigenteDesde <= :fecha AND (VigenteHasta IS NULL OR VigenteHasta >= :fecha)"
    )
    filas = db.execute(consulta, {"t": tributo, "c": codigo, "fecha": fecha})
    return [str(fila[0]) for fila in filas]


@pytest.mark.parametrize(
    ("fecha", "esperado"),
    [
        ("2017-12-15", "10.00"),
        ("2018-03-31", "10.00"),
        ("2018-04-01", "12.00"),
        ("2026-11-20", "12.00"),
    ],
)
def test_tasa_de_detraccion_segun_la_fecha(db: Session, fecha: str, esperado: str) -> None:
    assert _tasa(db, fecha, tributo="DETRACCION", codigo="022") == [esperado]


def test_igv_vigente(db: Session) -> None:
    assert _tasa(db, "2026-11-20", tributo="IGV", codigo="1000") == ["18.00"]


def test_las_vigencias_no_se_superponen(db: Session) -> None:
    mensaje = _signal(
        db,
        "INSERT INTO par_tasa (Tributo, Codigo, Descripcion, Porcentaje, VigenteDesde) "
        "VALUES ('DETRACCION', '022', 'Superpuesta', 15, '2020-01-01')",
    )
    assert "se superpone" in mensaje

    # Cerrar la vigencia actual y abrir una nueva sí es válido.
    db.execute(
        text(
            "UPDATE par_tasa SET VigenteHasta = '2030-12-31' "
            "WHERE Tributo = 'DETRACCION' AND Codigo = '022' AND VigenteHasta IS NULL"
        )
    )
    db.execute(
        text(
            "INSERT INTO par_tasa (Tributo, Codigo, Descripcion, Porcentaje, VigenteDesde) "
            "VALUES ('DETRACCION', '022', 'Nueva tasa', 15, '2031-01-01')"
        )
    )


def test_parametros_del_negocio(db: Session) -> None:
    valores = dict(db.execute(text("SELECT Codigo, Valor FROM par_parametro")).tuples().all())

    assert valores == {
        "DETRACCION_MONTO_MINIMO": Decimal("700.0000"),
        "TOLERANCIA_CONTABILIDAD_PEN": Decimal("5.0000"),
        "TOLERANCIA_CONTABILIDAD_USD": Decimal("2.0000"),
    }


# ----------------------------------------------------------------------------- 007 numeración


def _ultimo(db: Session, codigo_sunat: str = "01") -> int:
    return f.siguiente_correlativo(db, codigo_sunat) - 1


def test_series_iniciales(db: Session) -> None:
    series = _valores(
        db,
        "SELECT CONCAT(t.CodigoSunat, '-', s.Serie, '-', s.Activa) FROM fac_serie s "
        "JOIN tiposcomprobante t ON t.IdTipoComprobante = s.IdTipoComprobante",
    )
    assert series == {"01-E001-1", "07-E001-1"}


def test_el_ultimo_correlativo_se_mantiene_al_dia(db: Session, cliente: int) -> None:
    f.crear_comprobante(db, id_cliente=cliente)
    f.crear_comprobante(db, id_cliente=cliente)
    f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")

    assert _ultimo(db, "01") == 2
    assert _ultimo(db, "07") == 1


def test_no_se_saltan_numeros_pero_se_puede_completar_un_faltante(
    db: Session, cliente: int
) -> None:
    f.crear_comprobante(db, id_cliente=cliente)  # 1
    f.crear_comprobante(db, id_cliente=cliente)  # 2

    with pytest.raises(OperationalError, match="salta"), db.begin_nested():
        f.crear_comprobante(db, id_cliente=cliente, correlativo=5)

    f.crear_comprobante(db, id_cliente=cliente, correlativo=3)
    assert _ultimo(db) == 3


def test_numero_duplicado_imposible(db: Session, cliente: int) -> None:
    f.crear_comprobante(db, id_cliente=cliente)

    with pytest.raises(DBAPIError, match="Duplicate"), db.begin_nested():
        f.crear_comprobante(db, id_cliente=cliente, correlativo=1)


def test_la_numeracion_de_un_comprobante_no_se_modifica(db: Session, cliente: int) -> None:
    factura = f.crear_comprobante(db, id_cliente=cliente)

    assert "no se puede modificar" in _signal(
        db, "UPDATE comprobantespago SET Correlativo = 99 WHERE IdComprobante = :c", c=factura
    )
    # Otros datos del comprobante sí pueden corregirse.
    db.execute(
        text("UPDATE comprobantespago SET Observacion = 'corregido' WHERE IdComprobante = :c"),
        {"c": factura},
    )


def test_solo_series_registradas(db: Session, cliente: int) -> None:
    with pytest.raises(DBAPIError, match="foreign key"), db.begin_nested():
        f.crear_comprobante(db, id_cliente=cliente, serie="F001", correlativo=1)
