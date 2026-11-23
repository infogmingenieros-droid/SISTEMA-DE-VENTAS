"""Migración histórica (Fase 9): bitácora, correcciones exactas y datos del Excel.

La base de pruebas no tiene datos históricos: cada prueba crea registros con la forma del
histórico y vuelve a ejecutar la migración dentro de su transacción (sin START TRANSACTION
ni COMMIT, que confirmarían la transacción de la prueba).
"""

import re
from datetime import date
from decimal import Decimal
from typing import Any

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

from app.herramientas.migraciones import descubrir
from app.herramientas.sql import sentencias_sql
from tests.integracion import fabricas as f

D = Decimal


def _reaplicar(db: Session, version: str, *, valores: dict[str, str] | None = None) -> None:
    """Ejecuta la migración; `valores` reemplaza las filas de datos de una tabla temporal."""
    contenido = next(m for m in descubrir() if m.version == version).contenido
    for tabla, filas in (valores or {}).items():

        def reemplazo(coincidencia: re.Match[str], filas: str = filas) -> str:
            return coincidencia.group(1) + filas + ";\n"

        patron = rf"(INSERT INTO {tabla} \([^)]*\) VALUES\n)(.*?);\n"
        contenido, cambios = re.subn(patron, reemplazo, contenido, count=1, flags=re.S)
        assert cambios == 1, f"No se encontraron los datos de {tabla}"
    for sentencia in sentencias_sql(contenido):
        if sentencia.upper() not in ("START TRANSACTION", "COMMIT"):
            # El driver formatea «%» en las sentencias de SQLAlchemy (el aplicador real no).
            db.connection().exec_driver_sql(sentencia.replace("%", "%%"))


def _valor(db: Session, sql: str, **parametros: Any) -> Any:
    return db.execute(text(sql), parametros).scalar_one()


def _bitacora(db: Session, migracion: str) -> list[tuple[str, str, str, str | None, str | None]]:
    filas = db.execute(
        text(
            "SELECT Hallazgo, Registro, Columna, ValorAnterior, ValorNuevo "
            "FROM sis_correccion_historica WHERE Migracion = :m ORDER BY IdCorreccion"
        ),
        {"m": migracion},
    ).tuples()
    return list(filas.all())


def _numero(db: Session, id_comprobante: int) -> int:
    return int(
        _valor(
            db,
            "SELECT Correlativo FROM comprobantespago WHERE IdComprobante = :c",
            c=id_comprobante,
        )
    )


def _como_historico(db: Session, *comprobantes: int) -> None:
    """Sin emisor y con la unidad de medida histórica."""
    for comprobante in comprobantes:
        db.execute(
            text("UPDATE comprobantespago SET IdEmpresaEmisora = NULL WHERE IdComprobante = :c"),
            {"c": comprobante},
        )
        db.execute(
            text(
                "UPDATE comprobanteconceptos SET UnidadMedida = 'UNIDAD' WHERE IdComprobante = :c"
            ),
            {"c": comprobante},
        )


# ----------------------------------------------------------------------------- 015


def test_sis_exigir_y_bitacora_inmutable(db: Session) -> None:
    db.execute(text("CALL sis_exigir(TRUE, 'no debe fallar')"))
    for condicion in ("FALSE", "NULL"):
        with pytest.raises(OperationalError) as error, db.begin_nested():
            db.execute(text(f"CALL sis_exigir({condicion}, 'Verificación fallida')"))
        assert error.value.orig.args == (1644, "Verificación fallida")  # type: ignore[union-attr]

    db.execute(
        text(
            "INSERT INTO sis_correccion_historica "
            "(Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo) "
            "VALUES ('999', 'H-00', 'prueba', '01-E001-1', 'Columna', 'a', 'b')"
        )
    )
    for sentencia in (
        "UPDATE sis_correccion_historica SET ValorNuevo = 'c'",
        "DELETE FROM sis_correccion_historica",
    ):
        with pytest.raises(DBAPIError) as rechazo, db.begin_nested():
            db.execute(text(sentencia))
        assert "inmutable" in str(rechazo.value.orig.args[1])  # type: ignore[union-attr]


# ----------------------------------------------------------------------------- 016


