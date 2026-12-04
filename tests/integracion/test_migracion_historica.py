"""Migración histórica (Fase 9): bitácora, correcciones exactas y datos del Excel.

La base de pruebas no tiene datos históricos: cada prueba crea registros con la forma del
histórico y vuelve a ejecutar la migración dentro de su transacción (sin START TRANSACTION
ni COMMIT, que confirmarían la transacción de la prueba).
"""

import json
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


# ----------------------------------------------------------------------------- 025


def _ruc(db: Session, id_cliente: int) -> str:
    return str(
        _valor(db, "SELECT NroDocumento FROM contratantes WHERE IdContratante = :c", c=id_cliente)
    )


def _lote_de_prueba(db: Session) -> dict[str, Any]:
    """Dos clientes con un proyecto cada uno, con la forma del lote 1."""
    f.cargar_ubigeos(db)
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    cliente_a, cliente_b = f.crear_cliente(db), f.crear_cliente(db)
    proyecto_a = f.crear_proyecto(db, cliente_a, nombre="PROYECTO VIEJO A")
    proyecto_b = f.crear_proyecto(db, cliente_b, nombre="PROYECTO VIEJO B")
    principal = f.crear_comprobante(db, id_cliente=cliente_a, id_proyecto=proyecto_a)
    adicional = f.crear_comprobante(db, id_cliente=cliente_a, id_proyecto=proyecto_a)
    nota = f.crear_comprobante(
        db, id_cliente=cliente_a, id_proyecto=proyecto_a, codigo_sunat="07", valor_venta=D("100")
    )
    f.crear_nota_credito(db, id_nc=nota, id_factura=principal, tipo_afectacion="DESCUENTO")
    for comprobante in (principal, adicional, nota):
        f.agregar_concepto(db, comprobante, orden=1, entregable=propuesta)
    otra = f.crear_comprobante(db, id_cliente=cliente_b, id_proyecto=proyecto_b)
    f.agregar_concepto(db, otra, orden=1, entregable=propuesta)
    ruc_a, ruc_b = _ruc(db, cliente_a), _ruc(db, cliente_b)
    valores = {
        "tmp_lote_proyecto": (
            f"  (1, '{ruc_a}', 'PROYECTO VIEJO A', 'Proyecto Oficial A', 'PAC'),\n"
            f"  (2, '{ruc_b}', 'proyecto viejo b', 'Proyecto Oficial B', NULL)"
        ),
        "tmp_lote_ubicacion": "  (1, '150101'), (1, '08'), (2, '0813')",
        "tmp_lote_contrato": (
            "  (1, 'PRINCIPAL', NULL, 'Objeto A', '2026-01-02', '2026-01-02', '2026-03-31', "
            "2360.00, NULL, 'Monto pactado: S/ 2,000.00 más IGV.'),\n"
            "  (1, 'ADENDA', NULL, NULL, NULL, NULL, NULL, NULL, 1180.00, 'Adenda A'),\n"
            "  (2, 'PRINCIPAL', 'CT-B-01', NULL, '2026-01-05', NULL, NULL, 1180.00, NULL, NULL)"
        ),
        "tmp_lote_factura": (
            f"  (1, 'E001', {_numero(db, principal)}, 'PRINCIPAL'),\n"
            f"  (1, 'E001', {_numero(db, adicional)}, 'ADENDA'),\n"
            f"  (2, 'E001', {_numero(db, otra)}, 'PRINCIPAL')"
        ),
        "tmp_lote_entregable": "  (1, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL')",
    }
    return {
        "valores": valores,
        "clientes": (cliente_a, cliente_b),
        "proyectos": (proyecto_a, proyecto_b),
        "facturas": (principal, adicional, otra),
        "nota": nota,
    }