def test_emisor_tipo_de_operacion_y_unidad(db: Session) -> None:
    cliente = f.crear_cliente(db)
    sujeta = f.crear_comprobante(db, id_cliente=cliente)
    f.agregar_concepto(db, sujeta, orden=1)
    f.crear_detraccion(db, sujeta, estado="PENDIENTE")
    activo = f.crear_comprobante(db, id_cliente=cliente)
    f.agregar_concepto(db, activo, orden=1, clasificacion="VENTA ACTIVO")
    f.crear_detraccion(db, activo, estado="NO_APLICA")
    menor = f.crear_comprobante(db, id_cliente=cliente, valor_venta=D("500.00"))  # total 590
    sin_fila = f.crear_comprobante(db, id_cliente=cliente)  # 1 180 sin detracción: H-02
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    _como_historico(db, sujeta, activo, menor, sin_fila, nota)

    _reaplicar(db, "016")

    def comprobante(id_: int) -> tuple[Any, ...]:
        return tuple(
            db.execute(
                text(
                    "SELECT IdEmpresaEmisora, TipoOperacion FROM comprobantespago "
                    "WHERE IdComprobante = :c"
                ),
                {"c": id_},
            ).one()
        )

    assert comprobante(sujeta) == (1, "1001")
    assert comprobante(activo) == (1, "0101")
    assert comprobante(menor) == (1, "0101")
    assert comprobante(sin_fila) == (1, None)  # queda para la entrega 2
    assert comprobante(nota) == (1, None)
    unidades = db.execute(
        text(
            "SELECT IdComprobante, UnidadMedida FROM comprobanteconceptos "
            "WHERE IdComprobante IN (:a, :b)"
        ),
        {"a": sujeta, "b": activo},
    ).tuples()
    assert dict(unidades.all()) == {sujeta: "ZZ", activo: "NIU"}
    bitacora = _bitacora(db, "016")
    numero = _numero(db, sujeta)
    assert ("H-15", f"01-E001-{numero}", "IdEmpresaEmisora", None, "1") in bitacora
    assert ("H-15", f"07-E001-{_numero(db, nota)}", "IdEmpresaEmisora", None, "1") in bitacora
    assert ("H-03", f"01-E001-{numero}", "TipoOperacion", None, "1001") in bitacora
    assert ("H-17", f"01-E001-{numero}#1", "UnidadMedida", "UNIDAD", "ZZ") in bitacora
    # Idempotente: una segunda ejecución no cambia ni registra nada.
    _reaplicar(db, "016")
    assert len(_bitacora(db, "016")) == len(bitacora)


# ----------------------------------------------------------------------------- 017


def test_detracciones_por_depositar_se_calculan_por_fecha(db: Session) -> None:
    cliente = f.crear_cliente(db)
    en_2017 = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2017, 12, 15))
    f.crear_detraccion(db, en_2017, estado="NO_UBICADA", monto=None, porcentaje=None)
    con_monto = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, con_monto, estado="PENDIENTE", porcentaje=None)
    registrada = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, registrada)
    db.execute(text("UPDATE detracciones SET CodigoBienServicio = NULL"))

    _reaplicar(db, "017")

    def detraccion(id_: int) -> tuple[Any, ...]:
        return tuple(
            db.execute(
                text(
                    "SELECT CodigoBienServicio, PorcentajeDetraccion, MontoDetraccion "
                    "FROM detracciones WHERE IdComprobante = :c"
                ),
                {"c": id_},
            ).one()
        )

    assert detraccion(en_2017) == ("022", D("10.00"), D("118.00"))  # 10 % hasta 03/2018
    assert detraccion(con_monto) == ("022", D("12.00"), D("142.00"))  # el monto no cambia
    assert detraccion(registrada) == (None, D("12.00"), D("142.00"))  # no se toca
    numero = _numero(db, en_2017)
    assert [b for b in _bitacora(db, "017") if b[1] == f"01-E001-{numero}"] == [
        ("H-23", f"01-E001-{numero}", "CodigoBienServicio", None, "022"),
        ("H-23", f"01-E001-{numero}", "PorcentajeDetraccion", None, "10.00"),
        ("H-23", f"01-E001-{numero}", "MontoDetraccion", None, "118.00"),
    ]


# ----------------------------------------------------------------------------- 018


def test_reclasificacion_del_catalogo(db: Session) -> None:
    cliente = f.crear_cliente(db)
    textos = ["PAC-PROP.TECNICA", "PROPT.TECNICA", "SST-SCI", "EVALUACION-DISEÑO", "VENTA ACTIVO"]
    factura = f.crear_comprobante(db, id_cliente=cliente)
    for orden, texto in enumerate(textos, start=1):
        f.agregar_concepto(db, factura, orden=orden, clasificacion=texto)

    _reaplicar(db, "018")

    asignados = dict(
        db.execute(
            text(
                "SELECT OrdenDetalle, IdTipoEntregable FROM comprobanteconceptos "
                "WHERE IdComprobante = :c"
            ),
            {"c": factura},
        )
        .tuples()
        .all()
    )
    assert asignados == {
        1: f.entregable(db, "PAC", "PROPUESTA_TECNICA"),
        2: f.entregable(db, "PAC", "PROPUESTA_TECNICA"),
        3: f.entregable(db, "SST", "SPCI"),
        4: f.entregable(db, "VIAL", "EVALUACION_DISENO"),
        5: None,
    }
    numero = _numero(db, factura)
    assert (
        "CATALOGO",
        f"01-E001-{numero}#3",
        "IdTipoEntregable",
        "SST-SCI",
        "SST/SPCI",
    ) in _bitacora(db, "018")