def _eventos_025(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_025' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def test_lote1_actualiza_proyectos_crea_contratos_y_vincula_facturas(db: Session) -> None:
    lote = _lote_de_prueba(db)
    proyecto_a, proyecto_b = lote["proyectos"]
    principal, adicional, otra = lote["facturas"]

    _reaplicar(db, "025", valores=lote["valores"])

    nombres = db.execute(
        text(
            "SELECT IdProyecto, Nombre, IdLineaServicio FROM proyectos "
            "WHERE IdProyecto IN (:a, :b) ORDER BY IdProyecto"
        ),
        {"a": proyecto_a, "b": proyecto_b},
    ).tuples()
    pac = _valor(db, "SELECT IdLineaServicio FROM cat_linea_servicio WHERE Codigo = 'PAC'")
    assert list(nombres.all()) == [
        (proyecto_a, "Proyecto Oficial A", pac),
        (proyecto_b, "Proyecto Oficial B", None),  # sin línea indicada: no cambia
    ]
    ubicaciones = db.execute(
        text(
            "SELECT IdProyecto, CodigoUbigeo FROM proyecto_ubicacion "
            "WHERE IdProyecto IN (:a, :b) ORDER BY IdProyecto, CodigoUbigeo"
        ),
        {"a": proyecto_a, "b": proyecto_b},
    ).tuples()
    assert list(ubicaciones.all()) == [
        (proyecto_a, "08"),
        (proyecto_a, "150101"),
        (proyecto_b, "0813"),
    ]

    contratos = db.execute(
        text(
            "SELECT IdContratoProyecto, IdProyecto, TipoContrato, IdContratoPadre, "
            "NroDocumentoProyecto, ImporteTotal, VariacionImporte, Moneda, Estado "
            "FROM contratosdeproyectos WHERE IdProyecto IN (:a, :b) ORDER BY IdContratoProyecto"
        ),
        {"a": proyecto_a, "b": proyecto_b},
    ).tuples()
    filas = list(contratos.all())
    assert [fila[1:3] for fila in filas] == [
        (proyecto_a, "PRINCIPAL"),
        (proyecto_b, "PRINCIPAL"),
        (proyecto_a, "ADENDA"),
    ]
    principal_a, principal_b, adenda = (fila[0] for fila in filas)
    assert filas[0][3:] == (None, None, D("2360.00"), None, "PEN", "A")
    assert filas[1][4] == "CT-B-01"
    assert filas[2][3:7] == (principal_a, None, None, D("1180.00"))

    def contrato_de(id_comprobante: int) -> Any:
        return _valor(
            db,
            "SELECT IdContratoProyecto FROM comprobantespago WHERE IdComprobante = :c",
            c=id_comprobante,
        )

    assert contrato_de(principal) == principal_a
    assert contrato_de(adicional) == adenda
    assert contrato_de(otra) == principal_b
    assert contrato_de(lote["nota"]) is None  # una NC no se vincula a un contrato

    entregables = db.execute(
        text(
            "SELECT cp.IdProyecto, e.Codigo FROM comprobanteconceptos cc "
            "JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante "
            "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
            "WHERE cp.IdProyecto IN (:a, :b) ORDER BY cp.IdProyecto, cc.IdComprobante"
        ),
        {"a": proyecto_a, "b": proyecto_b},
    ).tuples()
    assert list(entregables.all()) == [
        (proyecto_a, "GENERAL"),
        (proyecto_a, "GENERAL"),
        (proyecto_a, "GENERAL"),  # también la línea de la NC
        (proyecto_b, "PROPUESTA_TECNICA"),  # su caso no cambia el entregable
    ]

    bitacora = _bitacora(db, "025")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre")] * 2
        + [("H-13", "IdLineaServicio")]
        + [("H-13", "CodigoUbigeo")] * 3
        + [("H-14", "ImporteTotal")] * 2
        + [("H-14", "VariacionImporte")]
        + [("H-14", "IdContratoProyecto")] * 3
        + [("CATALOGO", "IdTipoEntregable")] * 3
    )
    eventos = _eventos_025(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")] * 2
        + [("CREAR", "contrato")] * 3
        + [("ACTUALIZAR", "comprobante")] * 6
    )
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_025' "
            "AND Entidad = 'proyecto' AND IdEntidad = :p"
        ),
        {"p": str(proyecto_a)},
    ).one()
    assert json.loads(antes) == {
        "nombre": "PROYECTO VIEJO A",
        "id_linea_servicio": None,
        "ubicaciones": [],
    }
    assert json.loads(despues) == {
        "nombre": "Proyecto Oficial A",
        "id_linea_servicio": pac,
        "ubicaciones": ["08", "150101"],
    }
    creado = json.loads(
        _valor(
            db,
            "SELECT Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_025' "
            "AND Entidad = 'contrato' AND IdEntidad = :c",
            c=str(principal_a),
        )
    )
    assert creado["importe_total"] == "2360.00"
    assert creado["fecha_fin"] == "2026-03-31"
    assert creado["observacion"] == "Monto pactado: S/ 2,000.00 más IGV."

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "025", valores=lote["valores"])

    assert len(_bitacora(db, "025")) == len(bitacora)
    assert len(_eventos_025(db)) == len(eventos)
    total_contratos = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto IN (:a, :b)"
    assert _valor(db, total_contratos, a=proyecto_a, b=proyecto_b) == 3


def test_lote1_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre="AREQUIPA-YURA TRAMO III")

    _reaplicar(db, "025")  # datos reales: sus RUC no existen en la base de pruebas

    assert _bitacora(db, "025") == []
    assert _eventos_025(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=proyecto) == "AREQUIPA-YURA TRAMO III"


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("proyecto_ajeno", "es de otro cliente o de otro proyecto"),
        ("factura_inexistente", "alguna factura del lote no existe"),
        ("factura_fuera_del_lote", "tiene facturas que no figuran en el lote"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
        ("cliente_faltante", "falta en la base alguno de los clientes"),
    ],
)
def test_lote1_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote_de_prueba(db)
    valores = dict(lote["valores"])
    principal, _, otra = lote["facturas"]
    if alterar == "proyecto_ajeno":
        db.execute(
            text("UPDATE comprobantespago SET IdProyecto = NULL WHERE IdComprobante = :c"),
            {"c": otra},
        )
    elif alterar == "factura_inexistente":
        valores["tmp_lote_factura"] += ",\n  (2, 'E001', 999999, 'PRINCIPAL')"
    elif alterar == "factura_fuera_del_lote":
        cliente_a = lote["clientes"][0]
        f.crear_comprobante(db, id_cliente=cliente_a, id_proyecto=lote["proyectos"][0])
    elif alterar == "nombre_desconocido":
        valores["tmp_lote_proyecto"] = valores["tmp_lote_proyecto"].replace(
            "PROYECTO VIEJO A", "OTRO NOMBRE"
        )
    else:
        valores["tmp_lote_proyecto"] += ",\n  (3, '20000000001', 'X', 'Y', NULL)"

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "025", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "025") == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=lote["proyectos"][0]) == "PROYECTO VIEJO A"
    assert (
        _valor(
            db,
            "SELECT IdContratoProyecto FROM comprobantespago WHERE IdComprobante = :c",
            c=principal,
        )
        is None
    )


# ----------------------------------------------------------------------------- 026


def _contrato_principal(db: Session, id_proyecto: int, id_cliente: int, numero: str) -> int:
    db.execute(
        text(
            "INSERT INTO contratosdeproyectos (IdProyecto, IdContratante1, TipoContrato, "
            "NroDocumentoProyecto, ImporteTotal, Moneda, Estado) "
            "VALUES (:p, :c, 'PRINCIPAL', :n, 1180.00, 'PEN', 'A')"
        ),
        {"p": id_proyecto, "c": id_cliente, "n": numero},
    )
    return int(_valor(db, "SELECT LAST_INSERT_ID()"))


def _ajuste_de_prueba(db: Session) -> dict[str, Any]:
    """Un contrato con el número abreviado y un proyecto con líneas de «Propuesta técnica»."""
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    cliente_a, cliente_b = f.crear_cliente(db), f.crear_cliente(db)
    fortaleza = f.crear_proyecto(db, cliente_a, nombre="Monitoreo Oficial")
    juanjui = f.crear_proyecto(db, cliente_b, nombre="Afectaciones Oficial")
    contrato = _contrato_principal(db, fortaleza, cliente_a, "CT-18002")
    factura = f.crear_comprobante(db, id_cliente=cliente_b, id_proyecto=juanjui)
    nota = f.crear_comprobante(
        db, id_cliente=cliente_b, id_proyecto=juanjui, codigo_sunat="07", valor_venta=D("100")
    )
    f.crear_nota_credito(db, id_nc=nota, id_factura=factura, tipo_afectacion="DESCUENTO")
    for comprobante in (factura, nota):
        f.agregar_concepto(db, comprobante, orden=1, entregable=propuesta)
    ruc_a, ruc_b = _ruc(db, cliente_a), _ruc(db, cliente_b)
    valores = {
        "tmp_ajuste_contrato": (
            f"  (1, '{ruc_a}', 'Monitoreo Oficial', 'CT-18002', 'CT-18-002', "
            "'Servicio para el proyecto ''Puentes N° 4''', 'Plazo: 40 días calendario.')"
        ),
        "tmp_ajuste_entregable": (
            f"  (1, '{ruc_b}', 'Afectaciones Oficial', 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 2)"
        ),
    }
    return {
        "valores": valores,
        "clientes": (cliente_a, cliente_b),
        "proyectos": (fortaleza, juanjui),
        "contrato": contrato,
        "comprobantes": (factura, nota),
    }