def test_un_texto_sin_reclasificacion_detiene_la_migracion(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.agregar_concepto(db, factura, orden=1, clasificacion="TEXTO DESCONOCIDO")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "018")

    assert "sin reclasificación definida" in str(error.value.orig.args[1])  # type: ignore[union-attr]


# ----------------------------------------------------------------------------- 019


def test_linea_de_servicio_de_los_proyectos(db: Session) -> None:
    cliente = f.crear_cliente(db)
    pac, sst = f.entregable(db, "PAC", "GENERAL"), f.entregable(db, "SST", "GENERAL")
    social = f.entregable(db, "SOCIAL", "GENERAL")

    def proyecto(*conceptos: tuple[int | None, str]) -> int:
        id_proyecto = f.crear_proyecto(db, cliente)
        factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=id_proyecto)
        for orden, (entregable, monto) in enumerate(conceptos, start=1):
            f.agregar_concepto(
                db, factura, orden=orden, valor_unitario=D(monto), entregable=entregable
            )
        return id_proyecto

    mayoritario = proyecto((pac, "600"), (sst, "400"))
    empate = proyecto((social, "500"), (pac, "500"))
    con_linea = proyecto((pac, "900"))
    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = 2 WHERE IdProyecto = :p"), {"p": con_linea}
    )
    solo_activo = proyecto((None, "100"))

    _reaplicar(db, "019")

    lineas = dict(
        db.execute(
            text(
                "SELECT p.IdProyecto, l.Codigo FROM proyectos p "
                "LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
                "WHERE p.IdProyecto IN (:a, :b, :c, :d)"
            ),
            {"a": mayoritario, "b": empate, "c": con_linea, "d": solo_activo},
        )
        .tuples()
        .all()
    )
    assert lineas == {mayoritario: "PAC", empate: "PAC", con_linea: "SST", solo_activo: None}
    assert ("H-13", f"proyecto {mayoritario}", "IdLineaServicio", None, "PAC") in _bitacora(
        db, "019"
    )


# ----------------------------------------------------------------------------- 020


def test_vouchers_de_los_depositos(db: Session) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    con_voucher = f.registrar_pago(db, factura, monto=D("500.00"), fecha=date(2026, 2, 1))
    sin_voucher = f.registrar_pago(db, factura, monto=D("300.00"), fecha=date(2026, 3, 1))
    numero = _numero(db, factura)
    enlace = "https://drive.google.com/v1"

    _reaplicar(
        db, "020", valores={"tmp_voucher": f"  ({numero}, '2026-02-01', 500.00, '{enlace}')"}
    )

    vouchers = dict(
        db.execute(
            text(
                "SELECT IdDepositoBancario, HipervinculoVoucher FROM depositosbanco "
                "WHERE IdDepositoBancario IN (:a, :b)"
            ),
            {"a": con_voucher, "b": sin_voucher},
        )
        .tuples()
        .all()
    )
    assert vouchers == {con_voucher: enlace, sin_voucher: None}
    registro = f"deposito {con_voucher} (01-E001-{numero})"
    assert _bitacora(db, "020") == [("H-09", registro, "HipervinculoVoucher", None, enlace)]
    with pytest.raises(OperationalError) as error:
        _reaplicar(
            db, "020", valores={"tmp_voucher": f"  ({numero}, '2026-02-01', 999.00, '{enlace}')"}
        )
    assert "un voucher no corresponde" in str(error.value.orig.args[1])  # type: ignore[union-attr]


# ----------------------------------------------------------------------------- 021


def test_detraccion_de_las_facturas_anuladas(db: Session) -> None:
    cliente = f.crear_cliente(db)
    anulada = f.crear_comprobante(db, id_cliente=cliente)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=nota, id_factura=anulada)
    _reaplicar(db, "016")

    _reaplicar(db, "021")

    estado, observacion, tipo = db.execute(
        text(
            "SELECT d.Estado, d.Observacion, cp.TipoOperacion FROM detracciones d "
            "JOIN comprobantespago cp USING (IdComprobante) WHERE cp.IdComprobante = :c"
        ),
        {"c": anulada},
    ).one()
    assert (estado, tipo) == ("NO_APLICA", "1001")
    assert "anulada" in observacion
    numero = _numero(db, anulada)
    assert ("H-02", f"01-E001-{numero}", "Estado", None, "NO_APLICA") in _bitacora(db, "021")