def _eventos_026(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_026' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _datos_del_contrato(db: Session, id_contrato: int) -> tuple[Any, ...]:
    return tuple(
        db.execute(
            text(
                "SELECT NroDocumentoProyecto, ObjetoContrato, Observacion "
                "FROM contratosdeproyectos WHERE IdContratoProyecto = :c"
            ),
            {"c": id_contrato},
        ).one()
    )


def _entregables_del_proyecto(db: Session, id_proyecto: int) -> list[str]:
    return list(
        db.execute(
            text(
                "SELECT e.Codigo FROM comprobanteconceptos cc "
                "JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "WHERE cp.IdProyecto = :p ORDER BY cc.IdComprobante"
            ),
            {"p": id_proyecto},
        ).scalars()
    )


def test_ajuste_del_lote1_corrige_el_contrato_y_los_entregables(db: Session) -> None:
    ajuste = _ajuste_de_prueba(db)
    _, juanjui = ajuste["proyectos"]
    contrato = ajuste["contrato"]

    _reaplicar(db, "026", valores=ajuste["valores"])

    assert _datos_del_contrato(db, contrato) == (
        "CT-18-002",
        "Servicio para el proyecto 'Puentes N° 4'",
        "Plazo: 40 días calendario.",
    )
    assert _entregables_del_proyecto(db, juanjui) == ["GENERAL", "GENERAL"]  # factura y NC

    bitacora = _bitacora(db, "026")
    assert [(b[0], b[2]) for b in bitacora] == [
        ("H-14", "NroDocumentoProyecto"),
        ("H-14", "ObjetoContrato"),
        ("H-14", "Observacion"),
        ("CATALOGO", "IdTipoEntregable"),
        ("CATALOGO", "IdTipoEntregable"),
    ]
    assert bitacora[0][3:] == ("CT-18002", "CT-18-002")
    eventos = _eventos_026(db)
    assert [e[:2] for e in eventos] == [("ACTUALIZAR", "contrato")] + [
        ("ACTUALIZAR", "comprobante")
    ] * 2
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_026' "
            "AND Entidad = 'contrato' AND IdEntidad = :c"
        ),
        {"c": str(contrato)},
    ).one()
    assert json.loads(antes) == {
        "numero_documento": "CT-18002",
        "objeto": None,
        "observacion": None,
    }
    assert json.loads(despues) == {
        "numero_documento": "CT-18-002",
        "objeto": "Servicio para el proyecto 'Puentes N° 4'",
        "observacion": "Plazo: 40 días calendario.",
    }

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "026", valores=ajuste["valores"])

    assert len(_bitacora(db, "026")) == len(bitacora)
    assert len(_eventos_026(db)) == len(eventos)


def test_ajuste_del_lote1_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    _reaplicar(db, "026")  # datos reales: sus RUC no existen en la base de pruebas

    assert _bitacora(db, "026") == []
    assert _eventos_026(db) == []


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("objeto_de_la_web", "ya tiene otro objeto u otra observación"),
        ("numero_ocupado", "ya lo usa otro contrato"),
        ("otra_linea", "no tiene el número de líneas esperado"),
        ("numero_desconocido", "algún contrato no se encontró"),
        ("cliente_faltante", "falta en la base alguno de los clientes"),
    ],
)
def test_ajuste_del_lote1_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    ajuste = _ajuste_de_prueba(db)
    valores = dict(ajuste["valores"])
    _, juanjui = ajuste["proyectos"]
    contrato = ajuste["contrato"]
    if alterar == "objeto_de_la_web":
        db.execute(
            text(
                "UPDATE contratosdeproyectos SET ObjetoContrato = 'Otro objeto' "
                "WHERE IdContratoProyecto = :c"
            ),
            {"c": contrato},
        )
    elif alterar == "numero_ocupado":
        _contrato_principal(db, juanjui, ajuste["clientes"][1], "CT-18-002")
    elif alterar == "otra_linea":
        otra = f.crear_comprobante(db, id_cliente=ajuste["clientes"][1], id_proyecto=juanjui)
        f.agregar_concepto(db, otra, orden=1, entregable=f.entregable(db, "PAC", "GENERAL"))
    elif alterar == "numero_desconocido":
        valores["tmp_ajuste_contrato"] = valores["tmp_ajuste_contrato"].replace(
            "'CT-18002'", "'CT-99999'"
        )
    else:
        valores["tmp_ajuste_entregable"] += (
            ",\n  (2, '20000000001', 'X', 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 0)"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "026", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "026") == []
    assert _datos_del_contrato(db, contrato)[0] == "CT-18002"
    assert _entregables_del_proyecto(db, juanjui).count("PROPUESTA_TECNICA") == 2