def test_una_factura_vigente_sin_detraccion_detiene_la_migracion(db: Session) -> None:
    f.crear_comprobante(db, id_cliente=f.crear_cliente(db))  # 1 180, vigente y sin detracción

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "021")

    assert "más de S/ 700 sin detracción" in str(error.value.orig.args[1])  # type: ignore[union-attr]


# ----------------------------------------------------------------------------- 022


def test_tipo_y_detalle_de_las_notas_de_credito(db: Session) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente, valor_venta=D("10000.00"))
    pac = f.entregable(db, "PAC", "GENERAL")
    f.agregar_concepto(db, factura, orden=1, entregable=pac)
    motivos = {
        "ANULACIÓN DE LA OPERACIÓN / FACTURA EMITIDA POR ERROR": ("ANULACION", "01"),
        "ANULACIÓN POR ERROR EN EL RUC": ("ANULACION", "02"),
        "DESCUENTO POR ITEM / DESCUENTO": ("DESCUENTO", "05"),
        "AJUSTES - MONTOS Y/O FECHAS DE PAGO / REPROGRAMACIÓN": ("AJUSTE", "13"),
    }
    notas = {}
    for motivo, (afectacion, _) in motivos.items():
        nota = f.crear_comprobante(
            db, id_cliente=cliente, codigo_sunat="07", valor_venta=D("100.00")
        )
        f.crear_nota_credito(
            db,
            id_nc=nota,
            id_factura=factura,
            tipo_afectacion=afectacion,
            motivo=motivo,
            montos=[D("118.00")],
        )
        notas[motivo] = nota

    _reaplicar(db, "022")

    for motivo, (_, codigo) in motivos.items():
        nota = notas[motivo]
        consulta = "SELECT CodigoTipoNota FROM notascredito WHERE IdComprobanteNC = :n"
        assert _valor(db, consulta, n=nota) == codigo
        linea = db.execute(
            text(
                "SELECT Descripcion, ValorUnitario, UnidadMedida, IdTipoEntregable "
                "FROM comprobanteconceptos WHERE IdComprobante = :n"
            ),
            {"n": nota},
        ).one()
        assert tuple(linea) == (motivo, D("100.00"), "ZZ", pac)


def test_un_motivo_sin_tipo_de_nota_detiene_la_migracion(db: Session) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=nota, id_factura=factura, motivo="TEXTO LIBRE")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "022")

    assert "no indica el tipo de nota" in str(error.value.orig.args[1])  # type: ignore[union-attr]


# ----------------------------------------------------------------------------- 023


def test_direcciones_de_los_clientes(db: Session) -> None:
    con_direcciones = f.crear_cliente(db)
    antigua = f.crear_direccion(db, con_direcciones, direccion="JR. ANTIGUO 1")
    reciente = f.crear_direccion(db, con_direcciones, direccion="AV. RECIENTE 2")
    f.crear_comprobante(db, id_cliente=con_direcciones, id_direccion=antigua)
    f.crear_comprobante(
        db, id_cliente=con_direcciones, id_direccion=reciente, fecha=date(2026, 2, 10)
    )
    sin_direcciones = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=sin_direcciones, fecha=date(2026, 2, 11))
    fila = f"  ('01', {_numero(db, factura)}, 'AV. DEL EXCEL 123')"

    _reaplicar(db, "023", valores={"tmp_direccion_excel": fila})

    principales = db.execute(
        text(
            "SELECT IdContratante, Direccion FROM contratantedirecciones "
            "WHERE EsPrincipal = 1 AND IdContratante IN (:a, :b)"
        ),
        {"a": con_direcciones, "b": sin_direcciones},
    ).tuples()
    assert dict(principales.all()) == {
        con_direcciones: "AV. RECIENTE 2",
        sin_direcciones: "AV. DEL EXCEL 123",
    }
    enlazada = _valor(
        db,
        "SELECT d.Direccion FROM comprobantespago cp JOIN contratantedirecciones d "
        "ON d.IdDireccion = cp.IdDireccion WHERE cp.IdComprobante = :c",
        c=factura,
    )
    assert enlazada == "AV. DEL EXCEL 123"
    columnas = sorted(b[2] for b in _bitacora(db, "023"))
    assert columnas == ["Direccion", "EsPrincipal", "EsPrincipal", "IdDireccion"]
