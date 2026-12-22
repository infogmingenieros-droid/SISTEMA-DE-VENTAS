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
from sqlalchemy import bindparam, text
from sqlalchemy.exc import DBAPIError, OperationalError
from sqlalchemy.orm import Session

from app.herramientas.migraciones import descubrir
from app.herramientas.sql import sentencias_sql
from app.services import proyectos as proyectos_service
from app.services import saldos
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


# ----------------------------------------------------------------------------- 027


def _total(db: Session, id_comprobante: int) -> Decimal:
    return Decimal(
        _valor(db, "SELECT Total FROM comprobantespago WHERE IdComprobante = :c", c=id_comprobante)
    )


def _cesel_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de CESEL: un servicio partido en tres proyectos (uno queda vacío
    y se elimina), una NC tipo 13 que apunta a la factura de otro cliente, una línea y una
    descripción por corregir y una detracción con la fecha errada."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    servicio = f.crear_proyecto(db, cliente, nombre="CV VIEJO")
    reutilizado = f.crear_proyecto(db, cliente, nombre="PREDIAL VIEJO")
    vacio = f.crear_proyecto(db, cliente, nombre="SUBT VIEJO")
    vial = f.crear_proyecto(db, cliente, nombre="CERRO VIEJO")
    ajeno = f.crear_proyecto(db, otro, nombre="PROYECTO AJENO")

    adelanto = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=vacio)
    descuento = f.crear_comprobante(
        db, id_cliente=cliente, id_proyecto=vacio, codigo_sunat="07", valor_venta=D("100")
    )
    f.crear_nota_credito(db, id_nc=descuento, id_factura=adelanto, tipo_afectacion="DESCUENTO")
    predial = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=reutilizado)
    # Detracción depositada con la fecha errada (el año de la emisión también lo estaba).
    pac = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=servicio, fecha=date(2005, 5, 14))
    f.crear_detraccion(
        db, pac, constancia="270718467", fecha_deposito=date(2005, 5, 23), monto=D("142.00")
    )
    db.execute(
        text("UPDATE comprobantespago SET FechaEmision = '2025-05-14' WHERE IdComprobante = :c"),
        {"c": pac},
    )
    eia = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=servicio)
    credito = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=vial)
    factura_ajena = f.crear_comprobante(db, id_cliente=otro, id_proyecto=ajeno)
    db.execute(
        text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
        {"c": factura_ajena},
    )
    # NC tipo 13 del cliente registrada sobre la factura de otro cliente (hallazgo H-04).
    ajuste = f.crear_comprobante(
        db, id_cliente=otro, id_proyecto=ajeno, codigo_sunat="07", valor_venta=D("0")
    )
    f.crear_nota_credito(db, id_nc=ajuste, id_factura=factura_ajena, tipo_afectacion="AJUSTE")
    db.execute(
        text("UPDATE notascredito SET CodigoTipoNota = '13' WHERE IdComprobanteNC = :c"),
        {"c": ajuste},
    )
    db.execute(
        text(
            "UPDATE comprobantespago SET IdContratante = :cliente, IdProyecto = :p "
            "WHERE IdComprobante = :c"
        ),
        {"cliente": cliente, "p": vial, "c": ajuste},
    )

    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    f.agregar_concepto(db, adelanto, orden=1, entregable=f.entregable(db, "PAC", "GENERAL"))
    f.agregar_concepto(db, descuento, orden=1, entregable=f.entregable(db, "PAC", "GENERAL"))
    f.agregar_concepto(db, predial, orden=1, entregable=f.entregable(db, "PAC", "GENERAL"))
    f.agregar_concepto(db, pac, orden=1, entregable=propuesta)
    f.agregar_concepto(
        db,
        eia,
        orden=1,
        descripcion="EIA TRAMO ? T5",
        entregable=f.entregable(db, "AMBIENTAL", "EIA_SD"),
    )
    conservacion = f.entregable(db, "VIAL", "CONSERVACION")
    f.agregar_concepto(db, credito, orden=1, entregable=conservacion)
    f.agregar_concepto(db, ajuste, orden=1, valor_unitario=D("0"), entregable=propuesta)

    n = {c: _numero(db, c) for c in (adelanto, descuento, predial, pac, eia, credito, ajuste)}
    neto_servicio = _total(db, adelanto) + _total(db, predial) + _total(db, pac)
    neto_servicio -= _total(db, descuento)
    valores = {
        "tmp_cesel_cliente": f"  ('{_ruc(db, cliente)}')",
        "tmp_cesel_proyecto": (
            f"  (1, 'CV VIEJO', 'Servicio Oficial', 'PAC', {neto_servicio}),\n"
            f"  (2, 'predial viejo', 'EIA Oficial', 'AMBIENTAL', {_total(db, eia)}),\n"
            f"  (3, 'CERRO VIEJO', 'Vial Oficial', 'VIAL', {_total(db, credito)})"
        ),
        "tmp_cesel_ubicacion": "  (1, '08'), (1, '15'), (2, '0813'), (3, '080101')",
        "tmp_cesel_eliminar": "  ('SUBT VIEJO')",
        "tmp_cesel_comprobante": (
            f"  ('01', 'E001', {n[adelanto]}, 1, 'PRINCIPAL'), "
            f"('01', 'E001', {n[predial]}, 1, 'PRINCIPAL'),\n"
            f"  ('01', 'E001', {n[pac]}, 1, 'PRINCIPAL'),\n"
            f"  ('07', 'E001', {n[descuento]}, 1, NULL),\n"
            f"  ('01', 'E001', {n[eia]}, 2, NULL),\n"
            f"  ('01', 'E001', {n[credito]}, 3, NULL), ('07', 'E001', {n[ajuste]}, 3, NULL)"
        ),
        "tmp_cesel_contrato": (
            "  (1, 0, 'PRINCIPAL', NULL, 'Objeto del contrato', '2026-01-02', '2026-01-02', NULL, "
            "5000.00, NULL, 'Divide el 20 % inicial.'),\n"
            "  (1, 1, 'ADENDA', 'Adenda N° 1', 'Mantiene el monto', '2026-01-05', NULL, NULL, "
            "NULL, NULL, NULL),\n"
            "  (1, 2, 'ADENDA', 'Adenda N° 2', 'Reduce el monto', '2026-01-10', NULL, NULL, "
            "NULL, -1000.00, NULL)"
        ),
        "tmp_cesel_nota": (
            f"  ('E001', {n[ajuste]}, 'E001', {_numero(db, factura_ajena)}, {n[credito]})"
        ),
        "tmp_cesel_condicion": f"  ('E001', {n[credito]}, 'CREDITO')",
        "tmp_cesel_cuota": (
            f"  ('01', 'E001', {n[credito]}, 1, '2026-01-20', {_total(db, credito)}),\n"
            f"  ('07', 'E001', {n[ajuste]}, 1, '2026-01-20', 1038.00)"
        ),
        "tmp_cesel_entregable": (
            f"  ('01', 'E001', {n[pac]}, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),\n"
            f"  ('07', 'E001', {n[ajuste]}, 'PAC', 'PROPUESTA_TECNICA', 'VIAL', 'CONSERVACION')"
        ),
        "tmp_cesel_descripcion": (
            f"  ('01', 'E001', {n[eia]}, 1, 'EIA TRAMO ? T5', "
            "'EIA TRAMO - T3, CORRESPONDE AL 25% DEL SERVICIO')"
        ),
        "tmp_cesel_detraccion": (
            f"  ('E001', {n[pac]}, '270718467', 142.00, '2005-05-23', '2025-05-23')"
        ),
    }
    return {
        "valores": valores,
        "clientes": (cliente, otro),
        "proyectos": {"servicio": servicio, "eia": reutilizado, "vacio": vacio, "vial": vial},
        "comprobantes": {
            "adelanto": adelanto,
            "descuento": descuento,
            "predial": predial,
            "pac": pac,
            "eia": eia,
            "credito": credito,
            "ajuste": ajuste,
            "factura_ajena": factura_ajena,
        },
        "conservacion": conservacion,
    }


def _eventos_027(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_027' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _proyecto_de(db: Session, id_comprobante: int) -> Any:
    sql = "SELECT IdProyecto FROM comprobantespago WHERE IdComprobante = :c"
    return _valor(db, sql, c=id_comprobante)


def test_lote2_consolida_proyectos_crea_contratos_y_corrige_las_notas(db: Session) -> None:
    lote = _cesel_de_prueba(db)
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente = lote["clientes"][0]

    _reaplicar(db, "027", valores=lote["valores"])

    # Proyectos: nombre oficial y línea; el vacío se elimina con su cliente.
    filas = db.execute(
        text(
            "SELECT p.IdProyecto, p.Nombre, l.Codigo FROM proyectos p "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto IN (:a, :b, :c) ORDER BY p.IdProyecto"
        ),
        {"a": p["servicio"], "b": p["eia"], "c": p["vial"]},
    ).tuples()
    assert list(filas.all()) == [
        (p["servicio"], "Servicio Oficial", "PAC"),
        (p["eia"], "EIA Oficial", "AMBIENTAL"),
        (p["vial"], "Vial Oficial", "VIAL"),
    ]
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p", p=p["vacio"]) == 0
    sql_vinculos = "SELECT COUNT(*) FROM proyectoxcontratante WHERE IdProyecto = :p"
    assert _valor(db, sql_vinculos, p=p["vacio"]) == 0
    ubicaciones = db.execute(
        text(
            "SELECT IdProyecto, CodigoUbigeo FROM proyecto_ubicacion "
            "WHERE IdProyecto IN (:a, :b, :c) ORDER BY IdProyecto, CodigoUbigeo"
        ),
        {"a": p["servicio"], "b": p["eia"], "c": p["vial"]},
    ).tuples()
    assert list(ubicaciones.all()) == [
        (p["servicio"], "08"),
        (p["servicio"], "15"),
        (p["eia"], "0813"),
        (p["vial"], "080101"),
    ]

    # Comprobantes: mismo ID, en el proyecto de su caso.
    assert {nombre: _proyecto_de(db, id_) for nombre, id_ in c.items()} == {
        "adelanto": p["servicio"],
        "descuento": p["servicio"],
        "predial": p["servicio"],
        "pac": p["servicio"],
        "eia": p["eia"],
        "credito": p["vial"],
        "ajuste": p["vial"],
        "factura_ajena": _proyecto_de(db, c["factura_ajena"]),
    }

    # Contrato principal y sus dos adendas (sin cambio de monto y con reducción).
    contratos = db.execute(
        text(
            "SELECT IdContratoProyecto, TipoContrato, IdContratoPadre, NroDocumentoProyecto, "
            "ImporteTotal, VariacionImporte, Moneda, Estado FROM contratosdeproyectos "
            "WHERE IdProyecto = :p ORDER BY IdContratoProyecto"
        ),
        {"p": p["servicio"]},
    ).tuples()
    principal, adenda1, adenda2 = contratos.all()
    assert principal[1:] == ("PRINCIPAL", None, None, D("5000.00"), None, "PEN", "A")
    assert adenda1[1:] == ("ADENDA", principal[0], "Adenda N° 1", None, None, "PEN", "A")
    assert adenda2[1:] == ("ADENDA", principal[0], "Adenda N° 2", None, D("-1000.00"), "PEN", "A")

    def contrato_de(id_comprobante: int) -> Any:
        sql = "SELECT IdContratoProyecto FROM comprobantespago WHERE IdComprobante = :c"
        return _valor(db, sql, c=id_comprobante)

    assert [contrato_de(c[k]) for k in ("adelanto", "predial", "pac")] == [principal[0]] * 3
    assert contrato_de(c["descuento"]) is None  # la NC llega al contrato por su factura
    assert contrato_de(c["eia"]) is None

    # H-04: la NC tipo 13 modifica la factura correcta, al crédito, y cada una tiene su cuota.
    referencia = (
        "SELECT IdComprobanteFactura FROM notacredito_referencia WHERE IdComprobanteNC = :c"
    )
    assert _valor(db, referencia, c=c["ajuste"]) == c["credito"]
    condicion = "SELECT CondicionPago FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, condicion, c=c["credito"]) == "CREDITO"
    cuotas = db.execute(
        text(
            "SELECT IdComprobante, NumeroCuota, FechaVencimiento, Monto FROM comprobante_cuota "
            "WHERE IdComprobante IN (:a, :b) ORDER BY IdComprobante"
        ),
        {"a": c["credito"], "b": c["ajuste"]},
    ).tuples()
    assert sorted(cuotas.all()) == sorted(
        [
            (c["credito"], 1, date(2026, 1, 20), _total(db, c["credito"])),
            (c["ajuste"], 1, date(2026, 1, 20), D("1038.00")),
        ]
    )

    # Entregables, descripción y fecha de la detracción.
    assert _entregables_del_proyecto(db, p["servicio"]) == ["GENERAL"] * 4
    entregable = "SELECT IdTipoEntregable FROM comprobanteconceptos WHERE IdComprobante = :c"
    assert _valor(db, entregable, c=c["ajuste"]) == lote["conservacion"]
    descripcion = "SELECT Descripcion FROM comprobanteconceptos WHERE IdComprobante = :c"
    assert _valor(db, descripcion, c=c["eia"]) == "EIA TRAMO - T3, CORRESPONDE AL 25% DEL SERVICIO"
    fecha = "SELECT FechaDetraccion FROM detracciones WHERE IdComprobante = :c"
    assert _valor(db, fecha, c=c["pac"]) == date(2025, 5, 23)

    bitacora = _bitacora(db, "027")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre")] * 4  # 3 nombres oficiales y el proyecto eliminado
        + [("H-13", "IdLineaServicio")] * 3
        + [("H-13", "CodigoUbigeo")] * 4
        + [("H-13", "IdProyecto")] * 4  # adelanto, descuento, predial y EIA
        + [("H-13", "IdContratante")]
        + [("H-14", "ImporteTotal")]
        + [("H-14", "VariacionImporte")] * 2
        + [("H-14", "IdContratoProyecto")] * 3
        + [("H-18", "CondicionPago"), ("H-18", "FechaVencimiento y Monto")]
        + [("H-04", "FechaVencimiento y Monto"), ("H-04", "IdComprobanteFactura")]
        + [("CATALOGO", "IdTipoEntregable")] * 2
        + [("H-29", "Descripcion"), ("H-20", "FechaDetraccion")]
    )
    assert ("H-04", f"07-E001-{_numero(db, c['ajuste'])}", "IdComprobanteFactura") == next(
        b[:3] for b in bitacora if b[2] == "IdComprobanteFactura"
    )
    eventos = _eventos_027(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")] * 3
        + [("ELIMINAR", "proyecto")]
        + [("CREAR", "contrato")] * 3
        + [("ACTUALIZAR", "comprobante")] * 4  # proyectos
        + [("ACTUALIZAR", "comprobante")] * 3  # contrato
        + [("ACTUALIZAR", "comprobante")] * 4  # condición, 2 cronogramas y referencia
        + [("ACTUALIZAR", "comprobante")] * 3  # 2 entregables y la descripción
        + [("ACTUALIZAR", "detraccion")]
    )
    eliminado = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_027' "
            "AND Accion = 'ELIMINAR'"
        )
    ).one()
    assert json.loads(eliminado[0]) == {
        "nombre": "SUBT VIEJO",
        "id_linea_servicio": None,
        "clientes": [cliente],
        "ubicaciones": [],
    }
    assert eliminado[1] is None
    nota = json.loads(
        _valor(
            db,
            "SELECT Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_027' "
            "AND IdEntidad = :c AND JSON_CONTAINS_PATH(Despues, 'one', '$.facturas')",
            c=str(c["ajuste"]),
        )
    )
    assert nota == {"facturas": [c["credito"]]}

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "027", valores=lote["valores"])

    assert len(_bitacora(db, "027")) == len(bitacora)
    assert len(_eventos_027(db)) == len(eventos)
    total_contratos = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, total_contratos, p=p["servicio"]) == 3
    total_cuotas = "SELECT COUNT(*) FROM comprobante_cuota WHERE IdComprobante IN (:a, :b)"
    assert _valor(db, total_cuotas, a=c["credito"], b=c["ajuste"]) == 2


def test_lote2_sin_su_cliente_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre="T3-SUBT 3")

    _reaplicar(db, "027")  # datos reales: el RUC de CESEL no existe en la base de pruebas

    assert _bitacora(db, "027") == []
    assert _eventos_027(db) == []
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p", p=proyecto) == 1


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("comprobante_fuera_del_lote", "tiene comprobantes que no figuran en el lote"),
        ("proyecto_vacio_con_ubicacion", "el proyecto a eliminar tiene otros clientes"),
        ("contrato_distinto", "ya existe con otro monto"),
        ("referencia_distinta", "no modifica la factura esperada"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("descripcion_editada", "la descripción de una línea no es la esperada"),
        ("constancia_distinta", "no tiene la constancia, el monto o la fecha esperados"),
        ("neto_distinto", "no coincide con el de sus documentos"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
    ],
)
def test_lote2_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _cesel_de_prueba(db)
    valores = dict(lote["valores"])
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente = lote["clientes"][0]
    if alterar == "comprobante_fuera_del_lote":
        f.crear_comprobante(db, id_cliente=cliente, id_proyecto=p["vial"])
    elif alterar == "proyecto_vacio_con_ubicacion":
        db.execute(
            text("INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '15')"),
            {"p": p["vacio"]},
        )
    elif alterar == "contrato_distinto":
        _contrato_principal(db, p["servicio"], cliente, "CT-WEB")
    elif alterar == "referencia_distinta":
        valores["tmp_cesel_nota"] = (
            f"  ('E001', {_numero(db, c['ajuste'])}, 'E001', {_numero(db, c['predial'])}, "
            f"{_numero(db, c['credito'])})"
        )
    elif alterar == "cuota_distinta":
        db.execute(
            text(
                "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, "
                "Monto) VALUES (:c, 1, '2026-02-15', 500.00)"
            ),
            {"c": c["ajuste"]},
        )
    elif alterar == "descripcion_editada":
        db.execute(
            text("UPDATE comprobanteconceptos SET Descripcion = 'OTRA' WHERE IdComprobante = :c"),
            {"c": c["eia"]},
        )
    elif alterar == "constancia_distinta":
        valores["tmp_cesel_detraccion"] = valores["tmp_cesel_detraccion"].replace(
            "'270718467'", "'999999999'"
        )
    elif alterar == "neto_distinto":
        valores["tmp_cesel_proyecto"] = valores["tmp_cesel_proyecto"].replace(
            "'PAC', ", "'PAC', 1 + ", 1
        )
    else:
        valores["tmp_cesel_proyecto"] = valores["tmp_cesel_proyecto"].replace(
            "CERRO VIEJO", "OTRO NOMBRE"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "027", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "027") == []
    assert _eventos_027(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=p["servicio"]) == "CV VIEJO"
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p", p=p["vacio"]) == 1
    assert _proyecto_de(db, c["adelanto"]) == p["vacio"]


# ----------------------------------------------------------------------------- 028

_PENDIENTE = "Existe informacion de detraccion incompleta; pendiente completar datos"


def _ecocel_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de ECOCEL: un servicio partido en dos proyectos (el vacío se
    elimina con sus filas de bkproyectoxobjetoestudio), una factura anulada por NC, un contrato
    por crear, una fecha de emisión y un entregable por corregir, una factura al crédito sin
    cuotas y detracciones pendientes que ya tienen su constancia SPOT. Otro proyecto del
    cliente queda fuera del lote."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    monitoreo = f.crear_proyecto(db, cliente, nombre="MONITOREO VIEJO")
    db.execute(
        text(
            "UPDATE proyectos SET IdLineaServicio = (SELECT IdLineaServicio "
            "FROM cat_linea_servicio WHERE Codigo = 'AMBIENTAL') WHERE IdProyecto = :p"
        ),
        {"p": monitoreo},
    )
    anulado = f.crear_proyecto(db, cliente, nombre="CHACHAPOYAS VIEJO")
    expedientes = f.crear_proyecto(db, cliente, nombre="CAJAMARCA VIEJO")
    vacio = f.crear_proyecto(db, cliente, nombre="CAJAMARCA DUPLICADO ")  # espacio final
    jaen = f.crear_proyecto(db, cliente, nombre="JAEN VIEJO")
    fuera = f.crear_proyecto(db, cliente, nombre="FORTALEZA")

    monitoreo1 = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=monitoreo)
    monitoreo2 = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=monitoreo)
    chachapoyas = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=anulado)
    anulacion = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=anulado, codigo_sunat="07")
    f.crear_nota_credito(db, id_nc=anulacion, id_factura=chachapoyas)
    cajamarca = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=expedientes)
    movida = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=vacio)
    # Emitida el 10/01 según la base y el 12/01 según su PDF; su detracción es posterior.
    emision = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=jaen, fecha=date(2026, 1, 10))
    f.crear_detraccion(db, emision)
    # Al crédito según su PDF; su detracción y la de otra factura están pendientes, aunque
    # ya tienen su constancia SPOT.
    credito = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=jaen)
    spot = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=jaen)
    for factura, constancia, observacion in (
        (credito, "303939733", _PENDIENTE),
        (spot, "282642709", None),
    ):
        detraccion = f.crear_detraccion(db, factura, estado="PENDIENTE")
        db.execute(
            text(
                "UPDATE detracciones SET NumeroConstancia = :n, Observacion = :o "
                "WHERE IdDetraccion = :d"
            ),
            {"n": constancia, "o": observacion, "d": detraccion},
        )
    ajena = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=fuera)

    expediente = "EXPEDIENTE_INDIVIDUAL"
    f.agregar_concepto(db, cajamarca, orden=1, entregable=f.entregable(db, "PAC", expediente))
    f.agregar_concepto(db, movida, orden=1, entregable=f.entregable(db, "AMBIENTAL", expediente))
    for fila, proyecto, objeto, estado in (
        (910001, vacio, 1, "S"),
        (910002, vacio, 4, "N"),
        (910003, expedientes, 1, "S"),
    ):
        db.execute(
            text(
                "INSERT INTO bkproyectoxobjetoestudio "
                "(IdProyectoxObjectoEstudio, IdProyecto, IdObjetoEstudio, Estado) "
                "VALUES (:i, :p, :o, :e)"
            ),
            {"i": fila, "p": proyecto, "o": objeto, "e": estado},
        )

    comprobantes = {
        "monitoreo1": monitoreo1,
        "monitoreo2": monitoreo2,
        "chachapoyas": chachapoyas,
        "anulacion": anulacion,
        "cajamarca": cajamarca,
        "movida": movida,
        "emision": emision,
        "credito": credito,
        "spot": spot,
        "ajena": ajena,
    }
    n = {k: _numero(db, c) for k, c in comprobantes.items()}
    t = {k: _total(db, c) for k, c in comprobantes.items()}
    neto = {
        1: t["monitoreo1"] + t["monitoreo2"],
        2: t["chachapoyas"] - t["anulacion"],
        3: t["cajamarca"] + t["movida"],
        4: t["emision"] + t["credito"] + t["spot"],
    }
    neto_cliente = sum(neto.values(), t["ajena"])
    valores = {
        "tmp_ecocel_cliente": f"  ('{_ruc(db, cliente)}', {neto_cliente})",
        "tmp_ecocel_proyecto": (
            f"  (1, 'MONITOREO VIEJO', 'Monitoreo Oficial', 'AMBIENTAL', {neto[1]}),\n"
            f"  (2, 'CHACHAPOYAS VIEJO', 'Chachapoyas Oficial', 'PAC', {neto[2]}),\n"
            f"  (3, 'CAJAMARCA VIEJO', 'Cajamarca Oficial', 'PAC', {neto[3]}),\n"
            f"  (4, 'JAEN VIEJO', 'Jaén Oficial', 'PAC', {neto[4]})"
        ),
        "tmp_ecocel_ubicacion": (
            "  (1, '150101'), (2, '0801'), (2, '0813'), (3, '080101'), (3, '080108'), "
            "(4, '08'), (4, '15')"
        ),
        "tmp_ecocel_eliminar": "  ('CAJAMARCA DUPLICADO')",
        "tmp_ecocel_objeto_estudio": (
            "  ('CAJAMARCA DUPLICADO', 1, 'S'), ('CAJAMARCA DUPLICADO', 4, 'N')"
        ),
        "tmp_ecocel_comprobante": (
            f"  ('01', 'E001', {n['monitoreo1']}, 1, 'PRINCIPAL'), "
            f"('01', 'E001', {n['monitoreo2']}, 1, 'PRINCIPAL'),\n"
            f"  ('01', 'E001', {n['chachapoyas']}, 2, NULL), "
            f"('07', 'E001', {n['anulacion']}, 2, NULL),\n"
            f"  ('01', 'E001', {n['cajamarca']}, 3, NULL), "
            f"('01', 'E001', {n['movida']}, 3, NULL),\n"
            f"  ('01', 'E001', {n['emision']}, 4, NULL), ('01', 'E001', {n['credito']}, 4, NULL), "
            f"('01', 'E001', {n['spot']}, 4, NULL)"
        ),
        "tmp_ecocel_contrato": (
            "  (1, 'ECO-T-001', 'Objeto literal del contrato', '2018-03-20', '2018-03-21', "
            f"NULL, {neto[1] - D('0.02')}, 'Suscrito bajo la razón social anterior.')"
        ),
        "tmp_ecocel_entregable": (
            f"  ('01', 'E001', {n['movida']}, 'AMBIENTAL', 'EXPEDIENTE_INDIVIDUAL', 'PAC', "
            "'EXPEDIENTE_INDIVIDUAL')"
        ),
        "tmp_ecocel_fecha": f"  ('E001', {n['emision']}, '2026-01-10', '2026-01-12')",
        "tmp_ecocel_condicion": f"  ('E001', {n['credito']}, 'CREDITO')",
        "tmp_ecocel_cuota": (
            f"  ('E001', {n['credito']}, 1, '2026-02-15', {t['credito'] - D('142.00')})"
        ),
        "tmp_ecocel_detraccion": (
            f"  ('E001', {n['credito']}, '303939733', 142.00, '2026-02-10', 142.00, 'CLIENTE'),\n"
            f"  ('E001', {n['spot']}, '282642709', 142.00, '2026-01-20', 143.00, 'CLIENTE')"
        ),
    }
    return {
        "valores": valores,
        "clientes": (cliente, otro),
        "proyectos": {
            "monitoreo": monitoreo,
            "anulado": anulado,
            "expedientes": expedientes,
            "vacio": vacio,
            "jaen": jaen,
            "fuera": fuera,
        },
        "comprobantes": comprobantes,
        "neto": neto,
    }


def _eventos_028(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_028' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _filas_bk(db: Session, id_proyecto: int) -> list[tuple[int, int, str | None]]:
    filas = db.execute(
        text(
            "SELECT IdProyectoxObjectoEstudio, IdObjetoEstudio, Estado "
            "FROM bkproyectoxobjetoestudio WHERE IdProyecto = :p ORDER BY 1"
        ),
        {"p": id_proyecto},
    ).tuples()
    return list(filas.all())


def test_lote3_consolida_proyectos_crea_el_contrato_y_registra_las_detracciones(
    db: Session,
) -> None:
    lote = _ecocel_de_prueba(db)
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente = lote["clientes"][0]

    _reaplicar(db, "028", valores=lote["valores"])

    # Proyectos: nombre oficial y línea; el de fuera del lote no cambia; el vacío se elimina
    # con su cliente y sus filas heredadas (las del proyecto que queda siguen).
    filas = db.execute(
        text(
            "SELECT p.IdProyecto, p.Nombre, l.Codigo FROM proyectos p "
            "LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto IN :ids ORDER BY p.IdProyecto"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(p.values())},
    ).tuples()
    assert list(filas.all()) == [
        (p["monitoreo"], "Monitoreo Oficial", "AMBIENTAL"),
        (p["anulado"], "Chachapoyas Oficial", "PAC"),
        (p["expedientes"], "Cajamarca Oficial", "PAC"),
        (p["jaen"], "Jaén Oficial", "PAC"),
        (p["fuera"], "FORTALEZA", None),
    ]
    sql_vinculos = "SELECT COUNT(*) FROM proyectoxcontratante WHERE IdProyecto = :p"
    assert _valor(db, sql_vinculos, p=p["vacio"]) == 0
    assert _filas_bk(db, p["vacio"]) == []
    assert _filas_bk(db, p["expedientes"]) == [(910003, 1, "S")]
    ubicaciones = db.execute(
        text(
            "SELECT IdProyecto, CodigoUbigeo FROM proyecto_ubicacion "
            "WHERE IdProyecto IN :ids ORDER BY IdProyecto, CodigoUbigeo"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(p.values())},
    ).tuples()
    assert list(ubicaciones.all()) == [
        (p["monitoreo"], "150101"),
        (p["anulado"], "0801"),
        (p["anulado"], "0813"),
        (p["expedientes"], "080101"),
        (p["expedientes"], "080108"),
        (p["jaen"], "08"),
        (p["jaen"], "15"),
    ]

    # Comprobantes: mismo ID; solo el del proyecto vacío cambia de proyecto.
    assert _proyecto_de(db, c["movida"]) == p["expedientes"]
    assert _proyecto_de(db, c["anulacion"]) == p["anulado"]
    assert _proyecto_de(db, c["ajena"]) == p["fuera"]

    # Contrato principal con el monto literal y sus 2 facturas.
    contrato = db.execute(
        text(
            "SELECT IdContratoProyecto, IdContratante1, TipoContrato, NroDocumentoProyecto, "
            "ObjetoContrato, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Moneda, "
            "Observacion, Estado FROM contratosdeproyectos WHERE IdProyecto = :p"
        ),
        {"p": p["monitoreo"]},
    ).one()
    assert tuple(contrato[1:]) == (
        cliente,
        "PRINCIPAL",
        "ECO-T-001",
        "Objeto literal del contrato",
        date(2018, 3, 20),
        date(2018, 3, 21),
        None,
        lote["neto"][1] - D("0.02"),
        "PEN",
        "Suscrito bajo la razón social anterior.",
        "A",
    )
    vinculadas = db.execute(
        text("SELECT IdComprobante FROM comprobantespago WHERE IdContratoProyecto = :k"),
        {"k": contrato[0]},
    ).scalars()
    assert sorted(vinculadas.all()) == sorted([c["monitoreo1"], c["monitoreo2"]])

    # Entregable, fecha de emisión, crédito con su cuota y detracciones registradas.
    entregable = "SELECT IdTipoEntregable FROM comprobanteconceptos WHERE IdComprobante = :c"
    expediente_pac = f.entregable(db, "PAC", "EXPEDIENTE_INDIVIDUAL")
    assert _valor(db, entregable, c=c["movida"]) == expediente_pac
    emision = "SELECT FechaEmision FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, emision, c=c["emision"]) == date(2026, 1, 12)
    condicion = "SELECT CondicionPago FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, condicion, c=c["credito"]) == "CREDITO"
    cuotas = db.execute(
        text(
            "SELECT NumeroCuota, FechaVencimiento, Monto FROM comprobante_cuota "
            "WHERE IdComprobante = :c"
        ),
        {"c": c["credito"]},
    ).tuples()
    assert list(cuotas.all()) == [(1, date(2026, 2, 15), _total(db, c["credito"]) - 142)]
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, NumeroConstancia, MontoDetraccion, MontoDepositado, "
            "FechaDetraccion, DepositadoPor, Observacion FROM detracciones "
            "WHERE IdComprobante IN (:a, :b) ORDER BY IdComprobante"
        ),
        {"a": c["credito"], "b": c["spot"]},
    ).tuples()
    assert list(detracciones.all()) == [
        (
            c["credito"],
            "REGISTRADA",
            "303939733",
            D("142.00"),
            D("142.00"),
            date(2026, 2, 10),
            "CLIENTE",
            None,
        ),
        (
            c["spot"],
            "REGISTRADA",
            "282642709",
            D("142.00"),
            D("143.00"),
            date(2026, 1, 20),
            "CLIENTE",
            None,
        ),
    ]

    bitacora = _bitacora(db, "028")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre")] * 5  # 4 nombres oficiales y el proyecto eliminado
        + [("H-13", "IdLineaServicio")] * 3  # el de monitoreo ya tenía su línea
        + [("H-13", "CodigoUbigeo")] * 7
        + [("H-13", "IdProyecto")]
        + [("H-14", "ImporteTotal")]
        + [("H-14", "IdContratoProyecto")] * 2
        + [("H-13", "fila")] * 2
        + [("H-13", "IdContratante")]
        + [("CATALOGO", "IdTipoEntregable")]
        + [("H-30", "FechaEmision")]
        + [("H-18", "CondicionPago"), ("H-18", "FechaVencimiento y Monto")]
        + [("H-22", "Estado")] * 2
        + [("H-22", "FechaDetraccion")] * 2
        + [("H-22", "MontoDepositado")] * 2
        + [("H-21", "DepositadoPor")] * 2
        + [("H-22", "Observacion")]
    )
    assert [b[1:] for b in bitacora if b[2] == "fila"] == [
        (
            f"proyecto {p['vacio']} objeto 1",
            "fila",
            "IdProyectoxObjectoEstudio=910001; IdObjetoEstudio=1; Estado=S",
            None,
        ),
        (
            f"proyecto {p['vacio']} objeto 4",
            "fila",
            "IdProyectoxObjectoEstudio=910002; IdObjetoEstudio=4; Estado=N",
            None,
        ),
    ]
    registro = f"01-E001-{_numero(db, c['emision'])}"
    assert ("H-30", registro, "FechaEmision", "2026-01-10", "2026-01-12") in bitacora
    eventos = _eventos_028(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")] * 4
        + [("ACTUALIZAR", "comprobante")]  # proyecto
        + [("CREAR", "contrato")]
        + [("ACTUALIZAR", "comprobante")] * 2  # contrato
        + [("ELIMINAR", "proyecto")]
        + [("ACTUALIZAR", "comprobante")] * 4  # entregable, fecha, condición y cuotas
        + [("ACTUALIZAR", "detraccion")] * 2
    )

    def auditoria(accion: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_028' "
                "AND Accion = :a AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"a": accion, "i": str(id_entidad)},
        ).tuples()
        return [(json.loads(a) if a else None, json.loads(d) if d else None) for a, d in filas]

    assert auditoria("ELIMINAR", p["vacio"]) == [
        (
            {
                "nombre": "CAJAMARCA DUPLICADO ",
                "id_linea_servicio": None,
                "clientes": [cliente],
                "ubicaciones": [],
            },
            None,
        )
    ]
    id_detraccion = "SELECT IdDetraccion FROM detracciones WHERE IdComprobante = :c"
    assert auditoria("ACTUALIZAR", _valor(db, id_detraccion, c=c["credito"])) == [
        (
            {
                "estado": "PENDIENTE",
                "fecha_detraccion": None,
                "monto_depositado": None,
                "depositado_por": None,
                "observacion": _PENDIENTE,
            },
            {
                "estado": "REGISTRADA",
                "fecha_detraccion": "2026-02-10",
                "monto_depositado": "142.00",
                "depositado_por": "CLIENTE",
                "observacion": None,
            },
        )
    ]
    assert auditoria("ACTUALIZAR", c["credito"])[-1] == (
        {"cuotas": []},
        {"cuotas": [{"numero": 1, "vencimiento": "2026-02-15", "monto": "1038.00"}]},
    )

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "028", valores=lote["valores"])

    assert len(_bitacora(db, "028")) == len(bitacora)
    assert len(_eventos_028(db)) == len(eventos)
    total_contratos = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, total_contratos, p=p["monitoreo"]) == 1
    total_cuotas = "SELECT COUNT(*) FROM comprobante_cuota WHERE IdComprobante = :c"
    assert _valor(db, total_cuotas, c=c["credito"]) == 1


def test_lote3_sin_su_cliente_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre="DIA CAMINOS VECINALES CAJAMARCA")

    _reaplicar(db, "028")  # datos reales: el RUC de ECOCEL no existe en la base de pruebas

    assert _bitacora(db, "028") == []
    assert _eventos_028(db) == []
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p", p=proyecto) == 1


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("comprobante_fuera_del_lote", "tiene comprobantes que no figuran en el lote"),
        ("objeto_distinto", "los objetos de estudio del proyecto a eliminar no son los"),
        ("contrato_distinto", "ya existe con otro monto"),
        ("numero_ocupado", "ya lo usa un contrato de otro proyecto"),
        ("fecha_distinta", "la fecha de emisión de una factura no es la esperada"),
        ("detraccion_antes_de_la_emision", "quedaría antes de la emisión"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("cuota_sin_detraccion", "no suman el total menos la detracción"),
        ("observacion_editada", "no tiene la constancia, el monto o el estado esperados"),
        ("neto_distinto", "el facturado neto de un servicio no coincide"),
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
    ],
)
def test_lote3_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _ecocel_de_prueba(db)
    valores = dict(lote["valores"])
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente, otro = lote["clientes"]
    if alterar == "comprobante_fuera_del_lote":
        # De otro cliente del proyecto, para que el control del cliente no lo detecte antes.
        db.execute(
            text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
            {"p": p["jaen"], "c": otro},
        )
        f.crear_comprobante(db, id_cliente=otro, id_proyecto=p["jaen"])
    elif alterar == "objeto_distinto":
        db.execute(
            text(
                "UPDATE bkproyectoxobjetoestudio SET Estado = 'N' "
                "WHERE IdProyectoxObjectoEstudio = 910001"
            )
        )
    elif alterar == "contrato_distinto":
        _contrato_principal(db, p["monitoreo"], cliente, "ECO-T-001")
    elif alterar == "numero_ocupado":
        _contrato_principal(db, p["fuera"], cliente, "ECOT001")
    elif alterar == "fecha_distinta":
        valores["tmp_ecocel_fecha"] = valores["tmp_ecocel_fecha"].replace(
            "'2026-01-10'", "'2026-01-09'"
        )
    elif alterar == "detraccion_antes_de_la_emision":
        db.execute(
            text("UPDATE detracciones SET FechaDetraccion = '2026-01-11' WHERE IdComprobante = :c"),
            {"c": c["emision"]},
        )
    elif alterar == "cuota_distinta":
        db.execute(
            text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
            {"c": c["credito"]},
        )
        db.execute(
            text(
                "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, "
                "Monto) VALUES (:c, 1, '2026-03-01', 1038.00)"
            ),
            {"c": c["credito"]},
        )
    elif alterar == "cuota_sin_detraccion":
        valores["tmp_ecocel_cuota"] = valores["tmp_ecocel_cuota"].replace("1038.00", "1180.00")
    elif alterar == "observacion_editada":
        db.execute(
            text("UPDATE detracciones SET Observacion = 'Revisada' WHERE IdComprobante = :c"),
            {"c": c["credito"]},
        )
    elif alterar == "neto_distinto":
        valores["tmp_ecocel_proyecto"] = valores["tmp_ecocel_proyecto"].replace(
            "'PAC', ", "'PAC', 1 + ", 1
        )
    elif alterar == "neto_del_cliente_distinto":
        valores["tmp_ecocel_cliente"] = valores["tmp_ecocel_cliente"].replace(", ", ", 1 + ")
    else:
        valores["tmp_ecocel_proyecto"] = valores["tmp_ecocel_proyecto"].replace(
            "JAEN VIEJO", "OTRO NOMBRE"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "028", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "028") == []
    assert _eventos_028(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=p["jaen"]) == "JAEN VIEJO"
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p", p=p["vacio"]) == 1
    assert len(_filas_bk(db, p["vacio"])) == 2
    assert _proyecto_de(db, c["movida"]) == p["vacio"]


# ----------------------------------------------------------------------------- 029

_EXCEL_SIN_CONSTANCIA = (
    "El Excel enlaza la constancia, sin número ni fecha: registrarla desde el documento o el "
    "extracto del Banco de la Nación."
)


def _sin_depositante_ni_codigo(db: Session, id_comprobante: int) -> None:
    """Como las detracciones registradas históricas (H-21)."""
    db.execute(
        text(
            "UPDATE detracciones SET DepositadoPor = NULL, CodigoBienServicio = NULL "
            "WHERE IdComprobante = :c"
        ),
        {"c": id_comprobante},
    )


def _fcisa_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de FCISA: un servicio con contrato por crear (2 facturas, una
    al contado y otra al crédito con su detracción pendiente) y otro sin contrato (al crédito,
    con el entregable por corregir); detracciones registradas sin depositante ni código y un
    abono registrado con un monto menor que el del estado de cuenta."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    santa_rosa = f.crear_proyecto(db, cliente, nombre="STA ROSA VIEJO")
    db.execute(
        text(
            "UPDATE proyectos SET IdLineaServicio = (SELECT IdLineaServicio "
            "FROM cat_linea_servicio WHERE Codigo = 'PAC') WHERE IdProyecto = :p"
        ),
        {"p": santa_rosa},
    )
    leon = f.crear_proyecto(db, cliente, nombre="LEON VIEJO")

    contado = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=santa_rosa)
    f.crear_detraccion(db, contado, constancia="197194597")
    _sin_depositante_ni_codigo(db, contado)
    f.registrar_pago(db, contado, monto=D("500.00"), fecha=date(2026, 1, 20), banco=2)
    # El estado de cuenta dice 538.00; el registro, 537.00.
    abono = f.registrar_pago(db, contado, monto=D("537.00"), fecha=date(2026, 2, 14), banco=2)
    expedientes = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=leon)
    f.crear_detraccion(db, expedientes, constancia="184681473")
    _sin_depositante_ni_codigo(db, expedientes)
    credito = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=santa_rosa)
    pendiente = f.crear_detraccion(db, credito, estado="PENDIENTE")
    db.execute(
        text("UPDATE detracciones SET Observacion = :o WHERE IdDetraccion = :d"),
        {"o": _EXCEL_SIN_CONSTANCIA, "d": pendiente},
    )
    general = f.entregable(db, "PAC", "GENERAL")
    for comprobante in (contado, expedientes, credito):
        f.agregar_concepto(db, comprobante, orden=1, entregable=general)

    comprobantes = {"contado": contado, "expedientes": expedientes, "credito": credito}
    n = {k: _numero(db, c) for k, c in comprobantes.items()}
    t = {k: _total(db, c) for k, c in comprobantes.items()}
    neto = {1: t["contado"] + t["credito"], 2: t["expedientes"]}
    valores = {
        "tmp_fcisa_cliente": f"  ('{_ruc(db, cliente)}', {neto[1] + neto[2]})",
        "tmp_fcisa_proyecto": (
            f"  (1, 'STA ROSA VIEJO', 'Vía Expresa Oficial', 'PAC', {neto[1]}),\n"
            f"  (2, 'LEON VIEJO', 'Quebrada León Oficial', 'PAC', {neto[2]})"
        ),
        "tmp_fcisa_ubicacion": "  (1, '080101'), (1, '080108'), (1, '0813')",
        "tmp_fcisa_comprobante": (
            f"  ('01', 'E001', {n['contado']}, 1, 'PRINCIPAL'), "
            f"('01', 'E001', {n['credito']}, 1, 'PRINCIPAL'),\n"
            f"  ('01', 'E001', {n['expedientes']}, 2, NULL)"
        ),
        "tmp_fcisa_contrato": (
            "  (1, NULL, 'Objeto del proyecto ''VÍA EXPRESA''', '2021-12-02', '2021-12-01', "
            "NULL, 5000.00, 'La factura menciona ''ADENDA''.')"
        ),
        "tmp_fcisa_entregable": (
            f"  ('01', 'E001', {n['expedientes']}, 'PAC', 'GENERAL', 'PAC', "
            "'EXPEDIENTE_INDIVIDUAL')"
        ),
        "tmp_fcisa_condicion": (
            f"  ('E001', {n['contado']}, 'CONTADO'), ('E001', {n['expedientes']}, 'CREDITO'),\n"
            f"  ('E001', {n['credito']}, 'CREDITO')"
        ),
        "tmp_fcisa_cuota": (
            f"  ('E001', {n['expedientes']}, 1, '2026-02-15', 1038.00),\n"
            f"  ('E001', {n['credito']}, 1, '2026-02-20', 1038.00)"
        ),
        "tmp_fcisa_detraccion": (
            f"  ('E001', {n['contado']}, '197194597', 142.00, '2026-01-16', 142.00, 'CLIENTE', "
            "'022', NULL),\n"
            f"  ('E001', {n['expedientes']}, '184681473', 142.00, '2026-01-16', 142.00, "
            "'CLIENTE', '022', NULL),\n"
            f"  ('E001', {n['credito']}, '183930165', 142.00, '2026-01-25', 142.00, 'CLIENTE', "
            "'022', 'Operación 1702054944, periodo 202601')"
        ),
        "tmp_fcisa_deposito": (
            f"  ('E001', {n['contado']}, 'BBVA', '2026-02-14', 537.00, 538.00, '1061')"
        ),
    }
    return {
        "valores": valores,
        "clientes": (cliente, otro),
        "proyectos": {"santa_rosa": santa_rosa, "leon": leon},
        "comprobantes": comprobantes,
        "abono": abono,
        "pendiente": pendiente,
        "general": general,
    }


def _eventos_029(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_029' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _abono(db: Session, id_deposito: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT d.MontoTotalDepositado, d.NumeroOperacion, p.IdPagoFactura, p.MontoAplicado, "
            "p.MontoConsumidoDeposito FROM depositosbanco d "
            "JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDepositoBancario "
            "WHERE d.IdDepositoBancario = :d"
        ),
        {"d": id_deposito},
    ).one()
    return tuple(fila)


def test_lote4_crea_el_contrato_registra_detracciones_y_corrige_el_abono(db: Session) -> None:
    lote = _fcisa_de_prueba(db)
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente = lote["clientes"][0]

    _reaplicar(db, "029", valores=lote["valores"])

    # Proyectos: nombre oficial, línea (León no la tenía) y ámbito (León queda sin ámbito).
    filas = db.execute(
        text(
            "SELECT p.IdProyecto, p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo "
            "ORDER BY u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) "
            "FROM proyectos p JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto IN (:a, :b) ORDER BY p.IdProyecto"
        ),
        {"a": p["santa_rosa"], "b": p["leon"]},
    ).tuples()
    assert list(filas.all()) == [
        (p["santa_rosa"], "Vía Expresa Oficial", "PAC", "080101,080108,0813"),
        (p["leon"], "Quebrada León Oficial", "PAC", None),
    ]

    # Contrato principal sin número, con sus 2 facturas; la de León queda sin contrato.
    contrato = db.execute(
        text(
            "SELECT IdContratoProyecto, IdContratante1, TipoContrato, NroDocumentoProyecto, "
            "ObjetoContrato, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Moneda, "
            "Observacion, Estado FROM contratosdeproyectos WHERE IdProyecto = :p"
        ),
        {"p": p["santa_rosa"]},
    ).one()
    assert tuple(contrato[1:]) == (
        cliente,
        "PRINCIPAL",
        None,
        "Objeto del proyecto 'VÍA EXPRESA'",
        date(2021, 12, 2),
        date(2021, 12, 1),
        None,
        D("5000.00"),
        "PEN",
        "La factura menciona 'ADENDA'.",
        "A",
    )
    contrato_de = "SELECT IdContratoProyecto FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, contrato_de, c=c["contado"]) == contrato[0]
    assert _valor(db, contrato_de, c=c["credito"]) == contrato[0]
    assert _valor(db, contrato_de, c=c["expedientes"]) is None
    sin_contrato = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, sin_contrato, p=p["leon"]) == 0

    # Entregable, condición de pago y cuotas.
    entregable = "SELECT IdTipoEntregable FROM comprobanteconceptos WHERE IdComprobante = :c"
    expediente = f.entregable(db, "PAC", "EXPEDIENTE_INDIVIDUAL")
    assert _valor(db, entregable, c=c["expedientes"]) == expediente
    assert _valor(db, entregable, c=c["contado"]) == lote["general"]
    condicion = "SELECT CondicionPago FROM comprobantespago WHERE IdComprobante = :c"
    assert [_valor(db, condicion, c=c[k]) for k in ("contado", "expedientes", "credito")] == [
        "CONTADO",
        "CREDITO",
        "CREDITO",
    ]
    cuotas = db.execute(
        text(
            "SELECT IdComprobante, NumeroCuota, FechaVencimiento, Monto FROM comprobante_cuota "
            "WHERE IdComprobante IN (:a, :b, :c) ORDER BY IdComprobante"
        ),
        {"a": c["contado"], "b": c["expedientes"], "c": c["credito"]},
    ).tuples()
    assert sorted(cuotas.all()) == sorted(
        [
            (c["expedientes"], 1, date(2026, 2, 15), D("1038.00")),
            (c["credito"], 1, date(2026, 2, 20), D("1038.00")),
        ]
    )

    # Detracciones: la pendiente queda registrada; las 3 con depositante y código.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, NumeroConstancia, MontoDepositado, FechaDetraccion, "
            "DepositadoPor, CodigoBienServicio, Observacion FROM detracciones "
            "WHERE IdComprobante IN (:a, :b, :c) ORDER BY IdComprobante"
        ),
        {"a": c["contado"], "b": c["expedientes"], "c": c["credito"]},
    ).tuples()
    assert list(detracciones.all()) == [
        (
            c["contado"],
            "REGISTRADA",
            "197194597",
            D("142.00"),
            date(2026, 1, 16),
            "CLIENTE",
            "022",
            None,
        ),
        (
            c["expedientes"],
            "REGISTRADA",
            "184681473",
            D("142.00"),
            date(2026, 1, 16),
            "CLIENTE",
            "022",
            None,
        ),
        (
            c["credito"],
            "REGISTRADA",
            "183930165",
            D("142.00"),
            date(2026, 1, 25),
            "CLIENTE",
            "022",
            "Operación 1702054944, periodo 202601",
        ),
    ]

    # El abono y su aplicación quedan con el monto del estado de cuenta: la factura, pagada.
    monto, operacion, id_pago, aplicado, consumido = _abono(db, lote["abono"])
    assert (monto, operacion, aplicado, consumido) == (
        D("538.00"),
        "1061",
        D("538.00"),
        D("538.00"),
    )
    cobranza = saldos.cobranzas(db, ids=[c["contado"]])[0].saldo
    assert (cobranza.saldo, cobranza.estado) == (D("0.00"), "PAGADA")

    bitacora = _bitacora(db, "029")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre")] * 2
        + [("H-13", "IdLineaServicio")]
        + [("H-13", "CodigoUbigeo")] * 3
        + [("H-14", "ImporteTotal")]
        + [("H-14", "IdContratoProyecto")] * 2
        + [("CATALOGO", "IdTipoEntregable")]
        + [("H-18", "CondicionPago")] * 3
        + [("H-18", "FechaVencimiento y Monto")] * 2
        + [("H-22", "Estado"), ("H-22", "NumeroConstancia"), ("H-22", "FechaDetraccion")]
        + [("H-22", "MontoDepositado"), ("H-22", "Observacion")]
        + [("H-21", "DepositadoPor")] * 3
        + [("H-21", "CodigoBienServicio")] * 2
        + [("H-09", "MontoTotalDepositado"), ("H-09", "NumeroOperacion")]
        + [("H-09", "MontoAplicado")]
    )
    registro = f"(01-E001-{_numero(db, c['contado'])})"
    assert (
        "H-09",
        f"deposito {lote['abono']} {registro}",
        "MontoTotalDepositado",
        "537.00",
        "538.00",
    ) in bitacora
    assert (
        "H-09",
        f"aplicacion {id_pago} {registro}",
        "MontoAplicado",
        "537.00",
        "538.00",
    ) in bitacora
    assert (
        "H-22",
        f"01-E001-{_numero(db, c['credito'])}",
        "Observacion",
        _EXCEL_SIN_CONSTANCIA,
        "Operación 1702054944, periodo 202601",
    ) in bitacora
    eventos = _eventos_029(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")] * 2
        + [("CREAR", "contrato")]
        + [("ACTUALIZAR", "comprobante")] * 2  # contrato
        + [("ACTUALIZAR", "comprobante")] * 6  # entregable, 3 condiciones y 2 cronogramas
        + [("ACTUALIZAR", "detraccion")] * 3
        + [("ACTUALIZAR", "deposito"), ("ACTUALIZAR", "aplicacion_pago")]
    )

    def auditoria(entidad: str, id_entidad: int) -> tuple[Any, Any]:
        fila = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_029' "
                "AND Entidad = :e AND IdEntidad = :i"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).one()
        return json.loads(fila[0]), json.loads(fila[1])

    assert auditoria("detraccion", lote["pendiente"]) == (
        {
            "estado": "PENDIENTE",
            "numero_constancia": None,
            "fecha_detraccion": None,
            "monto_depositado": None,
            "depositado_por": None,
            "observacion": _EXCEL_SIN_CONSTANCIA,
        },
        {
            "estado": "REGISTRADA",
            "numero_constancia": "183930165",
            "fecha_detraccion": "2026-01-25",
            "monto_depositado": "142.00",
            "depositado_por": "CLIENTE",
            "observacion": "Operación 1702054944, periodo 202601",
        },
    )
    assert auditoria("deposito", lote["abono"]) == (
        {"monto_total": "537.00", "numero_operacion": None},
        {"monto_total": "538.00", "numero_operacion": "1061"},
    )
    assert auditoria("aplicacion_pago", id_pago) == (
        {"monto_aplicado": "537.00", "monto_consumido": "537.00"},
        {"monto_aplicado": "538.00", "monto_consumido": "538.00"},
    )

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "029", valores=lote["valores"])

    assert len(_bitacora(db, "029")) == len(bitacora)
    assert len(_eventos_029(db)) == len(eventos)
    assert _valor(db, sin_contrato, p=p["santa_rosa"]) == 1
    assert _abono(db, lote["abono"])[0] == D("538.00")


def test_lote4_sin_su_cliente_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre="V.E. STA. ROSA")

    _reaplicar(db, "029")  # datos reales: el RUC de FCISA no existe en la base de pruebas

    assert _bitacora(db, "029") == []
    assert _eventos_029(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=proyecto) == "V.E. STA. ROSA"


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("comprobante_fuera_del_lote", "tiene comprobantes que no figuran en el lote"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("contrato_con_numero", "ya tiene contratos o adendas distintos"),
        ("contrato_con_otro_monto", "ya existe con otro monto"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("constancia_distinta", "no tiene la constancia, el monto, el estado o la observación"),
        ("observacion_editada", "no tiene la constancia, el monto, el estado o la observación"),
        ("constancia_ocupada", "ya la usa otra detracción"),
        ("abono_con_otro_monto", "no tiene el monto, la aplicación o la operación esperados"),
        ("operacion_ocupada", "ya lo usa otro depósito vigente"),
        ("abono_excesivo", "quedaría pagada por encima de su neto"),
        ("neto_distinto", "el facturado neto de un servicio no coincide"),
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
    ],
)
def test_lote4_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _fcisa_de_prueba(db)
    valores = dict(lote["valores"])
    p, c = lote["proyectos"], lote["comprobantes"]
    cliente, otro = lote["clientes"]
    if alterar == "comprobante_fuera_del_lote":
        # De otro cliente del proyecto, para que el control del cliente no lo detecte antes.
        db.execute(
            text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
            {"p": p["santa_rosa"], "c": otro},
        )
        f.crear_comprobante(db, id_cliente=otro, id_proyecto=p["santa_rosa"])
    elif alterar == "comprobante_en_otro_proyecto":
        db.execute(
            text("UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c"),
            {"p": p["santa_rosa"], "c": c["expedientes"]},
        )
    elif alterar == "contrato_con_numero":
        _contrato_principal(db, p["santa_rosa"], cliente, "CT-WEB")
    elif alterar == "contrato_con_otro_monto":
        db.execute(
            text(
                "INSERT INTO contratosdeproyectos (IdProyecto, IdContratante1, TipoContrato, "
                "FechaSuscripcion, ImporteTotal, Moneda, Estado) "
                "VALUES (:p, :c, 'PRINCIPAL', '2021-12-02', 1180.00, 'PEN', 'A')"
            ),
            {"p": p["santa_rosa"], "c": cliente},
        )
    elif alterar == "condicion_distinta":
        db.execute(
            text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
            {"c": c["contado"]},
        )
    elif alterar == "cuota_distinta":
        db.execute(
            text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
            {"c": c["expedientes"]},
        )
        db.execute(
            text(
                "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, "
                "Monto) VALUES (:c, 1, '2026-03-01', 1038.00)"
            ),
            {"c": c["expedientes"]},
        )
    elif alterar == "constancia_distinta":
        db.execute(
            text("UPDATE detracciones SET NumeroConstancia = '999999999' WHERE IdComprobante = :c"),
            {"c": c["contado"]},
        )
    elif alterar == "observacion_editada":
        db.execute(
            text("UPDATE detracciones SET Observacion = 'Revisada' WHERE IdComprobante = :c"),
            {"c": c["credito"]},
        )
    elif alterar == "constancia_ocupada":
        ajeno = f.crear_proyecto(db, otro)
        factura = f.crear_comprobante(db, id_cliente=otro, id_proyecto=ajeno)
        f.crear_detraccion(db, factura, constancia="183930165")
    elif alterar == "abono_con_otro_monto":
        valores["tmp_fcisa_deposito"] = valores["tmp_fcisa_deposito"].replace("537.00", "536.00")
    elif alterar == "operacion_ocupada":
        deposito = f.registrar_pago(
            db, c["credito"], monto=D("100.00"), fecha=date(2026, 2, 14), banco=2
        )
        db.execute(
            text(
                "UPDATE depositosbanco SET NumeroOperacion = '1061' WHERE IdDepositoBancario = :d"
            ),
            {"d": deposito},
        )
    elif alterar == "abono_excesivo":
        valores["tmp_fcisa_deposito"] = valores["tmp_fcisa_deposito"].replace("538.00", "539.00")
    elif alterar == "neto_distinto":
        valores["tmp_fcisa_proyecto"] = valores["tmp_fcisa_proyecto"].replace(
            "'PAC', ", "'PAC', 1 + ", 1
        )
    elif alterar == "neto_del_cliente_distinto":
        valores["tmp_fcisa_cliente"] = valores["tmp_fcisa_cliente"].replace(", ", ", 1 + ")
    else:
        valores["tmp_fcisa_proyecto"] = valores["tmp_fcisa_proyecto"].replace(
            "LEON VIEJO", "OTRO NOMBRE"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "029", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "029") == []
    assert _eventos_029(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=p["santa_rosa"]) == "STA ROSA VIEJO"
    assert _abono(db, lote["abono"])[0] == D("537.00")


# ----------------------------------------------------------------------------- 030

_EXCEL_NO_UBICADA = (
    "Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece"
)
_SIN_LEYENDA_SPOT = (
    "El PDF de SUNAT no trae la leyenda SPOT y no hay constancia en Drive; pendiente de cruzar "
    "con el extracto del Banco de la Nación"
)
_OBSERVACION_PDF = "1RO 30%- INFORME TECNICO N° 01"


def _gbo_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de GBO: un solo servicio sin contrato con 3 facturas sin
    condición de pago, sus detracciones no ubicadas (sin constancia) y 2 abonos sin número de
    operación ni canal; la primera factura no tiene pagos."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente, nombre="LONGITUDINAL VIEJO")
    db.execute(
        text(
            "UPDATE proyectos SET IdLineaServicio = (SELECT IdLineaServicio "
            "FROM cat_linea_servicio WHERE Codigo = 'PAC') WHERE IdProyecto = :p"
        ),
        {"p": proyecto},
    )
    general = f.entregable(db, "PAC", "GENERAL")
    comprobantes: dict[str, int] = {}
    detracciones: dict[str, int] = {}
    for clave in ("sin_pago", "primero", "segundo"):
        comprobantes[clave] = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
        f.agregar_concepto(db, comprobantes[clave], orden=1, entregable=general)
        detracciones[clave] = f.crear_detraccion(db, comprobantes[clave], estado="NO_UBICADA")
        db.execute(
            text("UPDATE detracciones SET Observacion = :o WHERE IdDetraccion = :d"),
            {"o": _EXCEL_NO_UBICADA, "d": detracciones[clave]},
        )
    abonos = {
        "primero": f.registrar_pago(
            db, comprobantes["primero"], monto=D("1038.00"), fecha=date(2026, 1, 18), banco=2
        ),
        "segundo": f.registrar_pago(
            db, comprobantes["segundo"], monto=D("1038.00"), fecha=date(2026, 1, 25), banco=2
        ),
    }
    for abono in abonos.values():  # como los depósitos históricos (H-09)
        db.execute(
            text("UPDATE depositosbanco SET Canal = NULL WHERE IdDepositoBancario = :d"),
            {"d": abono},
        )

    n = {k: _numero(db, c) for k, c in comprobantes.items()}
    neto = sum((_total(db, c) for c in comprobantes.values()), D("0"))
    valores = {
        "tmp_gbo_cliente": f"  ('{_ruc(db, cliente)}', {neto})",
        "tmp_gbo_proyecto": f"  (1, 'LONGITUDINAL VIEJO', 'Carretera Oficial', 'PAC', {neto})",
        "tmp_gbo_ubicacion": "  (1, '08')",
        "tmp_gbo_comprobante": ",\n".join(
            f"  ('01', 'E001', {numero}, 1, 'PAC', 'GENERAL')" for numero in n.values()
        ),
        "tmp_gbo_condicion": ",\n".join(
            f"  ('E001', {numero}, 'CONTADO')" for numero in n.values()
        ),
        "tmp_gbo_observacion": f"  ('01', 'E001', {n['sin_pago']}, '{_OBSERVACION_PDF}')",
        "tmp_gbo_detraccion": (
            f"  ('E001', {n['sin_pago']}, 'NO_UBICADA', '022', 12.00, 142.00, "
            f"'{_SIN_LEYENDA_SPOT}'),\n"
            f"  ('E001', {n['primero']}, 'NO_UBICADA', '022', 12.00, 142.00, "
            f"'{_EXCEL_NO_UBICADA}'),\n"
            f"  ('E001', {n['segundo']}, 'NO_UBICADA', '022', 12.00, 142.00, "
            f"'{_EXCEL_NO_UBICADA}')"
        ),
        "tmp_gbo_deposito": (
            f"  ('E001', {n['primero']}, 'BBVA', '2026-01-18', 1038.00, '1682', "
            "'TRANSFERENCIA'),\n"
            f"  ('E001', {n['segundo']}, 'BBVA', '2026-01-25', 1038.00, '1696', "
            "'TRANSFERENCIA')"
        ),
    }
    return {
        "valores": valores,
        "clientes": (cliente, otro),
        "proyecto": proyecto,
        "comprobantes": comprobantes,
        "detracciones": detracciones,
        "abonos": abonos,
    }


def _eventos_030(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_030' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _deposito_gbo(db: Session, id_deposito: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT d.MontoTotalDepositado, d.FechaAbono, d.IdBanco, d.NumeroOperacion, d.Canal, "
            "d.HipervinculoVoucher, p.MontoAplicado FROM depositosbanco d "
            "JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDepositoBancario "
            "WHERE d.IdDepositoBancario = :d"
        ),
        {"d": id_deposito},
    ).one()
    return tuple(fila)


def test_lote5_completa_condicion_observaciones_y_operaciones_sin_crear_nada(
    db: Session,
) -> None:
    lote = _gbo_de_prueba(db)
    c, abonos = lote["comprobantes"], lote["abonos"]

    _reaplicar(db, "030", valores=lote["valores"])

    # Proyecto: nombre oficial y ámbito por departamento; la línea ya era PAC; sin contrato.
    fila = db.execute(
        text(
            "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo) FROM "
            "proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), (SELECT COUNT(*) FROM "
            "contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) FROM proyectos p "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto = :p"
        ),
        {"p": lote["proyecto"]},
    ).one()
    assert tuple(fila) == ("Carretera Oficial", "PAC", "08", 0)

    # Facturas: al contado, sin cuotas ni contrato, con el mismo entregable; solo la primera
    # recibe la observación de su PDF.
    facturas = db.execute(
        text(
            "SELECT c.IdComprobante, c.CondicionPago, c.Observacion, c.IdContratoProyecto, "
            "(SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante), "
            "(SELECT GROUP_CONCAT(e.Codigo) FROM comprobanteconceptos cc "
            "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
            "WHERE cc.IdComprobante = c.IdComprobante) "
            "FROM comprobantespago c WHERE c.IdComprobante IN :ids ORDER BY c.IdComprobante"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(c.values())},
    ).tuples()
    assert list(facturas.all()) == [
        (c["sin_pago"], "CONTADO", _OBSERVACION_PDF, None, 0, "GENERAL"),
        (c["primero"], "CONTADO", None, None, 0, "GENERAL"),
        (c["segundo"], "CONTADO", None, None, 0, "GENERAL"),
    ]

    # Detracciones: siguen no ubicadas, sin constancia ni depositante; solo cambia la
    # observación de la que no tiene leyenda SPOT.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, NumeroConstancia, FechaDetraccion, MontoDepositado, "
            "DepositadoPor, CodigoBienServicio, PorcentajeDetraccion, MontoDetraccion, Observacion "
            "FROM detracciones WHERE IdComprobante IN :ids ORDER BY IdComprobante"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(c.values())},
    ).tuples()
    base = ("NO_UBICADA", None, None, None, None, "022", D("12.00"), D("142.00"))
    assert list(detracciones.all()) == [
        (c["sin_pago"], *base, _SIN_LEYENDA_SPOT),
        (c["primero"], *base, _EXCEL_NO_UBICADA),
        (c["segundo"], *base, _EXCEL_NO_UBICADA),
    ]

    # Depósitos: operación y canal; el monto, la fecha, el banco, el voucher y el pago no cambian.
    assert _deposito_gbo(db, abonos["primero"]) == (
        D("1038.00"),
        date(2026, 1, 18),
        2,
        "1682",
        "TRANSFERENCIA",
        None,
        D("1038.00"),
    )
    assert _deposito_gbo(db, abonos["segundo"])[3:5] == ("1696", "TRANSFERENCIA")
    estados = {
        cobranza.factura.id_comprobante: (cobranza.saldo.saldo, cobranza.saldo.estado)
        for cobranza in saldos.cobranzas(db, ids=list(c.values()))
    }
    assert estados == {
        c["sin_pago"]: (D("1038.00"), "SIN_PAGO"),
        c["primero"]: (D("0.00"), "PAGADA"),
        c["segundo"]: (D("0.00"), "PAGADA"),
    }

    bitacora = _bitacora(db, "030")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre"), ("H-13", "CodigoUbigeo")]
        + [("H-18", "CondicionPago")] * 3
        + [("H-31", "Observacion"), ("H-23", "Observacion")]
        + [("H-09", "NumeroOperacion")] * 2
        + [("H-09", "Canal")] * 2
    )
    registro = f"01-E001-{_numero(db, c['sin_pago'])}"
    assert ("H-31", registro, "Observacion", None, _OBSERVACION_PDF) in bitacora
    assert ("H-23", registro, "Observacion", _EXCEL_NO_UBICADA, _SIN_LEYENDA_SPOT) in bitacora
    deposito = f"deposito {abonos['primero']} (01-E001-{_numero(db, c['primero'])})"
    assert ("H-09", deposito, "NumeroOperacion", None, "1682") in bitacora
    eventos = _eventos_030(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")]
        + [("ACTUALIZAR", "comprobante")] * 4  # 3 condiciones y una observación
        + [("ACTUALIZAR", "detraccion")]
        + [("ACTUALIZAR", "deposito")] * 2
    )
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_030' "
            "AND Entidad = 'deposito' AND IdEntidad = :i"
        ),
        {"i": str(abonos["primero"])},
    ).one()
    assert json.loads(antes) == {"numero_operacion": None, "canal": None}
    assert json.loads(despues) == {"numero_operacion": "1682", "canal": "TRANSFERENCIA"}

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "030", valores=lote["valores"])

    assert len(_bitacora(db, "030")) == len(bitacora)
    assert len(_eventos_030(db)) == len(eventos)


def test_lote5_sin_su_cliente_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(
        db, f.crear_cliente(db), nombre="LONGITUDINAL DE LA SIERRA-CAJAMARCA"
    )

    _reaplicar(db, "030")  # datos reales: el RUC de GBO no existe en la base de pruebas

    assert _bitacora(db, "030") == []
    assert _eventos_030(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=proyecto) == "LONGITUDINAL DE LA SIERRA-CAJAMARCA"


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("comprobante_fuera_del_lote", "tiene comprobantes que no figuran en el lote"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("entregable_distinto", "tiene otro entregable"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("observacion_distinta", "ya tiene otra observación"),
        ("detraccion_en_otro_estado", "o ya tiene constancia"),
        ("detraccion_con_otro_monto", "o ya tiene constancia"),
        ("observacion_de_detraccion_editada", "o ya tiene constancia"),
        ("deposito_con_otro_monto", "no tiene el monto, la aplicación, la operación o el canal"),
        ("canal_distinto", "no tiene el monto, la aplicación, la operación o el canal"),
        ("operacion_ocupada", "ya lo usa otro depósito vigente"),
        ("neto_distinto", "el facturado neto del servicio no coincide"),
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
    ],
)
def test_lote5_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _gbo_de_prueba(db)
    valores = dict(lote["valores"])
    c, abonos = lote["comprobantes"], lote["abonos"]
    cliente, otro = lote["clientes"]
    if alterar == "comprobante_fuera_del_lote":
        # De otro cliente del proyecto, para que el control del cliente no lo detecte antes.
        db.execute(
            text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
            {"p": lote["proyecto"], "c": otro},
        )
        f.crear_comprobante(db, id_cliente=otro, id_proyecto=lote["proyecto"])
    elif alterar == "comprobante_en_otro_proyecto":
        db.execute(
            text("UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c"),
            {"p": f.crear_proyecto(db, cliente), "c": c["segundo"]},
        )
    elif alterar == "entregable_distinto":
        db.execute(
            text("UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c"),
            {"e": f.entregable(db, "PAC", "EXPEDIENTE_INDIVIDUAL"), "c": c["primero"]},
        )
    elif alterar == "condicion_distinta":
        db.execute(
            text("UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c"),
            {"c": c["sin_pago"]},
        )
    elif alterar == "observacion_distinta":
        db.execute(
            text("UPDATE comprobantespago SET Observacion = 'Otra' WHERE IdComprobante = :c"),
            {"c": c["sin_pago"]},
        )
    elif alterar == "detraccion_en_otro_estado":
        # Una NO_UBICADA no admite constancia (CHECK); sí puede haber cambiado de estado.
        db.execute(
            text("UPDATE detracciones SET Estado = 'PENDIENTE' WHERE IdComprobante = :c"),
            {"c": c["primero"]},
        )
    elif alterar == "detraccion_con_otro_monto":
        db.execute(
            text("UPDATE detracciones SET MontoDetraccion = 143.00 WHERE IdComprobante = :c"),
            {"c": c["segundo"]},
        )
    elif alterar == "observacion_de_detraccion_editada":
        db.execute(
            text("UPDATE detracciones SET Observacion = 'Revisada' WHERE IdComprobante = :c"),
            {"c": c["sin_pago"]},
        )
    elif alterar == "deposito_con_otro_monto":
        valores["tmp_gbo_deposito"] = valores["tmp_gbo_deposito"].replace("1038.00", "1037.00", 1)
    elif alterar == "canal_distinto":
        db.execute(
            text(
                "UPDATE depositosbanco SET Canal = 'DEPOSITO_VENTANILLA' "
                "WHERE IdDepositoBancario = :d"
            ),
            {"d": abonos["segundo"]},
        )
    elif alterar == "operacion_ocupada":
        factura = f.crear_comprobante(db, id_cliente=otro, id_proyecto=f.crear_proyecto(db, otro))
        ajeno = f.registrar_pago(db, factura, monto=D("100.00"), fecha=date(2026, 1, 18), banco=2)
        db.execute(
            text(
                "UPDATE depositosbanco SET NumeroOperacion = '1682' WHERE IdDepositoBancario = :d"
            ),
            {"d": ajeno},
        )
    elif alterar == "neto_distinto":
        valores["tmp_gbo_proyecto"] = valores["tmp_gbo_proyecto"].replace("'PAC', ", "'PAC', 1 + ")
    elif alterar == "neto_del_cliente_distinto":
        valores["tmp_gbo_cliente"] = valores["tmp_gbo_cliente"].replace(", ", ", 1 + ")
    else:
        valores["tmp_gbo_proyecto"] = valores["tmp_gbo_proyecto"].replace(
            "LONGITUDINAL VIEJO", "OTRO NOMBRE"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "030", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "030") == []
    assert _eventos_030(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=lote["proyecto"]) == "LONGITUDINAL VIEJO"
    assert _deposito_gbo(db, abonos["primero"])[3:5] == (None, None)


# ----------------------------------------------------------------------------- 031

_COPIADA = "CAL. EPCM 668 - MIRAFLORES"
_COMPENSA = "COMPENSA CALCULO ERROR EN NC E001-14"
_AUTODETRACCION = "Autodetracción depositada por GM; operación 1500086326"


def _geoconsult_de_prueba(db: Session) -> dict[str, Any]:
    """Tres clientes con la forma del lote 6. Un consorcio con un servicio y su orden de
    servicio por registrar (una factura anulada y reemitida; detracciones registradas sin
    depositante ni código). Otro consorcio con un servicio sin contrato: entregables por
    corregir, una NC de descuento, una factura al contado con autodetracción y una factura
    anulada con su NC que en realidad son de la empresa EPCM, con la dirección de EPCM copiada
    en el consorcio. Y la empresa EPCM, con un servicio propio fuera del lote."""
    f.cargar_ubigeos(db)
    pm, ev, epcm, otro = [f.crear_cliente(db) for _ in range(4)]
    hyo = f.crear_proyecto(db, pm, nombre="HYO VIEJO")
    evitamiento = f.crear_proyecto(db, ev, nombre="EV VIEJO")
    for proyecto in (hyo, evitamiento):
        db.execute(
            text(
                "UPDATE proyectos SET IdLineaServicio = (SELECT IdLineaServicio "
                "FROM cat_linea_servicio WHERE Codigo = 'PAC') WHERE IdProyecto = :p"
            ),
            {"p": proyecto},
        )
    db.execute(
        text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
        {"p": evitamiento, "c": epcm},
    )
    vial = f.crear_proyecto(db, epcm, nombre="VIAL EPCM")
    direcciones = {
        "principal_ev": f.crear_direccion(db, ev, principal=True),
        "copiada": f.crear_direccion(db, ev, direccion=_COPIADA),
        "propia": f.crear_direccion(db, epcm, direccion=_COPIADA),
    }
    general = f.entregable(db, "PAC", "GENERAL")
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")

    def comprobante(
        cliente: int,
        proyecto: int,
        entregable: int,
        *,
        direccion: int | None = None,
        codigo: str = "01",
        valor: Decimal = D("1000.00"),
    ) -> int:
        nuevo = f.crear_comprobante(
            db,
            id_cliente=cliente,
            id_proyecto=proyecto,
            id_direccion=direccion,
            codigo_sunat=codigo,
            valor_venta=valor,
        )
        f.agregar_concepto(db, nuevo, orden=1, entregable=entregable, valor_unitario=valor)
        return nuevo

    principal_ev, copiada = direcciones["principal_ev"], direcciones["copiada"]
    c = {
        "firma": comprobante(pm, hyo, general),
        "anulada": comprobante(pm, hyo, general),
        "reemitida": comprobante(pm, hyo, general),
        "nc_anulacion": comprobante(pm, hyo, general, codigo="07"),
        "contado": comprobante(ev, evitamiento, propuesta, direccion=principal_ev),
        "campo": comprobante(ev, evitamiento, propuesta, direccion=principal_ev),
        "nc_descuento": comprobante(
            ev, evitamiento, propuesta, direccion=principal_ev, codigo="07", valor=D("100.00")
        ),
        "epcm": comprobante(ev, evitamiento, propuesta, direccion=copiada),
        "nc_epcm": comprobante(ev, evitamiento, propuesta, direccion=copiada, codigo="07"),
        "vial": comprobante(epcm, vial, propuesta),
    }
    f.crear_nota_credito(db, id_nc=c["nc_anulacion"], id_factura=c["anulada"])
    f.crear_nota_credito(
        db,
        id_nc=c["nc_descuento"],
        id_factura=c["campo"],
        tipo_afectacion="DESCUENTO",
        motivo="DESCUENTO GLOBAL / ERROR DE CALCULO",
    )
    f.crear_nota_credito(
        db, id_nc=c["nc_epcm"], id_factura=c["epcm"], motivo="ERROR DE RAZON SOCIAL"
    )
    detracciones = {
        "firma": f.crear_detraccion(
            db, c["firma"], monto=D("118.00"), porcentaje=D("10.00"), constancia="1817B27"
        ),
        "reemitida": f.crear_detraccion(db, c["reemitida"], constancia="1819702"),
        "contado": f.crear_detraccion(db, c["contado"], constancia="140137822"),
    }
    for clave in detracciones:
        _sin_depositante_ni_codigo(db, c[clave])
    # El cliente pagó el total: GM depositó la detracción (autodetracción).
    f.registrar_pago(db, c["contado"], monto=D("1180.00"), fecha=date(2026, 1, 20), banco=2)

    n = {k: _numero(db, v) for k, v in c.items()}
    t = {k: _total(db, v) for k, v in c.items()}
    neto_pm = t["firma"] + t["reemitida"]  # la anulada y su NC se compensan
    neto_ev = t["contado"] + t["campo"] - t["nc_descuento"]
    filas = [
        ("01", "firma", 1, "PM", "'PRINCIPAL'", "GENERAL", "GENERAL"),
        ("01", "anulada", 1, "PM", "'PRINCIPAL'", "GENERAL", "GENERAL"),
        ("01", "reemitida", 1, "PM", "'PRINCIPAL'", "GENERAL", "GENERAL"),
        ("07", "nc_anulacion", 1, "PM", "NULL", "GENERAL", "GENERAL"),
        ("01", "contado", 2, "EV", "NULL", "PROPUESTA_TECNICA", "GENERAL"),
        ("01", "campo", 2, "EV", "NULL", "PROPUESTA_TECNICA", "TRABAJO_CAMPO"),
        ("07", "nc_descuento", 2, "EV", "NULL", "PROPUESTA_TECNICA", "TRABAJO_CAMPO"),
        ("01", "epcm", 2, "EPCM", "NULL", "PROPUESTA_TECNICA", "TRABAJO_CAMPO"),
        ("07", "nc_epcm", 2, "EPCM", "NULL", "PROPUESTA_TECNICA", "TRABAJO_CAMPO"),
    ]
    valores = {
        "tmp_geo_cliente": (
            f"  ('PM', '{_ruc(db, pm)}', {neto_pm}, 1),\n"
            f"  ('EV', '{_ruc(db, ev)}', {neto_ev}, 1),\n"
            f"  ('EPCM', '{_ruc(db, epcm)}', {t['vial']}, 0)"
        ),
        "tmp_geo_proyecto": (
            f"  (1, 'PM', 'HYO VIEJO', 'Huancayo Oficial', 'PAC', {neto_pm}),\n"
            f"  (2, 'EV', 'EV VIEJO', 'Evitamiento Oficial', 'PAC', {neto_ev})"
        ),
        "tmp_geo_ubicacion": "  (1, '0801'), (1, '081301'),\n  (2, '0801')",
        "tmp_geo_comprobante": ",\n".join(
            f"  ('{tipo}', 'E001', {n[clave]}, {caso}, '{cliente}', {contrato}, 'PAC', "
            f"'{anterior}', '{nuevo}')"
            for tipo, clave, caso, cliente, contrato, anterior, nuevo in filas
        ),
        "tmp_geo_reasignacion": (
            f"  ('01', 'E001', {n['epcm']}, 'EV', '{_COPIADA}', '{_COPIADA}'),\n"
            f"  ('07', 'E001', {n['nc_epcm']}, 'EV', '{_COPIADA}', '{_COPIADA}')"
        ),
        "tmp_geo_direccion": f"  ('EV', '{_COPIADA}')",
        "tmp_geo_contrato": (
            "  (1, NULL, 'Objeto de la O.S. ''GE_006_17''', '2026-01-10', NULL, NULL, 3540.00, "
            "'Forma de pago: 30% firma.')"
        ),
        "tmp_geo_condicion": f"  ('E001', {n['contado']}, 'CONTADO')",
        "tmp_geo_observacion": f"  ('01', 'E001', {n['campo']}, '{_COMPENSA}')",
        "tmp_geo_detraccion": (
            f"  ('E001', {n['firma']}, '1817B27', 10.00, 118.00, '2026-01-16', 118.00, "
            "'CLIENTE', '022', NULL),\n"
            f"  ('E001', {n['reemitida']}, '1819702', 12.00, 142.00, '2026-01-16', 142.00, "
            "'CLIENTE', '022', NULL),\n"
            f"  ('E001', {n['contado']}, '140137822', 12.00, 142.00, '2026-01-16', 142.00, "
            f"'PROVEEDOR', '022', '{_AUTODETRACCION}')"
        ),
    }
    return {
        "valores": valores,
        "clientes": {"pm": pm, "ev": ev, "epcm": epcm, "otro": otro},
        "proyectos": {"hyo": hyo, "evitamiento": evitamiento, "vial": vial},
        "direcciones": direcciones,
        "comprobantes": c,
        "numeros": n,
        "detracciones": detracciones,
    }


def _eventos_031(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_031' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _cliente_y_direccion(db: Session, id_comprobante: int) -> tuple[Any, ...]:
    fila = db.execute(
        text("SELECT IdContratante, IdDireccion FROM comprobantespago WHERE IdComprobante = :c"),
        {"c": id_comprobante},
    ).one()
    return tuple(fila)


def test_lote6_reasigna_comprobantes_crea_el_contrato_y_completa_detracciones(
    db: Session,
) -> None:
    lote = _geoconsult_de_prueba(db)
    k, p, c, n = lote["clientes"], lote["proyectos"], lote["comprobantes"], lote["numeros"]
    d = lote["direcciones"]

    _reaplicar(db, "031", valores=lote["valores"])

    # Proyectos: nombre oficial y ámbito; la línea ya era PAC; el de EPCM no cambia.
    filas = db.execute(
        text(
            "SELECT p.IdProyecto, p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo "
            "ORDER BY u.CodigoUbigeo) FROM proyecto_ubicacion u "
            "WHERE u.IdProyecto = p.IdProyecto), "
            "(SELECT COUNT(*) FROM contratosdeproyectos x WHERE x.IdProyecto = p.IdProyecto) "
            "FROM proyectos p "
            "LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto IN :ids ORDER BY p.IdProyecto"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": [p["hyo"], p["evitamiento"], p["vial"]]},
    ).tuples()
    assert list(filas.all()) == [
        (p["hyo"], "Huancayo Oficial", "PAC", "0801,081301", 1),
        (p["evitamiento"], "Evitamiento Oficial", "PAC", "0801", 0),
        (p["vial"], "VIAL EPCM", None, None, 0),
    ]

    # Contrato principal sin número ni fechas de ejecución.
    contrato = db.execute(
        text(
            "SELECT IdContratoProyecto, IdContratante1, TipoContrato, NroDocumentoProyecto, "
            "ObjetoContrato, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Moneda, "
            "Observacion, Estado FROM contratosdeproyectos WHERE IdProyecto = :p"
        ),
        {"p": p["hyo"]},
    ).one()
    assert tuple(contrato[1:]) == (
        k["pm"],
        "PRINCIPAL",
        None,
        "Objeto de la O.S. 'GE_006_17'",
        date(2026, 1, 10),
        None,
        None,
        D("3540.00"),
        "PEN",
        "Forma de pago: 30% firma.",
        "A",
    )

    # Comprobantes: las 3 facturas del consorcio PM (también la anulada) en el contrato, su NC
    # no; la factura y la NC de EPCM con su cliente y su dirección; entregables, condición y
    # observación. El servicio propio de EPCM no cambia.
    comprobantes = db.execute(
        text(
            "SELECT c.IdComprobante, c.IdContratante, c.IdDireccion, c.IdContratoProyecto, "
            "c.CondicionPago, c.Observacion, (SELECT GROUP_CONCAT(e.Codigo) "
            "FROM comprobanteconceptos cc JOIN cat_tipo_entregable e "
            "ON e.IdTipoEntregable = cc.IdTipoEntregable WHERE cc.IdComprobante = c.IdComprobante) "
            "FROM comprobantespago c WHERE c.IdComprobante IN :ids"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(c.values())},
    ).tuples()
    contratado = (k["pm"], None, contrato[0], None, None, "GENERAL")
    assert {fila[0]: fila[1:] for fila in comprobantes.all()} == {
        c["firma"]: contratado,
        c["anulada"]: contratado,
        c["reemitida"]: contratado,
        c["nc_anulacion"]: (k["pm"], None, None, None, None, "GENERAL"),
        c["contado"]: (k["ev"], d["principal_ev"], None, "CONTADO", None, "GENERAL"),
        c["campo"]: (k["ev"], d["principal_ev"], None, None, _COMPENSA, "TRABAJO_CAMPO"),
        c["nc_descuento"]: (k["ev"], d["principal_ev"], None, None, None, "TRABAJO_CAMPO"),
        c["epcm"]: (k["epcm"], d["propia"], None, None, None, "TRABAJO_CAMPO"),
        c["nc_epcm"]: (k["epcm"], d["propia"], None, None, None, "TRABAJO_CAMPO"),
        c["vial"]: (k["epcm"], None, None, None, None, "PROPUESTA_TECNICA"),
    }

    # La dirección de EPCM copiada en el consorcio queda inactiva; las demás no cambian.
    activas = db.execute(
        text(
            "SELECT IdDireccion, Activa FROM contratantedirecciones WHERE IdDireccion IN :ids"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(d.values())},
    ).tuples()
    assert dict(activas.all()) == {d["principal_ev"]: 1, d["copiada"]: 0, d["propia"]: 1}

    # Detracciones: quién depositó y el código; la constancia, el monto y la fecha no cambian.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, NumeroConstancia, MontoDepositado, FechaDetraccion, "
            "DepositadoPor, CodigoBienServicio, Observacion FROM detracciones "
            "WHERE IdComprobante IN :ids ORDER BY IdComprobante"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": [c["firma"], c["reemitida"], c["contado"]]},
    ).tuples()
    dia = date(2026, 1, 16)
    assert list(detracciones.all()) == [
        (c["firma"], "REGISTRADA", "1817B27", D("118.00"), dia, "CLIENTE", "022", None),
        (c["reemitida"], "REGISTRADA", "1819702", D("142.00"), dia, "CLIENTE", "022", None),
        (
            c["contado"],
            "REGISTRADA",
            "140137822",
            D("142.00"),
            dia,
            "PROVEEDOR",
            "022",
            _AUTODETRACCION,
        ),
    ]
    cobranza = saldos.cobranzas(db, ids=[c["contado"]])[0].saldo
    assert (cobranza.saldo, cobranza.estado, cobranza.detraccion_a_cargo) == (
        D("0.00"),
        "PAGADA",
        "PROVEEDOR",
    )

    bitacora = _bitacora(db, "031")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-13", "Nombre")] * 2
        + [("H-13", "CodigoUbigeo")] * 3
        + [("H-32", "IdContratante")] * 2
        + [("H-32", "IdDireccion")] * 2
        + [("H-32", "Activa")]
        + [("H-14", "ImporteTotal")]
        + [("H-14", "IdContratoProyecto")] * 3
        + [("CATALOGO", "IdTipoEntregable")] * 5
        + [("H-18", "CondicionPago"), ("H-31", "Observacion")]
        + [("H-21", "DepositadoPor")] * 3
        + [("H-21", "CodigoBienServicio")] * 3
        + [("H-21", "Observacion")]
    )
    registro = f"01-E001-{n['epcm']}"
    assert ("H-32", registro, "IdContratante", str(k["ev"]), str(k["epcm"])) in bitacora
    assert ("H-32", registro, "IdDireccion", str(d["copiada"]), str(d["propia"])) in bitacora
    direccion = f"direccion {d['copiada']} (cliente {k['ev']})"
    assert ("H-32", direccion, "Activa", "1", "0") in bitacora
    entregable = ("CATALOGO", f"07-E001-{n['nc_descuento']} #1", "IdTipoEntregable")
    assert (*entregable, "PAC/PROPUESTA_TECNICA", "PAC/TRABAJO_CAMPO") in bitacora
    eventos = _eventos_031(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "proyecto")] * 2
        + [("ACTUALIZAR", "comprobante")] * 2  # cliente y dirección
        + [("ACTUALIZAR", "direccion"), ("CREAR", "contrato")]
        + [("ACTUALIZAR", "comprobante")] * 3  # contrato
        + [("ACTUALIZAR", "comprobante")] * 5  # entregable
        + [("ACTUALIZAR", "comprobante")] * 2  # condición y observación
        + [("ACTUALIZAR", "detraccion")] * 3
    )

    def auditoria(entidad: str, id_entidad: int) -> tuple[Any, Any]:
        fila = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_031' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento LIMIT 1"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).one()
        return json.loads(fila[0]), json.loads(fila[1])

    assert auditoria("comprobante", c["epcm"]) == (
        {"id_cliente": k["ev"], "id_direccion": d["copiada"]},
        {"id_cliente": k["epcm"], "id_direccion": d["propia"]},
    )
    assert auditoria("direccion", d["copiada"]) == ({"activa": True}, {"activa": False})
    assert auditoria("detraccion", lote["detracciones"]["contado"]) == (
        {"depositado_por": None, "codigo_bien_servicio": None, "observacion": None},
        {
            "depositado_por": "PROVEEDOR",
            "codigo_bien_servicio": "022",
            "observacion": _AUTODETRACCION,
        },
    )

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "031", valores=lote["valores"])

    assert len(_bitacora(db, "031")) == len(bitacora)
    assert len(_eventos_031(db)) == len(eventos)
    sin_contrato = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, sin_contrato, p=p["hyo"]) == 1
    assert _cliente_y_direccion(db, c["nc_epcm"]) == (k["epcm"], d["propia"])


def test_lote6_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre="HYO-IZCUCHACA")

    _reaplicar(db, "031")  # datos reales: los RUC del lote no existen en la base de pruebas

    assert _bitacora(db, "031") == []
    assert _eventos_031(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=proyecto) == "HYO-IZCUCHACA"


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("cliente_faltante", "falta alguno de los clientes del lote"),
        ("neto_del_cliente_distinto", "el facturado neto de un cliente no coincide"),
        ("nombre_desconocido", "algún proyecto no se encontró"),
        ("comprobante_fuera_del_proyecto", "un proyecto del lote tiene comprobantes que no"),
        ("comprobante_fuera_del_consorcio", "un consorcio del lote tiene comprobantes que no"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("entregable_distinto", "tiene otro entregable"),
        ("reasignada_con_otra_direccion", "no tiene el cliente y la dirección anteriores"),
        ("cliente_nuevo_sin_proyecto", "no está vinculado a su proyecto"),
        ("reasignada_con_adquirente", "tiene contrato, adquirente copiado, pagos"),
        ("direccion_nueva_inactiva", "falta la dirección anterior o la nueva"),
        ("direccion_principal", "es la principal de su cliente"),
        ("direccion_en_uso", "la usan comprobantes que no se reasignan"),
        ("contrato_ajeno", "ya tiene contratos o adendas distintos"),
        ("contrato_con_otro_monto", "ya existe con otro monto"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("observacion_distinta", "ya tiene otra observación"),
        ("constancia_distinta", "no tiene la constancia, el cálculo, el depósito"),
        ("depositante_distinto", "no tiene la constancia, el cálculo, el depósito"),
        ("neto_distinto", "el facturado neto de un servicio no coincide"),
    ],
)
def test_lote6_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _geoconsult_de_prueba(db)
    valores = dict(lote["valores"])
    k, p, c, n = lote["clientes"], lote["proyectos"], lote["comprobantes"], lote["numeros"]
    d = lote["direcciones"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    if alterar == "cliente_faltante":
        valores["tmp_geo_cliente"] = valores["tmp_geo_cliente"].replace(
            _ruc(db, k["epcm"]), f.ruc_valido()
        )
    elif alterar == "neto_del_cliente_distinto":
        valores["tmp_geo_cliente"] = valores["tmp_geo_cliente"].replace(", 1),", " + 1, 1),", 1)
    elif alterar == "nombre_desconocido":
        valores["tmp_geo_proyecto"] = valores["tmp_geo_proyecto"].replace("HYO VIEJO", "OTRO")
    elif alterar == "comprobante_fuera_del_proyecto":
        # De otro cliente del proyecto, para que el control del cliente no lo detecte antes.
        ejecutar(
            "INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)",
            p=p["hyo"],
            c=k["otro"],
        )
        f.crear_comprobante(db, id_cliente=k["otro"], id_proyecto=p["hyo"])
    elif alterar == "comprobante_fuera_del_consorcio":
        # Anulada por su NC: el facturado neto del consorcio no cambia.
        ajeno = f.crear_proyecto(db, k["ev"])
        factura = f.crear_comprobante(db, id_cliente=k["ev"], id_proyecto=ajeno)
        nota = f.crear_comprobante(db, id_cliente=k["ev"], id_proyecto=ajeno, codigo_sunat="07")
        f.crear_nota_credito(db, id_nc=nota, id_factura=factura)
    elif alterar == "comprobante_de_otro_cliente":
        valores["tmp_geo_comprobante"] = valores["tmp_geo_comprobante"].replace(
            f"('01', 'E001', {n['contado']}, 2, 'EV'", f"('01', 'E001', {n['contado']}, 2, 'PM'"
        )
    elif alterar == "comprobante_en_otro_proyecto":
        ejecutar(
            "UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c",
            p=f.crear_proyecto(db, k["ev"]),
            c=c["contado"],
        )
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "PAC", "EXPEDIENTE_INDIVIDUAL"),
            c=c["campo"],
        )
    elif alterar == "reasignada_con_otra_direccion":
        ejecutar(
            "UPDATE comprobantespago SET IdDireccion = :d WHERE IdComprobante = :c",
            d=d["principal_ev"],
            c=c["epcm"],
        )
    elif alterar == "cliente_nuevo_sin_proyecto":
        ejecutar(
            "DELETE FROM proyectoxcontratante WHERE IdProyecto = :p AND IdContratante = :c",
            p=p["evitamiento"],
            c=k["epcm"],
        )
    elif alterar == "reasignada_con_adquirente":
        # Una factura anulada no admite pagos (trigger); sí pudo copiar el adquirente.
        ejecutar(
            "UPDATE comprobantespago SET ClienteTipoDocumento = '6', ClienteNumeroDocumento = :r, "
            "ClienteRazonSocial = 'EPCM CONSULTING SAC' WHERE IdComprobante = :c",
            r=_ruc(db, k["epcm"]),
            c=c["epcm"],
        )
    elif alterar == "direccion_nueva_inactiva":
        ejecutar(
            "UPDATE contratantedirecciones SET Activa = 0 WHERE IdDireccion = :d", d=d["propia"]
        )
    elif alterar == "direccion_principal":
        ejecutar(
            "UPDATE contratantedirecciones SET EsPrincipal = 0 WHERE IdDireccion = :d",
            d=d["principal_ev"],
        )
        ejecutar(
            "UPDATE contratantedirecciones SET EsPrincipal = 1 WHERE IdDireccion = :d",
            d=d["copiada"],
        )
    elif alterar == "direccion_en_uso":
        ejecutar(
            "UPDATE comprobantespago SET IdDireccion = :d WHERE IdComprobante = :c",
            d=d["copiada"],
            c=c["contado"],
        )
    elif alterar == "contrato_ajeno":
        _contrato_principal(db, p["hyo"], k["pm"], "CT-WEB")
    elif alterar == "contrato_con_otro_monto":
        ejecutar(
            "INSERT INTO contratosdeproyectos (IdProyecto, IdContratante1, TipoContrato, "
            "FechaSuscripcion, ImporteTotal, Moneda, Estado) "
            "VALUES (:p, :c, 'PRINCIPAL', '2026-01-10', 1180.00, 'PEN', 'A')",
            p=p["hyo"],
            c=k["pm"],
        )
    elif alterar == "condicion_distinta":
        ejecutar(
            "UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c",
            c=c["contado"],
        )
    elif alterar == "observacion_distinta":
        ejecutar(
            "UPDATE comprobantespago SET Observacion = 'Otra' WHERE IdComprobante = :c",
            c=c["campo"],
        )
    elif alterar == "constancia_distinta":
        ejecutar(
            "UPDATE detracciones SET NumeroConstancia = '999999999' WHERE IdComprobante = :c",
            c=c["firma"],
        )
    elif alterar == "depositante_distinto":
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'PROVEEDOR' WHERE IdComprobante = :c",
            c=c["firma"],
        )
    else:
        valores["tmp_geo_proyecto"] = valores["tmp_geo_proyecto"].replace(
            "'PAC', ", "'PAC', 1 + ", 1
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "031", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "031") == []
    assert _eventos_031(db) == []
    nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, nombre, p=p["hyo"]) == "HYO VIEJO"
    assert _cliente_y_direccion(db, c["epcm"])[0] == k["ev"]


def test_lote6_no_separa_una_nota_de_credito_de_su_factura(db: Session) -> None:
    lote = _geoconsult_de_prueba(db)
    valores = dict(lote["valores"])
    c, n = lote["comprobantes"], lote["numeros"]
    # Solo la factura figura entre las reasignaciones; su NC (que ya no usa la dirección
    # copiada) seguiría en el consorcio. La comprobación final lo detiene.
    db.execute(
        text("UPDATE comprobantespago SET IdDireccion = :d WHERE IdComprobante = :c"),
        {"d": lote["direcciones"]["principal_ev"], "c": c["nc_epcm"]},
    )
    valores["tmp_geo_reasignacion"] = valores["tmp_geo_reasignacion"].split(",\n")[0]
    valores["tmp_geo_comprobante"] = valores["tmp_geo_comprobante"].replace(
        f"('07', 'E001', {n['nc_epcm']}, 2, 'EPCM'", f"('07', 'E001', {n['nc_epcm']}, 2, 'EV'"
    )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "031", valores=valores)

    assert "una nota de crédito quedó con otro cliente o proyecto que su factura" in str(
        error.value.orig.args[1]  # type: ignore[union-attr]
    )


# ----------------------------------------------------------------------------- 032

_SIN_PREFIJO = "MONITOREO OCUPACIONAL: SONOMETRIA (1),ILUMINACION (3)."
_SERVICIO_2018 = "Monitoreo 2018 (Propuesta PTE-2018-55)"


def _linea_sst(db: Session, id_proyecto: int) -> None:
    db.execute(
        text(
            "UPDATE proyectos SET IdLineaServicio = (SELECT IdLineaServicio "
            "FROM cat_linea_servicio WHERE Codigo = 'SST') WHERE IdProyecto = :p"
        ),
        {"p": id_proyecto},
    )


def _vincular(db: Session, id_proyecto: int, id_cliente: int) -> None:
    db.execute(
        text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
        {"p": id_proyecto, "c": id_cliente},
    )


def _monitoreo_de_prueba(db: Session) -> dict[str, Any]:
    """Dos clientes con la forma del lote 7, en un proyecto genérico de monitoreo que comparten
    con otro cliente. Cada uno tiene un servicio anterior (fuera del lote) y su orden de servicio
    del lote por registrar: adelanto (30 %) y final (70 %), con la descripción sin el texto del
    PDF y la detracción registrada sin depositante ni código. El adelanto de uno está pagado."""
    f.cargar_ubigeos(db)
    sa = f.crear_cliente(db)
    pc = f.crear_cliente(db, nombre="PACIFIC PRUEBA")
    otro = f.crear_cliente(db)
    generico = f.crear_proyecto(db, sa, nombre="MONITOREO GENERICO")
    _vincular(db, generico, pc)
    _vincular(db, generico, otro)
    _linea_sst(db, generico)
    monitoreo = f.entregable(db, "SST", "MONITOREO")

    def factura(cliente: int, valor: Decimal = D("1000.00"), descripcion: str = "ANTERIOR") -> int:
        nueva = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=generico, valor_venta=valor)
        f.agregar_concepto(
            db,
            nueva,
            orden=1,
            descripcion=descripcion,
            entregable=monitoreo,
            valor_unitario=valor,
            clasificacion="SST-MONITOREO",
        )
        return nueva

    c = {
        "anterior_sa": factura(sa),
        "anterior_pc": factura(pc),
        "adelanto_sa": factura(sa, D("300.00"), _SIN_PREFIJO),
        "final_sa": factura(sa, D("700.00"), _SIN_PREFIJO),
        "adelanto_pc": factura(pc, D("300.00"), _SIN_PREFIJO),
        "final_pc": factura(pc, D("700.00"), _SIN_PREFIJO),
        "ajeno": factura(otro),
    }
    lote = ("adelanto_sa", "final_sa", "adelanto_pc", "final_pc")
    montos = {"adelanto_sa": D("42.00"), "final_sa": D("99.00")}
    montos |= {"adelanto_pc": D("42.00"), "final_pc": D("99.00")}
    detracciones = {
        clave: f.crear_detraccion(db, c[clave], monto=montos[clave], constancia=f"8903297{i}")
        for i, clave in enumerate(lote)
    }
    for clave in lote:
        _sin_depositante_ni_codigo(db, c[clave])
    # El cliente pagó el adelanto menos la detracción: queda pagado antes y después.
    f.registrar_pago(db, c["adelanto_sa"], monto=D("312.00"), fecha=date(2026, 1, 20))

    n = {k: _numero(db, v) for k, v in c.items()}
    t = {k: _total(db, v) for k, v in c.items()}
    neto_sa = t["anterior_sa"] + t["adelanto_sa"] + t["final_sa"]
    neto_pc = t["anterior_pc"] + t["adelanto_pc"] + t["final_pc"]
    orden_sa, orden_pc = t["adelanto_sa"] + t["final_sa"], t["adelanto_pc"] + t["final_pc"]
    casos = {"adelanto_sa": 1, "final_sa": 1, "adelanto_pc": 2, "final_pc": 2}
    nuevas = {clave: f"PAGO {clave.upper()} SEGUN OS-{casos[clave]}, MONITOREO" for clave in lote}
    valores = {
        "tmp_mo_cliente": (
            f"  ('SA', '{_ruc(db, sa)}', {neto_sa}),\n  ('PC', '{_ruc(db, pc)}', {neto_pc})"
        ),
        "tmp_mo_razon_social": "  ('PC', 'PACIFIC PRUEBA', 'PACIFIC PRUEBA S.A.C.')",
        "tmp_mo_proyecto": (
            f"  (1, 'MONITOREO GENERICO', '{_SERVICIO_2018}', 'SST', {orden_sa + orden_pc})"
        ),
        "tmp_mo_ubicacion": "  ('150101')",
        "tmp_mo_contrato": (
            f"  (1, 'SA', 'OS-1', 'Objeto ''uno''', '2026-01-10', '2026-01-10', '2026-01-20', "
            f"{orden_sa}, 'Forma de pago: 30% adelanto.'),\n"
            f"  (2, 'PC', 'OS-2', 'Objeto dos', '2026-01-10', NULL, NULL, {orden_pc}, NULL)"
        ),
        "tmp_mo_comprobante": ",\n".join(
            f"  ('01', 'E001', {n[clave]}, {casos[clave]}, 'SST', 'MONITOREO')" for clave in lote
        ),
        "tmp_mo_descripcion": ",\n".join(
            f"  ('01', 'E001', {n[clave]}, 1, '{_SIN_PREFIJO}', '{nuevas[clave]}')"
            for clave in lote
        ),
        "tmp_mo_detraccion": ",\n".join(
            f"  ('E001', {n[clave]}, '8903297{i}', 12.00, {montos[clave]}, '2026-01-16', "
            f"{montos[clave]}, 'CLIENTE', '037', 'Operación 5{i}')"
            for i, clave in enumerate(lote)
        ),
    }
    return {
        "valores": valores,
        "clientes": {"sa": sa, "pc": pc, "otro": otro},
        "generico": generico,
        "comprobantes": c,
        "numeros": n,
        "detracciones": detracciones,
        "descripciones": nuevas,
        "casos": casos,
    }


def _eventos_032(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_032' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _proyecto_del_servicio(db: Session, lote: dict[str, Any], *, completo: bool = True) -> int:
    """El proyecto del servicio creado antes (p. ej. desde la web)."""
    k = lote["clientes"]
    proyecto = f.crear_proyecto(db, k["sa"], nombre=_SERVICIO_2018)
    if completo:
        _vincular(db, proyecto, k["pc"])
        _linea_sst(db, proyecto)
        db.execute(
            text("INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')"),
            {"p": proyecto},
        )
    return proyecto


def _razon_social(db: Session, id_cliente: int) -> str:
    sql = "SELECT NombreEmpresa FROM contratantes WHERE IdContratante = :c"
    return str(_valor(db, sql, c=id_cliente))


def test_lote7_crea_el_proyecto_del_servicio_con_sus_ordenes_y_completa_los_datos(
    db: Session,
) -> None:
    lote = _monitoreo_de_prueba(db)
    k, c, n = lote["clientes"], lote["comprobantes"], lote["numeros"]
    generico, casos = lote["generico"], lote["casos"]

    _reaplicar(db, "032", valores=lote["valores"])

    # Razón social de SUNAT (H-33); la del otro cliente no cambia.
    assert _razon_social(db, k["pc"]) == "PACIFIC PRUEBA S.A.C."
    assert _razon_social(db, k["sa"]).startswith("CLIENTE PRUEBA")

    # Proyecto nuevo con su línea, su ámbito y los dos clientes; el genérico no cambia.
    sql_proyecto = "SELECT IdProyecto FROM proyectos WHERE Nombre = :n"
    nuevo = int(_valor(db, sql_proyecto, n=_SERVICIO_2018))
    filas = db.execute(
        text(
            "SELECT p.IdProyecto, p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo) "
            "FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
            "(SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) "
            "FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto) FROM proyectos p "
            "LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto IN :ids ORDER BY p.IdProyecto"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": [generico, nuevo]},
    ).tuples()
    clientes = sorted([k["sa"], k["pc"]])
    assert list(filas.all()) == [
        (generico, "MONITOREO GENERICO", "SST", None, ",".join(map(str, sorted(k.values())))),
        (nuevo, _SERVICIO_2018, "SST", "150101", ",".join(map(str, clientes))),
    ]

    # Una orden de servicio por cliente, en el proyecto nuevo.
    contratos = db.execute(
        text(
            "SELECT IdContratante1, IdContratoProyecto, TipoContrato, NroDocumentoProyecto, "
            "ObjetoContrato, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Moneda, "
            "Observacion, Estado FROM contratosdeproyectos WHERE IdProyecto = :p"
        ),
        {"p": nuevo},
    ).tuples()
    ordenes = {fila[0]: fila[1:] for fila in contratos.all()}
    assert {cliente: fila[1:] for cliente, fila in ordenes.items()} == {
        k["sa"]: (
            "PRINCIPAL",
            "OS-1",
            "Objeto 'uno'",
            date(2026, 1, 10),
            date(2026, 1, 10),
            date(2026, 1, 20),
            D("1180.00"),
            "PEN",
            "Forma de pago: 30% adelanto.",
            "A",
        ),
        k["pc"]: (
            "PRINCIPAL",
            "OS-2",
            "Objeto dos",
            date(2026, 1, 10),
            None,
            None,
            D("1180.00"),
            "PEN",
            None,
            "A",
        ),
    }
    orden = {1: ordenes[k["sa"]][0], 2: ordenes[k["pc"]][0]}

    # Los 4 comprobantes del lote pasan al proyecto nuevo y a su orden, con su cliente, su
    # entregable y la descripción de su PDF. Los demás siguen en el genérico.
    comprobantes = db.execute(
        text(
            "SELECT c.IdComprobante, c.IdContratante, c.IdProyecto, c.IdContratoProyecto, "
            "e.Codigo, cc.Descripcion FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
            "WHERE c.IdComprobante IN :ids"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": list(c.values())},
    ).tuples()
    esperado = {
        c["anterior_sa"]: (k["sa"], generico, None, "MONITOREO", "ANTERIOR"),
        c["anterior_pc"]: (k["pc"], generico, None, "MONITOREO", "ANTERIOR"),
        c["ajeno"]: (k["otro"], generico, None, "MONITOREO", "ANTERIOR"),
    }
    for clave, caso in casos.items():
        cliente = k[clave.split("_")[1]]  # adelanto_sa -> sa
        descripcion = lote["descripciones"][clave]
        esperado[c[clave]] = (cliente, nuevo, orden[caso], "MONITOREO", descripcion)
    assert {fila[0]: fila[1:] for fila in comprobantes.all()} == esperado

    # Detracciones: depositadas por el cliente, código 037 y número de operación.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, MontoDepositado, DepositadoPor, CodigoBienServicio, "
            "Observacion FROM detracciones WHERE IdComprobante IN :ids ORDER BY IdComprobante"
        ).bindparams(bindparam("ids", expanding=True)),
        {"ids": [c[clave] for clave in casos]},
    ).tuples()
    assert list(detracciones.all()) == [
        (c["adelanto_sa"], "REGISTRADA", D("42.00"), "CLIENTE", "037", "Operación 50"),
        (c["final_sa"], "REGISTRADA", D("99.00"), "CLIENTE", "037", "Operación 51"),
        (c["adelanto_pc"], "REGISTRADA", D("42.00"), "CLIENTE", "037", "Operación 52"),
        (c["final_pc"], "REGISTRADA", D("99.00"), "CLIENTE", "037", "Operación 53"),
    ]
    cobranza = saldos.cobranzas(db, ids=[c["adelanto_sa"]])[0].saldo
    assert (cobranza.saldo, cobranza.estado, cobranza.detraccion_a_cargo) == (
        D("0.00"),
        "PAGADA",
        "CLIENTE",
    )

    bitacora = _bitacora(db, "032")
    assert sorted((b[0], b[2]) for b in bitacora) == sorted(
        [("H-33", "NombreEmpresa")]
        + [("H-13", "Nombre"), ("H-13", "IdLineaServicio"), ("H-13", "CodigoUbigeo")]
        + [("H-13", "IdContratante")] * 2
        + [("H-14", "ImporteTotal")] * 2
        + [("H-13", "IdProyecto")] * 4
        + [("H-14", "IdContratoProyecto")] * 4
        + [("H-29", "Descripcion")] * 4
        + [("H-21", "DepositadoPor")] * 4
        + [("H-21", "CodigoBienServicio")] * 4
        + [("H-21", "Observacion")] * 4
    )
    registro = f"01-E001-{n['final_pc']}"
    pacific = ("H-33", f"cliente {k['pc']}", "NombreEmpresa")
    assert (*pacific, "PACIFIC PRUEBA", "PACIFIC PRUEBA S.A.C.") in bitacora
    assert ("H-13", registro, "IdProyecto", str(generico), str(nuevo)) in bitacora
    assert ("H-14", registro, "IdContratoProyecto", None, str(orden[2])) in bitacora
    descripcion = ("H-29", f"{registro} #1", "Descripcion", _SIN_PREFIJO)
    assert (*descripcion, lote["descripciones"]["final_pc"]) in bitacora
    eventos = _eventos_032(db)
    assert sorted(e[:2] for e in eventos) == sorted(
        [("ACTUALIZAR", "cliente"), ("CREAR", "proyecto")]
        + [("CREAR", "contrato")] * 2
        + [("ACTUALIZAR", "comprobante")] * 8  # proyecto y orden; descripción
        + [("ACTUALIZAR", "detraccion")] * 4
    )

    def auditoria(entidad: str, id_entidad: int) -> tuple[Any, Any]:
        fila = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_032' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento LIMIT 1"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).one()
        return (json.loads(fila[0]) if fila[0] else None), json.loads(fila[1])

    linea_sst = _valor(db, "SELECT IdLineaServicio FROM cat_linea_servicio WHERE Codigo = 'SST'")
    assert auditoria("cliente", k["pc"]) == (
        {"nombre_empresa": "PACIFIC PRUEBA"},
        {"nombre_empresa": "PACIFIC PRUEBA S.A.C."},
    )
    assert auditoria("proyecto", nuevo) == (
        None,
        {
            "nombre": _SERVICIO_2018,
            "id_linea_servicio": linea_sst,
            "clientes": clientes,
            "ubicaciones": ["150101"],
        },
    )
    assert auditoria("comprobante", c["final_pc"]) == (
        {"id_proyecto": generico, "id_contrato": None},
        {"id_proyecto": nuevo, "id_contrato": orden[2]},
    )
    assert auditoria("detraccion", lote["detracciones"]["final_pc"]) == (
        {"depositado_por": None, "codigo_bien_servicio": None, "observacion": None},
        {"depositado_por": "CLIENTE", "codigo_bien_servicio": "037", "observacion": "Operación 53"},
    )

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "032", valores=lote["valores"])

    assert len(_bitacora(db, "032")) == len(bitacora)
    assert len(_eventos_032(db)) == len(eventos)
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE Nombre = :n", n=_SERVICIO_2018) == 1
    sql_contratos = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_contratos, p=nuevo) == 2


def test_lote7_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    f.crear_proyecto(db, f.crear_cliente(db), nombre="MONITOREO OCUPACIONAL")

    _reaplicar(db, "032")  # datos reales: los RUC del lote no existen en la base de pruebas

    assert _bitacora(db, "032") == []
    assert _eventos_032(db) == []
    nombre = "Servicio de Monitoreo Ocupacional / SSOMA (Propuesta PTE-2018-55)"
    assert _valor(db, "SELECT COUNT(*) FROM proyectos WHERE Nombre = :n", n=nombre) == 0


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("cliente_faltante", "falta alguno de los clientes del lote"),
        ("neto_del_cliente_distinto", "el facturado neto de un cliente no coincide"),
        ("razon_social_distinta", "la razón social de un cliente no es la anterior ni la nueva"),
        ("generico_desconocido", "el proyecto genérico no se encontró"),
        ("proyecto_nuevo_incompleto", "el proyecto nuevo ya existe con otra línea"),
        ("orden_en_otro_proyecto", "ya está registrada en otro proyecto"),
        ("orden_con_otro_monto", "una orden de servicio ya existe con otro monto"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto genérico ni en el nuevo"),
        ("comprobante_con_otro_contrato", "ya está vinculado a otro contrato"),
        ("entregable_distinto", "tiene otro entregable"),
        ("factura_con_nota_de_credito", "un comprobante del lote tiene notas de crédito"),
        ("proyecto_nuevo_con_otro_comprobante", "el proyecto nuevo tiene comprobantes que no"),
        ("orden_por_otro_monto", "no suman su importe total"),
        ("neto_del_servicio_distinto", "el facturado neto del servicio no coincide"),
        ("descripcion_distinta", "no tiene la descripción anterior ni la nueva"),
        ("constancia_distinta", "no tiene la constancia, el cálculo, el depósito"),
        ("depositante_distinto", "no tiene la constancia, el cálculo, el depósito"),
    ],
)
def test_lote7_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _monitoreo_de_prueba(db)
    valores = dict(lote["valores"])
    k, c, n, generico = lote["clientes"], lote["comprobantes"], lote["numeros"], lote["generico"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    if alterar == "cliente_faltante":
        valores["tmp_mo_cliente"] = valores["tmp_mo_cliente"].replace(
            _ruc(db, k["pc"]), f.ruc_valido()
        )
    elif alterar == "neto_del_cliente_distinto":
        ruc = _ruc(db, k["sa"])
        valores["tmp_mo_cliente"] = valores["tmp_mo_cliente"].replace(
            f"'{ruc}', ", f"'{ruc}', 1 + "
        )
    elif alterar == "razon_social_distinta":
        ejecutar(
            "UPDATE contratantes SET NombreEmpresa = 'OTRA' WHERE IdContratante = :c", c=k["pc"]
        )
    elif alterar == "generico_desconocido":
        valores["tmp_mo_proyecto"] = valores["tmp_mo_proyecto"].replace("GENERICO", "OTRO")
    elif alterar == "proyecto_nuevo_incompleto":
        _proyecto_del_servicio(db, lote, completo=False)
    elif alterar == "orden_en_otro_proyecto":
        _contrato_principal(db, generico, k["sa"], "OS-1")
    elif alterar == "orden_con_otro_monto":
        _contrato_principal(db, _proyecto_del_servicio(db, lote), k["sa"], "OS-1")
    elif alterar == "comprobante_inexistente":
        valores["tmp_mo_comprobante"] = valores["tmp_mo_comprobante"].replace(
            f"'E001', {n['final_pc']},", "'E001', 999999,"
        )
    elif alterar == "comprobante_de_otro_cliente":
        valores["tmp_mo_comprobante"] = valores["tmp_mo_comprobante"].replace(
            f"'E001', {n['final_sa']}, 1,", f"'E001', {n['final_sa']}, 2,"
        )
    elif alterar == "comprobante_en_otro_proyecto":
        ejecutar(
            "UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c",
            p=f.crear_proyecto(db, k["sa"]),
            c=c["final_sa"],
        )
    elif alterar == "comprobante_con_otro_contrato":
        ejecutar(
            "UPDATE comprobantespago SET IdContratoProyecto = :k WHERE IdComprobante = :c",
            k=_contrato_principal(db, generico, k["sa"], "CT-WEB"),
            c=c["final_sa"],
        )
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "SST", "GENERAL"),
            c=c["final_pc"],
        )
    elif alterar == "factura_con_nota_de_credito":
        # Por S/ 0.00: el facturado neto del cliente no cambia.
        nota = f.crear_comprobante(db, id_cliente=k["pc"], id_proyecto=generico, codigo_sunat="07")
        f.crear_nota_credito(db, id_nc=nota, id_factura=c["final_pc"], montos=[D("0")])
    elif alterar == "proyecto_nuevo_con_otro_comprobante":
        # Una NC sin facturas: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=k["sa"], id_proyecto=_proyecto_del_servicio(db, lote), codigo_sunat="07"
        )
    elif alterar == "orden_por_otro_monto":
        valores["tmp_mo_contrato"] = valores["tmp_mo_contrato"].replace(
            "'2026-01-20', ", "'2026-01-20', 1 + ", 1
        )
    elif alterar == "neto_del_servicio_distinto":
        valores["tmp_mo_proyecto"] = valores["tmp_mo_proyecto"].replace("'SST', ", "'SST', 1 + ")
    elif alterar == "descripcion_distinta":
        ejecutar(
            "UPDATE comprobanteconceptos SET Descripcion = 'OTRA' WHERE IdComprobante = :c",
            c=c["adelanto_pc"],
        )
    elif alterar == "constancia_distinta":
        ejecutar(
            "UPDATE detracciones SET NumeroConstancia = '999999999' WHERE IdComprobante = :c",
            c=c["final_sa"],
        )
    else:
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'PROVEEDOR' WHERE IdComprobante = :c",
            c=c["final_sa"],
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "032", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "032") == []
    assert _eventos_032(db) == []
    assert _razon_social(db, k["pc"]) in ("PACIFIC PRUEBA", "OTRA")
    proyecto = "SELECT IdProyecto FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, proyecto, c=c["adelanto_sa"]) == generico


# ----------------------------------------------------------------------------- 033

_ESTUDIO = "Estudio del Sistema de Ventilación (prueba)"
_ESTADO_DE_CUENTA = "https://ejemplo.invalid/eecc-bcp-2026-01.pdf"
_OBJETO_OS = "Objeto ''ventilación''"
_OBSERVACION_OS = "Orden de Servicio N° 0000101."


def _id_linea(db: Session, codigo: str) -> int:
    sql = "SELECT IdLineaServicio FROM cat_linea_servicio WHERE Codigo = :c"
    return int(_valor(db, sql, c=codigo))


def _consejo_fiscal_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma del Consejo Fiscal: un solo servicio, clasificado como evaluación
    de diseño vial, sin contrato ni ámbito, con una factura sin condición de pago ni cuotas, su
    detracción registrada sin depositante ni código y su abono del BCP sin operación ni canal,
    cuyo voucher (el estado de cuenta mensual) comparte con el abono de otro cliente."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente, nombre="MONITOREO VIEJO")
    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p"),
        {"l": _id_linea(db, "VIAL"), "p": proyecto},
    )
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    evaluacion = f.entregable(db, "VIAL", "EVALUACION_DISENO")
    f.agregar_concepto(db, factura, orden=1, entregable=evaluacion)
    detraccion = f.crear_detraccion(db, factura, constancia="181757744")
    _sin_depositante_ni_codigo(db, factura)
    ajena = f.crear_comprobante(db, id_cliente=otro, id_proyecto=f.crear_proyecto(db, otro))

    total = _total(db, factura)
    neto = total - D("142.00")
    abonos = {
        "factura": f.registrar_pago(db, factura, monto=neto, fecha=date(2026, 1, 20)),
        "ajena": f.registrar_pago(db, ajena, monto=D("1038.00"), fecha=date(2026, 1, 19)),
    }
    for abono in abonos.values():  # como los depósitos históricos (H-09)
        db.execute(
            text(
                "UPDATE depositosbanco SET Canal = NULL, HipervinculoVoucher = :v "
                "WHERE IdDepositoBancario = :d"
            ),
            {"v": _ESTADO_DE_CUENTA, "d": abono},
        )

    n = _numero(db, factura)
    valores = {
        "tmp_cf_cliente": f"  ('{_ruc(db, cliente)}', {total})",
        "tmp_cf_proyecto": f"  (1, 'MONITOREO VIEJO', '{_ESTUDIO}', 'VIAL', 'SST', {total})",
        "tmp_cf_ubicacion": "  (1, '150101')",
        "tmp_cf_contrato": (
            f"  (1, 'OS-0000101', '{_OBJETO_OS}', '2026-01-10', NULL, NULL, {total}, "
            f"'{_OBSERVACION_OS}')"
        ),
        "tmp_cf_comprobante": f"  ('01', 'E001', {n}, 1, 'VIAL', 'EVALUACION_DISENO', 'SST', "
        "'MONITOREO')",
        "tmp_cf_condicion": f"  ('E001', {n}, 'CREDITO')",
        "tmp_cf_cuota": f"  ('E001', {n}, 1, '2026-01-18', {neto})",
        "tmp_cf_detraccion": (
            f"  ('E001', {n}, '181757744', 12.00, 142.00, '2026-01-16', 142.00, 'CLIENTE', "
            "'022', 'Operación 1689956504')"
        ),
        "tmp_cf_deposito": (
            f"  ('E001', {n}, 'BCP', '2026-01-20', {neto}, '985153', 'TRANSFERENCIA')"
        ),
    }
    return {
        "valores": valores,
        "cliente": cliente,
        "otro": otro,
        "proyecto": proyecto,
        "factura": factura,
        "ajena": ajena,
        "numero": n,
        "detraccion": detraccion,
        "abonos": abonos,
        "total": total,
        "neto": neto,
    }


def _eventos_033(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_033' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def test_lote8_corrige_el_proyecto_crea_la_orden_y_completa_la_cobranza_sin_tocar_montos(
    db: Session,
) -> None:
    lote = _consejo_fiscal_de_prueba(db)
    cliente, proyecto, factura = lote["cliente"], lote["proyecto"], lote["factura"]
    abono, ajeno = lote["abonos"]["factura"], lote["abonos"]["ajena"]
    total, neto = lote["total"], lote["neto"]
    registro = f"01-E001-{lote['numero']}"
    saldo_antes = saldos.cobranzas(db, ids=[factura])[0].saldo
    deposito_ajeno = _deposito_gbo(db, ajeno)

    _reaplicar(db, "033", valores=lote["valores"])

    # El proyecto conserva su ID, con su nombre oficial, la línea SST, su ámbito y su cliente.
    fila = db.execute(
        text(
            "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo) "
            "FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
            "(SELECT GROUP_CONCAT(x.IdContratante) FROM proyectoxcontratante x "
            "WHERE x.IdProyecto = p.IdProyecto) FROM proyectos p "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto = :p"
        ),
        {"p": proyecto},
    ).one()
    assert tuple(fila) == (_ESTUDIO, "SST", "150101", str(cliente))

    # La orden de servicio, sin fechas de inicio ni de fin (la orden no las indica).
    contratos = db.execute(
        text(
            "SELECT IdContratoProyecto, IdContratante1, TipoContrato, NroDocumentoProyecto, "
            "ObjetoContrato, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Moneda, "
            "Observacion, Estado FROM contratosdeproyectos WHERE IdProyecto = :p"
        ),
        {"p": proyecto},
    ).tuples()
    [contrato] = contratos.all()
    orden = contrato[0]
    assert contrato[1:] == (
        cliente,
        "PRINCIPAL",
        "OS-0000101",
        "Objeto 'ventilación'",
        date(2026, 1, 10),
        None,
        None,
        total,
        "PEN",
        _OBSERVACION_OS,
        "A",
    )

    # La factura conserva su ID, su cliente, su proyecto y su total; queda con la orden, el
    # entregable de SST, al crédito y con la cuota de su PDF.
    fila = db.execute(
        text(
            "SELECT c.IdContratante, c.IdProyecto, c.IdContratoProyecto, c.CondicionPago, "
            "c.Total, l.Codigo, e.Codigo FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (cliente, proyecto, orden, "CREDITO", total, "SST", "MONITOREO")
    cuotas = db.execute(
        text(
            "SELECT NumeroCuota, FechaVencimiento, Monto FROM comprobante_cuota "
            "WHERE IdComprobante = :c"
        ),
        {"c": factura},
    ).tuples()
    assert list(cuotas.all()) == [(1, date(2026, 1, 18), neto)]

    # Detracción: la constancia, el cálculo y el depósito no cambian; se completan el
    # depositante, el código y el número de operación.
    fila = db.execute(
        text(
            "SELECT Estado, NumeroConstancia, PorcentajeDetraccion, MontoDetraccion, "
            "FechaDetraccion, MontoDepositado, DepositadoPor, CodigoBienServicio, Observacion "
            "FROM detracciones WHERE IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (
        "REGISTRADA",
        "181757744",
        D("12.00"),
        D("142.00"),
        date(2026, 1, 16),
        D("142.00"),
        "CLIENTE",
        "022",
        "Operación 1689956504",
    )

    # El abono recibe su operación y su canal; su monto, fecha, banco y voucher no cambian,
    # ni el abono del otro cliente que comparte el estado de cuenta. El saldo sigue en cero.
    assert _deposito_gbo(db, abono) == (
        neto,
        date(2026, 1, 20),
        1,
        "985153",
        "TRANSFERENCIA",
        _ESTADO_DE_CUENTA,
        neto,
    )
    assert _deposito_gbo(db, ajeno) == deposito_ajeno
    saldo = saldos.cobranzas(db, ids=[factura])[0].saldo
    assert (saldo.saldo, saldo.estado) == (saldo_antes.saldo, saldo_antes.estado)
    assert (saldo.saldo, saldo.estado, saldo.detraccion_a_cargo) == (
        D("0.00"),
        "PAGADA",
        "CLIENTE",
    )

    bitacora = _bitacora(db, "033")
    deposito = f"deposito {abono} ({registro})"
    assert bitacora == [
        ("H-13", f"proyecto {proyecto}", "Nombre", "MONITOREO VIEJO", _ESTUDIO),
        ("H-13", f"proyecto {proyecto}", "IdLineaServicio", "VIAL", "SST"),
        ("H-13", f"proyecto {proyecto}", "CodigoUbigeo", None, "150101"),
        ("H-14", f"proyecto {proyecto} PRINCIPAL {orden}", "ImporteTotal", None, str(total)),
        ("H-14", registro, "IdContratoProyecto", None, str(orden)),
        (
            "CATALOGO",
            f"{registro} #1",
            "IdTipoEntregable",
            "VIAL/EVALUACION_DISENO",
            "SST/MONITOREO",
        ),
        ("H-18", registro, "CondicionPago", None, "CREDITO"),
        ("H-18", f"{registro} cuota 1", "FechaVencimiento y Monto", None, f"2026-01-18 {neto}"),
        ("H-21", registro, "DepositadoPor", None, "CLIENTE"),
        ("H-21", registro, "CodigoBienServicio", None, "022"),
        ("H-21", registro, "Observacion", None, "Operación 1689956504"),
        ("H-09", deposito, "NumeroOperacion", None, "985153"),
        ("H-09", deposito, "Canal", None, "TRANSFERENCIA"),
    ]
    eventos = _eventos_033(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "proyecto"), ("CREAR", "contrato")]
        + [("ACTUALIZAR", "comprobante")] * 4  # orden, entregable, condición y cuotas
        + [("ACTUALIZAR", "detraccion"), ("ACTUALIZAR", "deposito")]
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_033' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [((json.loads(a) if a else None), json.loads(d)) for a, d in filas.all()]

    assert auditorias("proyecto", proyecto) == [
        (
            {
                "nombre": "MONITOREO VIEJO",
                "id_linea_servicio": _id_linea(db, "VIAL"),
                "ubicaciones": [],
            },
            {
                "nombre": _ESTUDIO,
                "id_linea_servicio": _id_linea(db, "SST"),
                "ubicaciones": ["150101"],
            },
        )
    ]
    [(antes, creado)] = auditorias("contrato", orden)
    assert antes is None
    assert (creado["id_proyecto"], creado["id_cliente"], creado["numero_documento"]) == (
        proyecto,
        cliente,
        "OS-0000101",
    )
    assert (creado["fecha_suscripcion"], creado["fecha_inicio"], creado["fecha_fin"]) == (
        "2026-01-10",
        None,
        None,
    )
    assert creado["importe_total"] == str(total)
    evaluacion = f.entregable(db, "VIAL", "EVALUACION_DISENO")
    monitoreo = f.entregable(db, "SST", "MONITOREO")
    assert auditorias("comprobante", factura) == [
        ({"id_contrato": None}, {"id_contrato": orden}),
        (
            {"linea": 1, "id_tipo_entregable": evaluacion},
            {"linea": 1, "id_tipo_entregable": monitoreo},
        ),
        ({"condicion_pago": None}, {"condicion_pago": "CREDITO"}),
        (
            {"cuotas": []},
            {"cuotas": [{"numero": 1, "vencimiento": "2026-01-18", "monto": str(neto)}]},
        ),
    ]
    assert auditorias("detraccion", lote["detraccion"]) == [
        (
            {"depositado_por": None, "codigo_bien_servicio": None, "observacion": None},
            {
                "depositado_por": "CLIENTE",
                "codigo_bien_servicio": "022",
                "observacion": "Operación 1689956504",
            },
        )
    ]
    assert auditorias("deposito", abono) == [
        (
            {"numero_operacion": None, "canal": None},
            {"numero_operacion": "985153", "canal": "TRANSFERENCIA"},
        )
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "033", valores=lote["valores"])

    assert _bitacora(db, "033") == bitacora
    assert _eventos_033(db) == eventos
    sql_contratos = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_contratos, p=proyecto) == 1
    sql_cuotas = "SELECT COUNT(*) FROM comprobante_cuota WHERE IdComprobante = :c"
    assert _valor(db, sql_cuotas, c=factura) == 1


def test_lote8_sin_su_cliente_no_hace_nada(db: Session) -> None:
    nombre = "MONITOREO OCUPACIONAL TECNICO"
    proyecto = f.crear_proyecto(db, f.crear_cliente(db), nombre=nombre)

    _reaplicar(db, "033")  # datos reales: el RUC del lote no existe en la base de pruebas

    assert _bitacora(db, "033") == []
    assert _eventos_033(db) == []
    assert _valor(db, "SELECT Nombre FROM proyectos WHERE IdProyecto = :p", p=proyecto) == nombre


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("proyecto_desconocido", "el proyecto no se encontró"),
        ("linea_desconocida", "una línea de servicio indicada no existe en el catálogo"),
        ("linea_distinta", "no tiene la línea de servicio anterior ni la nueva"),
        ("proyecto_con_otro_cliente", "el proyecto está vinculado a otros clientes"),
        ("otra_ubicacion", "el proyecto ya tiene otra ubicación"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("nota_de_credito_en_el_lote", "solo una factura se vincula a la orden de servicio"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("proyecto_con_otro_comprobante", "tiene comprobantes que no figuran en el lote"),
        ("factura_con_nota_de_credito", "un comprobante del lote tiene notas de crédito"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable anterior ni el nuevo"),
        ("orden_en_otro_proyecto", "la orden de servicio ya está registrada en otro proyecto"),
        ("proyecto_con_otro_contrato", "el proyecto ya tiene contratos o adendas distintos"),
        ("orden_con_otro_monto", "la orden de servicio ya existe con otro monto"),
        ("comprobante_con_otro_contrato", "el proyecto ya tiene contratos o adendas distintos"),
        ("orden_por_otro_monto", "no suman su importe total"),
        ("neto_del_servicio_distinto", "el facturado neto del servicio no coincide"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_distinta", "una factura del lote ya tiene otras cuotas"),
        ("cuotas_que_no_suman", "no suman el total menos la detracción"),
        ("cuotas_al_contado", "una factura con cuotas no queda al crédito"),
        ("constancia_distinta", "no tiene la constancia, el cálculo, el depósito"),
        ("depositante_distinto", "no tiene la constancia, el cálculo, el depósito"),
        ("abono_de_otro_banco", "el depósito del lote no se encontró"),
        ("abono_con_otro_monto", "no tiene el monto, la aplicación, la operación o el canal"),
        ("operacion_ocupada", "el número de operación ya lo usa otro depósito vigente"),
        ("abono_conciliado_con_otro", "está conciliado con otro abono del estado de cuenta"),
    ],
)
def test_lote8_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _consejo_fiscal_de_prueba(db)
    valores = dict(lote["valores"])
    cliente, proyecto, factura = lote["cliente"], lote["proyecto"], lote["factura"]
    n, total, neto, abono = lote["numero"], lote["total"], lote["neto"], lote["abonos"]["factura"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert antes in valores[tabla]
        valores[tabla] = valores[tabla].replace(antes, despues)

    if alterar == "neto_del_cliente_distinto":
        ruc = _ruc(db, cliente)
        reemplazar("tmp_cf_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_cf_proyecto", "MONITOREO VIEJO", "OTRO")
    elif alterar == "linea_desconocida":
        reemplazar("tmp_cf_proyecto", "'VIAL', 'SST'", "'VIAL', 'NO_EXISTE'")
    elif alterar == "linea_distinta":
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, "PAC"),
            p=proyecto,
        )
    elif alterar == "proyecto_con_otro_cliente":
        _vincular(db, proyecto, lote["otro"])
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '080101')",
            p=proyecto,
        )
    elif alterar == "comprobante_inexistente":
        reemplazar("tmp_cf_comprobante", f"'E001', {n},", "'E001', 999999,")
    elif alterar == "nota_de_credito_en_el_lote":
        # Una NC sin facturas: no cambia el facturado neto del cliente.
        nota = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto, codigo_sunat="07")
        valores["tmp_cf_comprobante"] += (
            f",\n  ('07', 'E001', {_numero(db, nota)}, 1, 'VIAL', 'EVALUACION_DISENO', 'SST', "
            "'MONITOREO')"
        )
    elif alterar == "comprobante_de_otro_cliente":
        reemplazar("tmp_cf_comprobante", f"'E001', {n},", f"'E001', {_numero(db, lote['ajena'])},")
    elif alterar == "comprobante_en_otro_proyecto":
        ejecutar(
            "UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c",
            p=f.crear_proyecto(db, cliente),
            c=factura,
        )
    elif alterar == "proyecto_con_otro_comprobante":
        f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto, codigo_sunat="07")
    elif alterar == "factura_con_nota_de_credito":
        # Por S/ 0.00 y en otro proyecto: el facturado neto del cliente no cambia.
        nota = f.crear_comprobante(
            db, id_cliente=cliente, id_proyecto=f.crear_proyecto(db, cliente), codigo_sunat="07"
        )
        f.crear_nota_credito(db, id_nc=nota, id_factura=factura, montos=[D("0")])
    elif alterar == "entregable_desconocido":
        reemplazar("tmp_cf_comprobante", "'MONITOREO'", "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "SST", "GENERAL"),
            c=factura,
        )
    elif alterar == "orden_en_otro_proyecto":
        _contrato_principal(db, f.crear_proyecto(db, cliente), cliente, "OS-0000101")
    elif alterar == "proyecto_con_otro_contrato":
        _contrato_principal(db, proyecto, cliente, "CT-WEB")
    elif alterar == "orden_con_otro_monto":
        # Por S/ 1,180.00 (como la factura), pero sin fecha de suscripción.
        _contrato_principal(db, proyecto, cliente, "OS-0000101")
    elif alterar == "comprobante_con_otro_contrato":
        # La base exige que el contrato sea del mismo proyecto y cliente que la factura.
        ejecutar(
            "UPDATE comprobantespago SET IdContratoProyecto = :k WHERE IdComprobante = :c",
            k=_contrato_principal(db, proyecto, cliente, "CT-WEB"),
            c=factura,
        )
    elif alterar == "orden_por_otro_monto":
        reemplazar("tmp_cf_contrato", f"NULL, NULL, {total}", f"NULL, NULL, 1 + {total}")
    elif alterar == "neto_del_servicio_distinto":
        reemplazar("tmp_cf_proyecto", "'SST', ", "'SST', 1 + ")
    elif alterar == "condicion_distinta":
        ejecutar(
            "UPDATE comprobantespago SET CondicionPago = 'CONTADO' WHERE IdComprobante = :c",
            c=factura,
        )
    elif alterar == "cuota_distinta":
        ejecutar(
            "UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c",
            c=factura,
        )
        ejecutar(
            "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
            "VALUES (:c, 1, '2026-01-25', :m)",
            c=factura,
            m=neto,
        )
    elif alterar == "cuotas_que_no_suman":
        reemplazar("tmp_cf_cuota", "'2026-01-18', ", "'2026-01-18', 1 + ")
    elif alterar == "cuotas_al_contado":
        reemplazar("tmp_cf_condicion", "'CREDITO'", "'CONTADO'")
    elif alterar == "constancia_distinta":
        ejecutar(
            "UPDATE detracciones SET NumeroConstancia = '999999999' WHERE IdComprobante = :c",
            c=factura,
        )
    elif alterar == "depositante_distinto":
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'PROVEEDOR' WHERE IdComprobante = :c",
            c=factura,
        )
    elif alterar == "abono_de_otro_banco":
        reemplazar("tmp_cf_deposito", "'BCP'", "'BBVA'")
    elif alterar == "abono_con_otro_monto":
        reemplazar("tmp_cf_deposito", "'2026-01-20', ", "'2026-01-20', 1 + ")
    elif alterar == "operacion_ocupada":
        otro_abono = f.crear_deposito_historico(db, monto=D("10.00"), fecha=date(2026, 1, 20))
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = '985153' WHERE IdDepositoBancario = :d",
            d=otro_abono,
        )
    else:
        ejecutar(
            "INSERT INTO tes_movimiento_bancario (IdCuentaEmpresa, FechaOperacion, "
            "NumeroOperacion, Descripcion, Monto, IdDepositoBancario, Estado, ImportadoPor) "
            "VALUES (:c, '2026-01-21', '985153', 'ABONO', :m, :d, 'CONCILIADO', :u)",
            c=f.crear_cuenta_empresa(db),
            m=neto,
            d=abono,
            u=f.crear_usuario(db)[0],
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "033", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "033") == []
    assert _eventos_033(db) == []
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyecto) == "MONITOREO VIEJO"
    assert _deposito_gbo(db, abono)[3] is None


# ----------------------------------------------------------------------------- 034

_DIRECCION_ANTERIOR = "AV. PRUEBA 150 URB.MIRAFLORES - LIMA"
_DIRECCION_PDF = "AV. PRUEBA 150 URB. MIRAFLORES - LIMA"
_PLAN_OFICIAL = "Plan de Cierre y Levantamiento Topográfico (prueba)"
_VOUCHER_EQUIVOCADO = "https://ejemplo.invalid/eecc-bcp-2026-02.pdf"
_TOPOGRAFICO = "AMBIENTAL/LEVANTAMIENTO_TOPOGRAFICO"


def _abono_ohla(db: Session, id_deposito: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT MontoTotalDepositado, FechaAbono, IdBanco, NumeroOperacion, Canal, "
            "HipervinculoVoucher FROM depositosbanco WHERE IdDepositoBancario = :d"
        ),
        {"d": id_deposito},
    ).one()
    return tuple(fila)


def _tipo_de_nota(db: Session, id_nc: int, codigo: str) -> None:
    db.execute(
        text("UPDATE notascredito SET CodigoTipoNota = :t WHERE IdComprobanteNC = :c"),
        {"t": codigo, "c": id_nc},
    )


def _ohla_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de OHLA: un solo servicio ambiental sin contrato ni ámbito; una
    factura anulada por su NC (con la fecha de emisión equivocada); facturas sin condición de
    pago ni cuotas, una con el entregable de otra línea y otra con su cronograma corregido por
    una NC tipo 13; sus detracciones registradas sin depositante ni código, y sus abonos del
    BCP sin operación ni canal: uno paga dos facturas, con la fecha y el voucher equivocados."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    direccion = f.crear_direccion(db, cliente, direccion=_DIRECCION_ANTERIOR, principal=True)
    proyecto = f.crear_proyecto(db, cliente, nombre="PLAN DE CIERRE VIEJO")
    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p"),
        {"l": _id_linea(db, "AMBIENTAL"), "p": proyecto},
    )

    def comprobante(codigo_sunat: str = "01", **datos: Any) -> int:
        return f.crear_comprobante(
            db,
            id_cliente=cliente,
            id_proyecto=proyecto,
            id_direccion=direccion,
            codigo_sunat=codigo_sunat,
            **datos,
        )

    anulada, plan, topografia, final = comprobante(), comprobante(), comprobante(), comprobante()
    anulacion = comprobante("07")
    ajuste = comprobante("07", fecha=date(2026, 1, 17), valor_venta=D("0"))
    f.crear_nota_credito(db, id_nc=anulacion, id_factura=anulada)
    _tipo_de_nota(db, anulacion, "01")
    f.crear_nota_credito(db, id_nc=ajuste, id_factura=final, tipo_afectacion="AJUSTE")
    _tipo_de_nota(db, ajuste, "13")
    ajena = f.crear_comprobante(db, id_cliente=otro, id_proyecto=f.crear_proyecto(db, otro))

    cierre = f.entregable(db, "AMBIENTAL", "PLAN_CIERRE")
    for documento in (anulada, plan, final, anulacion):
        f.agregar_concepto(db, documento, orden=1, entregable=cierre)
    f.agregar_concepto(db, ajuste, orden=1, entregable=cierre, valor_unitario=D("0"))
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    f.agregar_concepto(db, topografia, orden=1, entregable=propuesta)

    f.crear_detraccion(db, anulada, estado="NO_APLICA")
    detracciones = {
        "plan": f.crear_detraccion(
            db, plan, constancia="173761462", fecha_deposito=date(2026, 1, 21)
        ),
        "topografia": f.crear_detraccion(
            db, topografia, constancia="173761463", fecha_deposito=date(2026, 1, 21)
        ),
        "final": f.crear_detraccion(
            db, final, constancia="205941012", fecha_deposito=date(2026, 1, 26)
        ),
    }
    for factura in (plan, topografia, final):
        _sin_depositante_ni_codigo(db, factura)

    total = _total(db, plan)  # igual en las cuatro facturas
    neto = total - D("142.00")
    compartido = f.crear_deposito_historico(db, monto=2 * neto, fecha=date(2026, 2, 6))
    for factura in (plan, topografia):
        db.execute(
            text(
                "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
                "VALUES (:d, :c, :m)"
            ),
            {"d": compartido, "c": factura, "m": neto},
        )
    propio = f.registrar_pago(db, final, monto=neto, fecha=date(2026, 1, 25))
    db.execute(
        text(
            "UPDATE depositosbanco SET Canal = NULL, HipervinculoVoucher = "
            "IF(IdDepositoBancario = :c, :v, HipervinculoVoucher) "
            "WHERE IdDepositoBancario IN (:c, :p)"
        ),
        {"c": compartido, "p": propio, "v": _VOUCHER_EQUIVOCADO},
    )

    a, b, c, d = (_numero(db, x) for x in (anulada, plan, topografia, final))
    nc1, nc13 = _numero(db, anulacion), _numero(db, ajuste)
    neto_cliente = 3 * total  # cuatro facturas menos la anulada
    compartido_fila = f"'BCP', '2026-02-06', '2026-01-20', {2 * neto}, {neto}, '132634', "
    valores = {
        "tmp_oh_cliente": f"  ('{_ruc(db, cliente)}', {neto_cliente})",
        "tmp_oh_direccion": f"  ('{_DIRECCION_ANTERIOR}', '{_DIRECCION_PDF}')",
        "tmp_oh_proyecto": (
            f"  ('PLAN DE CIERRE VIEJO', '{_PLAN_OFICIAL}', 'AMBIENTAL', {neto_cliente})"
        ),
        "tmp_oh_ubicacion": "  ('08'),\n  ('15')",
        "tmp_oh_entregable": (
            "  ('AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO', 'Levantamiento topográfico')"
        ),
        "tmp_oh_comprobante": ",\n".join(
            [
                f"  ('01', 'E001', {a}, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE')",
                f"  ('01', 'E001', {b}, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE')",
                f"  ('01', 'E001', {c}, 'PAC', 'PROPUESTA_TECNICA', 'AMBIENTAL', "
                "'LEVANTAMIENTO_TOPOGRAFICO')",
                f"  ('01', 'E001', {d}, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', "
                "'LEVANTAMIENTO_TOPOGRAFICO')",
                f"  ('07', 'E001', {nc1}, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE')",
                f"  ('07', 'E001', {nc13}, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', "
                "'LEVANTAMIENTO_TOPOGRAFICO')",
            ]
        ),
        "tmp_oh_nota": (
            f"  ('E001', {nc1}, 'E001', {a}, '01', {total}),\n"
            f"  ('E001', {nc13}, 'E001', {d}, '13', 0.00)"
        ),
        "tmp_oh_fecha": f"  ('07', 'E001', {nc1}, '2026-01-15', '2026-01-16')",
        "tmp_oh_condicion": (
            f"  ('E001', {a}, 'CONTADO'),\n  ('E001', {b}, 'CREDITO'),\n"
            f"  ('E001', {c}, 'CREDITO'),\n  ('E001', {d}, 'CREDITO')"
        ),
        "tmp_oh_cuota": ",\n".join(
            [
                f"  ('01', 'E001', {b}, 1, '2026-01-22', {neto})",
                f"  ('01', 'E001', {c}, 1, '2026-01-22', {neto})",
                f"  ('01', 'E001', {d}, 1, '2026-01-22', 1000.00)",  # la que corrige la NC 13
                f"  ('07', 'E001', {nc13}, 1, '2026-01-22', {neto})",
            ]
        ),
        "tmp_oh_observacion": f"  ('01', 'E001', {b}, 'CREDITO A 7 DIAS')",
        "tmp_oh_detraccion": ",\n".join(
            [
                f"  ('E001', {b}, '173761462', 12.00, 142.00, '2026-01-21', 142.00, 'CLIENTE', "
                "'022', 'Operación 1647255570')",
                f"  ('E001', {c}, '173761463', 12.00, 142.00, '2026-01-21', 142.00, 'CLIENTE', "
                "'022', 'Operación 1647255570')",
                f"  ('E001', {d}, '205941012', 12.00, 142.00, '2026-01-26', 142.00, 'CLIENTE', "
                "'037', 'Operación 1825418181')",
            ]
        ),
        "tmp_oh_deposito": ",\n".join(
            [
                f"  ('E001', {b}, {compartido_fila}'TRANSFERENCIA', '{_VOUCHER_EQUIVOCADO}')",
                f"  ('E001', {c}, {compartido_fila}'TRANSFERENCIA', '{_VOUCHER_EQUIVOCADO}')",
                f"  ('E001', {d}, 'BCP', '2026-01-25', '2026-01-25', {neto}, {neto}, '536445', "
                "'TRANSFERENCIA', NULL)",
            ]
        ),
    }
    return {
        "valores": valores,
        "cliente": cliente,
        "otro": otro,
        "direccion": direccion,
        "proyecto": proyecto,
        "facturas": {"anulada": anulada, "plan": plan, "topografia": topografia, "final": final},
        "notas": {"anulacion": anulacion, "ajuste": ajuste},
        "ajena": ajena,
        "numeros": {"a": a, "b": b, "c": c, "d": d, "nc1": nc1, "nc13": nc13},
        "detracciones": detracciones,
        "abonos": {"compartido": compartido, "propio": propio},
        "entregables": {"cierre": cierre, "propuesta": propuesta},
        "total": total,
        "neto": neto,
    }


def _eventos_034(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_034' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _tipos_topograficos(db: Session) -> int:
    sql = "SELECT COUNT(*) FROM cat_tipo_entregable WHERE Codigo = 'LEVANTAMIENTO_TOPOGRAFICO'"
    return int(_valor(db, sql))


def test_lote9_normaliza_el_servicio_y_la_cobranza_sin_tocar_montos_ni_crear_contratos(
    db: Session,
) -> None:
    lote = _ohla_de_prueba(db)
    cliente, proyecto, direccion = lote["cliente"], lote["proyecto"], lote["direccion"]
    facturas, notas, abonos = lote["facturas"], lote["notas"], lote["abonos"]
    numeros, total, neto = lote["numeros"], lote["total"], lote["neto"]
    ra, rb, rc, rd = (f"01-E001-{numeros[k]}" for k in "abcd")
    rn1, rn13 = f"07-E001-{numeros['nc1']}", f"07-E001-{numeros['nc13']}"
    saldos_antes = {k: saldos.cobranzas(db, ids=[v])[0].saldo for k, v in facturas.items()}
    ajeno = f.crear_deposito_historico(db, monto=D("10.00"), fecha=date(2026, 1, 20))
    ajeno_antes = _abono_ohla(db, ajeno)

    _reaplicar(db, "034", valores=lote["valores"])

    # La dirección queda como en los PDF; sigue siendo la principal activa.
    fila = db.execute(
        text(
            "SELECT Direccion, EsPrincipal, Activa FROM contratantedirecciones "
            "WHERE IdDireccion = :d"
        ),
        {"d": direccion},
    ).one()
    assert tuple(fila) == (_DIRECCION_PDF, 1, 1)

    # El proyecto conserva su ID, su línea y su cliente, con su nombre oficial y su ámbito; no
    # se crea ningún contrato.
    fila = db.execute(
        text(
            "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY "
            "u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
            "(SELECT GROUP_CONCAT(x.IdContratante) FROM proyectoxcontratante x "
            "WHERE x.IdProyecto = p.IdProyecto), (SELECT COUNT(*) FROM contratosdeproyectos k "
            "WHERE k.IdProyecto = p.IdProyecto) FROM proyectos p "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto = :p"
        ),
        {"p": proyecto},
    ).one()
    assert tuple(fila) == (_PLAN_OFICIAL, "AMBIENTAL", "08,15", str(cliente), 0)

    # El tipo de entregable nuevo, activo en la línea ambiental.
    topografico = f.entregable(db, "AMBIENTAL", "LEVANTAMIENTO_TOPOGRAFICO")
    sql_tipo = "SELECT Nombre, Activo FROM cat_tipo_entregable WHERE IdTipoEntregable = :e"
    assert tuple(db.execute(text(sql_tipo), {"e": topografico}).one()) == (
        "Levantamiento topográfico",
        1,
    )

    def ficha(id_comprobante: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT c.FechaEmision, c.CondicionPago, c.Observacion, c.Total, "
                "(SELECT GROUP_CONCAT(CONCAT(l.Codigo, '/', e.Codigo)) "
                "FROM comprobanteconceptos cc "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ' ', q.FechaVencimiento, ' ', "
                "q.Monto)) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdComprobante = :c"
            ),
            {"c": id_comprobante},
        ).one()
        return tuple(fila)

    emision = date(2026, 1, 15)
    cierre = "AMBIENTAL/PLAN_CIERRE"
    cuota = f"1 2026-01-22 {neto}"
    assert ficha(facturas["anulada"]) == (emision, "CONTADO", None, total, cierre, None)
    assert ficha(facturas["plan"]) == (
        emision,
        "CREDITO",
        "CREDITO A 7 DIAS",
        total,
        cierre,
        cuota,
    )
    assert ficha(facturas["topografia"]) == (emision, "CREDITO", None, total, _TOPOGRAFICO, cuota)
    # La cuota original de la factura queda como en su PDF; la vigente es la de su NC tipo 13.
    assert ficha(facturas["final"]) == (
        emision,
        "CREDITO",
        None,
        total,
        _TOPOGRAFICO,
        "1 2026-01-22 1000.00",
    )
    assert ficha(notas["anulacion"]) == (date(2026, 1, 16), None, None, total, cierre, None)
    assert ficha(notas["ajuste"]) == (
        date(2026, 1, 17),
        None,
        None,
        D("0.00"),
        _TOPOGRAFICO,
        cuota,
    )
    referencias = db.execute(
        text(
            "SELECT IdComprobanteNC, IdComprobanteFactura, MontoAfectado "
            "FROM notacredito_referencia WHERE IdComprobanteNC IN :n ORDER BY IdComprobanteNC"
        ).bindparams(bindparam("n", expanding=True)),
        {"n": list(notas.values())},
    ).tuples()
    assert list(referencias.all()) == [
        (notas["anulacion"], facturas["anulada"], total),
        (notas["ajuste"], facturas["final"], D("0.00")),
    ]

    # Detracciones: la constancia, el cálculo y el depósito no cambian; se completan el
    # depositante, el código y el número de operación. La anulada sigue sin detracción.
    def detraccion(id_factura: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT Estado, NumeroConstancia, MontoDetraccion, FechaDetraccion, "
                "MontoDepositado, DepositadoPor, CodigoBienServicio, Observacion "
                "FROM detracciones WHERE IdComprobante = :c"
            ),
            {"c": id_factura},
        ).one()
        return tuple(fila)

    assert detraccion(facturas["anulada"]) == (
        "NO_APLICA",
        None,
        None,
        None,
        None,
        None,
        None,
        None,
    )
    assert detraccion(facturas["plan"]) == (
        "REGISTRADA",
        "173761462",
        D("142.00"),
        date(2026, 1, 21),
        D("142.00"),
        "CLIENTE",
        "022",
        "Operación 1647255570",
    )
    assert detraccion(facturas["final"])[5:] == ("CLIENTE", "037", "Operación 1825418181")

    # Abonos: la fecha y el número de operación del estado de cuenta, el canal y sin el voucher
    # equivocado; sus montos y aplicaciones no cambian, ni el abono de otro cliente.
    assert _abono_ohla(db, abonos["compartido"]) == (
        2 * neto,
        date(2026, 1, 20),
        1,
        "132634",
        "TRANSFERENCIA",
        None,
    )
    assert _abono_ohla(db, abonos["propio"]) == (
        neto,
        date(2026, 1, 25),
        1,
        "536445",
        "TRANSFERENCIA",
        None,
    )
    assert _abono_ohla(db, ajeno) == ajeno_antes
    aplicaciones = db.execute(
        text(
            "SELECT IdDepositoBancario, IdComprobante, MontoAplicado FROM pagosfactura "
            "WHERE IdDepositoBancario IN :d ORDER BY IdPagoFactura"
        ).bindparams(bindparam("d", expanding=True)),
        {"d": list(abonos.values())},
    ).tuples()
    assert list(aplicaciones.all()) == [
        (abonos["compartido"], facturas["plan"], neto),
        (abonos["compartido"], facturas["topografia"], neto),
        (abonos["propio"], facturas["final"], neto),
    ]
    for nombre, id_factura in facturas.items():
        saldo = saldos.cobranzas(db, ids=[id_factura])[0].saldo
        assert (saldo.saldo, saldo.estado) == (
            saldos_antes[nombre].saldo,
            saldos_antes[nombre].estado,
        )
        if nombre != "anulada":
            assert (saldo.saldo, saldo.estado) == (D("0.00"), "PAGADA")

    bitacora = _bitacora(db, "034")
    compartido = f"deposito {abonos['compartido']} ({rb}, {rc})"
    propio = f"deposito {abonos['propio']} ({rd})"
    cuotas = "FechaVencimiento y Monto"
    assert bitacora == [
        (
            "H-12",
            f"direccion {direccion} (cliente {cliente})",
            "Direccion",
            _DIRECCION_ANTERIOR,
            _DIRECCION_PDF,
        ),
        ("H-13", f"proyecto {proyecto}", "Nombre", "PLAN DE CIERRE VIEJO", _PLAN_OFICIAL),
        ("H-13", f"proyecto {proyecto}", "CodigoUbigeo", None, "08"),
        ("H-13", f"proyecto {proyecto}", "CodigoUbigeo", None, "15"),
        ("CATALOGO", _TOPOGRAFICO, "Nombre", None, "Levantamiento topográfico"),
        ("CATALOGO", f"{rc} #1", "IdTipoEntregable", "PAC/PROPUESTA_TECNICA", _TOPOGRAFICO),
        ("CATALOGO", f"{rd} #1", "IdTipoEntregable", cierre, _TOPOGRAFICO),
        ("CATALOGO", f"{rn13} #1", "IdTipoEntregable", cierre, _TOPOGRAFICO),
        ("H-30", rn1, "FechaEmision", "2026-01-15", "2026-01-16"),
        ("H-18", ra, "CondicionPago", None, "CONTADO"),
        ("H-18", rb, "CondicionPago", None, "CREDITO"),
        ("H-18", rc, "CondicionPago", None, "CREDITO"),
        ("H-18", rd, "CondicionPago", None, "CREDITO"),
        ("H-18", f"{rb} cuota 1", cuotas, None, f"2026-01-22 {neto}"),
        ("H-18", f"{rc} cuota 1", cuotas, None, f"2026-01-22 {neto}"),
        ("H-18", f"{rd} cuota 1", cuotas, None, "2026-01-22 1000.00"),
        ("H-18", f"{rn13} cuota 1", cuotas, None, f"2026-01-22 {neto}"),
        ("H-31", rb, "Observacion", None, "CREDITO A 7 DIAS"),
        ("H-21", rb, "DepositadoPor", None, "CLIENTE"),
        ("H-21", rc, "DepositadoPor", None, "CLIENTE"),
        ("H-21", rd, "DepositadoPor", None, "CLIENTE"),
        ("H-21", rb, "CodigoBienServicio", None, "022"),
        ("H-21", rc, "CodigoBienServicio", None, "022"),
        ("H-21", rd, "CodigoBienServicio", None, "037"),
        ("H-21", rb, "Observacion", None, "Operación 1647255570"),
        ("H-21", rc, "Observacion", None, "Operación 1647255570"),
        ("H-21", rd, "Observacion", None, "Operación 1825418181"),
        ("H-34", compartido, "FechaAbono", "2026-02-06", "2026-01-20"),
        ("H-09", compartido, "NumeroOperacion", None, "132634"),
        ("H-09", propio, "NumeroOperacion", None, "536445"),
        ("H-09", compartido, "Canal", None, "TRANSFERENCIA"),
        ("H-09", propio, "Canal", None, "TRANSFERENCIA"),
        ("H-09", compartido, "HipervinculoVoucher", _VOUCHER_EQUIVOCADO, None),
    ]
    eventos = _eventos_034(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "direccion"), ("ACTUALIZAR", "proyecto"), ("CREAR", "tipo_entregable")]
        # 3 entregables, 1 fecha, 4 condiciones, 4 cronogramas y 1 observación
        + [("ACTUALIZAR", "comprobante")] * 13
        + [("ACTUALIZAR", "detraccion")] * 3
        + [("ACTUALIZAR", "deposito")] * 2
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_034' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [((json.loads(a) if a else None), json.loads(d)) for a, d in filas.all()]

    assert auditorias("direccion", direccion) == [
        ({"direccion": _DIRECCION_ANTERIOR}, {"direccion": _DIRECCION_PDF})
    ]
    assert auditorias("proyecto", proyecto) == [
        (
            {"nombre": "PLAN DE CIERRE VIEJO", "ubicaciones": []},
            {"nombre": _PLAN_OFICIAL, "ubicaciones": ["08", "15"]},
        )
    ]
    assert auditorias("tipo_entregable", topografico) == [
        (
            None,
            {
                "id_linea_servicio": _id_linea(db, "AMBIENTAL"),
                "codigo": "LEVANTAMIENTO_TOPOGRAFICO",
                "nombre": "Levantamiento topográfico",
            },
        )
    ]
    assert auditorias("comprobante", facturas["final"]) == [
        (
            {"linea": 1, "id_tipo_entregable": lote["entregables"]["cierre"]},
            {"linea": 1, "id_tipo_entregable": topografico},
        ),
        ({"condicion_pago": None}, {"condicion_pago": "CREDITO"}),
        (
            {"cuotas": []},
            {"cuotas": [{"numero": 1, "vencimiento": "2026-01-22", "monto": "1000.00"}]},
        ),
    ]
    assert auditorias("comprobante", notas["anulacion"]) == [
        ({"fecha_emision": "2026-01-15"}, {"fecha_emision": "2026-01-16"})
    ]
    assert auditorias("comprobante", facturas["plan"])[-1] == (
        {"observacion": None},
        {"observacion": "CREDITO A 7 DIAS"},
    )
    assert auditorias("detraccion", lote["detracciones"]["final"]) == [
        (
            {"depositado_por": None, "codigo_bien_servicio": None, "observacion": None},
            {
                "depositado_por": "CLIENTE",
                "codigo_bien_servicio": "037",
                "observacion": "Operación 1825418181",
            },
        )
    ]
    assert auditorias("deposito", abonos["compartido"]) == [
        (
            {
                "fecha_abono": "2026-02-06",
                "numero_operacion": None,
                "canal": None,
                "hipervinculo_voucher": _VOUCHER_EQUIVOCADO,
            },
            {
                "fecha_abono": "2026-01-20",
                "numero_operacion": "132634",
                "canal": "TRANSFERENCIA",
                "hipervinculo_voucher": None,
            },
        )
    ]
    assert auditorias("deposito", abonos["propio"]) == [
        (
            {"numero_operacion": None, "canal": None},
            {"numero_operacion": "536445", "canal": "TRANSFERENCIA"},
        )
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "034", valores=lote["valores"])

    assert _bitacora(db, "034") == bitacora
    assert _eventos_034(db) == eventos
    assert _tipos_topograficos(db) == 1
    sql_cuotas = "SELECT COUNT(*) FROM comprobante_cuota WHERE IdComprobante IN :c"
    ids = [*facturas.values(), *notas.values()]
    consulta = text(sql_cuotas).bindparams(bindparam("c", expanding=True))
    assert db.execute(consulta, {"c": ids}).scalar_one() == 4


def test_lote9_sin_su_cliente_no_hace_nada(db: Session) -> None:
    # Una factura de otro cliente con el número de una del lote: sin el cliente no se toca.
    cliente = f.crear_cliente(db)
    nombre = "PLAN DE CIERRE INSTACIONES AUXILIARES RV4"
    proyecto = f.crear_proyecto(db, cliente, nombre=nombre)
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    f.agregar_concepto(db, factura, orden=1, entregable=propuesta)
    n = _numero(db, factura)
    valores = {  # el RUC del lote es el real: no existe en la base de pruebas
        "tmp_oh_comprobante": f"  ('01', 'E001', {n}, 'PAC', 'PROPUESTA_TECNICA', 'AMBIENTAL', "
        "'LEVANTAMIENTO_TOPOGRAFICO')",
        "tmp_oh_condicion": f"  ('E001', {n}, 'CREDITO')",
        "tmp_oh_observacion": f"  ('01', 'E001', {n}, 'CREDITO A 7 DIAS')",
    }

    _reaplicar(db, "034", valores=valores)

    assert _bitacora(db, "034") == []
    assert _eventos_034(db) == []
    assert _tipos_topograficos(db) == 0
    assert _valor(db, "SELECT Nombre FROM proyectos WHERE IdProyecto = :p", p=proyecto) == nombre
    fila = db.execute(
        text(
            "SELECT c.CondicionPago, c.Observacion, cc.IdTipoEntregable FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (None, None, propuesta)


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("direccion_desconocida", "la dirección del cliente no se encontró"),
        ("direccion_no_principal", "no es la principal activa del cliente"),
        ("proyecto_desconocido", "el proyecto no se encontró"),
        ("linea_distinta", "el proyecto no tiene la línea de servicio indicada"),
        ("proyecto_con_otro_cliente", "el proyecto está vinculado a otros clientes"),
        ("otra_ubicacion", "el proyecto ya tiene otra ubicación"),
        ("proyecto_con_contrato", "el proyecto tiene contratos"),
        ("linea_del_tipo_nuevo_desconocida", "la línea del tipo de entregable nuevo no existe"),
        ("tipo_nuevo_con_otro_nombre", "ya existe con otro nombre o inactivo"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto del lote"),
        ("cliente_con_otro_comprobante", "tienen comprobantes que no figuran en el lote"),
        ("comprobante_con_otra_direccion", "no tiene la dirección del lote"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable anterior ni el nuevo"),
        ("nota_de_otro_tipo", "no modifica su factura con el tipo y el importe esperados"),
        ("factura_con_otra_nota", "hay notas de crédito sobre las facturas del lote"),
        ("fecha_distinta", "no tiene la fecha de emisión anterior ni la nueva"),
        ("nota_antes_de_su_factura", "es anterior a la de su factura"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("cuotas_que_no_suman", "no suma el total menos la detracción"),
        ("cronograma_de_la_nota_que_no_suma", "no suma el total menos la detracción"),
        ("cuotas_en_una_nota_que_no_es_13", "solo una nota de crédito tipo 13 del lote"),
        ("cuotas_al_contado", "una factura con cuotas no queda al crédito"),
        ("observacion_distinta", "ya tiene otra observación"),
        ("constancia_distinta", "no tiene la constancia, el cálculo, el depósito"),
        ("depositante_distinto", "no tiene la constancia, el cálculo, el depósito"),
        ("anulada_sin_no_aplica", "sin constancia no tiene la detracción como no aplica"),
        ("abono_de_otra_fecha", "algún depósito del lote no se encontró"),
        ("abono_con_aplicaciones_fuera_del_lote", "tiene aplicaciones fuera del lote"),
        ("abono_con_datos_distintos", "datos distintos en sus facturas"),
        ("abono_con_otro_monto", "no tiene el monto o la aplicación esperados"),
        ("abono_con_otra_operacion", "ya tiene otra operación u otro canal"),
        ("voucher_distinto", "el voucher por quitar de un depósito no es el esperado"),
        ("operacion_ocupada", "el número de operación ya lo usa otro depósito vigente"),
        ("abono_conciliado_con_otro", "está conciliado con otro abono del estado de cuenta"),
        ("abono_antes_de_la_factura", "es anterior a la emisión de una de sus facturas"),
    ],
)
def test_lote9_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _ohla_de_prueba(db)
    valores = dict(lote["valores"])
    cliente, otro, proyecto = lote["cliente"], lote["otro"], lote["proyecto"]
    facturas, notas, abonos = lote["facturas"], lote["notas"], lote["abonos"]
    n, neto = lote["numeros"], lote["neto"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    if alterar == "neto_del_cliente_distinto":
        ruc = _ruc(db, cliente)
        reemplazar("tmp_oh_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "direccion_desconocida":
        reemplazar("tmp_oh_direccion", "URB.MIRAFLORES", "URB.SAN ISIDRO")
    elif alterar == "direccion_no_principal":
        ejecutar(
            "UPDATE contratantedirecciones SET EsPrincipal = 0 WHERE IdDireccion = :d",
            d=lote["direccion"],
        )
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_oh_proyecto", "PLAN DE CIERRE VIEJO", "OTRO")
    elif alterar == "linea_distinta":
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, "PAC"),
            p=proyecto,
        )
    elif alterar == "proyecto_con_otro_cliente":
        _vincular(db, proyecto, otro)
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')",
            p=proyecto,
        )
    elif alterar == "proyecto_con_contrato":
        _contrato_principal(db, proyecto, cliente, "CT-004")
    elif alterar == "linea_del_tipo_nuevo_desconocida":
        reemplazar("tmp_oh_entregable", "('AMBIENTAL'", "('NO_EXISTE'")
    elif alterar == "tipo_nuevo_con_otro_nombre":
        ejecutar(
            "INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo) "
            "VALUES (:l, 'LEVANTAMIENTO_TOPOGRAFICO', 'Topografía', 1)",
            l=_id_linea(db, "AMBIENTAL"),
        )
    elif alterar == "comprobante_inexistente":
        reemplazar("tmp_oh_comprobante", f"('01', 'E001', {n['b']},", "('01', 'E001', 999999,")
    elif alterar == "comprobante_de_otro_cliente":
        reemplazar(
            "tmp_oh_comprobante",
            f"('01', 'E001', {n['b']},",
            f"('01', 'E001', {_numero(db, lote['ajena'])},",
        )
    elif alterar == "comprobante_en_otro_proyecto":
        ejecutar(
            "UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c",
            p=f.crear_proyecto(db, cliente),
            c=facturas["plan"],
        )
    elif alterar == "cliente_con_otro_comprobante":
        # Una NC sin facturas, en otro proyecto: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=cliente, id_proyecto=f.crear_proyecto(db, cliente), codigo_sunat="07"
        )
    elif alterar == "comprobante_con_otra_direccion":
        ejecutar(
            "UPDATE comprobantespago SET IdDireccion = :d WHERE IdComprobante = :c",
            d=f.crear_direccion(db, cliente),
            c=facturas["plan"],
        )
    elif alterar == "entregable_desconocido":
        reemplazar("tmp_oh_comprobante", "'PROPUESTA_TECNICA'", "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "SST", "GENERAL"),
            c=facturas["plan"],
        )
    elif alterar == "nota_de_otro_tipo":
        _tipo_de_nota(db, notas["anulacion"], "02")
    elif alterar == "factura_con_otra_nota":
        # Por S/ 0.00 (no cambia el neto) y registrada luego en otro cliente (hallazgo H-04).
        nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=D("0"))
        f.crear_nota_credito(db, id_nc=nota, id_factura=facturas["plan"], montos=[D("0")])
        ejecutar(
            "UPDATE comprobantespago SET IdContratante = :o WHERE IdComprobante = :c",
            o=otro,
            c=nota,
        )
    elif alterar == "fecha_distinta":
        reemplazar("tmp_oh_fecha", "'2026-01-15', ", "'2026-01-14', ")
    elif alterar == "nota_antes_de_su_factura":
        reemplazar("tmp_oh_fecha", "'2026-01-16')", "'2026-01-14')")
    elif alterar == "condicion_distinta":
        ejecutar(
            "UPDATE comprobantespago SET CondicionPago = 'CONTADO' WHERE IdComprobante = :c",
            c=facturas["plan"],
        )
    elif alterar == "cuota_distinta":
        ejecutar(
            "UPDATE comprobantespago SET CondicionPago = 'CREDITO' WHERE IdComprobante = :c",
            c=facturas["topografia"],
        )
        ejecutar(
            "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
            "VALUES (:c, 1, '2026-01-25', :m)",
            c=facturas["topografia"],
            m=neto,
        )
    elif alterar == "cuotas_que_no_suman":
        fila = f"('01', 'E001', {n['b']}, 1, '2026-01-22', "
        reemplazar("tmp_oh_cuota", fila, fila + "1 + ")
    elif alterar == "cronograma_de_la_nota_que_no_suma":
        fila = f"('07', 'E001', {n['nc13']}, 1, '2026-01-22', "
        reemplazar("tmp_oh_cuota", fila, fila + "1 + ")
    elif alterar == "cuotas_en_una_nota_que_no_es_13":
        valores["tmp_oh_cuota"] += f",\n  ('07', 'E001', {n['nc1']}, 1, '2026-01-22', 0.00)"
    elif alterar == "cuotas_al_contado":
        reemplazar(
            "tmp_oh_condicion", f"('E001', {n['b']}, 'CREDITO')", f"('E001', {n['b']}, 'CONTADO')"
        )
    elif alterar == "observacion_distinta":
        ejecutar(
            "UPDATE comprobantespago SET Observacion = 'OTRA' WHERE IdComprobante = :c",
            c=facturas["plan"],
        )
    elif alterar == "constancia_distinta":
        ejecutar(
            "UPDATE detracciones SET NumeroConstancia = '999999999' WHERE IdComprobante = :c",
            c=facturas["plan"],
        )
    elif alterar == "depositante_distinto":
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'PROVEEDOR' WHERE IdComprobante = :c",
            c=facturas["plan"],
        )
    elif alterar == "anulada_sin_no_aplica":
        ejecutar("DELETE FROM detracciones WHERE IdComprobante = :c", c=facturas["anulada"])
    elif alterar == "abono_de_otra_fecha":
        reemplazar("tmp_oh_deposito", "'2026-01-25', '2026-01-25'", "'2026-01-24', '2026-01-24'")
    elif alterar == "abono_con_aplicaciones_fuera_del_lote":
        filas = valores["tmp_oh_deposito"].split(",\n")
        valores["tmp_oh_deposito"] = ",\n".join(
            fila for fila in filas if not fila.startswith(f"  ('E001', {n['c']}, ")
        )
    elif alterar == "abono_con_datos_distintos":
        # La misma operación debe figurar en las dos facturas que paga el abono.
        fila = f"('E001', {n['c']}, 'BCP', '2026-02-06', '2026-01-20', {2 * neto}, {neto}, "
        reemplazar("tmp_oh_deposito", fila + "'132634'", fila + "'132635'")
    elif alterar == "abono_con_otro_monto":
        fila = "'2026-01-25', '2026-01-25', "
        reemplazar("tmp_oh_deposito", fila, fila + "1 + ")
    elif alterar == "abono_con_otra_operacion":
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = '999999' WHERE IdDepositoBancario = :d",
            d=abonos["propio"],
        )
    elif alterar == "voucher_distinto":
        ejecutar(
            "UPDATE depositosbanco SET HipervinculoVoucher = 'https://ejemplo.invalid/otro.pdf' "
            "WHERE IdDepositoBancario = :d",
            d=abonos["compartido"],
        )
    elif alterar == "operacion_ocupada":
        otro_abono = f.crear_deposito_historico(db, monto=D("10.00"), fecha=date(2026, 1, 20))
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = '132634' WHERE IdDepositoBancario = :d",
            d=otro_abono,
        )
    elif alterar == "abono_conciliado_con_otro":
        ejecutar(
            "INSERT INTO tes_movimiento_bancario (IdCuentaEmpresa, FechaOperacion, "
            "NumeroOperacion, Descripcion, Monto, IdDepositoBancario, Estado, ImportadoPor) "
            "VALUES (:c, '2026-01-20', '132634', 'ABONO', :m, :d, 'CONCILIADO', :u)",
            c=f.crear_cuenta_empresa(db),
            m=neto,
            d=abonos["compartido"],
            u=f.crear_usuario(db)[0],
        )
    else:
        antes = "'2026-02-06', '2026-01-20'"
        assert valores["tmp_oh_deposito"].count(antes) == 2
        valores["tmp_oh_deposito"] = valores["tmp_oh_deposito"].replace(
            antes, "'2026-02-06', '2026-01-10'"
        )

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "034", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "034") == []
    assert _eventos_034(db) == []
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyecto) == "PLAN DE CIERRE VIEJO"
    assert _abono_ohla(db, abonos["propio"])[3] in (None, "999999")


# ----------------------------------------------------------------------------- 035

_CORREDOR_OFICIAL = "Estudios del Corredor Vial (prueba)"
_GENERICA = "PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO (EXCEL)"
_LITERAL_ANULADA = "PAGO DEL 10% POR ADELANTO DEL CORREDOR APUR?MAC- CUSCO ? MONITOREO"
_LITERAL_ADELANTO = "PAGO DEL 10% POR ADELANTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO"
_LITERAL_FINAL = "SERVICIO DE ESTUDIOS EN EL CORREDOR APURIMAC-CUSCO,MONITOREO"
_OBJETO_SIGT = "Estudios del componente ''socio ambiental'' (prueba)"
_OBSERVACION_SIGT = "Contrato sin número; Liquidación N° 001 (redondeo de IGV)."
_CENTIMOS = "Constancia SPOT por S/ 141.78; pendiente de ajustar con el lote de pagos"


def _sigt_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de SIGT: un solo servicio PAC sin contrato ni ámbito; una
    factura anulada por su NC tipo 01; dos vigentes con la descripción genérica del Excel y su
    detracción registrada sin depositante ni código. El adelanto se pagó completo y algo más
    (la API toma su detracción como del proveedor, por cercanía); el final, por el neto menos
    unos céntimos y con un ajuste de redondeo."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    direccion = f.crear_direccion(db, cliente, principal=True)
    proyecto = f.crear_proyecto(db, cliente, nombre="CORREDOR VIEJO")
    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p"),
        {"l": _id_linea(db, "PAC"), "p": proyecto},
    )

    def comprobante(codigo_sunat: str = "01") -> int:
        return f.crear_comprobante(
            db,
            id_cliente=cliente,
            id_proyecto=proyecto,
            id_direccion=direccion,
            codigo_sunat=codigo_sunat,
        )

    anulada, adelanto, final = comprobante(), comprobante(), comprobante()
    anulacion = comprobante("07")
    f.crear_nota_credito(db, id_nc=anulacion, id_factura=anulada)
    _tipo_de_nota(db, anulacion, "01")
    ajena = f.crear_comprobante(db, id_cliente=otro, id_proyecto=f.crear_proyecto(db, otro))

    general = f.entregable(db, "PAC", "GENERAL")
    for documento in (anulada, adelanto, final):
        f.agregar_concepto(db, documento, orden=1, descripcion=_GENERICA, entregable=general)
    f.agregar_concepto(db, anulacion, orden=1, entregable=general)

    f.crear_detraccion(db, anulada, estado="NO_APLICA")
    detracciones = {
        "adelanto": f.crear_detraccion(db, adelanto, constancia="181871901937700"),
        "final": f.crear_detraccion(
            db, final, constancia="132663774", fecha_deposito=date(2026, 1, 20)
        ),
    }
    for factura in (adelanto, final):
        _sin_depositante_ni_codigo(db, factura)

    total = _total(db, adelanto)  # igual en las tres facturas
    neto = total - D("142.00")
    abonos = {
        "adelanto": f.registrar_pago(db, adelanto, monto=total + 100, fecha=date(2026, 1, 15)),
        "final": f.registrar_pago(db, final, monto=neto - D("0.18"), fecha=date(2026, 1, 21)),
    }
    ajuste = f.crear_ajuste(db, final, monto=D("0.10"))

    a, b, c, nc = (_numero(db, x) for x in (anulada, adelanto, final, anulacion))
    neto_cliente = 2 * total  # tres facturas menos la anulada
    valores = {
        "tmp_sg_cliente": f"  ('{_ruc(db, cliente)}', {neto_cliente})",
        "tmp_sg_proyecto": f"  ('CORREDOR VIEJO', '{_CORREDOR_OFICIAL}', 'PAC', {neto_cliente})",
        "tmp_sg_ubicacion": "  ('15')",
        "tmp_sg_contrato": (
            f"  (NULL, '{_OBJETO_SIGT}', '2026-01-10', NULL, NULL, {neto_cliente + D('1.50')}, "
            f"1.50, '{_OBSERVACION_SIGT}')"
        ),
        "tmp_sg_comprobante": ",\n".join(
            [
                f"  ('01', 'E001', {a}, 'PAC', 'GENERAL', 1)",
                f"  ('01', 'E001', {b}, 'PAC', 'GENERAL', 1)",
                f"  ('01', 'E001', {c}, 'PAC', 'GENERAL', 1)",
                f"  ('07', 'E001', {nc}, 'PAC', 'GENERAL', 0)",
            ]
        ),
        "tmp_sg_nota": f"  ('E001', {nc}, 'E001', {a}, '01', {total})",
        "tmp_sg_descripcion": ",\n".join(
            [
                f"  ('01', 'E001', {a}, 1, '{_GENERICA}', '{_LITERAL_ANULADA}')",
                f"  ('01', 'E001', {b}, 1, '{_GENERICA}', '{_LITERAL_ADELANTO}')",
                f"  ('01', 'E001', {c}, 1, '{_GENERICA}', '{_LITERAL_FINAL}')",
            ]
        ),
        "tmp_sg_detraccion": (
            f"  ('E001', {b}, '181871901937700', 12.00, 142.00, '2026-01-16', 142.00, '022', "
            f"'{_CENTIMOS}'),\n"
            f"  ('E001', {c}, '132663774', 12.00, 142.00, '2026-01-20', 142.00, '022', "
            "'Operación 1473293132')"
        ),
    }
    return {
        "valores": valores,
        "cliente": cliente,
        "otro": otro,
        "proyecto": proyecto,
        "facturas": {"anulada": anulada, "adelanto": adelanto, "final": final},
        "anulacion": anulacion,
        "ajena": ajena,
        "numeros": {"a": a, "b": b, "c": c, "nc": nc},
        "detracciones": detracciones,
        "abonos": abonos,
        "ajuste": ajuste,
        "total": total,
        "neto": neto,
        "neto_cliente": neto_cliente,
    }


def _eventos_035(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_035' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _contratos_del_proyecto(db: Session, id_proyecto: int) -> int:
    sql = "SELECT COUNT(*) FROM contratosdeproyectos WHERE IdProyecto = :p"
    return int(_valor(db, sql, p=id_proyecto))


def _cobranza(db: Session, id_factura: int) -> tuple[Any, ...]:
    saldo = saldos.cobranzas(db, ids=[id_factura])[0].saldo
    return (saldo.saldo, saldo.estado, saldo.detraccion_a_cargo, saldo.detraccion_descontada)


def test_lote10_crea_el_contrato_y_completa_textos_sin_mover_ningun_saldo(db: Session) -> None:
    lote = _sigt_de_prueba(db)
    cliente, proyecto, facturas = lote["cliente"], lote["proyecto"], lote["facturas"]
    numeros, total, neto, neto_cliente = (
        lote["numeros"],
        lote["total"],
        lote["neto"],
        lote["neto_cliente"],
    )
    ra, rb, rc = (f"01-E001-{numeros[k]}" for k in "abc")
    cobranza_antes = {k: _cobranza(db, v) for k, v in facturas.items()}
    # Los saldos de partida: el adelanto, sobrepagado con la detracción a cargo del proveedor
    # (por cercanía); el final, con unos céntimos pendientes.
    assert cobranza_antes["adelanto"] == (D("-100.00"), "SOBREPAGADA", "PROVEEDOR", D("0.00"))
    assert cobranza_antes["final"] == (D("0.08"), "PARCIAL", "CLIENTE", D("142.00"))

    _reaplicar(db, "035", valores=lote["valores"])

    # El proyecto conserva su ID, su línea y su cliente, con su nombre oficial y su ámbito.
    fila = db.execute(
        text(
            "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY "
            "u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
            "(SELECT GROUP_CONCAT(x.IdContratante) FROM proyectoxcontratante x "
            "WHERE x.IdProyecto = p.IdProyecto) FROM proyectos p "
            "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
            "WHERE p.IdProyecto = :p"
        ),
        {"p": proyecto},
    ).one()
    assert tuple(fila) == (_CORREDOR_OFICIAL, "PAC", "15", str(cliente))

    # El contrato principal sin número, con las 3 facturas (también la anulada): la API lo
    # muestra con lo facturado neto y lo que queda por facturar.
    (nodo,) = proyectos_service.contratos(db, proyecto)
    contrato = nodo.contrato
    assert (
        contrato.tipo_contrato,
        contrato.numero_documento,
        contrato.objeto,
        contrato.fecha_suscripcion,
        contrato.fecha_inicio,
        contrato.fecha_fin,
        contrato.importe_total,
        contrato.moneda,
        contrato.observacion,
        contrato.estado,
        contrato.id_contratante,
    ) == (
        "PRINCIPAL",
        None,
        "Estudios del componente 'socio ambiental' (prueba)",
        date(2026, 1, 10),
        None,
        None,
        neto_cliente + D("1.50"),
        "PEN",
        _OBSERVACION_SIGT,
        "A",
        cliente,
    )
    assert (nodo.facturas, nodo.facturado_neto, nodo.saldo_por_facturar) == (
        3,
        neto_cliente,
        D("1.50"),
    )
    id_contrato = contrato.id_contrato

    def ficha(id_comprobante: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT c.IdContratoProyecto, c.CondicionPago, c.Observacion, c.Total, "
                "(SELECT GROUP_CONCAT(CONCAT(l.Codigo, '/', e.Codigo)) "
                "FROM comprobanteconceptos cc "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(cc.Descripcion) FROM comprobanteconceptos cc "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT COUNT(*) FROM comprobante_cuota q "
                "WHERE q.IdComprobante = c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdComprobante = :c"
            ),
            {"c": id_comprobante},
        ).one()
        return tuple(fila)

    # Las facturas, con el contrato y el literal de su PDF; sin condición de pago, observación
    # ni cuotas (ningún PDF las consigna). La NC sigue sin contrato y con su texto.
    pac = "PAC/GENERAL"
    assert ficha(facturas["anulada"]) == (id_contrato, None, None, total, pac, _LITERAL_ANULADA, 0)
    assert ficha(facturas["adelanto"]) == (
        id_contrato,
        None,
        None,
        total,
        pac,
        _LITERAL_ADELANTO,
        0,
    )
    assert ficha(facturas["final"]) == (id_contrato, None, None, total, pac, _LITERAL_FINAL, 0)
    assert ficha(lote["anulacion"]) == (None, None, None, total, pac, "SERVICIO DE PRUEBA", 0)

    # Detracciones: la constancia, el cálculo, el depósito y el depositante (vacío) no cambian;
    # se completan el código y la observación. La anulada sigue sin detracción.
    def detraccion(id_factura: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT Estado, NumeroConstancia, MontoDetraccion, FechaDetraccion, "
                "MontoDepositado, DepositadoPor, CodigoBienServicio, Observacion "
                "FROM detracciones WHERE IdComprobante = :c"
            ),
            {"c": id_factura},
        ).one()
        return tuple(fila)

    assert detraccion(facturas["anulada"])[:2] == ("NO_APLICA", None)
    assert detraccion(facturas["adelanto"]) == (
        "REGISTRADA",
        "181871901937700",
        D("142.00"),
        date(2026, 1, 16),
        D("142.00"),
        None,
        "022",
        _CENTIMOS,
    )
    assert detraccion(facturas["final"])[5:] == (None, "022", "Operación 1473293132")

    # Ningún saldo se mueve: ni pagos, ni ajustes, ni quién cargó con la detracción.
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]
    aplicaciones = db.execute(
        text(
            "SELECT IdDepositoBancario, IdComprobante, MontoAplicado FROM pagosfactura "
            "WHERE IdDepositoBancario IN :d ORDER BY IdPagoFactura"
        ).bindparams(bindparam("d", expanding=True)),
        {"d": list(lote["abonos"].values())},
    ).tuples()
    assert list(aplicaciones.all()) == [
        (lote["abonos"]["adelanto"], facturas["adelanto"], total + 100),
        (lote["abonos"]["final"], facturas["final"], neto - D("0.18")),
    ]
    sql_ajuste = (
        "SELECT IdComprobante, MontoRegularizado, Estado FROM regularizacionesfactura "
        "WHERE IdRegularizacion = :a"
    )
    assert tuple(db.execute(text(sql_ajuste), {"a": lote["ajuste"]}).one()) == (
        facturas["final"],
        D("0.10"),
        "APROBADA",
    )

    bitacora = _bitacora(db, "035")
    assert bitacora == [
        ("H-13", f"proyecto {proyecto}", "Nombre", "CORREDOR VIEJO", _CORREDOR_OFICIAL),
        ("H-13", f"proyecto {proyecto}", "CodigoUbigeo", None, "15"),
        (
            "H-14",
            f"proyecto {proyecto} PRINCIPAL {id_contrato}",
            "ImporteTotal",
            None,
            str(neto_cliente + D("1.50")),
        ),
        ("H-14", ra, "IdContratoProyecto", None, str(id_contrato)),
        ("H-14", rb, "IdContratoProyecto", None, str(id_contrato)),
        ("H-14", rc, "IdContratoProyecto", None, str(id_contrato)),
        ("H-29", f"{ra} #1", "Descripcion", _GENERICA, _LITERAL_ANULADA),
        ("H-29", f"{rb} #1", "Descripcion", _GENERICA, _LITERAL_ADELANTO),
        ("H-29", f"{rc} #1", "Descripcion", _GENERICA, _LITERAL_FINAL),
        ("H-21", rb, "CodigoBienServicio", None, "022"),
        ("H-21", rc, "CodigoBienServicio", None, "022"),
        ("H-21", rb, "Observacion", None, _CENTIMOS),
        ("H-21", rc, "Observacion", None, "Operación 1473293132"),
    ]
    eventos = _eventos_035(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "proyecto"), ("CREAR", "contrato")]
        + [("ACTUALIZAR", "comprobante")] * 6  # 3 contratos y 3 descripciones
        + [("ACTUALIZAR", "detraccion")] * 2
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_035' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [((json.loads(a) if a else None), json.loads(d)) for a, d in filas.all()]

    assert auditorias("proyecto", proyecto) == [
        (
            {"nombre": "CORREDOR VIEJO", "ubicaciones": []},
            {"nombre": _CORREDOR_OFICIAL, "ubicaciones": ["15"]},
        )
    ]
    ((antes, creado),) = auditorias("contrato", id_contrato)
    assert antes is None
    assert creado == {
        "id_proyecto": proyecto,
        "id_cliente": cliente,
        "tipo_contrato": "PRINCIPAL",
        "id_contrato_padre": None,
        "numero_documento": None,
        "objeto": "Estudios del componente 'socio ambiental' (prueba)",
        "fecha_suscripcion": "2026-01-10",
        "fecha_inicio": None,
        "fecha_fin": None,
        "importe_total": str(neto_cliente + D("1.50")),
        "variacion_importe": None,
        "moneda": "PEN",
        "nombre_consorcio": None,
        "porcentaje_participacion": None,
        "observacion": _OBSERVACION_SIGT,
        "estado": "A",
    }
    assert auditorias("comprobante", facturas["adelanto"]) == [
        ({"id_contrato": None}, {"id_contrato": id_contrato}),
        (
            {"linea": 1, "descripcion": _GENERICA},
            {"linea": 1, "descripcion": _LITERAL_ADELANTO},
        ),
    ]
    assert auditorias("detraccion", lote["detracciones"]["adelanto"]) == [
        (
            {"codigo_bien_servicio": None, "observacion": None},
            {"codigo_bien_servicio": "022", "observacion": _CENTIMOS},
        )
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "035", valores=lote["valores"])

    assert _bitacora(db, "035") == bitacora
    assert _eventos_035(db) == eventos
    assert _contratos_del_proyecto(db, proyecto) == 1
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]


def test_lote10_sin_su_cliente_no_hace_nada(db: Session) -> None:
    # Una factura de otro cliente con el número y el texto de una del lote: sin el cliente no
    # se toca.
    cliente = f.crear_cliente(db)
    nombre = "CORREDOR VIAL APURIMAC CUSCO T 1-2"
    proyecto = f.crear_proyecto(db, cliente, nombre=nombre)
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    general = f.entregable(db, "PAC", "GENERAL")
    f.agregar_concepto(db, factura, orden=1, descripcion=_GENERICA, entregable=general)
    n = _numero(db, factura)
    valores = {  # el RUC del lote es el real: no existe en la base de pruebas
        "tmp_sg_comprobante": f"  ('01', 'E001', {n}, 'PAC', 'GENERAL', 1)",
        "tmp_sg_descripcion": f"  ('01', 'E001', {n}, 1, '{_GENERICA}', '{_LITERAL_FINAL}')",
    }

    _reaplicar(db, "035", valores=valores)

    assert _bitacora(db, "035") == []
    assert _eventos_035(db) == []
    assert _contratos_del_proyecto(db, proyecto) == 0
    assert _valor(db, "SELECT Nombre FROM proyectos WHERE IdProyecto = :p", p=proyecto) == nombre
    fila = db.execute(
        text(
            "SELECT c.IdContratoProyecto, cc.Descripcion FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (None, _GENERICA)


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("proyecto_desconocido", "el proyecto no se encontró"),
        ("linea_distinta", "el proyecto no tiene la línea de servicio indicada"),
        ("proyecto_con_otro_cliente", "el proyecto está vinculado a otros clientes"),
        ("otra_ubicacion", "el proyecto ya tiene otra ubicación"),
        ("proyecto_con_otro_contrato", "ya tiene contratos o adendas distintos al del lote"),
        ("contrato_con_otros_datos", "ya existe con otros datos, otra moneda o inactivo"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto del lote"),
        ("cliente_con_otro_comprobante", "tienen comprobantes que no figuran en el lote"),
        ("nota_por_vincular", "solo las facturas se vinculan al contrato"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable indicado"),
        ("nota_de_otro_tipo", "no modifica su factura con el tipo y el importe esperados"),
        ("factura_con_otra_nota", "hay notas de crédito sobre las facturas del lote"),
        ("por_facturar_distinto", "no dejan por facturar lo esperado"),
        ("neto_del_servicio_distinto", "el facturado neto del servicio no coincide"),
        ("descripcion_inexistente", "alguna línea con descripción no existe"),
        ("descripcion_distinta", "no tiene la descripción anterior ni la nueva"),
        ("detraccion_inexistente", "alguna detracción del lote no existe"),
        ("constancia_distinta", "no tiene la constancia, el cálculo o el depósito esperados"),
        ("deposito_con_centimos", "no tiene la constancia, el cálculo o el depósito esperados"),
        ("con_depositante", "ya tiene depositante"),
        ("codigo_distinto", "ya tiene otro código"),
        ("observacion_distinta", "la observación esperada no coincide"),
        ("anulada_sin_no_aplica", "sin constancia no tiene la detracción como no aplica"),
    ],
)
def test_lote10_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _sigt_de_prueba(db)
    valores = dict(lote["valores"])
    cliente, otro, proyecto = lote["cliente"], lote["otro"], lote["proyecto"]
    facturas, n = lote["facturas"], lote["numeros"]
    contratos_antes = _contratos_del_proyecto(db, proyecto)

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def detraccion_del_adelanto(asignacion: str) -> None:
        sql = "UPDATE detracciones SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=facturas["adelanto"])

    if alterar == "neto_del_cliente_distinto":
        ruc = _ruc(db, cliente)
        reemplazar("tmp_sg_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_sg_proyecto", "'CORREDOR VIEJO'", "'OTRO'")
    elif alterar == "linea_distinta":
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, "AMBIENTAL"),
            p=proyecto,
        )
    elif alterar == "proyecto_con_otro_cliente":
        _vincular(db, proyecto, otro)
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')",
            p=proyecto,
        )
    elif alterar == "proyecto_con_otro_contrato":
        _contrato_principal(db, proyecto, cliente, "CT-1")
        contratos_antes += 1
    elif alterar == "contrato_con_otros_datos":
        ejecutar(
            "INSERT INTO contratosdeproyectos (IdProyecto, IdContratante1, TipoContrato, "
            "ImporteTotal, Moneda, Estado) VALUES (:p, :c, 'PRINCIPAL', 1180.00, 'PEN', 'A')",
            p=proyecto,
            c=cliente,
        )
        contratos_antes += 1
    elif alterar == "comprobante_inexistente":
        reemplazar("tmp_sg_comprobante", f"('01', 'E001', {n['b']},", "('01', 'E001', 999999,")
    elif alterar == "comprobante_de_otro_cliente":
        reemplazar(
            "tmp_sg_comprobante",
            f"('01', 'E001', {n['b']},",
            f"('01', 'E001', {_numero(db, lote['ajena'])},",
        )
    elif alterar == "comprobante_en_otro_proyecto":
        ejecutar(
            "UPDATE comprobantespago SET IdProyecto = :p WHERE IdComprobante = :c",
            p=f.crear_proyecto(db, cliente),
            c=facturas["adelanto"],
        )
    elif alterar == "cliente_con_otro_comprobante":
        # Una NC sin facturas, en otro proyecto: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=cliente, id_proyecto=f.crear_proyecto(db, cliente), codigo_sunat="07"
        )
    elif alterar == "nota_por_vincular":
        reemplazar("tmp_sg_comprobante", "'GENERAL', 0)", "'GENERAL', 1)")
    elif alterar == "entregable_desconocido":
        fila = f"('01', 'E001', {n['b']}, 'PAC', "
        reemplazar("tmp_sg_comprobante", fila + "'GENERAL'", fila + "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "PAC", "PROPUESTA_TECNICA"),
            c=facturas["final"],
        )
    elif alterar == "nota_de_otro_tipo":
        _tipo_de_nota(db, lote["anulacion"], "02")
    elif alterar == "factura_con_otra_nota":
        # Por S/ 0.00 (no cambia el neto) y registrada luego en otro cliente (hallazgo H-04).
        nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=D("0"))
        f.crear_nota_credito(db, id_nc=nota, id_factura=facturas["adelanto"], montos=[D("0")])
        ejecutar(
            "UPDATE comprobantespago SET IdContratante = :o WHERE IdComprobante = :c",
            o=otro,
            c=nota,
        )
    elif alterar == "por_facturar_distinto":
        reemplazar("tmp_sg_contrato", ", 1.50, ", ", 1.51, ")
    elif alterar == "neto_del_servicio_distinto":
        neto = lote["neto_cliente"]
        reemplazar("tmp_sg_proyecto", f"'PAC', {neto}", f"'PAC', 1 + {neto}")
    elif alterar == "descripcion_inexistente":
        reemplazar(
            "tmp_sg_descripcion", f"('01', 'E001', {n['c']}, 1,", f"('01', 'E001', {n['c']}, 2,"
        )
    elif alterar == "descripcion_distinta":
        ejecutar(
            "UPDATE comprobanteconceptos SET Descripcion = 'OTRA' WHERE IdComprobante = :c",
            c=facturas["final"],
        )
    elif alterar == "detraccion_inexistente":
        ejecutar("DELETE FROM detracciones WHERE IdComprobante = :c", c=facturas["final"])
    elif alterar == "constancia_distinta":
        detraccion_del_adelanto("NumeroConstancia = '999999999'")
    elif alterar == "deposito_con_centimos":
        detraccion_del_adelanto("MontoDepositado = 141.78")
    elif alterar == "con_depositante":
        detraccion_del_adelanto("DepositadoPor = 'CLIENTE'")
    elif alterar == "codigo_distinto":
        detraccion_del_adelanto("CodigoBienServicio = '037'")
    elif alterar == "observacion_distinta":
        detraccion_del_adelanto("Observacion = 'OTRA'")
    else:
        ejecutar("DELETE FROM detracciones WHERE IdComprobante = :c", c=facturas["anulada"])

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "035", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "035") == []
    assert _eventos_035(db) == []
    assert _contratos_del_proyecto(db, proyecto) == contratos_antes
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyecto) == "CORREDOR VIEJO"


# ----------------------------------------------------------------------------- 036

_PM_OFICIAL_UNO = "Estudio de Afectaciones Prediales - Carretera Uno (prueba)"
_PM_OFICIAL_DOS = "Estudio de Afectaciones Prediales - Carretera Dos (prueba)"
_PM_PRINCIPAL = "JR. PRUEBA 239 LIMA-LIMA-SURCO"
_PM_DUPLICADA = "JR. PRUEBA 239 LIMA LIMA SURCO"
_PM_MOTIVO_ANTES = "ANULACION DE LA OPERACIÓN / ERROR EN EL MONTO ASIGNADO"
_PM_MOTIVO_PDF = "ANULACION DE LA OPERACIÓN / ERROR EN EL MONTO CONSIGANDO"
_PM_LITERAL = "SERVICIO DE PRUEBA, PRIMER PAGO 20%"
_PM_SPOT = "OPERACION AFECTA AL SPOT 12%"


def _pm_peru_de_prueba(db: Session) -> dict[str, Any]:
    """Un cliente con la forma de PM PERU: un servicio PAC en su propio proyecto, sin contrato
    ni ámbito, con una factura anulada por una NC que supera su total en S/ 1.18 y otra pagada
    por el neto; y otro servicio registrado en un proyecto compartido con otro cliente, con una
    factura de «Propuesta técnica» en una dirección duplicada, pagada por el total (la API toma
    su detracción como del proveedor, por cercanía). Sin condición de pago, cuotas ni
    observación, y las detracciones registradas sin depositante ni código."""
    f.cargar_ubigeos(db)
    cliente, otro = f.crear_cliente(db), f.crear_cliente(db)
    principal = f.crear_direccion(db, cliente, direccion=_PM_PRINCIPAL, principal=True)
    duplicada = f.crear_direccion(db, cliente, direccion=_PM_DUPLICADA)
    pac = _id_linea(db, "PAC")
    viejo = f.crear_proyecto(db, cliente, nombre="PROYECTO VIEJO")
    compartido = f.crear_proyecto(db, otro, nombre="CARRETERA COMPARTIDA")
    _vincular(db, compartido, cliente)
    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto IN (:a, :b)"),
        {"l": pac, "a": viejo, "b": compartido},
    )
    ajena = f.crear_comprobante(db, id_cliente=otro, id_proyecto=compartido)

    general = f.entregable(db, "PAC", "GENERAL")
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    # La anulada se registra por S/ 1,181.18 para poder anularla por ese importe y luego se
    # corrige a S/ 1,180.00: así queda la NC por encima de su factura, como E001-54.
    anulada = f.crear_comprobante(
        db, id_cliente=cliente, id_proyecto=viejo, id_direccion=principal, valor_venta=D("1001")
    )
    pagada = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=viejo, id_direccion=principal)
    credito = f.crear_comprobante(
        db, id_cliente=cliente, id_proyecto=compartido, id_direccion=duplicada
    )
    anulacion = f.crear_comprobante(
        db,
        id_cliente=cliente,
        id_proyecto=viejo,
        id_direccion=principal,
        codigo_sunat="07",
        valor_venta=D("1001"),
    )
    f.crear_nota_credito(db, id_nc=anulacion, id_factura=anulada, motivo=_PM_MOTIVO_ANTES)
    _tipo_de_nota(db, anulacion, "01")
    db.execute(
        text("UPDATE comprobantespago SET ValorVenta = 1000.00 WHERE IdComprobante = :c"),
        {"c": anulada},
    )
    f.agregar_concepto(db, anulada, orden=1, entregable=general)
    f.agregar_concepto(db, pagada, orden=1, entregable=general)
    f.agregar_concepto(db, credito, orden=1, entregable=propuesta)
    f.agregar_concepto(
        db,
        anulacion,
        orden=1,
        descripcion=_PM_MOTIVO_ANTES,
        valor_unitario=D("1001.00"),
        entregable=general,
    )

    f.crear_detraccion(db, anulada, estado="NO_APLICA")
    detracciones = {
        "pagada": f.crear_detraccion(db, pagada, constancia="140691685"),
        "credito": f.crear_detraccion(db, credito, constancia="131761184"),
    }
    for factura in (pagada, credito):
        _sin_depositante_ni_codigo(db, factura)

    total = _total(db, pagada)  # S/ 1,180.00, igual en las tres facturas
    abonos = {
        "pagada": f.registrar_pago(db, pagada, monto=total - 142, fecha=date(2026, 1, 20)),
        "credito": f.registrar_pago(db, credito, monto=total, fecha=date(2026, 1, 21)),
    }

    a, p, c, nc = (_numero(db, x) for x in (anulada, pagada, credito, anulacion))
    valores = {
        "tmp_pm_cliente": f"  ('{_ruc(db, cliente)}', 2358.82, 2360.00)",
        "tmp_pm_proyecto": (
            f"  (1, 'PROYECTO VIEJO', '{_PM_OFICIAL_UNO}', 'PAC', 1180.00),\n"
            f"  (2, NULL, '{_PM_OFICIAL_DOS}', 'PAC', 1180.00)"
        ),
        "tmp_pm_compartido": "  (2, 'CARRETERA COMPARTIDA')",
        "tmp_pm_ubicacion": "  (1, '15'),\n  (2, '08')",
        "tmp_pm_contrato": (
            "  (1, 'OS-001-2026', 'Objeto uno (prueba)', '2026-01-10', NULL, NULL, 1500.00, "
            "320.00, 'Orden de servicio uno'),\n"
            "  (2, 'OS-002-2026', 'Objeto dos (prueba)', '2026-01-11', NULL, NULL, 1180.00, "
            "0.00, NULL)"
        ),
        "tmp_pm_comprobante": ",\n".join(
            [
                f"  ('01', 'E001', {a}, 1, 'PAC', 'GENERAL', 'GENERAL', 1)",
                f"  ('01', 'E001', {p}, 1, 'PAC', 'GENERAL', 'GENERAL', 1)",
                f"  ('07', 'E001', {nc}, 1, 'PAC', 'GENERAL', 'GENERAL', 0)",
                f"  ('01', 'E001', {c}, 2, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 1)",
            ]
        ),
        "tmp_pm_nota": f"  ('E001', {nc}, 'E001', {a}, '01', 1181.18, 1180.00)",
        "tmp_pm_nota_importe": f"  ('E001', {nc}, 1, 1001.00, 1000.00, 1180.00)",
        "tmp_pm_motivo": f"  ('E001', {nc}, '{_PM_MOTIVO_ANTES}', '{_PM_MOTIVO_PDF}')",
        "tmp_pm_descripcion": f"  ('01', 'E001', {p}, 1, 'SERVICIO DE PRUEBA', '{_PM_LITERAL}')",
        "tmp_pm_direccion": f"  ('01', 'E001', {c}, '{_PM_DUPLICADA}', '{_PM_PRINCIPAL}')",
        "tmp_pm_direccion_inactiva": f"  ('{_PM_DUPLICADA}')",
        "tmp_pm_condicion": f"  ('E001', {p}, 'CONTADO'),\n  ('E001', {c}, 'CREDITO')",
        "tmp_pm_cuota": f"  ('01', 'E001', {c}, 1, '2026-02-15', 1038.00)",
        "tmp_pm_observacion": f"  ('01', 'E001', {c}, '{_PM_SPOT}')",
        "tmp_pm_detraccion": (
            f"  ('E001', {p}, '140691685', 12.00, 142.00, '2026-01-16', 142.00, 'CLIENTE', "
            "'022', 'Operación 1501189820'),\n"
            f"  ('E001', {c}, '131761184', 12.00, 142.00, '2026-01-16', 142.00, 'PROVEEDOR', "
            "'022', 'Operación 1470264080')"
        ),
    }
    return {
        "valores": valores,
        "cliente": cliente,
        "otro": otro,
        "direcciones": {"principal": principal, "duplicada": duplicada},
        "viejo": viejo,
        "compartido": compartido,
        "ajena": ajena,
        "facturas": {"anulada": anulada, "pagada": pagada, "credito": credito},
        "anulacion": anulacion,
        "numeros": {"a": a, "p": p, "c": c, "nc": nc},
        "detracciones": detracciones,
        "abonos": abonos,
        "total": total,
    }


def _eventos_036(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_036' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _proyecto_oficial(db: Session, nombre: str) -> int | None:
    sql = "SELECT MIN(IdProyecto) FROM proyectos WHERE Nombre = :n"
    valor = _valor(db, sql, n=nombre)
    return None if valor is None else int(valor)


def test_lote11_ordena_los_servicios_y_corrige_la_nc_sin_mover_ningun_saldo(
    db: Session,
) -> None:
    lote = _pm_peru_de_prueba(db)
    cliente, otro, viejo, compartido = (
        lote["cliente"],
        lote["otro"],
        lote["viejo"],
        lote["compartido"],
    )
    facturas, anulacion, numeros, total = (
        lote["facturas"],
        lote["anulacion"],
        lote["numeros"],
        lote["total"],
    )
    principal, duplicada = lote["direcciones"]["principal"], lote["direcciones"]["duplicada"]
    ra, rp, rc = (f"01-E001-{numeros[k]}" for k in "apc")
    rn = f"07-E001-{numeros['nc']}"
    cobranza_antes = {k: _cobranza(db, v) for k, v in facturas.items()}
    # De partida: la pagada, con la detracción a cargo del cliente; la del proyecto compartido,
    # pagada por el total, con la detracción a cargo del proveedor (por cercanía).
    assert cobranza_antes["pagada"][1:3] == ("PAGADA", "CLIENTE")
    assert cobranza_antes["credito"][1:3] == ("PAGADA", "PROVEEDOR")
    assert _proyecto_oficial(db, _PM_OFICIAL_DOS) is None

    _reaplicar(db, "036", valores=lote["valores"])

    nuevo = _proyecto_oficial(db, _PM_OFICIAL_DOS)
    assert nuevo is not None

    def proyecto(id_proyecto: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY "
                "u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) "
                "FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(c.IdComprobante ORDER BY c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) "
                "FROM proyectos p "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
                "WHERE p.IdProyecto = :p"
            ),
            {"p": id_proyecto},
        ).one()
        return tuple(fila)

    # El proyecto propio conserva su ID, su línea, su cliente y sus documentos, con su nombre
    # oficial y su ámbito; el servicio del compartido pasa a un proyecto nuevo con su factura
    # (con el mismo ID), y el compartido queda intacto con su otro cliente.
    propios = ",".join(str(x) for x in (facturas["anulada"], facturas["pagada"], anulacion))
    assert proyecto(viejo) == (_PM_OFICIAL_UNO, "PAC", "15", str(cliente), propios)
    assert proyecto(nuevo) == (_PM_OFICIAL_DOS, "PAC", "08", str(cliente), str(facturas["credito"]))
    assert proyecto(compartido) == (
        "CARRETERA COMPARTIDA",
        "PAC",
        None,
        str(otro),
        str(lote["ajena"]),
    )

    # Una orden de servicio por proyecto, con todas sus facturas (también la anulada): la API
    # las muestra con lo facturado neto (con la NC corregida) y lo que queda por facturar.
    (nodo_uno,) = proyectos_service.contratos(db, viejo)
    (nodo_dos,) = proyectos_service.contratos(db, nuevo)
    for nodo, numero, objeto, importe, observacion in (
        (nodo_uno, "OS-001-2026", "Objeto uno (prueba)", D("1500.00"), "Orden de servicio uno"),
        (nodo_dos, "OS-002-2026", "Objeto dos (prueba)", D("1180.00"), None),
    ):
        k = nodo.contrato
        assert (
            k.tipo_contrato,
            k.numero_documento,
            k.objeto,
            k.fecha_inicio,
            k.fecha_fin,
            k.importe_total,
            k.moneda,
            k.observacion,
            k.estado,
            k.id_contratante,
        ) == ("PRINCIPAL", numero, objeto, None, None, importe, "PEN", observacion, "A", cliente)
    assert (nodo_uno.facturas, nodo_uno.facturado_neto, nodo_uno.saldo_por_facturar) == (
        2,
        D("1180.00"),
        D("320.00"),
    )
    assert (nodo_dos.facturas, nodo_dos.facturado_neto, nodo_dos.saldo_por_facturar) == (
        1,
        D("1180.00"),
        D("0.00"),
    )
    k1, k2 = nodo_uno.contrato.id_contrato, nodo_dos.contrato.id_contrato

    def ficha(id_comprobante: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT c.IdContratoProyecto, c.IdDireccion, c.CondicionPago, c.Observacion, "
                "c.ValorVenta, c.Total, "
                "(SELECT GROUP_CONCAT(CONCAT(l.Codigo, '/', e.Codigo)) "
                "FROM comprobanteconceptos cc "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(cc.Descripcion) FROM comprobanteconceptos cc "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ' ', q.FechaVencimiento, ' ', "
                "q.Monto)) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdComprobante = :c"
            ),
            {"c": id_comprobante},
        ).one()
        return tuple(fila)

    pac, venta = "PAC/GENERAL", D("1000.00")
    assert ficha(facturas["anulada"]) == (
        k1,
        principal,
        None,
        None,
        venta,
        total,
        pac,
        "SERVICIO DE PRUEBA",
        None,
    )
    assert ficha(facturas["pagada"]) == (
        k1,
        principal,
        "CONTADO",
        None,
        venta,
        total,
        pac,
        _PM_LITERAL,
        None,
    )
    assert ficha(facturas["credito"]) == (
        k2,
        principal,
        "CREDITO",
        _PM_SPOT,
        venta,
        total,
        pac,
        "SERVICIO DE PRUEBA",
        "1 2026-02-15 1038.00",
    )
    # La NC, sin contrato, por el total de su factura y con el motivo literal de su PDF.
    assert ficha(anulacion) == (
        None,
        principal,
        None,
        None,
        venta,
        total,
        pac,
        _PM_MOTIVO_PDF,
        None,
    )
    nota = db.execute(
        text(
            "SELECT n.Motivo, x.IdComprobanteFactura, x.MontoAfectado, cc.ValorUnitario "
            "FROM notascredito n "
            "JOIN notacredito_referencia x ON x.IdComprobanteNC = n.IdComprobanteNC "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = n.IdComprobanteNC "
            "WHERE n.IdComprobanteNC = :c"
        ),
        {"c": anulacion},
    ).one()
    assert tuple(nota) == (_PM_MOTIVO_PDF, facturas["anulada"], total, D("1000.000000"))

    # La dirección duplicada queda inactiva (no se borra); la principal sigue igual.
    direcciones = db.execute(
        text(
            "SELECT IdDireccion, EsPrincipal, Activa FROM contratantedirecciones "
            "WHERE IdContratante = :c ORDER BY IdDireccion"
        ),
        {"c": cliente},
    ).tuples()
    assert list(direcciones.all()) == [(principal, 1, 1), (duplicada, 0, 0)]

    def detraccion(id_factura: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT Estado, NumeroConstancia, MontoDetraccion, FechaDetraccion, "
                "MontoDepositado, DepositadoPor, CodigoBienServicio, Observacion "
                "FROM detracciones WHERE IdComprobante = :c"
            ),
            {"c": id_factura},
        ).one()
        return tuple(fila)

    assert detraccion(facturas["anulada"])[:2] == ("NO_APLICA", None)
    assert detraccion(facturas["pagada"]) == (
        "REGISTRADA",
        "140691685",
        D("142.00"),
        date(2026, 1, 16),
        D("142.00"),
        "CLIENTE",
        "022",
        "Operación 1501189820",
    )
    assert detraccion(facturas["credito"])[5:] == ("PROVEEDOR", "022", "Operación 1470264080")

    # Ningún saldo se mueve: ni pagos, ni quién cargó con la detracción.
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]
    aplicaciones = db.execute(
        text(
            "SELECT IdDepositoBancario, IdComprobante, MontoAplicado FROM pagosfactura "
            "WHERE IdDepositoBancario IN :d ORDER BY IdPagoFactura"
        ).bindparams(bindparam("d", expanding=True)),
        {"d": list(lote["abonos"].values())},
    ).tuples()
    assert list(aplicaciones.all()) == [
        (lote["abonos"]["pagada"], facturas["pagada"], total - 142),
        (lote["abonos"]["credito"], facturas["credito"], total),
    ]

    bitacora = _bitacora(db, "036")
    assert bitacora == [
        ("H-13", f"proyecto {viejo}", "Nombre", "PROYECTO VIEJO", _PM_OFICIAL_UNO),
        ("H-13", f"proyecto {viejo}", "CodigoUbigeo", None, "15"),
        ("H-13", f"proyecto {nuevo}", "Nombre", None, _PM_OFICIAL_DOS),
        ("H-13", f"proyecto {nuevo}", "IdLineaServicio", None, "PAC"),
        ("H-13", f"proyecto {nuevo}", "IdContratante", None, str(cliente)),
        ("H-13", f"proyecto {nuevo}", "CodigoUbigeo", None, "08"),
        ("H-14", f"proyecto {viejo} PRINCIPAL {k1}", "ImporteTotal", None, "1500.00"),
        ("H-14", f"proyecto {nuevo} PRINCIPAL {k2}", "ImporteTotal", None, "1180.00"),
        ("H-13", rc, "IdProyecto", str(compartido), str(nuevo)),
        ("H-14", ra, "IdContratoProyecto", None, str(k1)),
        ("H-14", rp, "IdContratoProyecto", None, str(k1)),
        ("H-14", rc, "IdContratoProyecto", None, str(k2)),
        ("H-13", f"proyecto {compartido}", "IdContratante", str(cliente), None),
        ("CATALOGO", f"{rc} #1", "IdTipoEntregable", "PAC/PROPUESTA_TECNICA", "PAC/GENERAL"),
        ("H-12", rc, "IdDireccion", str(duplicada), str(principal)),
        ("H-12", f"direccion {duplicada} (cliente {cliente})", "Activa", "1", "0"),
        ("H-05", rn, "MontoAfectado", "1181.18", "1180.00"),
        ("H-05", rn, "ValorVenta", "1001.00", "1000.00"),
        ("H-05", f"{rn} #1", "ValorUnitario", "1001.000000", "1000.000000"),
        ("H-19", rn, "Motivo", _PM_MOTIVO_ANTES, _PM_MOTIVO_PDF),
        ("H-19", f"{rn} #1", "Descripcion", _PM_MOTIVO_ANTES, _PM_MOTIVO_PDF),
        ("H-29", f"{rp} #1", "Descripcion", "SERVICIO DE PRUEBA", _PM_LITERAL),
        ("H-18", rp, "CondicionPago", None, "CONTADO"),
        ("H-18", rc, "CondicionPago", None, "CREDITO"),
        ("H-18", f"{rc} cuota 1", "FechaVencimiento y Monto", None, "2026-02-15 1038.00"),
        ("H-31", rc, "Observacion", None, _PM_SPOT),
        ("H-21", rp, "DepositadoPor", None, "CLIENTE"),
        ("H-21", rc, "DepositadoPor", None, "PROVEEDOR"),
        ("H-21", rp, "CodigoBienServicio", None, "022"),
        ("H-21", rc, "CodigoBienServicio", None, "022"),
        ("H-21", rp, "Observacion", None, "Operación 1501189820"),
        ("H-21", rc, "Observacion", None, "Operación 1470264080"),
    ]
    eventos = _eventos_036(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "proyecto"), ("CREAR", "proyecto")]
        + [("CREAR", "contrato")] * 2
        + [("ACTUALIZAR", "comprobante")] * 3  # proyecto y contrato
        + [("DESASOCIAR", "proyecto")]
        + [("ACTUALIZAR", "comprobante")] * 2  # entregable y dirección
        + [("ACTUALIZAR", "direccion")]
        + [("ACTUALIZAR", "comprobante")] * 7  # NC (2), descripción, condición (2), cuotas, obs.
        + [("ACTUALIZAR", "detraccion")] * 2
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_036' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [
            ((json.loads(a) if a else None), (json.loads(d) if d else None)) for a, d in filas.all()
        ]

    assert auditorias("proyecto", viejo) == [
        (
            {"nombre": "PROYECTO VIEJO", "ubicaciones": []},
            {"nombre": _PM_OFICIAL_UNO, "ubicaciones": ["15"]},
        )
    ]
    assert auditorias("proyecto", nuevo) == [
        (
            None,
            {
                "nombre": _PM_OFICIAL_DOS,
                "id_linea_servicio": _id_linea(db, "PAC"),
                "clientes": [cliente],
                "ubicaciones": ["08"],
            },
        )
    ]
    assert auditorias("proyecto", compartido) == [({"id_cliente": cliente}, None)]
    ((antes, creado),) = auditorias("contrato", k1)
    assert antes is None
    assert creado == {
        "id_proyecto": viejo,
        "id_cliente": cliente,
        "tipo_contrato": "PRINCIPAL",
        "id_contrato_padre": None,
        "numero_documento": "OS-001-2026",
        "objeto": "Objeto uno (prueba)",
        "fecha_suscripcion": "2026-01-10",
        "fecha_inicio": None,
        "fecha_fin": None,
        "importe_total": "1500.00",
        "variacion_importe": None,
        "moneda": "PEN",
        "nombre_consorcio": None,
        "porcentaje_participacion": None,
        "observacion": "Orden de servicio uno",
        "estado": "A",
    }
    assert auditorias("comprobante", facturas["credito"]) == [
        (
            {"id_contrato": None, "id_proyecto": compartido},
            {"id_contrato": k2, "id_proyecto": nuevo},
        ),
        (
            {"linea": 1, "id_tipo_entregable": f.entregable(db, "PAC", "PROPUESTA_TECNICA")},
            {"linea": 1, "id_tipo_entregable": f.entregable(db, "PAC", "GENERAL")},
        ),
        ({"id_direccion": duplicada}, {"id_direccion": principal}),
        ({"condicion_pago": None}, {"condicion_pago": "CREDITO"}),
        (
            {"cuotas": []},
            {"cuotas": [{"numero": 1, "vencimiento": "2026-02-15", "monto": "1038.00"}]},
        ),
        ({"observacion": None}, {"observacion": _PM_SPOT}),
    ]
    assert auditorias("direccion", duplicada) == [({"activa": True}, {"activa": False})]
    assert auditorias("comprobante", anulacion) == [
        (
            {
                "valor_venta": "1001.00",
                "total": "1181.18",
                "facturas": [{"id_factura": facturas["anulada"], "monto_afectado": "1181.18"}],
                "linea": 1,
                "valor_unitario": "1001.000000",
            },
            {
                "valor_venta": "1000.00",
                "total": "1180.00",
                "facturas": [{"id_factura": facturas["anulada"], "monto_afectado": "1180.00"}],
                "linea": 1,
                "valor_unitario": "1000.000000",
            },
        ),
        (
            {"motivo": _PM_MOTIVO_ANTES, "linea": 1, "descripcion": _PM_MOTIVO_ANTES},
            {"motivo": _PM_MOTIVO_PDF, "linea": 1, "descripcion": _PM_MOTIVO_PDF},
        ),
    ]
    assert auditorias("detraccion", lote["detracciones"]["credito"]) == [
        (
            {"depositado_por": None, "codigo_bien_servicio": None, "observacion": None},
            {
                "depositado_por": "PROVEEDOR",
                "codigo_bien_servicio": "022",
                "observacion": "Operación 1470264080",
            },
        )
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "036", valores=lote["valores"])

    assert _bitacora(db, "036") == bitacora
    assert _eventos_036(db) == eventos
    assert _proyecto_oficial(db, _PM_OFICIAL_DOS) == nuevo
    assert _contratos_del_proyecto(db, viejo) == 1
    assert _contratos_del_proyecto(db, nuevo) == 1
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]


def test_lote11_sin_su_cliente_no_hace_nada(db: Session) -> None:
    # Una factura de otro cliente con el número de una del lote, en un proyecto con el nombre
    # de uno del lote: sin el cliente no se toca ni se crea el proyecto nuevo.
    cliente = f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente, nombre="LLATA")
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    general = f.entregable(db, "PAC", "GENERAL")
    f.agregar_concepto(db, factura, orden=1, entregable=general)
    n = _numero(db, factura)
    proyectos_antes = _valor(db, "SELECT COUNT(*) FROM proyectos")
    valores = {  # el RUC del lote es el real: no existe en la base de pruebas
        "tmp_pm_comprobante": f"  ('01', 'E001', {n}, 3, 'PAC', 'GENERAL', 'GENERAL', 1)",
        "tmp_pm_descripcion": f"  ('01', 'E001', {n}, 1, 'SERVICIO DE PRUEBA', 'OTRA')",
        "tmp_pm_condicion": f"  ('E001', {n}, 'CONTADO')",
    }

    _reaplicar(db, "036", valores=valores)

    assert _bitacora(db, "036") == []
    assert _eventos_036(db) == []
    assert _valor(db, "SELECT COUNT(*) FROM proyectos") == proyectos_antes
    assert _contratos_del_proyecto(db, proyecto) == 0
    assert _valor(db, "SELECT Nombre FROM proyectos WHERE IdProyecto = :p", p=proyecto) == "LLATA"
    fila = db.execute(
        text(
            "SELECT c.IdContratoProyecto, c.CondicionPago, cc.Descripcion FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (None, None, "SERVICIO DE PRUEBA")


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("neto_del_cliente_distinto", "el facturado neto del cliente no coincide"),
        ("proyecto_desconocido", "un proyecto no se encontró"),
        ("nuevo_repetido", "hay más de un proyecto con el nombre del proyecto nuevo"),
        ("linea_distinta", "un proyecto no tiene la línea de servicio indicada"),
        ("proyecto_con_otro_cliente", "un proyecto del lote está vinculado a otros clientes"),
        ("nuevo_sin_el_cliente", "el proyecto nuevo ya existe sin el cliente"),
        ("otra_ubicacion", "un proyecto del lote ya tiene otra ubicación"),
        ("compartido_desconocido", "el proyecto compartido no se encontró"),
        ("compartido_sin_otros", "el proyecto compartido no tiene otros clientes"),
        ("contrato_en_compartido", "el cliente tiene contratos en el proyecto compartido"),
        ("orden_en_otro_proyecto", "ya está registrada en otro proyecto"),
        ("proyecto_con_otro_contrato", "ya tiene contratos o adendas distintos a su orden"),
        ("contrato_con_otros_datos", "ya existe con otros datos, otra moneda o inactiva"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("cliente_con_otro_comprobante", "tienen comprobantes que no figuran en el lote"),
        ("nota_por_vincular", "solo las facturas se vinculan al contrato"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable indicado"),
        ("nota_de_otro_tipo", "no modifica su factura con el tipo y el importe esperados"),
        ("factura_con_otra_nota", "hay notas de crédito sobre las facturas del lote"),
        ("nota_con_dos_lineas", "no tiene el valor de venta anterior ni el nuevo"),
        ("nota_por_otro_total", "no es el total de la factura que anula"),
        ("anulada_con_ajuste", "la factura de la NC por corregir tiene pagos o ajustes"),
        ("motivo_distinto", "no tiene el motivo anterior ni el nuevo"),
        ("por_facturar_distinto", "no dejan por facturar lo esperado"),
        ("neto_del_servicio_distinto", "el facturado neto de un servicio no coincide"),
        ("descripcion_distinta", "no tiene la descripción anterior ni la nueva"),
        ("direccion_distinta", "no tiene la dirección anterior ni la nueva"),
        ("direccion_principal", "una dirección por desactivar es la principal"),
        ("direccion_en_uso", "la usan comprobantes que no cambian de dirección"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_sin_credito", "una factura con cuotas no queda al crédito"),
        ("cuota_mayor_al_total", "una cuota supera el total de su factura"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("observacion_distinta", "ya tiene otra observación"),
        ("constancia_distinta", "no tiene la constancia, el cálculo o el depósito esperados"),
        ("con_otro_depositante", "ya tiene otro depositante u otro código"),
        ("depositante_que_mueve_el_saldo", "no es el que la API ya deduce"),
        ("anulada_sin_no_aplica", "sin constancia no tiene la detracción como no aplica"),
    ],
)
def test_lote11_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _pm_peru_de_prueba(db)
    valores = dict(lote["valores"])
    cliente, otro, viejo, compartido = (
        lote["cliente"],
        lote["otro"],
        lote["viejo"],
        lote["compartido"],
    )
    facturas, n = lote["facturas"], lote["numeros"]
    contratos_antes = _contratos_del_proyecto(db, viejo)
    nuevos_antes = _valor(db, "SELECT COUNT(*) FROM proyectos WHERE Nombre = :n", n=_PM_OFICIAL_DOS)

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def comprobante(id_comprobante: int, asignacion: str) -> None:
        sql = "UPDATE comprobantespago SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=id_comprobante)

    def detraccion_de_la_pagada(asignacion: str) -> None:
        sql = "UPDATE detracciones SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=facturas["pagada"])

    def proyecto_oficial_sin_cliente() -> None:
        ejecutar(
            "INSERT INTO proyectos (Nombre, IdLineaServicio) VALUES (:n, :l)",
            n=_PM_OFICIAL_DOS,
            l=_id_linea(db, "PAC"),
        )

    if alterar == "neto_del_cliente_distinto":
        ruc = _ruc(db, cliente)
        reemplazar("tmp_pm_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_pm_proyecto", "'PROYECTO VIEJO'", "'OTRO'")
    elif alterar == "nuevo_repetido":
        proyecto_oficial_sin_cliente()
        proyecto_oficial_sin_cliente()
        nuevos_antes += 2
    elif alterar == "linea_distinta":
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, "AMBIENTAL"),
            p=viejo,
        )
    elif alterar == "proyecto_con_otro_cliente":
        _vincular(db, viejo, otro)
    elif alterar == "nuevo_sin_el_cliente":
        proyecto_oficial_sin_cliente()
        nuevos_antes += 1
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')",
            p=viejo,
        )
    elif alterar == "compartido_desconocido":
        reemplazar("tmp_pm_compartido", "'CARRETERA COMPARTIDA'", "'OTRA'")
    elif alterar == "compartido_sin_otros":
        # El otro cliente se lleva su factura a otro proyecto y deja el compartido.
        comprobante(lote["ajena"], f"IdProyecto = {f.crear_proyecto(db, otro)}")
        ejecutar(
            "DELETE FROM proyectoxcontratante WHERE IdProyecto = :p AND IdContratante = :c",
            p=compartido,
            c=otro,
        )
    elif alterar == "contrato_en_compartido":
        _contrato_principal(db, compartido, cliente, "CT-9")
    elif alterar == "orden_en_otro_proyecto":
        _contrato_principal(db, f.crear_proyecto(db, cliente), cliente, "OS-001-2026")
    elif alterar == "proyecto_con_otro_contrato":
        _contrato_principal(db, viejo, cliente, "CT-1")
        contratos_antes += 1
    elif alterar == "contrato_con_otros_datos":
        _contrato_principal(db, viejo, cliente, "OS-001-2026")  # por S/ 1,180.00, sin objeto
        contratos_antes += 1
    elif alterar == "comprobante_inexistente":
        reemplazar("tmp_pm_comprobante", f"('01', 'E001', {n['p']},", "('01', 'E001', 999999,")
    elif alterar == "comprobante_de_otro_cliente":
        reemplazar(
            "tmp_pm_comprobante",
            f"('01', 'E001', {n['p']},",
            f"('01', 'E001', {_numero(db, lote['ajena'])},",
        )
    elif alterar == "comprobante_en_otro_proyecto":
        comprobante(facturas["pagada"], f"IdProyecto = {f.crear_proyecto(db, cliente)}")
    elif alterar == "cliente_con_otro_comprobante":
        # Una NC sin facturas, en otro proyecto: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=cliente, id_proyecto=f.crear_proyecto(db, cliente), codigo_sunat="07"
        )
    elif alterar == "nota_por_vincular":
        reemplazar("tmp_pm_comprobante", "'GENERAL', 0)", "'GENERAL', 1)")
    elif alterar == "entregable_desconocido":
        fila = f"('01', 'E001', {n['p']}, 1, 'PAC', 'GENERAL', "
        reemplazar("tmp_pm_comprobante", fila + "'GENERAL'", fila + "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "PAC", "PROPUESTA_TECNICA"),
            c=facturas["pagada"],
        )
    elif alterar == "nota_de_otro_tipo":
        _tipo_de_nota(db, lote["anulacion"], "02")
    elif alterar == "factura_con_otra_nota":
        # Por S/ 0.00 (no cambia el neto) y registrada luego en otro cliente (hallazgo H-04).
        nota = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=D("0"))
        f.crear_nota_credito(db, id_nc=nota, id_factura=facturas["pagada"], montos=[D("0")])
        comprobante(nota, f"IdContratante = {otro}")
    elif alterar == "nota_con_dos_lineas":
        f.agregar_concepto(
            db,
            lote["anulacion"],
            orden=2,
            valor_unitario=D("0"),
            entregable=f.entregable(db, "PAC", "GENERAL"),
        )
    elif alterar == "nota_por_otro_total":
        reemplazar("tmp_pm_nota_importe", "1000.00, 1180.00)", "1000.00, 1179.00)")
    elif alterar == "anulada_con_ajuste":
        f.crear_ajuste(db, facturas["anulada"], monto=D("0.10"))
    elif alterar == "motivo_distinto":
        ejecutar(
            "UPDATE notascredito SET Motivo = 'OTRO' WHERE IdComprobanteNC = :c",
            c=lote["anulacion"],
        )
    elif alterar == "por_facturar_distinto":
        reemplazar("tmp_pm_contrato", " 320.00, ", " 320.01, ")
    elif alterar == "neto_del_servicio_distinto":
        reemplazar(
            "tmp_pm_proyecto", f"'{_PM_OFICIAL_UNO}', 'PAC', ", f"'{_PM_OFICIAL_UNO}', 'PAC', 1 + "
        )
    elif alterar == "descripcion_distinta":
        ejecutar(
            "UPDATE comprobanteconceptos SET Descripcion = 'OTRA' WHERE IdComprobante = :c",
            c=facturas["pagada"],
        )
    elif alterar == "direccion_distinta":
        comprobante(facturas["credito"], f"IdDireccion = {f.crear_direccion(db, cliente)}")
    elif alterar == "direccion_principal":
        principal, duplicada = lote["direcciones"]["principal"], lote["direcciones"]["duplicada"]
        sql = "UPDATE contratantedirecciones SET EsPrincipal = :e WHERE IdDireccion = :d"
        ejecutar(sql, e=0, d=principal)
        ejecutar(sql, e=1, d=duplicada)
    elif alterar == "direccion_en_uso":
        comprobante(facturas["pagada"], f"IdDireccion = {lote['direcciones']['duplicada']}")
    elif alterar == "condicion_distinta":
        comprobante(facturas["pagada"], "CondicionPago = 'CREDITO'")
    elif alterar == "cuota_sin_credito":
        reemplazar("tmp_pm_condicion", f"{n['c']}, 'CREDITO')", f"{n['c']}, 'CONTADO')")
    elif alterar == "cuota_mayor_al_total":
        reemplazar("tmp_pm_cuota", "1038.00)", "1200.00)")
    elif alterar == "cuota_distinta":
        comprobante(facturas["credito"], "CondicionPago = 'CREDITO'")
        ejecutar(
            "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
            "VALUES (:c, 1, '2026-02-15', 1000.00)",
            c=facturas["credito"],
        )
    elif alterar == "observacion_distinta":
        comprobante(facturas["credito"], "Observacion = 'OTRA'")
    elif alterar == "constancia_distinta":
        detraccion_de_la_pagada("NumeroConstancia = '999999999'")
    elif alterar == "con_otro_depositante":
        detraccion_de_la_pagada("DepositadoPor = 'PROVEEDOR'")
    elif alterar == "depositante_que_mueve_el_saldo":
        reemplazar("tmp_pm_detraccion", "'CLIENTE', '022'", "'PROVEEDOR', '022'")
    else:
        ejecutar("DELETE FROM detracciones WHERE IdComprobante = :c", c=facturas["anulada"])

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "036", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "036") == []
    assert _eventos_036(db) == []
    assert _contratos_del_proyecto(db, viejo) == contratos_antes
    sql_nuevos = "SELECT COUNT(*) FROM proyectos WHERE Nombre = :n"
    assert _valor(db, sql_nuevos, n=_PM_OFICIAL_DOS) == nuevos_antes
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=viejo) == "PROYECTO VIEJO"


# ----------------------------------------------------------------------------- 037

_L12_RAZON_ANTES = "SONDEOS PRUEBA"
_L12_RAZON_SUNAT = "SONDEOS PRUEBA DEL PERU S.A.C. - SONDEOS S.A.C."
_L12_DIR_ANTES = "AV. PALMA 341 URB.MUNICIPAL LIMA-LIMA-MIRAFLORES"
_L12_DIR_PDF = "AV. PALMA 341 URB. MUNICIPAL LIMA-LIMA-MIRAFLORES"
_L12_DIR_AJENA = "JR. MONSERRATE 192 LIMA-LIMA-RIMAC"
_L12_TAMBILLO = "Estudio Definitivo: Carretera Tambillo (prueba)"
_L12_PALLAR = "Estudio Definitivo: Puente Pallar (prueba)"
_L12_CORRAL = "Estudio de Preinversión: Corral Quemado (prueba)"
_L12_EVAP = "Ampliación de la Av. Universitaria (prueba)"
_L12_MOTIVO_ANTES = "ANULACION DE LA OPERACION / NO SE LLEVO ACABO EL SERVICIO"
_L12_MOTIVO_PDF = "ANULACION DE LA OPERACION / NO SE LLEVO A CABO EL SERVICIO"
_L12_LITERAL = "PRESENTACION DEL PLAN DE TRABAJO SOCIAMBIENTAL (PRUEBA)"
_L12_ADELANTO = "ADELANTO DE 40%"
_L12_ENCUESTAS = "50% DE ADELANTO"
_L12_AL_CREDITO = ("fusionada", "credito")


def _lote12_de_prueba(db: Session) -> dict[str, Any]:
    """Cuatro clientes con la forma del lote 12. ISE: la razón social por corregir, un
    proyecto PAC con una factura pagada y otra anulada (con el motivo de su NC por corregir) y
    otro proyecto de la misma obra por fusionar, con una factura de otra línea y la descripción
    por corregir. CVLL: la dirección principal sin un espacio, su proyecto (con una factura del
    entregable nuevo del catálogo y la fecha equivocada) y una factura pagada de CVSSM
    registrada en CVLL, en el proyecto de CVSSM y con la dirección de CVSSM copiada en CVLL.
    CVSSM: dueño de ese proyecto, con otra factura. ZANELLI: una factura de S/ 590.00 como
    operación sujeta a detracción (pendiente) y otra reprogramada por una NC tipo 13. Ninguna
    factura tiene condición de pago, cuotas ni observación."""
    f.cargar_ubigeos(db)
    ise = f.crear_cliente(db, nombre=_L12_RAZON_ANTES)
    cvll, cvssm, zanelli, otro = (f.crear_cliente(db) for _ in range(4))
    direcciones = {
        "cvll": f.crear_direccion(db, cvll, direccion=_L12_DIR_ANTES, principal=True),
        "copiada": f.crear_direccion(db, cvll, direccion=_L12_DIR_AJENA),
        "cvssm": f.crear_direccion(db, cvssm, direccion=_L12_DIR_AJENA, principal=True),
    }
    proyectos = {
        "tambillo": f.crear_proyecto(db, ise, nombre="TAMBILLO VIEJO"),
        "matara": f.crear_proyecto(db, ise, nombre="MATARA VIEJO"),
        "pallar": f.crear_proyecto(db, cvll, nombre="PALLAR VIEJO"),
        "corral": f.crear_proyecto(db, cvssm, nombre="CORRAL VIEJO"),
        "evap": f.crear_proyecto(db, zanelli, nombre="EVAP VIEJO"),
    }
    _vincular(db, proyectos["corral"], cvll)
    for nombre, id_proyecto in proyectos.items():
        db.execute(
            text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p"),
            {"l": _id_linea(db, "AMBIENTAL" if nombre == "evap" else "PAC"), "p": id_proyecto},
        )

    def comprobante(cliente: int, proyecto: str, direccion: int | None = None, **datos: Any) -> int:
        return f.crear_comprobante(
            db,
            id_cliente=cliente,
            id_proyecto=proyectos[proyecto],
            id_direccion=direccion,
            **datos,
        )

    # En el orden de sus ID, que es el de la bitácora y la auditoría.
    facturas = {
        "pagada": comprobante(ise, "tambillo"),
        "anulada": comprobante(ise, "tambillo"),
        "fusionada": comprobante(ise, "matara"),
        "topografia": comprobante(cvll, "pallar", direcciones["cvll"]),
        "reasignada": comprobante(cvll, "corral", direcciones["copiada"]),
        "cvssm": comprobante(cvssm, "corral", direcciones["cvssm"]),
        "encuestas": comprobante(zanelli, "evap", valor_venta=D("500.00")),
        "credito": comprobante(zanelli, "evap"),
    }
    anulacion = comprobante(ise, "tambillo", codigo_sunat="07")
    reprogramacion = comprobante(
        zanelli, "evap", codigo_sunat="07", fecha=date(2026, 1, 17), valor_venta=D("0")
    )
    f.crear_nota_credito(
        db, id_nc=anulacion, id_factura=facturas["anulada"], motivo=_L12_MOTIVO_ANTES
    )
    _tipo_de_nota(db, anulacion, "01")
    f.crear_nota_credito(
        db,
        id_nc=reprogramacion,
        id_factura=facturas["credito"],
        tipo_afectacion="AJUSTE",
        montos=[D("0")],
    )
    _tipo_de_nota(db, reprogramacion, "13")
    db.execute(
        text("UPDATE comprobantespago SET TipoOperacion = '1001' WHERE IdComprobante = :c"),
        {"c": facturas["encuestas"]},
    )

    general = f.entregable(db, "PAC", "GENERAL")
    propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    iga = f.entregable(db, "AMBIENTAL", "IGA")
    monitoreo = f.entregable(db, "SOCIAL", "MONITOREO")
    for nombre, tipo in (
        ("pagada", general),
        ("anulada", general),
        ("fusionada", monitoreo),
        ("topografia", propuesta),
        ("reasignada", propuesta),
        ("cvssm", propuesta),
        ("credito", iga),
    ):
        f.agregar_concepto(db, facturas[nombre], orden=1, entregable=tipo)
    f.agregar_concepto(
        db, facturas["encuestas"], orden=1, valor_unitario=D("500.00"), entregable=iga
    )
    f.agregar_concepto(db, anulacion, orden=1, descripcion=_L12_MOTIVO_ANTES, entregable=general)
    f.agregar_concepto(db, reprogramacion, orden=1, valor_unitario=D("0"), entregable=iga)

    f.crear_detraccion(db, facturas["anulada"], estado="NO_APLICA")
    for nombre in ("pagada", "topografia", "reasignada"):
        f.crear_detraccion(db, facturas[nombre])
    for nombre in ("fusionada", "cvssm", "credito"):
        f.crear_detraccion(db, facturas[nombre], estado="PENDIENTE")
    f.crear_detraccion(db, facturas["encuestas"], estado="PENDIENTE", monto=D("71.00"))

    total = _total(db, facturas["pagada"])  # S/ 1,180.00, igual en todas menos «encuestas»
    abonos = {
        nombre: f.registrar_pago(db, facturas[nombre], monto=total - 142, fecha=fecha)
        for nombre, fecha in (("pagada", date(2026, 1, 20)), ("reasignada", date(2026, 1, 21)))
    }

    n = {k: _numero(db, v) for k, v in facturas.items()}
    n["anulacion"], n["reprogramacion"] = _numero(db, anulacion), _numero(db, reprogramacion)
    clientes = {"ise": ise, "cvll": cvll, "cvssm": cvssm, "zanelli": zanelli}
    ruc = {k: _ruc(db, v) for k, v in clientes.items()}

    def fila(codigo: str, numero: int, cliente: str, caso: int, antes: str, despues: str) -> str:
        la, ea = antes.split("/")
        ln, en = despues.split("/")
        datos = f"'{cliente}', {caso}, '{la}', '{ea}', '{ln}', '{en}'"
        return f"  ('{codigo}', 'E001', {numero}, {datos})"

    valores = {
        "tmp_l12_cliente": (
            f"  ('ISE', '{ruc['ise']}', 2360.00, 2360.00),\n"
            f"  ('CVLL', '{ruc['cvll']}', 2360.00, 1180.00),\n"
            f"  ('CVSSM', '{ruc['cvssm']}', 1180.00, 2360.00),\n"
            f"  ('ZANELLI', '{ruc['zanelli']}', 1770.00, 1770.00)"
        ),
        "tmp_l12_razon_social": f"  ('ISE', '{_L12_RAZON_ANTES}', '{_L12_RAZON_SUNAT}')",
        "tmp_l12_direccion_texto": f"  ('CVLL', '{_L12_DIR_ANTES}', '{_L12_DIR_PDF}')",
        "tmp_l12_proyecto": (
            f"  (1, 'ISE', 'TAMBILLO VIEJO', '{_L12_TAMBILLO}', 'PAC', 2360.00),\n"
            f"  (2, 'CVLL', 'PALLAR VIEJO', '{_L12_PALLAR}', 'PAC', 1180.00),\n"
            f"  (3, 'CVSSM', 'CORRAL VIEJO', '{_L12_CORRAL}', 'PAC', 2360.00),\n"
            f"  (4, 'ZANELLI', 'EVAP VIEJO', '{_L12_EVAP}', 'AMBIENTAL', 1770.00)"
        ),
        "tmp_l12_fusion": "  (1, 'MATARA VIEJO')",
        "tmp_l12_ubicacion": (
            "  (1, '15'),\n  (2, '080101'),\n  (2, '080108'),\n  (3, '08'),\n  (4, '150101')"
        ),
        "tmp_l12_desvincular": "  (3, 'CVLL')",
        "tmp_l12_comprobante": ",\n".join(
            [
                fila("01", n["pagada"], "ISE", 1, "PAC/GENERAL", "PAC/GENERAL"),
                fila("01", n["anulada"], "ISE", 1, "PAC/GENERAL", "PAC/GENERAL"),
                fila("01", n["fusionada"], "ISE", 1, "SOCIAL/MONITOREO", "PAC/SOCIOAMBIENTAL"),
                fila("07", n["anulacion"], "ISE", 1, "PAC/GENERAL", "PAC/GENERAL"),
                fila(
                    "01",
                    n["topografia"],
                    "CVLL",
                    2,
                    "PAC/PROPUESTA_TECNICA",
                    "PAC/LEVANTAMIENTO_TOPOGRAFICO",
                ),
                fila("01", n["reasignada"], "CVSSM", 3, "PAC/PROPUESTA_TECNICA", "PAC/GENERAL"),
                fila("01", n["cvssm"], "CVSSM", 3, "PAC/PROPUESTA_TECNICA", "PAC/GENERAL"),
                fila("01", n["encuestas"], "ZANELLI", 4, "AMBIENTAL/IGA", "AMBIENTAL/IGA"),
                fila("01", n["credito"], "ZANELLI", 4, "AMBIENTAL/IGA", "AMBIENTAL/IGA"),
                fila("07", n["reprogramacion"], "ZANELLI", 4, "AMBIENTAL/IGA", "AMBIENTAL/IGA"),
            ]
        ),
        "tmp_l12_reasignacion": (
            f"  ('01', 'E001', {n['reasignada']}, 'CVLL', '{_L12_DIR_AJENA}', '{_L12_DIR_AJENA}')"
        ),
        "tmp_l12_direccion_inactiva": f"  ('CVLL', '{_L12_DIR_AJENA}')",
        "tmp_l12_fecha": f"  ('E001', {n['topografia']}, '2026-01-15', '2026-01-14')",
        "tmp_l12_tipo_operacion": f"  ('E001', {n['encuestas']}, '1001', '0101')",
        "tmp_l12_motivo": (
            f"  ('E001', {n['anulacion']}, '{_L12_MOTIVO_ANTES}', '{_L12_MOTIVO_PDF}')"
        ),
        "tmp_l12_descripcion": (
            f"  ('01', 'E001', {n['fusionada']}, 1, 'SERVICIO DE PRUEBA', '{_L12_LITERAL}')"
        ),
        "tmp_l12_condicion": ",\n".join(
            f"  ('E001', {n[k]}, '{'CREDITO' if k in _L12_AL_CREDITO else 'CONTADO'}')"
            for k in facturas
        ),
        "tmp_l12_cuota": (
            f"  ('01', 'E001', {n['fusionada']}, 1, '2026-02-15', 1038.00),\n"
            f"  ('01', 'E001', {n['credito']}, 1, '2026-02-20', 1038.00),\n"
            f"  ('07', 'E001', {n['reprogramacion']}, 1, '2026-03-20', 1038.00)"
        ),
        "tmp_l12_observacion": (
            f"  ('01', 'E001', {n['topografia']}, '{_L12_ADELANTO}'),\n"
            f"  ('01', 'E001', {n['encuestas']}, '{_L12_ENCUESTAS}')"
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "otro": otro,
        "direcciones": direcciones,
        "proyectos": proyectos,
        "facturas": facturas,
        "anulacion": anulacion,
        "reprogramacion": reprogramacion,
        "numeros": n,
        "abonos": abonos,
        "total": total,
    }


def _eventos_037(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_037' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _topografico_pac(db: Session) -> int | None:
    sql = (
        "SELECT MIN(e.IdTipoEntregable) FROM cat_tipo_entregable e "
        "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
        "WHERE l.Codigo = 'PAC' AND e.Codigo = 'LEVANTAMIENTO_TOPOGRAFICO'"
    )
    valor = _valor(db, sql)
    return None if valor is None else int(valor)


def test_lote12_ordena_clientes_proyectos_y_comprobantes_sin_mover_ningun_saldo(
    db: Session,
) -> None:
    lote = _lote12_de_prueba(db)
    clientes, p, direcciones = lote["clientes"], lote["proyectos"], lote["direcciones"]
    facturas, n, total = lote["facturas"], lote["numeros"], lote["total"]
    anulacion, reprogramacion = lote["anulacion"], lote["reprogramacion"]
    ise, cvll, cvssm = clientes["ise"], clientes["cvll"], clientes["cvssm"]
    r = {k: f"01-E001-{v}" for k, v in n.items()}
    r["anulacion"] = f"07-E001-{n['anulacion']}"
    r["reprogramacion"] = f"07-E001-{n['reprogramacion']}"
    cobranza_antes = {k: _cobranza(db, v) for k, v in facturas.items()}
    assert [cobranza_antes[k][1] for k in ("pagada", "anulada", "reasignada")] == [
        "PAGADA",
        "ANULADA",
        "PAGADA",
    ]
    assert _topografico_pac(db) is None

    _reaplicar(db, "037", valores=lote["valores"])

    # La razón social de SUNAT y la dirección principal de CVLL con el texto de su PDF; la de
    # CVSSM copiada en CVLL queda inactiva, sin borrarse.
    assert _razon_social(db, ise) == _L12_RAZON_SUNAT
    direcciones_cvll = db.execute(
        text(
            "SELECT IdDireccion, Direccion, EsPrincipal, Activa FROM contratantedirecciones "
            "WHERE IdContratante = :c ORDER BY IdDireccion"
        ),
        {"c": cvll},
    ).tuples()
    assert list(direcciones_cvll.all()) == [
        (direcciones["cvll"], _L12_DIR_PDF, 1, 1),
        (direcciones["copiada"], _L12_DIR_AJENA, 0, 0),
    ]

    # El tipo de entregable nuevo del catálogo de PAC.
    topografico = _topografico_pac(db)
    assert topografico is not None
    sql_tipo = "SELECT Nombre, Activo FROM cat_tipo_entregable WHERE IdTipoEntregable = :e"
    tipo = db.execute(text(sql_tipo), {"e": topografico}).one()
    assert tuple(tipo) == ("Levantamiento topográfico", 1)

    def proyecto(id_proyecto: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY "
                "u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) "
                "FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(c.IdComprobante ORDER BY c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) "
                "FROM proyectos p "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
                "WHERE p.IdProyecto = :p"
            ),
            {"p": id_proyecto},
        ).one()
        return tuple(fila)

    def ids(*comprobantes: int) -> str:
        return ",".join(str(x) for x in sorted(comprobantes))

    # Cada proyecto conserva su ID, con su nombre oficial y su ámbito; el de Matará se fusiona
    # en el de Tambillo (con su factura) y se elimina; CVLL deja el proyecto de CVSSM.
    tambillo = ids(facturas["pagada"], facturas["anulada"], facturas["fusionada"], anulacion)
    evap = ids(facturas["encuestas"], facturas["credito"], reprogramacion)
    assert proyecto(p["tambillo"]) == (_L12_TAMBILLO, "PAC", "15", str(ise), tambillo)
    assert proyecto(p["pallar"]) == (
        _L12_PALLAR,
        "PAC",
        "080101,080108",
        str(cvll),
        str(facturas["topografia"]),
    )
    assert proyecto(p["corral"]) == (
        _L12_CORRAL,
        "PAC",
        "08",
        str(cvssm),
        ids(facturas["reasignada"], facturas["cvssm"]),
    )
    assert proyecto(p["evap"]) == (
        _L12_EVAP,
        "AMBIENTAL",
        "150101",
        str(clientes["zanelli"]),
        evap,
    )
    sql_existe = "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_existe, p=p["matara"]) == 0
    assert all(_contratos_del_proyecto(db, x) == 0 for x in p.values())

    def ficha(id_comprobante: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT c.IdContratante, c.IdDireccion, c.FechaEmision, c.TipoOperacion, "
                "c.CondicionPago, c.Observacion, c.Total, "
                "(SELECT GROUP_CONCAT(CONCAT(l.Codigo, '/', e.Codigo)) "
                "FROM comprobanteconceptos cc "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(cc.Descripcion) FROM comprobanteconceptos cc "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ' ', q.FechaVencimiento, ' ', "
                "q.Monto)) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdComprobante = :c"
            ),
            {"c": id_comprobante},
        ).one()
        return tuple(fila)

    emision, servicio, pac = date(2026, 1, 15), "SERVICIO DE PRUEBA", "PAC/GENERAL"
    assert ficha(facturas["pagada"]) == (
        ise,
        None,
        emision,
        None,
        "CONTADO",
        None,
        total,
        pac,
        servicio,
        None,
    )
    assert ficha(facturas["fusionada"]) == (
        ise,
        None,
        emision,
        None,
        "CREDITO",
        None,
        total,
        "PAC/SOCIOAMBIENTAL",
        _L12_LITERAL,
        "1 2026-02-15 1038.00",
    )
    assert ficha(anulacion) == (
        ise,
        None,
        emision,
        None,
        None,
        None,
        total,
        pac,
        _L12_MOTIVO_PDF,
        None,
    )
    assert ficha(facturas["topografia"]) == (
        cvll,
        direcciones["cvll"],
        date(2026, 1, 14),
        None,
        "CONTADO",
        _L12_ADELANTO,
        total,
        "PAC/LEVANTAMIENTO_TOPOGRAFICO",
        servicio,
        None,
    )
    # La factura de CVSSM pasa a su cliente y a su dirección, con su pago.
    assert ficha(facturas["reasignada"]) == (
        cvssm,
        direcciones["cvssm"],
        emision,
        None,
        "CONTADO",
        None,
        total,
        pac,
        servicio,
        None,
    )
    assert ficha(facturas["encuestas"]) == (
        clientes["zanelli"],
        None,
        emision,
        "0101",
        "CONTADO",
        _L12_ENCUESTAS,
        D("590.00"),
        "AMBIENTAL/IGA",
        servicio,
        None,
    )
    assert ficha(facturas["credito"])[4:] == (
        "CREDITO",
        None,
        total,
        "AMBIENTAL/IGA",
        servicio,
        "1 2026-02-20 1038.00",
    )
    # La NC tipo 13 conserva su importe y recibe el cronograma de su PDF.
    assert ficha(reprogramacion)[4:] == (
        None,
        None,
        D("0.00"),
        "AMBIENTAL/IGA",
        servicio,
        "1 2026-03-20 1038.00",
    )
    sql_motivo = "SELECT Motivo FROM notascredito WHERE IdComprobanteNC = :c"
    assert _valor(db, sql_motivo, c=anulacion) == _L12_MOTIVO_PDF
    # La detracción de la factura que pasa a 0101 sigue pendiente (se revisa en el lote 14).
    sql_detraccion = "SELECT Estado, MontoDetraccion FROM detracciones WHERE IdComprobante = :c"
    detraccion = db.execute(text(sql_detraccion), {"c": facturas["encuestas"]}).one()
    assert tuple(detraccion) == ("PENDIENTE", D("71.00"))

    # Ningún saldo se mueve y los depósitos siguen aplicados igual.
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]
    aplicaciones = db.execute(
        text(
            "SELECT IdDepositoBancario, IdComprobante, MontoAplicado FROM pagosfactura "
            "WHERE IdDepositoBancario IN :d ORDER BY IdPagoFactura"
        ).bindparams(bindparam("d", expanding=True)),
        {"d": list(lote["abonos"].values())},
    ).tuples()
    assert list(aplicaciones.all()) == [
        (lote["abonos"]["pagada"], facturas["pagada"], total - 142),
        (lote["abonos"]["reasignada"], facturas["reasignada"], total - 142),
    ]

    propuesta = "PAC/PROPUESTA_TECNICA"
    entregables = [
        ("fusionada", "SOCIAL/MONITOREO", "PAC/SOCIOAMBIENTAL"),
        ("topografia", propuesta, "PAC/LEVANTAMIENTO_TOPOGRAFICO"),
        ("reasignada", propuesta, pac),
        ("cvssm", propuesta, pac),
    ]
    cuotas = [
        ("fusionada", "2026-02-15"),
        ("credito", "2026-02-20"),
        ("reprogramacion", "2026-03-20"),
    ]
    copiada = f"direccion {direcciones['copiada']} (cliente {cvll})"
    bitacora = _bitacora(db, "037")
    assert bitacora == [
        ("H-33", f"cliente {ise}", "NombreEmpresa", _L12_RAZON_ANTES, _L12_RAZON_SUNAT),
        (
            "H-12",
            f"direccion {direcciones['cvll']} (cliente {cvll})",
            "Direccion",
            _L12_DIR_ANTES,
            _L12_DIR_PDF,
        ),
        ("CATALOGO", "PAC/LEVANTAMIENTO_TOPOGRAFICO", "Nombre", None, "Levantamiento topográfico"),
        ("H-13", f"proyecto {p['tambillo']}", "Nombre", "TAMBILLO VIEJO", _L12_TAMBILLO),
        ("H-13", f"proyecto {p['pallar']}", "Nombre", "PALLAR VIEJO", _L12_PALLAR),
        ("H-13", f"proyecto {p['corral']}", "Nombre", "CORRAL VIEJO", _L12_CORRAL),
        ("H-13", f"proyecto {p['evap']}", "Nombre", "EVAP VIEJO", _L12_EVAP),
        ("H-13", f"proyecto {p['tambillo']}", "CodigoUbigeo", None, "15"),
        ("H-13", f"proyecto {p['pallar']}", "CodigoUbigeo", None, "080101"),
        ("H-13", f"proyecto {p['pallar']}", "CodigoUbigeo", None, "080108"),
        ("H-13", f"proyecto {p['corral']}", "CodigoUbigeo", None, "08"),
        ("H-13", f"proyecto {p['evap']}", "CodigoUbigeo", None, "150101"),
        ("H-13", r["fusionada"], "IdProyecto", str(p["matara"]), str(p["tambillo"])),
        ("H-13", f"proyecto {p['matara']}", "IdContratante", str(ise), None),
        ("H-13", f"proyecto {p['matara']}", "Nombre", "MATARA VIEJO", None),
        ("H-32", r["reasignada"], "IdContratante", str(cvll), str(cvssm)),
        (
            "H-32",
            r["reasignada"],
            "IdDireccion",
            str(direcciones["copiada"]),
            str(direcciones["cvssm"]),
        ),
        ("H-13", f"proyecto {p['corral']}", "IdContratante", str(cvll), None),
        ("H-32", copiada, "Activa", "1", "0"),
        *[
            ("CATALOGO", f"{r[k]} #1", "IdTipoEntregable", antes, despues)
            for k, antes, despues in entregables
        ],
        ("H-30", r["topografia"], "FechaEmision", "2026-01-15", "2026-01-14"),
        ("H-03", r["encuestas"], "TipoOperacion", "1001", "0101"),
        ("H-19", r["anulacion"], "Motivo", _L12_MOTIVO_ANTES, _L12_MOTIVO_PDF),
        ("H-19", f"{r['anulacion']} #1", "Descripcion", _L12_MOTIVO_ANTES, _L12_MOTIVO_PDF),
        ("H-29", f"{r['fusionada']} #1", "Descripcion", servicio, _L12_LITERAL),
        *[
            (
                "H-18",
                r[k],
                "CondicionPago",
                None,
                "CREDITO" if k in _L12_AL_CREDITO else "CONTADO",
            )
            for k in facturas
        ],
        *[
            ("H-18", f"{r[k]} cuota 1", "FechaVencimiento y Monto", None, f"{vence} 1038.00")
            for k, vence in cuotas
        ],
        ("H-31", r["topografia"], "Observacion", None, _L12_ADELANTO),
        ("H-31", r["encuestas"], "Observacion", None, _L12_ENCUESTAS),
    ]
    eventos = _eventos_037(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "cliente"), ("ACTUALIZAR", "direccion"), ("CREAR", "tipo_entregable")]
        + [("ACTUALIZAR", "proyecto")] * 4
        + [("ACTUALIZAR", "comprobante"), ("ELIMINAR", "proyecto")]  # fusión
        + [("ACTUALIZAR", "comprobante"), ("DESASOCIAR", "proyecto")]  # reasignación
        + [("ACTUALIZAR", "direccion")]
        + [("ACTUALIZAR", "comprobante")] * 4  # entregables
        + [("ACTUALIZAR", "comprobante")] * 4  # fecha, tipo de operación, motivo, descripción
        + [("ACTUALIZAR", "comprobante")] * 8  # condición de pago
        + [("ACTUALIZAR", "comprobante")] * 3  # cuotas
        + [("ACTUALIZAR", "comprobante")] * 2  # observaciones
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_037' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [
            ((json.loads(a) if a else None), (json.loads(d) if d else None)) for a, d in filas.all()
        ]

    assert auditorias("cliente", ise) == [
        ({"nombre_empresa": _L12_RAZON_ANTES}, {"nombre_empresa": _L12_RAZON_SUNAT})
    ]
    assert auditorias("direccion", direcciones["cvll"]) == [
        ({"direccion": _L12_DIR_ANTES}, {"direccion": _L12_DIR_PDF})
    ]
    assert auditorias("direccion", direcciones["copiada"]) == [
        ({"activa": True}, {"activa": False})
    ]
    assert auditorias("tipo_entregable", topografico) == [
        (
            None,
            {
                "id_linea_servicio": _id_linea(db, "PAC"),
                "codigo": "LEVANTAMIENTO_TOPOGRAFICO",
                "nombre": "Levantamiento topográfico",
            },
        )
    ]
    assert auditorias("proyecto", p["pallar"]) == [
        (
            {"nombre": "PALLAR VIEJO", "ubicaciones": []},
            {"nombre": _L12_PALLAR, "ubicaciones": ["080101", "080108"]},
        )
    ]
    assert auditorias("proyecto", p["matara"]) == [
        (
            {
                "nombre": "MATARA VIEJO",
                "id_linea_servicio": _id_linea(db, "PAC"),
                "clientes": [ise],
                "ubicaciones": [],
            },
            None,
        )
    ]
    assert auditorias("proyecto", p["corral"])[-1] == ({"id_cliente": cvll}, None)
    id_propuesta = f.entregable(db, "PAC", "PROPUESTA_TECNICA")
    assert auditorias("comprobante", facturas["reasignada"]) == [
        (
            {"id_cliente": cvll, "id_direccion": direcciones["copiada"]},
            {"id_cliente": cvssm, "id_direccion": direcciones["cvssm"]},
        ),
        (
            {"linea": 1, "id_tipo_entregable": id_propuesta},
            {"linea": 1, "id_tipo_entregable": f.entregable(db, "PAC", "GENERAL")},
        ),
        ({"condicion_pago": None}, {"condicion_pago": "CONTADO"}),
    ]
    assert auditorias("comprobante", facturas["fusionada"])[0] == (
        {"id_proyecto": p["matara"]},
        {"id_proyecto": p["tambillo"]},
    )
    assert auditorias("comprobante", facturas["topografia"])[:2] == [
        (
            {"linea": 1, "id_tipo_entregable": id_propuesta},
            {"linea": 1, "id_tipo_entregable": topografico},
        ),
        ({"fecha_emision": "2026-01-15"}, {"fecha_emision": "2026-01-14"}),
    ]
    assert auditorias("comprobante", facturas["encuestas"]) == [
        ({"tipo_operacion": "1001"}, {"tipo_operacion": "0101"}),
        ({"condicion_pago": None}, {"condicion_pago": "CONTADO"}),
        ({"observacion": None}, {"observacion": _L12_ENCUESTAS}),
    ]
    assert auditorias("comprobante", anulacion) == [
        (
            {"motivo": _L12_MOTIVO_ANTES, "linea": 1, "descripcion": _L12_MOTIVO_ANTES},
            {"motivo": _L12_MOTIVO_PDF, "linea": 1, "descripcion": _L12_MOTIVO_PDF},
        )
    ]
    assert auditorias("comprobante", reprogramacion) == [
        (
            {"cuotas": []},
            {"cuotas": [{"numero": 1, "vencimiento": "2026-03-20", "monto": "1038.00"}]},
        )
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "037", valores=lote["valores"])

    assert _bitacora(db, "037") == bitacora
    assert _eventos_037(db) == eventos
    assert _topografico_pac(db) == topografico
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]


def test_lote12_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Una factura de otro cliente con el número de una del lote, en un proyecto con el nombre
    # de uno del lote: sin los clientes del lote no se toca nada ni se crea el entregable.
    cliente = f.crear_cliente(db, nombre="CONS. VIAL OVENTENI")
    proyecto = f.crear_proyecto(db, cliente, nombre="TAMBILLO - AYACUCHO")
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    f.agregar_concepto(db, factura, orden=1, entregable=f.entregable(db, "PAC", "GENERAL"))
    n = _numero(db, factura)
    valores = {  # los RUC del lote son los reales: no existen en la base de pruebas
        "tmp_l12_comprobante": (
            f"  ('01', 'E001', {n}, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'LEVANTAMIENTO_TOPOGRAFICO')"
        ),
        "tmp_l12_descripcion": f"  ('01', 'E001', {n}, 1, 'SERVICIO DE PRUEBA', 'OTRA')",
        "tmp_l12_condicion": f"  ('E001', {n}, 'CONTADO')",
        "tmp_l12_observacion": f"  ('01', 'E001', {n}, 'OTRA')",
    }

    _reaplicar(db, "037", valores=valores)

    assert _bitacora(db, "037") == []
    assert _eventos_037(db) == []
    assert _topografico_pac(db) is None
    assert _razon_social(db, cliente) == "CONS. VIAL OVENTENI"
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyecto) == "TAMBILLO - AYACUCHO"
    fila = db.execute(
        text(
            "SELECT c.CondicionPago, c.Observacion, cc.Descripcion FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (None, None, "SERVICIO DE PRUEBA")


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("neto_del_cliente_distinto", "el facturado neto de un cliente no coincide"),
        ("razon_social_distinta", "no tiene la razón social anterior ni la nueva"),
        ("direccion_desconocida", "una dirección por corregir no se encontró"),
        ("direccion_no_principal", "no es la principal activa de su cliente"),
        ("entregable_con_otro_nombre", "ya existe con otro nombre o inactivo"),
        ("proyecto_desconocido", "algún proyecto no se encontró"),
        ("linea_distinta", "un proyecto no tiene la línea de servicio indicada"),
        ("proyecto_con_otro_cliente", "un proyecto del lote está vinculado a otros clientes"),
        ("otra_ubicacion", "un proyecto del lote ya tiene otra ubicación"),
        ("proyecto_con_contrato", "un proyecto del lote tiene contratos"),
        ("fusion_ambigua", "el proyecto por fusionar es ambiguo"),
        ("fusion_de_otra_linea", "o tiene otra línea de servicio"),
        ("fusion_con_otro_cliente", "el proyecto por fusionar tiene otros clientes"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("cliente_con_otro_comprobante", "tienen comprobantes que no figuran en el lote"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable indicado"),
        ("nota_de_otro_cliente", "no es de una factura del lote del mismo cliente"),
        ("reasignada_con_otra_direccion", "no tiene el cliente y la dirección anteriores"),
        ("reasignada_con_ajuste", "tiene contrato, adquirente, NC, ajustes, cuotas"),
        ("deposito_compartido", "paga comprobantes de otro cliente"),
        ("direccion_inactiva_en_uso", "la usan comprobantes que no se reasignan"),
        ("fecha_distinta", "la fecha de emisión de una factura no es la esperada"),
        ("fecha_despues_de_la_detraccion", "quedaría antes de la emisión"),
        ("tipo_operacion_distinto", "no tiene el tipo de operación anterior ni el nuevo"),
        ("tipo_operacion_sobre_el_minimo", "supera el mínimo de la detracción"),
        ("motivo_distinto", "no tiene el motivo anterior ni el nuevo"),
        ("descripcion_distinta", "no tiene la descripción anterior ni la nueva"),
        ("factura_sin_condicion", "no tiene su condición de pago en el lote"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_sin_credito", "una factura con cuotas no queda al crédito"),
        ("cuota_de_nota_sin_tipo_13", "una NC con cuotas no es de tipo 13"),
        ("cuota_mayor_al_total", "supera el total de su factura"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("observacion_distinta", "ya tiene otra observación"),
    ],
)
def test_lote12_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote12_de_prueba(db)
    valores = dict(lote["valores"])
    clientes, proyectos, direcciones = lote["clientes"], lote["proyectos"], lote["direcciones"]
    facturas, n, otro = lote["facturas"], lote["numeros"], lote["otro"]
    ise = clientes["ise"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def comprobante(id_comprobante: int, asignacion: str) -> None:
        sql = "UPDATE comprobantespago SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=id_comprobante)

    def linea_del_proyecto(nombre: str, linea: str) -> None:
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, linea),
            p=proyectos[nombre],
        )

    def direccion(asignacion: str) -> None:
        sql = "UPDATE contratantedirecciones SET {} WHERE IdDireccion = :d"
        ejecutar(sql.format(asignacion), d=direcciones["cvll"])

    if alterar == "falta_un_cliente":
        reemplazar("tmp_l12_cliente", f"'{_ruc(db, ise)}'", "'10000000001'")
    elif alterar == "neto_del_cliente_distinto":
        # CVLL: el neto actual no es el anterior alterado ni el nuevo (sin E001-313).
        ruc = _ruc(db, clientes["cvll"])
        reemplazar("tmp_l12_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "razon_social_distinta":
        ejecutar("UPDATE contratantes SET NombreEmpresa = 'OTRA' WHERE IdContratante = :c", c=ise)
    elif alterar == "direccion_desconocida":
        direccion("Direccion = 'OTRA'")
    elif alterar == "direccion_no_principal":
        direccion("EsPrincipal = 0")
    elif alterar == "entregable_con_otro_nombre":
        ejecutar(
            "INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo) "
            "VALUES (:l, 'LEVANTAMIENTO_TOPOGRAFICO', 'Topografía', 1)",
            l=_id_linea(db, "PAC"),
        )
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_l12_proyecto", "'TAMBILLO VIEJO'", "'OTRO'")
    elif alterar == "linea_distinta":
        linea_del_proyecto("tambillo", "AMBIENTAL")
    elif alterar == "proyecto_con_otro_cliente":
        _vincular(db, proyectos["tambillo"], otro)
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')",
            p=proyectos["tambillo"],
        )
    elif alterar == "proyecto_con_contrato":
        _contrato_principal(db, proyectos["pallar"], clientes["cvll"], "CT-1")
    elif alterar == "fusion_ambigua":
        f.crear_proyecto(db, ise, nombre="MATARA VIEJO")
    elif alterar == "fusion_de_otra_linea":
        linea_del_proyecto("matara", "AMBIENTAL")
    elif alterar == "fusion_con_otro_cliente":
        _vincular(db, proyectos["matara"], otro)
    elif alterar == "comprobante_inexistente":
        reemplazar(
            "tmp_l12_comprobante", f"('01', 'E001', {n['pagada']},", "('01', 'E001', 999999,"
        )
    elif alterar == "comprobante_en_otro_proyecto":
        comprobante(facturas["pagada"], f"IdProyecto = {f.crear_proyecto(db, ise)}")
    elif alterar == "cliente_con_otro_comprobante":
        # Una NC sin facturas, en otro proyecto: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=ise, id_proyecto=f.crear_proyecto(db, ise), codigo_sunat="07"
        )
    elif alterar == "entregable_desconocido":
        fila = f"('01', 'E001', {n['pagada']}, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', "
        reemplazar("tmp_l12_comprobante", fila + "'GENERAL'", fila + "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        ejecutar(
            "UPDATE comprobanteconceptos SET IdTipoEntregable = :e WHERE IdComprobante = :c",
            e=f.entregable(db, "PAC", "PROPUESTA_TECNICA"),
            c=facturas["pagada"],
        )
    elif alterar == "nota_de_otro_cliente":
        nota = f"('07', 'E001', {n['anulacion']}, "
        reemplazar("tmp_l12_comprobante", nota + "'ISE',", nota + "'CVLL',")
    elif alterar == "reasignada_con_otra_direccion":
        otra = f.crear_direccion(db, clientes["cvll"])
        comprobante(facturas["reasignada"], f"IdDireccion = {otra}")
    elif alterar == "reasignada_con_ajuste":
        f.crear_ajuste(db, facturas["reasignada"], monto=D("0.10"))
    elif alterar == "deposito_compartido":
        # El abono de la factura por reasignar también paga una factura que queda en CVLL.
        ejecutar(
            "UPDATE depositosbanco SET MontoTotalDepositado = MontoTotalDepositado + 1 "
            "WHERE IdDepositoBancario = :d",
            d=lote["abonos"]["reasignada"],
        )
        ejecutar(
            "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
            "VALUES (:d, :c, 1.00)",
            d=lote["abonos"]["reasignada"],
            c=facturas["topografia"],
        )
    elif alterar == "direccion_inactiva_en_uso":
        comprobante(facturas["topografia"], f"IdDireccion = {direcciones['copiada']}")
    elif alterar == "fecha_distinta":
        comprobante(facturas["topografia"], "FechaEmision = '2026-01-13'")
    elif alterar == "fecha_despues_de_la_detraccion":
        reemplazar("tmp_l12_fecha", "'2026-01-14')", "'2026-01-17')")
    elif alterar == "tipo_operacion_distinto":
        comprobante(facturas["encuestas"], "TipoOperacion = '0200'")
    elif alterar == "tipo_operacion_sobre_el_minimo":
        comprobante(facturas["credito"], "TipoOperacion = '1001'")
        reemplazar(
            "tmp_l12_tipo_operacion",
            f"('E001', {n['encuestas']},",
            f"('E001', {n['credito']},",
        )
    elif alterar == "motivo_distinto":
        ejecutar(
            "UPDATE notascredito SET Motivo = 'OTRO' WHERE IdComprobanteNC = :c",
            c=lote["anulacion"],
        )
    elif alterar == "descripcion_distinta":
        ejecutar(
            "UPDATE comprobanteconceptos SET Descripcion = 'OTRA' WHERE IdComprobante = :c",
            c=facturas["fusionada"],
        )
    elif alterar == "factura_sin_condicion":
        reemplazar("tmp_l12_condicion", f"  ('E001', {n['pagada']}, 'CONTADO'),\n", "")
    elif alterar == "condicion_distinta":
        comprobante(facturas["pagada"], "CondicionPago = 'CREDITO'")
    elif alterar == "cuota_sin_credito":
        fusionada = f"('E001', {n['fusionada']}, "
        reemplazar("tmp_l12_condicion", fusionada + "'CREDITO')", fusionada + "'CONTADO')")
    elif alterar == "cuota_de_nota_sin_tipo_13":
        _tipo_de_nota(db, lote["reprogramacion"], "10")
    elif alterar == "cuota_mayor_al_total":
        reemplazar("tmp_l12_cuota", "'2026-02-15', 1038.00)", "'2026-02-15', 1180.01)")
    elif alterar == "cuota_distinta":
        comprobante(facturas["fusionada"], "CondicionPago = 'CREDITO'")
        ejecutar(
            "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
            "VALUES (:c, 1, '2026-02-15', 1000.00)",
            c=facturas["fusionada"],
        )
    else:
        comprobante(facturas["encuestas"], "Observacion = 'OTRA'")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "037", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "037") == []
    assert _eventos_037(db) == []
    assert _topografico_pac(db) is None or alterar == "entregable_con_otro_nombre"
    sql_existe = "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_existe, p=proyectos["matara"]) == 1
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyectos["tambillo"]) == "TAMBILLO VIEJO"
    assert _cliente_y_direccion(db, facturas["reasignada"])[0] == clientes["cvll"]


# ----------------------------------------------------------------------------- 038

_L13_DIR_ANTES = "CAL. PADRE URRACA 111 LIMA-LIMA-SAN"
_L13_DIR_PDF = "CAL. PADRE URRACA 111 LIMA-LIMA-SAN MIGUEL"
_L13_COLQUEMARCA = "Colquemarca y Quiñota (prueba)"
_L13_CURSOS = "Cursos y capacitaciones virtuales (prueba)"
_L13_SST = "Servicios SST (prueba)"
_L13_ESPARTANAS = "Monitoreo ocupacional (prueba)"
_L13_MOTIVO_ANTES = "ANULACION DE OPERACION / FACTURA EMITA POR ERROR"
_L13_MOTIVO_PDF = "ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR"
_L13_LITERAL = "ESTUDIO DE IMPACTO AMBIENTAL (PRUEBA).ADELANTO DE 1ER. PAGO"
_L13_OBS_CREDITO = "1RO 35% - A LA FIRMA DEL CONTRATO"
_L13_OBS_CONTADO = "FORMA DE PAGO: CONTADO"
_L13_EIA = "Estudio de impacto ambiental"
_L13_CLIENTES = (
    "san_antonio",
    "quispe",
    "cursos",
    "bim",
    "epp",
    "contadores",
    "espartanas",
    "puente",
)


def _lote13_de_prueba(db: Session) -> dict[str, Any]:
    """Ocho clientes con la forma del lote 13. QUISPE: un proyecto PAC que pasa a AMBIENTAL con
    su ámbito, con una factura al crédito (entregable nuevo EIA, descripción y observación por
    completar). CURSOS: el proyecto de cursos (SST), con su curso pagado, la factura de BIM
    registrada por más que su PDF y anulada por su NC (con el motivo por corregir) y una factura
    de EPP que pasa a un proyecto SST nuevo. CONTADORES: un proyecto de cursos aparte, con filas
    heredadas de objetos de estudio, que se fusiona en el de cursos. ESPARTANAS: la dirección
    por completar y una factura en el proyecto de monitoreo de SAN ANTONIO (de 2017, sin nada
    que corregir), que pasa a un proyecto propio. PUENTE (otro lote): una factura sin condición
    anulada por una NC que la supera en 1.18 y otra al contado con su observación."""
    f.cargar_ubigeos(db)
    clientes = {k: f.crear_cliente(db) for k in _L13_CLIENTES}
    otro = f.crear_cliente(db)
    direccion = f.crear_direccion(
        db, clientes["espartanas"], direccion=_L13_DIR_ANTES, principal=True
    )
    proyectos = {
        "colquemarca": f.crear_proyecto(db, clientes["quispe"], nombre="COLQUEMARCA VIEJO"),
        "cursos": f.crear_proyecto(db, clientes["cursos"], nombre="CURSOS VIEJO"),
        "monitoreo": f.crear_proyecto(db, clientes["san_antonio"], nombre="MONITOREO OCUPACIONAL"),
        "contadores": f.crear_proyecto(db, clientes["contadores"], nombre="CURSO CONTADORES"),
        "puente": f.crear_proyecto(db, clientes["puente"], nombre="PUENTE (OTRO LOTE)"),
    }
    for cliente in ("bim", "epp"):
        _vincular(db, proyectos["cursos"], clientes[cliente])
    _vincular(db, proyectos["monitoreo"], clientes["espartanas"])
    for nombre, linea in (
        ("colquemarca", "PAC"),
        ("cursos", "SST"),
        ("monitoreo", "SST"),
        ("contadores", "SST"),
        ("puente", "VIAL"),
    ):
        db.execute(
            text("UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p"),
            {"l": _id_linea(db, linea), "p": proyectos[nombre]},
        )
    for id_fila, objeto, estado in ((990001, 1, "N"), (990002, 2, "S")):
        db.execute(
            text(
                "INSERT INTO bkproyectoxobjetoestudio "
                "(IdProyectoxObjectoEstudio, IdProyecto, IdObjetoEstudio, Estado) "
                "VALUES (:f, :p, :o, :e)"
            ),
            {"f": id_fila, "p": proyectos["contadores"], "o": objeto, "e": estado},
        )

    def comprobante(cliente: str, proyecto: str, **datos: Any) -> int:
        return f.crear_comprobante(
            db, id_cliente=clientes[cliente], id_proyecto=proyectos[proyecto], **datos
        )

    # En el orden de sus ID, que es el de la bitácora y la auditoría.
    facturas = {
        "san_antonio": comprobante("san_antonio", "monitoreo", fecha=date(2017, 6, 1)),
        "quispe": comprobante("quispe", "colquemarca"),
        "curso": comprobante("cursos", "cursos"),
        "bim": comprobante("bim", "cursos", valor_venta=D("350.00")),
        "epp": comprobante("epp", "cursos"),
        "contadores": comprobante("contadores", "contadores"),
        "espartanas": comprobante("espartanas", "monitoreo"),
        "anulada": comprobante("puente", "puente", valor_venta=D("1001.00")),
        "contado": comprobante("puente", "puente"),
    }
    notas = {
        "bim_nc": comprobante("bim", "cursos", codigo_sunat="07", valor_venta=D("296.61")),
        "nc48": comprobante("puente", "puente", codigo_sunat="07", valor_venta=D("1001.00")),
    }
    f.crear_nota_credito(
        db, id_nc=notas["bim_nc"], id_factura=facturas["bim"], motivo=_L13_MOTIVO_ANTES
    )
    f.crear_nota_credito(db, id_nc=notas["nc48"], id_factura=facturas["anulada"])
    for nota in notas.values():
        _tipo_de_nota(db, nota, "01")
    # La factura anulada quedó registrada por menos que su NC (como E001-182 y su NC E001-48).
    db.execute(
        text("UPDATE comprobantespago SET ValorVenta = 1000.00 WHERE IdComprobante = :c"),
        {"c": facturas["anulada"]},
    )

    tipos = {
        "pac": f.entregable(db, "PAC", "GENERAL"),
        "spci": f.entregable(db, "SST", "SPCI"),
        "epp": f.entregable(db, "SST", "EPP"),
        "sst": f.entregable(db, "SST", "GENERAL"),
        "monitoreo": f.entregable(db, "SST", "MONITOREO"),
        "vial": f.entregable(db, "VIAL", "GENERAL"),
        "curso": f.entregable(db, "CAPACITACION", "CURSO"),
    }
    for nombre, tipo in (
        ("san_antonio", "monitoreo"),
        ("quispe", "pac"),
        ("curso", "spci"),
        ("epp", "epp"),
        ("contadores", "sst"),
        ("espartanas", "sst"),
        ("contado", "vial"),
    ):
        f.agregar_concepto(db, facturas[nombre], orden=1, entregable=tipos[tipo])
    f.agregar_concepto(
        db, facturas["bim"], orden=1, valor_unitario=D("350.00"), entregable=tipos["spci"]
    )
    f.agregar_concepto(db, facturas["anulada"], orden=1, entregable=tipos["vial"])
    f.agregar_concepto(
        db,
        notas["bim_nc"],
        orden=1,
        descripcion=_L13_MOTIVO_ANTES,
        valor_unitario=D("296.61"),
        entregable=tipos["spci"],
    )
    f.agregar_concepto(
        db, notas["nc48"], orden=1, valor_unitario=D("1001.00"), entregable=tipos["vial"]
    )

    for nombre in ("bim", "anulada"):
        f.crear_detraccion(db, facturas[nombre], estado="NO_APLICA")
    f.crear_detraccion(db, facturas["curso"])
    total = _total(db, facturas["curso"])  # S/ 1,180.00
    abono = f.registrar_pago(db, facturas["curso"], monto=total - 142, fecha=date(2026, 1, 20))

    n = {k: _numero(db, v) for k, v in {**facturas, **notas}.items()}
    ruc = {k: _ruc(db, v) for k, v in clientes.items()}
    netos = {"bim": ("63.00", "0.00"), "puente": ("1178.82", "1180.00")}

    def fila(codigo: str, clave: str, cliente: str, casos: str, antes: str, despues: str) -> str:
        la, ea = antes.split("/")
        ln, en = despues.split("/")
        datos = f"'{cliente}', {casos}, '{la}', '{ea}', '{ln}', '{en}'"
        return f"  ('{codigo}', 'E001', {n[clave]}, {datos})"

    sst, curso = "SST/GENERAL", "CAPACITACION/CURSO"
    valores = {
        "tmp_l13_cliente": ",\n".join(
            f"  ('{k.upper()}', '{ruc[k]}', {netos.get(k, ('1180.00',) * 2)[0]}, "
            f"{netos.get(k, ('1180.00',) * 2)[1]})"
            for k in _L13_CLIENTES
        ),
        "tmp_l13_direccion_texto": f"  ('ESPARTANAS', '{_L13_DIR_ANTES}', '{_L13_DIR_PDF}')",
        "tmp_l13_proyecto": (
            f"  (1, 'QUISPE', 'COLQUEMARCA VIEJO', '{_L13_COLQUEMARCA}', 'PAC', 'AMBIENTAL', "
            "NULL, 1180.00),\n"
            f"  (2, 'CURSOS', 'CURSOS VIEJO', '{_L13_CURSOS}', 'SST', 'CAPACITACION', NULL, "
            "2360.00),\n"
            f"  (3, 'EPP', NULL, '{_L13_SST}', NULL, 'SST', NULL, 1180.00),\n"
            f"  (4, 'ESPARTANAS', NULL, '{_L13_ESPARTANAS}', NULL, 'SST', NULL, 1180.00),\n"
            "  (5, 'SAN_ANTONIO', 'MONITOREO OCUPACIONAL', 'MONITOREO OCUPACIONAL', 'SST', "
            "'SST', NULL, 1180.00),\n"
            "  (6, 'CONTADORES', 'CURSO CONTADORES', 'CURSO CONTADORES', 'SST', 'SST', 2, NULL)"
        ),
        "tmp_l13_ubicacion": "  (1, '080101'),\n  (1, '080108')",
        "tmp_l13_objeto": "  (6, 1, 'N'),\n  (6, 2, 'S')",
        "tmp_l13_comprobante": ",\n".join(
            [
                fila("01", "san_antonio", "SAN_ANTONIO", "5, 5", "SST/MONITOREO", "SST/MONITOREO"),
                fila("01", "quispe", "QUISPE", "1, 1", "PAC/GENERAL", "AMBIENTAL/EIA"),
                fila("01", "curso", "CURSOS", "2, 2", "SST/SPCI", curso),
                fila("01", "bim", "BIM", "2, 2", "SST/SPCI", curso),
                fila("01", "epp", "EPP", "2, 3", "SST/EPP", "SST/EPP"),
                fila("01", "contadores", "CONTADORES", "6, 2", sst, curso),
                fila("01", "espartanas", "ESPARTANAS", "5, 4", sst, "SST/MONITOREO"),
                fila("07", "bim_nc", "BIM", "2, 2", "SST/SPCI", curso),
            ]
        ),
        "tmp_l13_otro": (
            f"  ('01', 'E001', {n['anulada']}, 'PUENTE'),\n"
            f"  ('01', 'E001', {n['contado']}, 'PUENTE'),\n"
            f"  ('07', 'E001', {n['nc48']}, 'PUENTE')"
        ),
        "tmp_l13_importe": (
            f"  ('07', 'E001', {n['nc48']}, 1001.00, 1000.00, 1180.00, 1181.18, 1180.00, 'H-05'),\n"
            f"  ('01', 'E001', {n['bim']}, 350.00, 296.61, 350.00, NULL, NULL, 'H-35')"
        ),
        "tmp_l13_motivo": f"  ('E001', {n['bim_nc']}, '{_L13_MOTIVO_ANTES}', '{_L13_MOTIVO_PDF}')",
        "tmp_l13_descripcion": (
            f"  ('01', 'E001', {n['quispe']}, 1, 'SERVICIO DE PRUEBA', '{_L13_LITERAL}')"
        ),
        "tmp_l13_condicion": ",\n".join(
            f"  ('E001', {n[k]}, {condicion})"
            for k, condicion in (
                ("quispe", "'CREDITO'"),
                ("curso", "'CONTADO'"),
                ("bim", "'CONTADO'"),
                ("epp", "'CONTADO'"),
                ("contadores", "'CONTADO'"),
                ("espartanas", "'CONTADO'"),
                ("anulada", "NULL"),
                ("contado", "'CONTADO'"),
            )
        ),
        "tmp_l13_cuota": f"  ('E001', {n['quispe']}, 1, '2026-02-15', 1038.00)",
        "tmp_l13_observacion": (
            f"  ('01', 'E001', {n['quispe']}, '{_L13_OBS_CREDITO}'),\n"
            f"  ('01', 'E001', {n['contado']}, '{_L13_OBS_CONTADO}')"
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "otro": otro,
        "direccion": direccion,
        "proyectos": proyectos,
        "facturas": facturas,
        "notas": notas,
        "tipos": tipos,
        "numeros": n,
        "abono": abono,
        "total": total,
    }


def _eventos_038(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_038' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _eia(db: Session) -> int | None:
    sql = (
        "SELECT MIN(e.IdTipoEntregable) FROM cat_tipo_entregable e "
        "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
        "WHERE l.Codigo = 'AMBIENTAL' AND e.Codigo = 'EIA'"
    )
    valor = _valor(db, sql)
    return None if valor is None else int(valor)


def test_lote13_cubre_los_comprobantes_pendientes_sin_mover_ningun_saldo(db: Session) -> None:
    lote = _lote13_de_prueba(db)
    clientes, p, facturas, notas = (
        lote["clientes"],
        lote["proyectos"],
        lote["facturas"],
        lote["notas"],
    )
    n, tipos, total = lote["numeros"], lote["tipos"], lote["total"]
    r = {k: f"01-E001-{n[k]}" for k in facturas}
    r.update({k: f"07-E001-{n[k]}" for k in notas})
    cobranza_antes = {k: _cobranza(db, v) for k, v in facturas.items()}
    assert [cobranza_antes[k][1] for k in ("curso", "bim", "anulada")] == [
        "PAGADA",
        "ANULADA",
        "ANULADA",
    ]
    assert _eia(db) is None

    _reaplicar(db, "038", valores=lote["valores"])

    # La dirección principal de ESPARTANAS con el texto de su PDF.
    sql_direccion = "SELECT Direccion FROM contratantedirecciones WHERE IdDireccion = :d"
    assert _valor(db, sql_direccion, d=lote["direccion"]) == _L13_DIR_PDF

    # El tipo de entregable nuevo del catálogo de AMBIENTAL.
    eia = _eia(db)
    assert eia is not None
    sql_tipo = "SELECT Nombre, Activo FROM cat_tipo_entregable WHERE IdTipoEntregable = :e"
    assert tuple(db.execute(text(sql_tipo), {"e": eia}).one()) == (_L13_EIA, 1)

    def nuevo(nombre: str) -> int:
        return int(_valor(db, "SELECT IdProyecto FROM proyectos WHERE Nombre = :n", n=nombre))

    sst, espartanas = nuevo(_L13_SST), nuevo(_L13_ESPARTANAS)

    def proyecto(id_proyecto: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT p.Nombre, l.Codigo, (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY "
                "u.CodigoUbigeo) FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) "
                "FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto), "
                "(SELECT GROUP_CONCAT(c.IdComprobante ORDER BY c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) "
                "FROM proyectos p "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio "
                "WHERE p.IdProyecto = :p"
            ),
            {"p": id_proyecto},
        ).one()
        return tuple(fila)

    def ids(*valores: int) -> str:
        return ",".join(str(x) for x in sorted(valores))

    # El proyecto de cursos pasa a CAPACITACION con el curso de CONTADORES (su proyecto se
    # fusiona y se elimina con sus filas heredadas); la factura de EPP pasa al proyecto SST
    # nuevo y la de ESPARTANAS al suyo. Cada proyecto queda con los clientes de sus
    # comprobantes; el de monitoreo conserva solo la factura de 2017.
    assert proyecto(p["colquemarca"]) == (
        _L13_COLQUEMARCA,
        "AMBIENTAL",
        "080101,080108",
        str(clientes["quispe"]),
        str(facturas["quispe"]),
    )
    assert proyecto(p["cursos"]) == (
        _L13_CURSOS,
        "CAPACITACION",
        None,
        ids(clientes["cursos"], clientes["bim"], clientes["contadores"]),
        ids(facturas["curso"], facturas["bim"], facturas["contadores"], notas["bim_nc"]),
    )
    assert proyecto(sst) == (_L13_SST, "SST", None, str(clientes["epp"]), str(facturas["epp"]))
    assert proyecto(espartanas) == (
        _L13_ESPARTANAS,
        "SST",
        None,
        str(clientes["espartanas"]),
        str(facturas["espartanas"]),
    )
    assert proyecto(p["monitoreo"]) == (
        "MONITOREO OCUPACIONAL",
        "SST",
        None,
        str(clientes["san_antonio"]),
        str(facturas["san_antonio"]),
    )
    sql_existe = "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_existe, p=p["contadores"]) == 0
    sql_filas = "SELECT COUNT(*) FROM bkproyectoxobjetoestudio WHERE IdProyecto = :p"
    assert _valor(db, sql_filas, p=p["contadores"]) == 0
    assert all(_contratos_del_proyecto(db, x) == 0 for x in (*p.values(), sst, espartanas))

    def ficha(id_comprobante: int) -> tuple[Any, ...]:
        fila = db.execute(
            text(
                "SELECT c.CondicionPago, c.Observacion, c.ValorVenta, c.Total, "
                "(SELECT GROUP_CONCAT(CONCAT(l.Codigo, '/', e.Codigo)) "
                "FROM comprobanteconceptos cc "
                "JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(CONCAT(cc.ValorUnitario, ' ', cc.Descripcion)) "
                "FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante), "
                "(SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ' ', q.FechaVencimiento, ' ', "
                "q.Monto)) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) "
                "FROM comprobantespago c WHERE c.IdComprobante = :c"
            ),
            {"c": id_comprobante},
        ).one()
        return tuple(fila)

    servicio = "1000.000000 SERVICIO DE PRUEBA"
    assert ficha(facturas["quispe"]) == (
        "CREDITO",
        _L13_OBS_CREDITO,
        D("1000.00"),
        total,
        "AMBIENTAL/EIA",
        f"1000.000000 {_L13_LITERAL}",
        "1 2026-02-15 1038.00",
    )
    # BIM: la factura por el importe de su PDF, anulada entera por su NC con el motivo literal.
    assert ficha(facturas["bim"]) == (
        "CONTADO",
        None,
        D("296.61"),
        D("350.00"),
        "CAPACITACION/CURSO",
        "296.610000 SERVICIO DE PRUEBA",
        None,
    )
    assert ficha(notas["bim_nc"])[3:6] == (
        D("350.00"),
        "CAPACITACION/CURSO",
        f"296.610000 {_L13_MOTIVO_PDF}",
    )
    sql_motivo = "SELECT Motivo FROM notascredito WHERE IdComprobanteNC = :c"
    assert _valor(db, sql_motivo, c=notas["bim_nc"]) == _L13_MOTIVO_PDF
    # PUENTE: la NC por el total de la factura que anula, que sigue sin condición de pago.
    assert ficha(notas["nc48"])[2:4] == (D("1000.00"), total)
    sql_monto = "SELECT MontoAfectado FROM notacredito_referencia WHERE IdComprobanteNC = :c"
    assert _valor(db, sql_monto, c=notas["nc48"]) == total
    assert ficha(facturas["anulada"])[:2] == (None, None)
    assert ficha(facturas["contado"])[:2] == ("CONTADO", _L13_OBS_CONTADO)
    assert ficha(facturas["epp"])[:6] == ("CONTADO", None, D("1000.00"), total, "SST/EPP", servicio)
    assert ficha(facturas["san_antonio"]) == (
        None,
        None,
        D("1000.00"),
        total,
        "SST/MONITOREO",
        servicio,
        None,
    )

    # Ningún saldo se mueve y el depósito sigue aplicado igual.
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]
    aplicaciones = db.execute(
        text("SELECT IdComprobante, MontoAplicado FROM pagosfactura WHERE IdDepositoBancario = :d"),
        {"d": lote["abono"]},
    ).tuples()
    assert list(aplicaciones.all()) == [(facturas["curso"], total - 142)]

    c = {k: str(v) for k, v in clientes.items()}
    contadores = f"proyecto {p['contadores']}"
    entregables = [
        ("quispe", "PAC/GENERAL", "AMBIENTAL/EIA"),
        ("curso", "SST/SPCI", "CAPACITACION/CURSO"),
        ("bim", "SST/SPCI", "CAPACITACION/CURSO"),
        ("contadores", "SST/GENERAL", "CAPACITACION/CURSO"),
        ("espartanas", "SST/GENERAL", "SST/MONITOREO"),
        ("bim_nc", "SST/SPCI", "CAPACITACION/CURSO"),
    ]
    condiciones = [
        ("quispe", "CREDITO"),
        *[(k, "CONTADO") for k in ("curso", "bim", "epp", "contadores", "espartanas", "contado")],
    ]
    bitacora = _bitacora(db, "038")
    assert bitacora == [
        (
            "H-12",
            f"direccion {lote['direccion']} (cliente {c['espartanas']})",
            "Direccion",
            _L13_DIR_ANTES,
            _L13_DIR_PDF,
        ),
        ("CATALOGO", "AMBIENTAL/EIA", "Nombre", None, _L13_EIA),
        ("H-05", r["nc48"], "MontoAfectado", "1181.18", "1180.00"),
        ("H-35", r["bim"], "ValorVenta", "350.00", "296.61"),
        ("H-05", r["nc48"], "ValorVenta", "1001.00", "1000.00"),
        ("H-35", f"{r['bim']} #1", "ValorUnitario", "350.000000", "296.610000"),
        ("H-05", f"{r['nc48']} #1", "ValorUnitario", "1001.000000", "1000.000000"),
        ("H-13", f"proyecto {p['colquemarca']}", "Nombre", "COLQUEMARCA VIEJO", _L13_COLQUEMARCA),
        ("H-13", f"proyecto {p['cursos']}", "Nombre", "CURSOS VIEJO", _L13_CURSOS),
        ("H-13", f"proyecto {p['colquemarca']}", "IdLineaServicio", "PAC", "AMBIENTAL"),
        ("H-13", f"proyecto {p['cursos']}", "IdLineaServicio", "SST", "CAPACITACION"),
        ("H-13", f"proyecto {p['colquemarca']}", "CodigoUbigeo", None, "080101"),
        ("H-13", f"proyecto {p['colquemarca']}", "CodigoUbigeo", None, "080108"),
        ("H-13", f"proyecto {sst}", "Nombre", None, _L13_SST),
        ("H-13", f"proyecto {espartanas}", "Nombre", None, _L13_ESPARTANAS),
        ("H-13", f"proyecto {sst}", "IdLineaServicio", None, "SST"),
        ("H-13", f"proyecto {espartanas}", "IdLineaServicio", None, "SST"),
        ("H-13", f"proyecto {sst}", "IdContratante", None, c["epp"]),
        ("H-13", f"proyecto {espartanas}", "IdContratante", None, c["espartanas"]),
        ("H-13", f"proyecto {p['cursos']}", "IdContratante", None, c["contadores"]),
        ("H-13", r["epp"], "IdProyecto", str(p["cursos"]), str(sst)),
        ("H-13", r["contadores"], "IdProyecto", str(p["contadores"]), str(p["cursos"])),
        ("H-13", r["espartanas"], "IdProyecto", str(p["monitoreo"]), str(espartanas)),
        (
            "H-13",
            f"{contadores} objeto 1",
            "fila",
            "IdProyectoxObjectoEstudio=990001; IdObjetoEstudio=1; Estado=N",
            None,
        ),
        (
            "H-13",
            f"{contadores} objeto 2",
            "fila",
            "IdProyectoxObjectoEstudio=990002; IdObjetoEstudio=2; Estado=S",
            None,
        ),
        ("H-13", contadores, "IdContratante", c["contadores"], None),
        ("H-13", contadores, "Nombre", "CURSO CONTADORES", None),
        ("H-13", f"proyecto {p['cursos']}", "IdContratante", c["epp"], None),
        ("H-13", f"proyecto {p['monitoreo']}", "IdContratante", c["espartanas"], None),
        *[
            ("CATALOGO", f"{r[k]} #1", "IdTipoEntregable", antes, despues)
            for k, antes, despues in entregables
        ],
        ("H-19", r["bim_nc"], "Motivo", _L13_MOTIVO_ANTES, _L13_MOTIVO_PDF),
        ("H-19", f"{r['bim_nc']} #1", "Descripcion", _L13_MOTIVO_ANTES, _L13_MOTIVO_PDF),
        ("H-29", f"{r['quispe']} #1", "Descripcion", "SERVICIO DE PRUEBA", _L13_LITERAL),
        *[("H-18", r[k], "CondicionPago", None, condicion) for k, condicion in condiciones],
        ("H-18", f"{r['quispe']} cuota 1", "FechaVencimiento y Monto", None, "2026-02-15 1038.00"),
        ("H-31", r["quispe"], "Observacion", None, _L13_OBS_CREDITO),
        ("H-31", r["contado"], "Observacion", None, _L13_OBS_CONTADO),
        # La factura de 2017, sin nada que corregir: revisada contra su PDF.
        ("REVISION", r["san_antonio"], "HipervinculoComprobante", None, None),
    ]
    eventos = _eventos_038(db)
    assert [e[:2] for e in eventos] == (
        [("ACTUALIZAR", "direccion"), ("CREAR", "tipo_entregable")]
        + [("ACTUALIZAR", "comprobante")] * 2  # importes
        + [("ACTUALIZAR", "proyecto")] * 2
        + [("CREAR", "proyecto")] * 2
        + [("ASOCIAR", "proyecto")]
        + [("ACTUALIZAR", "comprobante")] * 3  # cambio de proyecto
        + [("ELIMINAR", "proyecto"), ("DESASOCIAR", "proyecto"), ("DESASOCIAR", "proyecto")]
        + [("ACTUALIZAR", "comprobante")] * 6  # entregables
        + [("ACTUALIZAR", "comprobante")] * 2  # motivo y descripción
        + [("ACTUALIZAR", "comprobante")] * 7  # condición de pago
        + [("ACTUALIZAR", "comprobante")] * 3  # cuota y observaciones
    )

    def auditorias(entidad: str, id_entidad: int) -> list[tuple[Any, Any]]:
        filas = db.execute(
            text(
                "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_038' "
                "AND Entidad = :e AND IdEntidad = :i ORDER BY IdEvento"
            ),
            {"e": entidad, "i": str(id_entidad)},
        ).tuples()
        return [
            ((json.loads(a) if a else None), (json.loads(d) if d else None)) for a, d in filas.all()
        ]

    linea = {k: _id_linea(db, k) for k in ("PAC", "SST", "AMBIENTAL", "CAPACITACION")}
    assert auditorias("direccion", lote["direccion"]) == [
        ({"direccion": _L13_DIR_ANTES}, {"direccion": _L13_DIR_PDF})
    ]
    assert auditorias("tipo_entregable", eia) == [
        (None, {"id_linea_servicio": linea["AMBIENTAL"], "codigo": "EIA", "nombre": _L13_EIA})
    ]
    assert auditorias("comprobante", facturas["bim"]) == [
        (
            {
                "valor_venta": "350.00",
                "total": "413.00",
                "linea": 1,
                "valor_unitario": "350.000000",
            },
            {
                "valor_venta": "296.61",
                "total": "350.00",
                "linea": 1,
                "valor_unitario": "296.610000",
            },
        ),
        (
            {"linea": 1, "id_tipo_entregable": tipos["spci"]},
            {"linea": 1, "id_tipo_entregable": tipos["curso"]},
        ),
        ({"condicion_pago": None}, {"condicion_pago": "CONTADO"}),
    ]
    assert auditorias("comprobante", notas["nc48"]) == [
        (
            {
                "valor_venta": "1001.00",
                "total": "1181.18",
                "facturas": [{"id_factura": facturas["anulada"], "monto_afectado": "1181.18"}],
                "linea": 1,
                "valor_unitario": "1001.000000",
            },
            {
                "valor_venta": "1000.00",
                "total": "1180.00",
                "facturas": [{"id_factura": facturas["anulada"], "monto_afectado": "1180.00"}],
                "linea": 1,
                "valor_unitario": "1000.000000",
            },
        )
    ]
    assert auditorias("comprobante", notas["bim_nc"])[1] == (
        {"motivo": _L13_MOTIVO_ANTES, "linea": 1, "descripcion": _L13_MOTIVO_ANTES},
        {"motivo": _L13_MOTIVO_PDF, "linea": 1, "descripcion": _L13_MOTIVO_PDF},
    )
    assert auditorias("comprobante", facturas["quispe"]) == [
        ({"linea": 1, "id_tipo_entregable": tipos["pac"]}, {"linea": 1, "id_tipo_entregable": eia}),
        (
            {"linea": 1, "descripcion": "SERVICIO DE PRUEBA"},
            {"linea": 1, "descripcion": _L13_LITERAL},
        ),
        ({"condicion_pago": None}, {"condicion_pago": "CREDITO"}),
        (
            {"cuotas": []},
            {"cuotas": [{"numero": 1, "vencimiento": "2026-02-15", "monto": "1038.00"}]},
        ),
        ({"observacion": None}, {"observacion": _L13_OBS_CREDITO}),
    ]
    assert auditorias("comprobante", facturas["epp"]) == [
        ({"id_proyecto": p["cursos"]}, {"id_proyecto": sst}),
        ({"condicion_pago": None}, {"condicion_pago": "CONTADO"}),
    ]
    assert auditorias("proyecto", p["colquemarca"]) == [
        (
            {"nombre": "COLQUEMARCA VIEJO", "id_linea_servicio": linea["PAC"], "ubicaciones": []},
            {
                "nombre": _L13_COLQUEMARCA,
                "id_linea_servicio": linea["AMBIENTAL"],
                "ubicaciones": ["080101", "080108"],
            },
        )
    ]
    assert auditorias("proyecto", p["cursos"]) == [
        (
            {"nombre": "CURSOS VIEJO", "id_linea_servicio": linea["SST"]},
            {"nombre": _L13_CURSOS, "id_linea_servicio": linea["CAPACITACION"]},
        ),
        (None, {"id_cliente": clientes["contadores"]}),
        ({"id_cliente": clientes["epp"]}, None),
    ]
    assert auditorias("proyecto", sst) == [
        (
            None,
            {
                "nombre": _L13_SST,
                "id_linea_servicio": linea["SST"],
                "clientes": [clientes["epp"]],
                "ubicaciones": [],
            },
        )
    ]
    assert auditorias("proyecto", p["contadores"]) == [
        (
            {
                "nombre": "CURSO CONTADORES",
                "id_linea_servicio": linea["SST"],
                "clientes": [clientes["contadores"]],
                "ubicaciones": [],
            },
            None,
        )
    ]
    assert auditorias("proyecto", p["monitoreo"]) == [
        ({"id_cliente": clientes["espartanas"]}, None)
    ]

    # Idempotente: una segunda ejecución no cambia nada ni deja más rastros.
    _reaplicar(db, "038", valores=lote["valores"])

    assert _bitacora(db, "038") == bitacora
    assert _eventos_038(db) == eventos
    assert _eia(db) == eia
    assert nuevo(_L13_SST) == sst
    for nombre, id_factura in facturas.items():
        assert _cobranza(db, id_factura) == cobranza_antes[nombre]


def test_lote13_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Una factura de otro cliente con el número de una del lote, en un proyecto con el nombre
    # de uno del lote: sin los clientes del lote no se toca nada ni se crea el entregable.
    cliente = f.crear_cliente(db, nombre="CURSOS VIRTUALES S.A.C.")
    nombre = "GESTION DE SEGURIDAD Y SALUD EN EL TRABAJO"
    proyecto = f.crear_proyecto(db, cliente, nombre=nombre)
    factura = f.crear_comprobante(db, id_cliente=cliente, id_proyecto=proyecto)
    f.agregar_concepto(db, factura, orden=1, entregable=f.entregable(db, "SST", "SPCI"))
    n = _numero(db, factura)
    valores = {  # los RUC del lote son los reales: no existen en la base de pruebas
        "tmp_l13_comprobante": (
            f"  ('01', 'E001', {n}, 'BOZA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO')"
        ),
        "tmp_l13_descripcion": f"  ('01', 'E001', {n}, 1, 'SERVICIO DE PRUEBA', 'OTRA')",
        "tmp_l13_condicion": f"  ('E001', {n}, 'CONTADO')",
        "tmp_l13_observacion": f"  ('01', 'E001', {n}, 'OTRA')",
    }

    _reaplicar(db, "038", valores=valores)

    assert _bitacora(db, "038") == []
    assert _eventos_038(db) == []
    assert _eia(db) is None
    sql_proyecto = "SELECT Nombre, IdLineaServicio FROM proyectos WHERE IdProyecto = :p"
    assert tuple(db.execute(text(sql_proyecto), {"p": proyecto}).one()) == (nombre, None)
    fila = db.execute(
        text(
            "SELECT c.IdProyecto, c.CondicionPago, c.Observacion, cc.Descripcion, "
            "cc.IdTipoEntregable FROM comprobantespago c "
            "JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante "
            "WHERE c.IdComprobante = :c"
        ),
        {"c": factura},
    ).one()
    assert tuple(fila) == (
        proyecto,
        None,
        None,
        "SERVICIO DE PRUEBA",
        f.entregable(db, "SST", "SPCI"),
    )


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("neto_del_cliente_distinto", "el facturado neto de un cliente no coincide"),
        ("direccion_desconocida", "una dirección por corregir no se encontró"),
        ("direccion_no_principal", "no es la principal activa de su cliente"),
        ("entregable_con_otro_nombre", "ya existe con otro nombre o inactivo"),
        ("proyecto_desconocido", "algún proyecto no se encontró"),
        ("proyecto_ambiguo", "o el nombre es ambiguo"),
        ("linea_distinta", "no tiene la línea de servicio anterior ni la nueva"),
        ("proyecto_con_contrato", "un proyecto del lote tiene contratos"),
        ("otra_ubicacion", "un proyecto del lote ya tiene otra ubicación"),
        ("cliente_sin_comprobantes", "tiene un cliente vinculado sin comprobantes en él"),
        ("fusion_con_otro_cliente", "el proyecto por fusionar tiene otros clientes"),
        ("fila_heredada_distinta", "filas heredadas de objetos de estudio no esperadas"),
        ("falta_fila_heredada", "le faltan filas heredadas de objetos de estudio"),
        ("comprobante_inexistente", "algún comprobante del lote no existe"),
        ("comprobante_en_otro_proyecto", "no está en el proyecto de su caso"),
        ("proyecto_con_otro_comprobante", "tienen comprobantes que no figuran en el lote"),
        ("entregable_desconocido", "un tipo de entregable indicado no existe"),
        ("entregable_distinto", "no tiene el entregable indicado"),
        ("otro_inexistente", "algún documento de otro lote no existe"),
        ("otro_de_otro_cliente", "algún comprobante del lote es de otro cliente"),
        ("nota_de_otro_caso", "no es de una factura del lote del mismo cliente y proyecto"),
        ("importe_distinto", "no tiene el valor de venta anterior ni el nuevo"),
        ("nota_que_no_anula_su_factura", "la NC por corregir no anula entera su factura"),
        ("factura_con_nota_de_otro_tipo", "no queda anulada entera por sus NC"),
        ("motivo_distinto", "no tiene el motivo anterior ni el nuevo"),
        ("descripcion_distinta", "no tiene la descripción anterior ni la nueva"),
        ("factura_sin_condicion", "no tiene su condición de pago en el lote"),
        ("condicion_distinta", "ya tiene otra condición de pago"),
        ("cuota_sin_credito", "una factura con cuotas no queda al crédito"),
        ("cuota_mayor_al_total", "supera el total de su factura"),
        ("cuota_distinta", "ya tiene otras cuotas"),
        ("observacion_distinta", "ya tiene otra observación"),
    ],
)
def test_lote13_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote13_de_prueba(db)
    valores = dict(lote["valores"])
    clientes, proyectos, facturas, notas = (
        lote["clientes"],
        lote["proyectos"],
        lote["facturas"],
        lote["notas"],
    )
    n, otro = lote["numeros"], lote["otro"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def comprobante(id_comprobante: int, asignacion: str) -> None:
        sql = "UPDATE comprobantespago SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=id_comprobante)

    def linea(id_comprobante: int, asignacion: str) -> None:
        sql = "UPDATE comprobanteconceptos SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=id_comprobante)

    if alterar == "falta_un_cliente":
        reemplazar("tmp_l13_cliente", f"'{_ruc(db, clientes['quispe'])}'", "'10000000001'")
    elif alterar == "neto_del_cliente_distinto":
        # PUENTE: el neto actual no es el anterior alterado ni el nuevo.
        ruc = _ruc(db, clientes["puente"])
        reemplazar("tmp_l13_cliente", f"'{ruc}', ", f"'{ruc}', 1 + ")
    elif alterar == "direccion_desconocida":
        ejecutar(
            "UPDATE contratantedirecciones SET Direccion = 'OTRA' WHERE IdDireccion = :d",
            d=lote["direccion"],
        )
    elif alterar == "direccion_no_principal":
        ejecutar(
            "UPDATE contratantedirecciones SET EsPrincipal = 0 WHERE IdDireccion = :d",
            d=lote["direccion"],
        )
    elif alterar == "entregable_con_otro_nombre":
        ejecutar(
            "INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo) "
            "VALUES (:l, 'EIA', 'Otro', 1)",
            l=_id_linea(db, "AMBIENTAL"),
        )
    elif alterar == "proyecto_desconocido":
        reemplazar("tmp_l13_proyecto", "'COLQUEMARCA VIEJO'", "'OTRO'")
    elif alterar == "proyecto_ambiguo":
        f.crear_proyecto(db, clientes["quispe"], nombre="COLQUEMARCA VIEJO")
    elif alterar == "linea_distinta":
        ejecutar(
            "UPDATE proyectos SET IdLineaServicio = :l WHERE IdProyecto = :p",
            l=_id_linea(db, "VIAL"),
            p=proyectos["colquemarca"],
        )
    elif alterar == "proyecto_con_contrato":
        _contrato_principal(db, proyectos["colquemarca"], clientes["quispe"], "CT-1")
    elif alterar == "otra_ubicacion":
        ejecutar(
            "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '150101')",
            p=proyectos["colquemarca"],
        )
    elif alterar == "cliente_sin_comprobantes":
        _vincular(db, proyectos["cursos"], otro)
    elif alterar == "fusion_con_otro_cliente":
        # Con un comprobante (una NC sin facturas): no es un vínculo sin comprobantes.
        _vincular(db, proyectos["contadores"], otro)
        f.crear_comprobante(
            db, id_cliente=otro, id_proyecto=proyectos["contadores"], codigo_sunat="07"
        )
    elif alterar == "fila_heredada_distinta":
        ejecutar(
            "UPDATE bkproyectoxobjetoestudio SET Estado = 'N' "
            "WHERE IdProyectoxObjectoEstudio = 990002"
        )
    elif alterar == "falta_fila_heredada":
        ejecutar("DELETE FROM bkproyectoxobjetoestudio WHERE IdProyectoxObjectoEstudio = 990002")
    elif alterar == "comprobante_inexistente":
        reemplazar("tmp_l13_comprobante", f"('01', 'E001', {n['curso']},", "('01', 'E001', 999999,")
    elif alterar == "comprobante_en_otro_proyecto":
        # La NC de BIM (su factura sigue en el proyecto de cursos).
        otro_proyecto = f.crear_proyecto(db, clientes["bim"])
        comprobante(notas["bim_nc"], f"IdProyecto = {otro_proyecto}")
    elif alterar == "proyecto_con_otro_comprobante":
        # Una NC sin facturas: no cambia el facturado neto del cliente.
        f.crear_comprobante(
            db, id_cliente=clientes["cursos"], id_proyecto=proyectos["cursos"], codigo_sunat="07"
        )
    elif alterar == "entregable_desconocido":
        fila = f"('01', 'E001', {n['curso']}, 'CURSOS', 2, 2, 'SST', 'SPCI', 'CAPACITACION', "
        reemplazar("tmp_l13_comprobante", fila + "'CURSO'", fila + "'NO_EXISTE'")
    elif alterar == "entregable_distinto":
        linea(facturas["curso"], f"IdTipoEntregable = {lote['tipos']['epp']}")
    elif alterar == "otro_inexistente":
        reemplazar("tmp_l13_otro", f"('01', 'E001', {n['contado']},", "('01', 'E001', 999999,")
    elif alterar == "otro_de_otro_cliente":
        reemplazar("tmp_l13_otro", f"{n['contado']}, 'PUENTE')", f"{n['contado']}, 'BIM')")
    elif alterar == "nota_de_otro_caso":
        nota = f"('07', 'E001', {n['bim_nc']}, 'BIM', 2, "
        reemplazar("tmp_l13_comprobante", nota + "2,", nota + "3,")
    elif alterar == "importe_distinto":
        linea(notas["nc48"], "ValorUnitario = 999.00")
    elif alterar == "nota_que_no_anula_su_factura":
        reemplazar("tmp_l13_importe", "1181.18, 1180.00, 'H-05'", "1181.18, 1179.00, 'H-05'")
    elif alterar == "factura_con_nota_de_otro_tipo":
        _tipo_de_nota(db, notas["bim_nc"], "10")
    elif alterar == "motivo_distinto":
        ejecutar(
            "UPDATE notascredito SET Motivo = 'OTRO' WHERE IdComprobanteNC = :c",
            c=notas["bim_nc"],
        )
    elif alterar == "descripcion_distinta":
        linea(facturas["quispe"], "Descripcion = 'OTRA'")
    elif alterar == "factura_sin_condicion":
        reemplazar("tmp_l13_condicion", f"  ('E001', {n['curso']}, 'CONTADO'),\n", "")
    elif alterar == "condicion_distinta":
        comprobante(facturas["curso"], "CondicionPago = 'CREDITO'")
    elif alterar == "cuota_sin_credito":
        quispe = f"('E001', {n['quispe']}, "
        reemplazar("tmp_l13_condicion", quispe + "'CREDITO')", quispe + "'CONTADO')")
    elif alterar == "cuota_mayor_al_total":
        reemplazar("tmp_l13_cuota", "'2026-02-15', 1038.00)", "'2026-02-15', 1180.01)")
    elif alterar == "cuota_distinta":
        comprobante(facturas["quispe"], "CondicionPago = 'CREDITO'")
        ejecutar(
            "INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto) "
            "VALUES (:c, 1, '2026-02-15', 1000.00)",
            c=facturas["quispe"],
        )
    else:
        comprobante(facturas["contado"], "Observacion = 'OTRA'")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "038", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "038") == []
    assert _eventos_038(db) == []
    assert _eia(db) is None or alterar == "entregable_con_otro_nombre"
    sql_existe = "SELECT COUNT(*) FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_existe, p=proyectos["contadores"]) == 1
    sql_nombre = "SELECT Nombre FROM proyectos WHERE IdProyecto = :p"
    assert _valor(db, sql_nombre, p=proyectos["colquemarca"]) == "COLQUEMARCA VIEJO"
    sql_proyecto = "SELECT IdProyecto FROM comprobantespago WHERE IdComprobante = :c"
    assert _valor(db, sql_proyecto, c=facturas["epp"]) == proyectos["cursos"]


# ----------------------------------------------------------------------------- 039

_L14_ANULADA = "Factura anulada: la detracción no aplica (migración histórica, H-02)."
_L14_MENOR = "Monto menor a S/ 700 (prueba)."
_L14_COMPRA = "La constancia era de una compra de GM (prueba)."
_L14_CODIGO = "La constancia consigna el código 027 (prueba)."
_L14_POR_GM = "Constancia pagada por GM (prueba)."
_L14_CUENTA = f"{_L14_ANULADA} Cuenta del BN mal digitada (prueba)."
_L14_VACIA = (None,) * 7  # constancia, fecha, monto, depositado, depositante, porcentaje y código


def _detraccion_l14(db: Session, id_factura: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT Estado, NumeroConstancia, FechaDetraccion, MontoDetraccion, MontoDepositado, "
            "DepositadoPor, PorcentajeDetraccion, CodigoBienServicio, Observacion "
            "FROM detracciones WHERE IdComprobante = :c"
        ),
        {"c": id_factura},
    ).one_or_none()
    return () if fila is None else tuple(fila)


def _id_detraccion(db: Session, id_factura: int) -> int:
    sql = "SELECT IdDetraccion FROM detracciones WHERE IdComprobante = :c"
    return int(_valor(db, sql, c=id_factura))


def _tipo_operacion(db: Session, id_factura: int) -> str | None:
    sql = "SELECT TipoOperacion FROM comprobantespago WHERE IdComprobante = :c"
    valor = _valor(db, sql, c=id_factura)
    return None if valor is None else str(valor)


def _lote14_de_prueba(db: Session) -> dict[str, Any]:
    """Tres clientes con la forma del lote 14. Registradas sin depositante ni código: pagadas
    por el neto (una con céntimos en su constancia), por el total (autodetracción) o por el neto
    con la constancia pagada por GM (queda sin depositante). Pendientes que no superan el mínimo
    y que el cliente pagó completas (una con la constancia de una compra de GM). Una no ubicada
    y un curso (sin detracción) anulados, y una anulada con su observación."""
    clientes = {clave: f.crear_cliente(db) for clave in ("a", "b", "c")}

    def factura(cliente: str, valor: str = "1000.00") -> int:
        return f.crear_comprobante(db, id_cliente=clientes[cliente], valor_venta=D(valor))

    facturas = {
        "centimos": factura("a"),
        "cliente": factura("a"),
        "gm": factura("b"),
        "pendiente": factura("b"),
        "chica": factura("b", "500.00"),
        "compra": factura("c", "50.00"),
        "anulada": factura("c"),
        "curso": factura("c", "300.00"),
        "anulada_obs": factura("c"),
    }
    notas = {}
    for clave in ("anulada", "curso", "anulada_obs"):
        valor = "300.00" if clave == "curso" else "1000.00"
        notas[clave] = f.crear_comprobante(
            db, id_cliente=clientes["c"], codigo_sunat="07", valor_venta=D(valor)
        )
        f.crear_nota_credito(db, id_nc=notas[clave], id_factura=facturas[clave])
    ajena = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, ajena, constancia="CONST-Z1")
    _sin_depositante_ni_codigo(db, ajena)

    for clave, constancia in (
        ("centimos", "CONST-A1"),
        ("cliente", "CONST-A2"),
        ("gm", "CONST-B1"),
        ("pendiente", "CONST-B2"),
    ):
        f.crear_detraccion(db, facturas[clave], constancia=constancia)
        _sin_depositante_ni_codigo(db, facturas[clave])
    f.crear_detraccion(db, facturas["chica"], estado="PENDIENTE", monto=D("71.00"))
    f.crear_detraccion(db, facturas["compra"], estado="PENDIENTE", monto=D("7.00"))
    f.crear_detraccion(db, facturas["anulada"], estado="NO_UBICADA")
    f.crear_detraccion(db, facturas["anulada_obs"], estado="NO_APLICA")

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    ejecutar(
        "UPDATE detracciones SET NumeroConstancia = 'CONST-C1', FechaDetraccion = '2026-01-20' "
        "WHERE IdComprobante = :c",
        c=facturas["compra"],
    )
    ejecutar(
        "UPDATE detracciones SET Observacion = :o WHERE IdComprobante = :c",
        o=_L14_ANULADA,
        c=facturas["anulada_obs"],
    )
    for clave, tipo in (("chica", "0101"), ("compra", "1001")):
        ejecutar(
            "UPDATE comprobantespago SET TipoOperacion = :t WHERE IdComprobante = :c",
            t=tipo,
            c=facturas[clave],
        )

    total = _total(db, facturas["centimos"])  # 1180.00, igual en las de S/ 1,000 de valor
    neto = total - D("142.00")
    for clave, monto in (
        ("centimos", neto),
        ("cliente", neto),
        ("gm", total),
        ("pendiente", neto),
        ("chica", _total(db, facturas["chica"])),
        ("compra", _total(db, facturas["compra"])),
    ):
        f.registrar_pago(db, facturas[clave], monto=monto, fecha=date(2026, 1, 20))
    f.registrar_pago(db, ajena, monto=neto, fecha=date(2026, 1, 20))

    n = {clave: _numero(db, id_factura) for clave, id_factura in facturas.items()}
    ruc = {clave: _ruc(db, id_cliente) for clave, id_cliente in clientes.items()}

    def registrada(clave: str, cliente: str, constancia: str, nuevo: str, por: str) -> str:
        return (
            f"  ('E001', {n[clave]}, '{ruc[cliente]}', '{constancia}', '2026-01-16', 142.00, "
            f"142.00, {nuevo}, {por})"
        )

    valores = {
        "tmp_l14_no_aplica": ",\n".join(
            [
                f"  ('E001', {n['chica']}, '{ruc['b']}', 'PENDIENTE', NULL, NULL, 71.00, 12.00, "
                f"'022', '0101', '0101', NULL, '{_L14_MENOR}')",
                f"  ('E001', {n['compra']}, '{ruc['c']}', 'PENDIENTE', 'CONST-C1', '2026-01-20', "
                f"7.00, 12.00, '022', '1001', '0101', NULL, '{_L14_COMPRA}')",
                f"  ('E001', {n['anulada']}, '{ruc['c']}', 'NO_UBICADA', NULL, NULL, 142.00, "
                f"12.00, '022', NULL, NULL, NULL, '{_L14_ANULADA}')",
            ]
        ),
        "tmp_l14_sin_fila": f"  ('E001', {n['curso']}, '{ruc['c']}')",
        "tmp_l14_registrada": ",\n".join(
            [
                registrada("centimos", "a", "CONST-A1", "142.36", "'CLIENTE', NULL, '022'"),
                registrada("cliente", "a", "CONST-A2", "142.00", "'CLIENTE', NULL, '037'"),
                registrada("gm", "b", "CONST-B1", "142.00", "'PROVEEDOR', NULL, '022'"),
                registrada("pendiente", "b", "CONST-B2", "142.00", "NULL, NULL, '022'"),
            ]
        ),
        "tmp_l14_observacion": ",\n".join(
            [
                f"  ('E001', {n['cliente']}, '{ruc['a']}', 'H-37', NULL, '{_L14_CODIGO}')",
                f"  ('E001', {n['pendiente']}, '{ruc['b']}', 'H-21', NULL, '{_L14_POR_GM}')",
                f"  ('E001', {n['anulada_obs']}, '{ruc['c']}', 'H-37', '{_L14_ANULADA}', "
                f"'{_L14_CUENTA}')",
            ]
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "facturas": facturas,
        "notas": notas,
        "ajena": ajena,
        "numeros": n,
        "rucs": ruc,
    }


def _eventos_039(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_039' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def test_lote14_depura_y_completa_las_detracciones_y_solo_mueve_los_centimos(
    db: Session,
) -> None:
    lote = _lote14_de_prueba(db)
    facturas, n = lote["facturas"], lote["numeros"]
    ids = [*facturas.values(), lote["ajena"]]
    antes = {i: _cobranza(db, i) for i in ids}
    ajena = _detraccion_l14(db, lote["ajena"])

    _reaplicar(db, "039", valores=lote["valores"])

    # «No aplica» (H-36): sin constancia, fecha, monto, porcentaje ni código.
    assert _detraccion_l14(db, facturas["chica"]) == ("NO_APLICA", *_L14_VACIA, _L14_MENOR)
    assert _detraccion_l14(db, facturas["compra"]) == ("NO_APLICA", *_L14_VACIA, _L14_COMPRA)
    assert _detraccion_l14(db, facturas["anulada"]) == ("NO_APLICA", *_L14_VACIA, _L14_ANULADA)
    assert _tipo_operacion(db, facturas["compra"]) == "0101"
    assert _tipo_operacion(db, facturas["chica"]) == "0101"
    # H-02: el curso anulado recibe su detracción.
    assert _detraccion_l14(db, facturas["curso"]) == ("NO_APLICA", *_L14_VACIA, _L14_ANULADA)
    # H-21: depositante, código y céntimos de la constancia; H-37: observaciones.
    deposito = date(2026, 1, 16)
    assert _detraccion_l14(db, facturas["centimos"]) == (
        "REGISTRADA", "CONST-A1", deposito, D("142.00"), D("142.36"), "CLIENTE", D("12.00"),
        "022", None,
    )  # fmt: skip
    assert _detraccion_l14(db, facturas["cliente"]) == (
        "REGISTRADA", "CONST-A2", deposito, D("142.00"), D("142.00"), "CLIENTE", D("12.00"),
        "037", _L14_CODIGO,
    )  # fmt: skip
    assert _detraccion_l14(db, facturas["gm"]) == (
        "REGISTRADA", "CONST-B1", deposito, D("142.00"), D("142.00"), "PROVEEDOR", D("12.00"),
        "022", None,
    )  # fmt: skip
    assert _detraccion_l14(db, facturas["pendiente"]) == (
        "REGISTRADA", "CONST-B2", deposito, D("142.00"), D("142.00"), None, D("12.00"), "022",
        _L14_POR_GM,
    )  # fmt: skip
    assert _detraccion_l14(db, facturas["anulada_obs"]) == ("NO_APLICA", *_L14_VACIA, _L14_CUENTA)
    assert _detraccion_l14(db, lote["ajena"]) == ajena

    # Solo cambia el saldo de la factura con céntimos en su constancia.
    despues = {i: _cobranza(db, i) for i in ids}
    assert [i for i in ids if despues[i][:2] != antes[i][:2]] == [facturas["centimos"]]
    assert antes[facturas["centimos"]][:2] == (D("0.00"), "PAGADA")
    assert despues[facturas["centimos"]][:2] == (D("-0.36"), "SOBREPAGADA")
    # Las que pasan a «no aplica» dejan de tener detracción a cargo de alguien (era GM, por
    # cercanía de lo pagado); el descuento sigue en cero.
    for clave in ("chica", "compra"):
        assert antes[facturas[clave]][2:] == ("PROVEEDOR", D("0.00"))
        assert despues[facturas[clave]][2:] == (None, D("0.00"))

    def r(clave: str) -> str:
        return f"01-E001-{n[clave]}"

    bitacora = [
        ("H-36", r("chica"), "Estado", "PENDIENTE", "NO_APLICA"),
        ("H-36", r("chica"), "MontoDetraccion", "71.00", None),
        ("H-36", r("chica"), "PorcentajeDetraccion", "12.00", None),
        ("H-36", r("chica"), "CodigoBienServicio", "022", None),
        ("H-36", r("chica"), "Observacion", None, _L14_MENOR),
        ("H-36", r("compra"), "Estado", "PENDIENTE", "NO_APLICA"),
        ("H-36", r("compra"), "NumeroConstancia", "CONST-C1", None),
        ("H-36", r("compra"), "FechaDetraccion", "2026-01-20", None),
        ("H-36", r("compra"), "MontoDetraccion", "7.00", None),
        ("H-36", r("compra"), "PorcentajeDetraccion", "12.00", None),
        ("H-36", r("compra"), "CodigoBienServicio", "022", None),
        ("H-36", r("compra"), "Observacion", None, _L14_COMPRA),
        ("H-36", r("anulada"), "Estado", "NO_UBICADA", "NO_APLICA"),
        ("H-36", r("anulada"), "MontoDetraccion", "142.00", None),
        ("H-36", r("anulada"), "PorcentajeDetraccion", "12.00", None),
        ("H-36", r("anulada"), "CodigoBienServicio", "022", None),
        ("H-36", r("anulada"), "Observacion", None, _L14_ANULADA),
        ("H-03", r("compra"), "TipoOperacion", "1001", "0101"),
        ("H-21", r("centimos"), "DepositadoPor", None, "CLIENTE"),
        ("H-21", r("centimos"), "CodigoBienServicio", None, "022"),
        ("H-21", r("centimos"), "MontoDepositado", "142.00", "142.36"),
        ("H-21", r("cliente"), "DepositadoPor", None, "CLIENTE"),
        ("H-21", r("cliente"), "CodigoBienServicio", None, "037"),
        ("H-21", r("gm"), "DepositadoPor", None, "PROVEEDOR"),
        ("H-21", r("gm"), "CodigoBienServicio", None, "022"),
        ("H-21", r("pendiente"), "CodigoBienServicio", None, "022"),
        ("H-37", r("cliente"), "Observacion", None, _L14_CODIGO),
        ("H-21", r("pendiente"), "Observacion", None, _L14_POR_GM),
        ("H-37", r("anulada_obs"), "Observacion", _L14_ANULADA, _L14_CUENTA),
        ("H-02", r("curso"), "Estado", None, "NO_APLICA"),
    ]
    assert _bitacora(db, "039") == bitacora

    def d(clave: str) -> str:
        return str(_id_detraccion(db, facturas[clave]))

    eventos = [
        ("ACTUALIZAR", "detraccion", d("chica")),
        ("ACTUALIZAR", "detraccion", d("compra")),
        ("ACTUALIZAR", "detraccion", d("anulada")),
        ("ACTUALIZAR", "comprobante", str(facturas["compra"])),
        ("ACTUALIZAR", "detraccion", d("centimos")),
        ("ACTUALIZAR", "detraccion", d("cliente")),
        ("ACTUALIZAR", "detraccion", d("gm")),
        ("ACTUALIZAR", "detraccion", d("pendiente")),
        ("ACTUALIZAR", "detraccion", d("anulada_obs")),
        ("CREAR", "detraccion", d("curso")),
    ]
    assert _eventos_039(db) == eventos
    # Mismo formato que la API: solo los campos que cambian, con montos y fechas como texto.
    cambio = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_039' "
            "AND Entidad = 'detraccion' AND IdEntidad = :i"
        ),
        {"i": d("centimos")},
    ).one()
    assert json.loads(cambio.Antes) == {
        "depositado_por": None,
        "codigo_bien_servicio": None,
        "monto_depositado": "142.00",
    }
    assert json.loads(cambio.Despues) == {
        "depositado_por": "CLIENTE",
        "codigo_bien_servicio": "022",
        "monto_depositado": "142.36",
    }
    creado = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_039' "
            "AND Accion = 'CREAR'"
        )
    ).one()
    assert creado.Antes is None
    assert json.loads(creado.Despues) == {
        "id_comprobante": facturas["curso"],
        "estado": "NO_APLICA",
        "observacion": _L14_ANULADA,
    }

    # Idempotente: la segunda vez no cambia nada ni repite la bitácora o la auditoría.
    fotos = {i: _detraccion_l14(db, i) for i in ids}
    _reaplicar(db, "039", valores=lote["valores"])
    assert _bitacora(db, "039") == bitacora
    assert _eventos_039(db) == eventos
    assert {i: _detraccion_l14(db, i) for i in ids} == fotos
    assert {i: _cobranza(db, i) for i in ids} == despues


def test_lote14_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Una registrada sin depositante ni código de otro cliente con el número de una del lote.
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, factura, constancia="CONST-X1")
    _sin_depositante_ni_codigo(db, factura)
    antes = _detraccion_l14(db, factura)
    n = _numero(db, factura)
    valores = {  # los RUC del lote son los reales: no existen en la base de pruebas
        "tmp_l14_registrada": (
            f"  ('E001', {n}, '20570763564', 'CONST-X1', '2026-01-16', 142.00, 142.00, 142.36, "
            "'CLIENTE', NULL, '022')"
        ),
        "tmp_l14_observacion": f"  ('E001', {n}, '20570763564', 'H-37', NULL, 'OTRA')",
    }

    _reaplicar(db, "039", valores=valores)

    assert _bitacora(db, "039") == []
    assert _eventos_039(db) == []
    assert _detraccion_l14(db, factura) == antes


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("factura_de_otro_cliente", "no existe o es de otro cliente"),
        ("observacion_sin_detraccion", "por registrar no tiene detracción"),
        ("no_aplica_con_otro_monto", "no tiene los datos del diagnóstico"),
        ("no_aplica_conciliada", "está conciliada con el extracto del BN"),
        ("no_aplica_sobre_el_minimo", "no está anulada y supera el mínimo"),
        ("api_descuenta_la_detraccion", "la API descuenta la detracción"),
        ("tipo_de_operacion_distinto", "no tiene el tipo de operación anterior ni el nuevo"),
        ("curso_con_otra_detraccion", "no está anulada o ya tiene otra detracción"),
        ("registrada_con_otra_constancia", "no tiene la constancia, la fecha o el monto"),
        ("registrada_con_otro_depositante", "otro depositado, otro depositante u otro código"),
        ("depositado_fuera_de_centimos", "difiere de la detracción en S/ 1 o más"),
        ("depositante_que_la_api_no_deduce", "no es el que la API deduce de lo pagado"),
        ("codigo_sin_tasa", "no tiene en par_tasa la tasa de su detracción"),
        ("observacion_distinta", "ya tiene otra observación"),
    ],
)
def test_lote14_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote14_de_prueba(db)
    valores = dict(lote["valores"])
    facturas, n, ruc = lote["facturas"], lote["numeros"], lote["rucs"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def detraccion(clave: str, asignacion: str) -> None:
        sql = "UPDATE detracciones SET {} WHERE IdComprobante = :c"
        ejecutar(sql.format(asignacion), c=facturas[clave])

    if alterar == "falta_un_cliente":
        reemplazar("tmp_l14_sin_fila", f"'{ruc['c']}'", "'10000000001'")
    elif alterar == "factura_de_otro_cliente":
        reemplazar(
            "tmp_l14_registrada", f"{n['centimos']}, '{ruc['a']}'", f"{n['centimos']}, '{ruc['b']}'"
        )
    elif alterar == "observacion_sin_detraccion":
        valores["tmp_l14_observacion"] += (
            f",\n  ('E001', {n['curso']}, '{ruc['c']}', 'H-37', NULL, 'X')"
        )
    elif alterar == "no_aplica_con_otro_monto":
        detraccion("chica", "MontoDetraccion = 70.00")
    elif alterar == "no_aplica_conciliada":
        id_usuario, _ = f.crear_usuario(db)
        ejecutar(
            "INSERT INTO tes_movimiento_detraccion (NumeroConstancia, FechaDeposito, Monto, "
            "Estado, IdDetraccion, ImportadoPor) VALUES ('CONST-C1', '2026-01-20', 7, "
            "'CONCILIADO', :d, :u)",
            d=_id_detraccion(db, facturas["compra"]),
            u=id_usuario,
        )
    elif alterar == "no_aplica_sobre_el_minimo":
        ejecutar("UPDATE par_parametro SET Valor = 500 WHERE Codigo = 'DETRACCION_MONTO_MINIMO'")
    elif alterar == "api_descuenta_la_detraccion":
        # Pagó el neto: la API descuenta la detracción y pasarla a «no aplica» subiría el saldo.
        ejecutar(
            "UPDATE pagosfactura SET MontoAplicado = 519.00 WHERE IdComprobante = :c",
            c=facturas["chica"],
        )
    elif alterar == "tipo_de_operacion_distinto":
        ejecutar(
            "UPDATE comprobantespago SET TipoOperacion = '0112' WHERE IdComprobante = :c",
            c=facturas["compra"],
        )
    elif alterar == "curso_con_otra_detraccion":
        f.crear_detraccion(db, facturas["curso"], estado="NO_APLICA")
    elif alterar == "registrada_con_otra_constancia":
        detraccion("cliente", "NumeroConstancia = 'OTRA'")
    elif alterar == "registrada_con_otro_depositante":
        detraccion("cliente", "DepositadoPor = 'PROVEEDOR'")
    elif alterar == "depositado_fuera_de_centimos":
        reemplazar("tmp_l14_registrada", "142.00, 142.36,", "142.00, 143.36,")
    elif alterar == "depositante_que_la_api_no_deduce":
        reemplazar("tmp_l14_registrada", "'PROVEEDOR', NULL,", "'CLIENTE', NULL,")
    elif alterar == "codigo_sin_tasa":
        reemplazar("tmp_l14_registrada", "'037')", "'099')")
    else:
        detraccion("pendiente", "Observacion = 'OTRA'")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "039", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "039") == []
    assert _eventos_039(db) == []
    assert _detraccion_l14(db, facturas["curso"])[1:] in ((), (*_L14_VACIA, None))
    assert _detraccion_l14(db, facturas["centimos"])[4:6] == (D("142.00"), None)
    assert _tipo_operacion(db, facturas["compra"]) in ("1001", "0112")


# ----------------------------------------------------------------------------- 040

_L15_BCP, _L15_BBVA = 1, 2
_L15_EECC = "https://drive.google.com/file/d/eecc-bbva-febrero-prueba/view"
_L15_VOUCHER = "https://drive.google.com/file/d/abono-unico-prueba/view"
_L15_UNICO = "Abono único (prueba)."
_L15_GLOSA = "Glosa del EECC (prueba)."
_L15_CUENTAS = {
    "BCP": ("191-2408553-0-17", "00219100240855301758"),
    "BBVA": ("0011-0108-0100040023-82", "01110800010004002382"),
    "BN": ("00-012-026633", None),
}


def _deposito_l15(
    db: Session,
    banco: int,
    fecha: str,
    monto: str,
    *pagos: tuple[int, str],
    voucher: str | None = None,
) -> int:
    """Depósito histórico (sin cuenta, canal ni operación) aplicado a una o más facturas."""
    id_deposito = f.crear_deposito_historico(
        db, monto=D(monto), fecha=date.fromisoformat(fecha), banco=banco
    )
    db.execute(
        text("UPDATE depositosbanco SET HipervinculoVoucher = :v WHERE IdDepositoBancario = :d"),
        {"v": voucher, "d": id_deposito},
    )
    for id_factura, aplicado in pagos:
        db.execute(
            text(
                "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
                "VALUES (:d, :c, :m)"
            ),
            {"d": id_deposito, "c": id_factura, "m": D(aplicado)},
        )
    return id_deposito


def _deposito_l15_datos(db: Session, id_deposito: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT FechaAbono, MontoTotalDepositado, NumeroOperacion, HipervinculoVoucher, "
            "Observacion, IdCuentaEmpresa FROM depositosbanco WHERE IdDepositoBancario = :d"
        ),
        {"d": id_deposito},
    ).one_or_none()
    return () if fila is None else tuple(fila)


def _pagos_l15(db: Session, id_factura: int) -> list[tuple[int, Decimal]]:
    filas = db.execute(
        text(
            "SELECT IdDepositoBancario, MontoAplicado FROM pagosfactura "
            "WHERE IdComprobante = :c ORDER BY IdDepositoBancario"
        ),
        {"c": id_factura},
    ).tuples()
    return [(int(d), Decimal(m)) for d, m in filas.all()]


def _id_pago(db: Session, id_deposito: int, id_factura: int) -> int:
    sql = (
        "SELECT IdPagoFactura FROM pagosfactura "
        "WHERE IdDepositoBancario = :d AND IdComprobante = :c"
    )
    return int(_valor(db, sql, d=id_deposito, c=id_factura))


def _saldos_l15(db: Session, facturas: dict[str, int]) -> dict[str, Decimal]:
    return {
        clave: saldos.cobranzas(db, ids=[id_factura])[0].saldo.saldo
        for clave, id_factura in facturas.items()
    }


def _eventos_040(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_040' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _lote15a_de_prueba(db: Session) -> dict[str, Any]:
    """Tres clientes con la forma del lote 15A (facturas de S/ 1,180.00 con detracción de
    S/ 142.00 depositada por el cliente: neto S/ 1,038.00).
    A: un abono truncado (S/ 1,037.00) que toma el enlace del EECC del mes de otro depósito, un
    depósito que solo recibe su operación (su factura, los céntimos de la constancia) y uno del
    BCP con la fecha errada.
    B: un abono único registrado como dos depósitos del mismo día (S/ 1,627.00 y S/ 590.95), que
    paga una factura y otra de S/ 590.00 sin detracción.
    C: un sobrepago que se reasigna dentro de su depósito, un reparto de céntimos, una factura sin
    pago y una autodetracción sin el pago de la detracción.
    Y un depósito de otro cliente, que solo recibe la cuenta de su banco."""
    clientes = {clave: f.crear_cliente(db) for clave in ("a", "b", "c")}

    def factura(cliente: str, valor: str = "1000.00", *, detraccion: bool = True) -> int:
        id_factura = f.crear_comprobante(db, id_cliente=clientes[cliente], valor_venta=D(valor))
        if detraccion:
            f.crear_detraccion(db, id_factura)
        return id_factura

    facturas = {
        "truncado": factura("a"),
        "centimos": factura("a"),
        "fecha": factura("a"),
        "unico": factura("b"),
        "chica": factura("b", "500.00", detraccion=False),
        "sobrepago": factura("c"),
        "falta": factura("c"),
        "reparto1": factura("c"),
        "reparto2": factura("c"),
        "sin_pago": factura("c"),
        "autodetraccion": factura("c"),
    }
    db.execute(
        text("UPDATE detracciones SET DepositadoPor = NULL WHERE IdComprobante = :c"),
        {"c": facturas["autodetraccion"]},
    )
    ajena = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, ajena)

    bcp, bbva, fa = _L15_BCP, _L15_BBVA, facturas
    depositos = {
        "truncado": _deposito_l15(db, bbva, "2026-02-02", "1037.00", (fa["truncado"], "1037.00")),
        "operacion": _deposito_l15(db, bbva, "2026-02-10", "1038.00", (fa["centimos"], "1038.00")),
        "fecha": _deposito_l15(db, bcp, "2026-03-25", "1038.00", (fa["fecha"], "1038.00")),
        "unico": _deposito_l15(db, bbva, "2026-02-05", "1627.00", (fa["unico"], "1627.00")),
        "duplicado": _deposito_l15(
            db, bbva, "2026-02-05", "590.95", (fa["chica"], "590.95"), voucher=_L15_VOUCHER
        ),
        "sobrepago": _deposito_l15(db, bbva, "2026-02-12", "1088.00", (fa["sobrepago"], "1088.00")),
        "falta": _deposito_l15(db, bbva, "2026-02-13", "988.00", (fa["falta"], "988.00")),
        "reparto": _deposito_l15(
            db,
            bcp,
            "2026-02-16",
            "2076.00",
            (fa["reparto1"], "1038.20"),
            (fa["reparto2"], "1037.80"),
        ),
        "autodetraccion": _deposito_l15(
            db, bbva, "2026-02-17", "1038.00", (fa["autodetraccion"], "1038.00"), voucher=_L15_EECC
        ),
        "ajeno": _deposito_l15(db, bcp, "2026-02-18", "1038.00", (ajena, "1038.00")),
    }

    n = {clave: _numero(db, id_factura) for clave, id_factura in facturas.items()}
    ruc = {clave: _ruc(db, id_cliente) for clave, id_cliente in clientes.items()}
    constancia = {
        clave: str(
            _valor(
                db,
                "SELECT NumeroConstancia FROM detracciones WHERE IdComprobante = :c",
                c=facturas[clave],
            )
        )
        for clave in ("centimos", "autodetraccion")
    }
    a, b, c = ruc["a"], ruc["b"], ruc["c"]
    valores = {
        "tmp_l15_cliente": f"  ('{a}', 'A'),\n  ('{b}', 'B'),\n  ('{c}', 'C')",
        "tmp_l15_deposito": ",\n".join(
            [
                f"  ('D1', 'H-10', 'CORREGIR', '{a}', 'BBVA', {n['truncado']}, '2026-02-02', "
                f"1037.00, '2026-02-02', 1038.00, 'A-1', '{_L15_EECC}', NULL, NULL)",
                f"  ('D2', 'H-09', 'CORREGIR', '{a}', 'BBVA', {n['centimos']}, '2026-02-10', "
                "1038.00, '2026-02-10', 1038.00, 'A-2', NULL, NULL, NULL)",
                f"  ('D3', 'H-34', 'CORREGIR', '{a}', 'BCP', {n['fecha']}, '2026-03-25', "
                "1038.00, '2026-02-25', 1038.00, 'A-3', NULL, NULL, NULL)",
                f"  ('D4', 'H-10', 'CORREGIR', '{b}', 'BBVA', {n['unico']}, '2026-02-05', "
                f"1627.00, '2026-02-05', 1628.00, 'B-1', '{_L15_VOUCHER}', '{_L15_UNICO}', NULL)",
                f"  ('D5', 'H-10', 'ELIMINAR', '{b}', 'BBVA', {n['chica']}, '2026-02-05', "
                "590.95, NULL, NULL, NULL, NULL, NULL, 'D4')",
                f"  ('D6', 'H-09', 'CORREGIR', '{c}', 'BBVA', {n['sobrepago']}, '2026-02-12', "
                "1088.00, '2026-02-12', 1088.00, 'C-1', NULL, NULL, NULL)",
                f"  ('D8', 'H-11', 'CORREGIR', '{c}', 'BCP', {n['reparto1']}, '2026-02-16', "
                "2076.00, '2026-02-16', 2076.00, NULL, NULL, NULL, NULL)",
                f"  ('N1', 'H-38', 'CREAR', '{c}', 'BBVA', {n['autodetraccion']}, NULL, NULL, "
                f"'2026-02-20', 142.00, 'C-6', '{_L15_EECC}', '{_L15_GLOSA}', NULL)",
                f"  ('N2', 'H-38', 'CREAR', '{c}', 'BBVA', {n['sin_pago']}, NULL, NULL, "
                f"'2026-02-27', 1038.00, 'C-5', '{_L15_EECC}', NULL, NULL)",
            ]
        ),
        "tmp_l15_aplicacion": ",\n".join(
            [
                f"  ('D1', {n['truncado']}, 'H-10', 1037.00, 1038.00)",
                f"  ('D4', {n['unico']}, 'H-10', 1627.00, 1038.00)",
                f"  ('D4', {n['chica']}, 'H-10', NULL, 590.00)",
                f"  ('D5', {n['chica']}, 'H-10', 590.95, NULL)",
                f"  ('D6', {n['sobrepago']}, 'H-10', 1088.00, 1038.00)",
                f"  ('D6', {n['falta']}, 'H-10', NULL, 50.00)",
                f"  ('D8', {n['reparto1']}, 'H-11', 1038.20, 1038.00)",
                f"  ('D8', {n['reparto2']}, 'H-11', 1037.80, 1038.00)",
                f"  ('N1', {n['autodetraccion']}, 'H-38', NULL, 142.00)",
                f"  ('N2', {n['sin_pago']}, 'H-38', NULL, 1038.00)",
            ]
        ),
        "tmp_l15_detraccion": ",\n".join(
            [
                f"  ('{a}', {n['centimos']}, 'H-21', '{constancia['centimos']}', 'CLIENTE', "
                "'CLIENTE', 142.00, 141.60)",
                f"  ('{c}', {n['autodetraccion']}, 'H-21', '{constancia['autodetraccion']}', "
                "NULL, 'PROVEEDOR', 142.00, 142.00)",
            ]
        ),
        "tmp_l15_saldo": ",\n".join(
            [
                f"  ('{a}', {n['truncado']}, 1.00, 0.00)",
                f"  ('{a}', {n['centimos']}, 0.00, 0.40)",
                f"  ('{a}', {n['fecha']}, 0.00, 0.00)",
                f"  ('{b}', {n['unico']}, -589.00, 0.00)",
                f"  ('{b}', {n['chica']}, -0.95, 0.00)",
                f"  ('{c}', {n['sobrepago']}, -50.00, 0.00)",
                f"  ('{c}', {n['falta']}, 50.00, 0.00)",
                f"  ('{c}', {n['reparto1']}, -0.20, 0.00)",
                f"  ('{c}', {n['reparto2']}, 0.20, 0.00)",
                f"  ('{c}', {n['sin_pago']}, 1038.00, 0.00)",
                f"  ('{c}', {n['autodetraccion']}, 0.00, 0.00)",
            ]
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "facturas": facturas,
        "depositos": depositos,
        "ajena": ajena,
        "numeros": n,
        "rucs": ruc,
    }


def _bitacora_040_esperada(
    db: Session,
    lote: dict[str, Any],
    cuentas: dict[str, int],
    pagos: dict[str, int],
    nuevos: dict[str, int],
    nuevas: dict[str, int],
) -> list[tuple[str, str, str, str | None, str | None]]:
    """Cada valor que cambia, con su clave natural, en el orden de la migración."""
    de, n = lote["depositos"], lote["numeros"]

    def reg(id_deposito: int, *claves: str) -> str:
        facturas = ", ".join(f"01-E001-{numero}" for numero in sorted(n[k] for k in claves))
        return f"deposito {id_deposito} ({facturas})"

    def app(id_pago: int, clave: str) -> str:
        return f"aplicacion {id_pago} (01-E001-{n[clave]})"

    registros = {
        "truncado": reg(de["truncado"], "truncado"),
        "operacion": reg(de["operacion"], "centimos"),
        "fecha": reg(de["fecha"], "fecha"),
        "unico": reg(de["unico"], "unico"),
        "duplicado": reg(de["duplicado"], "chica"),
        "sobrepago": reg(de["sobrepago"], "sobrepago"),
        "falta": reg(de["falta"], "falta"),
        "reparto": reg(de["reparto"], "reparto1", "reparto2"),
        "autodetraccion": reg(de["autodetraccion"], "autodetraccion"),
        "ajeno": f"deposito {de['ajeno']} (01-E001-{_numero(db, lote['ajena'])})",
    }
    cuenta_de = {"fecha": "BCP", "reparto": "BCP", "ajeno": "BCP"}
    bitacora: list[tuple[str, str, str, str | None, str | None]] = []
    for banco in ("BCP", "BBVA", "BN"):
        numero, cci = _L15_CUENTAS[banco]
        cuenta = f"cuenta {banco} {numero}"
        bitacora += [
            ("H-09", cuenta, "TipoCuenta", None, "DETRACCIONES" if banco == "BN" else "CORRIENTE"),
            ("H-09", cuenta, "Moneda", None, "PEN"),
            ("H-09", cuenta, "NumeroCuenta", None, numero),
        ]
        if cci:
            bitacora.append(("H-09", cuenta, "CCI", None, cci))
    bitacora += [
        (
            "H-09",
            registros[clave],
            "IdCuentaEmpresa",
            None,
            str(cuentas[cuenta_de.get(clave, "BBVA")]),
        )
        for clave in de
        if clave != "duplicado"
    ]
    bitacora += [
        ("H-10", registros["truncado"], "MontoTotalDepositado", "1037.00", "1038.00"),
        ("H-09", registros["truncado"], "NumeroOperacion", None, "A-1"),
        ("H-09", registros["truncado"], "HipervinculoVoucher", None, _L15_EECC),
        ("H-09", registros["operacion"], "NumeroOperacion", None, "A-2"),
        ("H-34", registros["fecha"], "FechaAbono", "2026-03-25", "2026-02-25"),
        ("H-09", registros["fecha"], "NumeroOperacion", None, "A-3"),
        ("H-10", registros["unico"], "MontoTotalDepositado", "1627.00", "1628.00"),
        ("H-09", registros["unico"], "NumeroOperacion", None, "B-1"),
        ("H-09", registros["unico"], "HipervinculoVoucher", None, _L15_VOUCHER),
        ("H-10", registros["unico"], "Observacion", None, _L15_UNICO),
        ("H-09", registros["sobrepago"], "NumeroOperacion", None, "C-1"),
    ]
    montos = ("MontoAplicado", "MontoConsumidoDeposito")
    for clave, hallazgo, antes, despues in (
        ("unico", "H-10", "1627.00", "1038.00"),
        ("sobrepago", "H-10", "1088.00", "1038.00"),
        ("reparto1", "H-11", "1038.20", "1038.00"),
    ):
        bitacora += [(hallazgo, app(pagos[clave], clave), m, antes, despues) for m in montos]
    revertida = app(pagos["duplicado"], "chica")
    bitacora += [
        ("H-10", revertida, "IdDepositoBancario", str(de["duplicado"]), None),
        ("H-10", revertida, "MontoAplicado", "590.95", None),
    ]
    for operacion, clave, fecha, monto, observacion in (
        ("C-6", "autodetraccion", "2026-02-20", "142.00", _L15_GLOSA),
        ("C-5", "sin_pago", "2026-02-27", "1038.00", None),
    ):
        registro = reg(nuevos[operacion], clave)
        bitacora += [
            ("H-38", registro, "IdBanco", None, str(_L15_BBVA)),
            ("H-38", registro, "IdCuentaEmpresa", None, str(cuentas["BBVA"])),
            ("H-38", registro, "FechaAbono", None, fecha),
            ("H-38", registro, "MontoTotalDepositado", None, monto),
            ("H-38", registro, "NumeroOperacion", None, operacion),
            ("H-38", registro, "HipervinculoVoucher", None, _L15_EECC),
        ]
        if observacion:
            bitacora.append(("H-38", registro, "Observacion", None, observacion))
    for clave, hallazgo, antes, despues in (
        ("truncado", "H-10", "1037.00", "1038.00"),
        ("reparto2", "H-11", "1037.80", "1038.00"),
    ):
        bitacora += [(hallazgo, app(pagos[clave], clave), m, antes, despues) for m in montos]
    for clave, deposito, hallazgo, monto in (
        ("chica", de["unico"], "H-10", "590.00"),
        ("falta", de["sobrepago"], "H-10", "50.00"),
        ("autodetraccion", nuevos["C-6"], "H-38", "142.00"),
        ("sin_pago", nuevos["C-5"], "H-38", "1038.00"),
    ):
        bitacora += [
            (hallazgo, app(nuevas[clave], clave), "IdDepositoBancario", None, str(deposito)),
            (hallazgo, app(nuevas[clave], clave), "MontoAplicado", None, monto),
        ]
    eliminado = registros["duplicado"]
    bitacora += [
        ("H-10", eliminado, "IdBanco", str(_L15_BBVA), None),
        ("H-10", eliminado, "FechaAbono", "2026-02-05", None),
        ("H-10", eliminado, "MontoTotalDepositado", "590.95", None),
        ("H-10", eliminado, "Moneda", "PEN", None),
        ("H-10", eliminado, "HipervinculoVoucher", _L15_VOUCHER, None),
        ("H-10", eliminado, "Estado", "VIGENTE", None),
        ("H-21", f"01-E001-{n['centimos']}", "MontoDepositado", "142.00", "141.60"),
        ("H-21", f"01-E001-{n['autodetraccion']}", "DepositadoPor", None, "PROVEEDOR"),
    ]
    return bitacora


def _evento_040(db: Session, accion: str, entidad: str, id_entidad: int) -> tuple[Any, Any]:
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_040' "
            "AND Accion = :a AND Entidad = :e AND IdEntidad = :i"
        ),
        {"a": accion, "e": entidad, "i": str(id_entidad)},
    ).one()
    return (
        None if antes is None else json.loads(antes),
        None if despues is None else json.loads(despues),
    )


def test_lote15a_corrige_depositos_y_pagos_y_solo_mueve_los_saldos_del_lote(
    db: Session,
) -> None:
    lote = _lote15a_de_prueba(db)
    fa, de = lote["facturas"], lote["depositos"]
    saldo_ajena = saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo
    cero = D("0.00")
    assert _saldos_l15(db, fa) == {
        "truncado": D("1.00"),
        "centimos": cero,
        "fecha": cero,
        "unico": D("-589.00"),
        "chica": D("-0.95"),
        "sobrepago": D("-50.00"),
        "falta": D("50.00"),
        "reparto1": D("-0.20"),
        "reparto2": D("0.20"),
        "sin_pago": D("1038.00"),
        "autodetraccion": cero,
    }
    pagos = {
        "truncado": _id_pago(db, de["truncado"], fa["truncado"]),
        "unico": _id_pago(db, de["unico"], fa["unico"]),
        "duplicado": _id_pago(db, de["duplicado"], fa["chica"]),
        "sobrepago": _id_pago(db, de["sobrepago"], fa["sobrepago"]),
        "reparto1": _id_pago(db, de["reparto"], fa["reparto1"]),
        "reparto2": _id_pago(db, de["reparto"], fa["reparto2"]),
    }

    _reaplicar(db, "040", valores=lote["valores"])

    # Saldos: todas las facturas del lote quedan pagadas (la de céntimos, con los de su
    # constancia); la ajena no cambia.
    saldos_nuevos = {clave: cero for clave in fa} | {"centimos": D("0.40")}
    assert _saldos_l15(db, fa) == saldos_nuevos
    assert saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo == saldo_ajena

    # Cuentas de GM, y la de su banco en cada depósito (también el ajeno y los nuevos).
    filas = db.execute(
        text("SELECT NumeroCuenta, IdCuentaEmpresa, TipoCuenta, CCI FROM tes_cuenta_empresa")
    ).tuples()
    registradas = {str(numero): (int(id_), str(tipo), cci) for numero, id_, tipo, cci in filas}
    assert {numero: datos[1:] for numero, datos in registradas.items()} == {
        "191-2408553-0-17": ("CORRIENTE", "00219100240855301758"),
        "0011-0108-0100040023-82": ("CORRIENTE", "01110800010004002382"),
        "00-012-026633": ("DETRACCIONES", None),
    }
    cuentas = {banco: registradas[datos[0]][0] for banco, datos in _L15_CUENTAS.items()}
    bcp, bbva = cuentas["BCP"], cuentas["BBVA"]
    sql_nuevo = "SELECT IdDepositoBancario FROM depositosbanco WHERE NumeroOperacion = :o"
    nuevos = {operacion: int(_valor(db, sql_nuevo, o=operacion)) for operacion in ("C-6", "C-5")}
    n1, n2 = nuevos["C-6"], nuevos["C-5"]
    dia = date.fromisoformat
    datos = {clave: _deposito_l15_datos(db, id_deposito) for clave, id_deposito in de.items()}
    assert datos == {
        "truncado": (dia("2026-02-02"), D("1038.00"), "A-1", _L15_EECC, None, bbva),
        "operacion": (dia("2026-02-10"), D("1038.00"), "A-2", None, None, bbva),
        "fecha": (dia("2026-02-25"), D("1038.00"), "A-3", None, None, bcp),
        "unico": (dia("2026-02-05"), D("1628.00"), "B-1", _L15_VOUCHER, _L15_UNICO, bbva),
        "duplicado": (),
        "sobrepago": (dia("2026-02-12"), D("1088.00"), "C-1", None, None, bbva),
        "falta": (dia("2026-02-13"), D("988.00"), None, None, None, bbva),
        "reparto": (dia("2026-02-16"), D("2076.00"), None, None, None, bcp),
        "autodetraccion": (dia("2026-02-17"), D("1038.00"), None, _L15_EECC, None, bbva),
        "ajeno": (dia("2026-02-18"), D("1038.00"), None, None, None, bcp),
    }
    assert _deposito_l15_datos(db, n1) == (
        dia("2026-02-20"),
        D("142.00"),
        "C-6",
        _L15_EECC,
        _L15_GLOSA,
        bbva,
    )
    assert _deposito_l15_datos(db, n2) == (
        dia("2026-02-27"),
        D("1038.00"),
        "C-5",
        _L15_EECC,
        None,
        bbva,
    )
    assert n1 < n2

    # Aplicaciones.
    assert {clave: _pagos_l15(db, id_factura) for clave, id_factura in fa.items()} == {
        "truncado": [(de["truncado"], D("1038.00"))],
        "centimos": [(de["operacion"], D("1038.00"))],
        "fecha": [(de["fecha"], D("1038.00"))],
        "unico": [(de["unico"], D("1038.00"))],
        "chica": [(de["unico"], D("590.00"))],
        "sobrepago": [(de["sobrepago"], D("1038.00"))],
        "falta": [(de["sobrepago"], D("50.00")), (de["falta"], D("988.00"))],
        "reparto1": [(de["reparto"], D("1038.00"))],
        "reparto2": [(de["reparto"], D("1038.00"))],
        "sin_pago": [(n2, D("1038.00"))],
        "autodetraccion": [(de["autodetraccion"], D("1038.00")), (n1, D("142.00"))],
    }
    sql_pago = "SELECT COUNT(*) FROM pagosfactura WHERE IdPagoFactura = :p"
    assert _valor(db, sql_pago, p=pagos["duplicado"]) == 0
    nuevas = {
        clave: _id_pago(db, deposito, fa[clave])
        for clave, deposito in (
            ("chica", de["unico"]),
            ("falta", de["sobrepago"]),
            ("autodetraccion", n1),
            ("sin_pago", n2),
        )
    }

    # Detracciones: los céntimos de la constancia y la autodetracción.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, MontoDepositado, DepositadoPor FROM detracciones "
            "WHERE IdComprobante IN :c ORDER BY IdComprobante"
        ).bindparams(bindparam("c", expanding=True)),
        {"c": [fa["centimos"], fa["autodetraccion"]]},
    ).tuples()
    assert list(detracciones.all()) == [
        (fa["centimos"], D("141.60"), "CLIENTE"),
        (fa["autodetraccion"], D("142.00"), "PROVEEDOR"),
    ]

    bitacora = _bitacora_040_esperada(db, lote, cuentas, pagos, nuevos, nuevas)
    assert _bitacora(db, "040") == bitacora

    # Auditoría con el formato de la API: altas, bajas y aplicaciones, y luego un evento por
    # registro actualizado, solo con los campos que cambian.
    detraccion = {
        clave: str(_id_detraccion(db, fa[clave])) for clave in ("centimos", "autodetraccion")
    }
    eventos = [
        *(("CREAR", "cuenta_empresa", str(cuentas[banco])) for banco in ("BCP", "BBVA", "BN")),
        ("REVERTIR", "aplicacion_pago", str(pagos["duplicado"])),
        ("CREAR", "deposito", str(n1)),
        ("CREAR", "deposito", str(n2)),
        *(("APLICAR", "aplicacion_pago", str(id_pago)) for id_pago in nuevas.values()),
        ("ELIMINAR", "deposito", str(de["duplicado"])),
        *(("ACTUALIZAR", "deposito", str(de[clave])) for clave in de if clave != "duplicado"),
        *(
            ("ACTUALIZAR", "aplicacion_pago", str(pagos[clave]))
            for clave in ("unico", "sobrepago", "reparto1", "truncado", "reparto2")
        ),
        ("ACTUALIZAR", "detraccion", detraccion["centimos"]),
        ("ACTUALIZAR", "detraccion", detraccion["autodetraccion"]),
    ]
    assert _eventos_040(db) == eventos
    assert _evento_040(db, "ACTUALIZAR", "deposito", de["truncado"]) == (
        {
            "monto_total": "1037.00",
            "numero_operacion": None,
            "hipervinculo_voucher": None,
            "id_cuenta_empresa": None,
        },
        {
            "monto_total": "1038.00",
            "numero_operacion": "A-1",
            "hipervinculo_voucher": _L15_EECC,
            "id_cuenta_empresa": bbva,
        },
    )
    assert _evento_040(db, "CREAR", "deposito", n1) == (
        None,
        {
            "id_cuenta_empresa": bbva,
            "id_banco": _L15_BBVA,
            "moneda": "PEN",
            "fecha_abono": "2026-02-20",
            "monto_total": "142.00",
            "numero_operacion": "C-6",
            "canal": None,
            "depositado_por": None,
            "hipervinculo_voucher": _L15_EECC,
            "tipo_cambio": None,
            "observacion": _L15_GLOSA,
            "estado": "VIGENTE",
        },
    )
    assert _evento_040(db, "REVERTIR", "aplicacion_pago", pagos["duplicado"]) == (
        {
            "id_deposito": de["duplicado"],
            "id_comprobante": fa["chica"],
            "monto_aplicado": "590.95",
            "monto_consumido": "590.95",
            "tipo_cambio_aplicado": None,
        },
        {
            "motivo": f"Migración 040 (H-10): el abono es el del depósito {de['unico']}; "
            f"el depósito {de['duplicado']} se elimina."
        },
    )
    assert _evento_040(db, "ELIMINAR", "deposito", de["duplicado"])[1] == {
        "motivo": "Migración 040 (H-10): registro duplicado del abono del 05/02/2026, que es el "
        f"del depósito {de['unico']}."
    }
    assert _evento_040(db, "ACTUALIZAR", "aplicacion_pago", pagos["reparto1"]) == (
        {"monto_aplicado": "1038.20", "monto_consumido": "1038.20"},
        {"monto_aplicado": "1038.00", "monto_consumido": "1038.00"},
    )
    id_autodetraccion = int(detraccion["autodetraccion"])
    assert _evento_040(db, "ACTUALIZAR", "detraccion", id_autodetraccion) == (
        {"depositado_por": None},
        {"depositado_por": "PROVEEDOR"},
    )

    # Una segunda ejecución lo encuentra todo con los valores nuevos y no cambia nada.
    _reaplicar(db, "040", valores=lote["valores"])
    assert _bitacora(db, "040") == bitacora
    assert _eventos_040(db) == eventos
    assert {clave: _deposito_l15_datos(db, id_) for clave, id_ in de.items()} == datos
    sql_operaciones = "SELECT COUNT(*) FROM depositosbanco WHERE NumeroOperacion IN ('C-5', 'C-6')"
    assert _valor(db, sql_operaciones) == 2
    assert _saldos_l15(db, fa) == saldos_nuevos


def test_lote15a_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Un depósito histórico del BBVA de otro cliente: con los RUC reales del lote (que no
    # existen en la base de pruebas) ni se crean las cuentas ni recibe la suya.
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    deposito = _deposito_l15(db, _L15_BBVA, "2026-02-02", "1180.00", (factura, "1180.00"))
    antes = _deposito_l15_datos(db, deposito)

    _reaplicar(db, "040")

    assert _bitacora(db, "040") == []
    assert _eventos_040(db) == []
    assert _deposito_l15_datos(db, deposito) == antes
    assert _valor(db, "SELECT COUNT(*) FROM tes_cuenta_empresa") == 0


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("accion_incompleta", "no tiene los valores de su acción"),
        ("deposito_sin_factura_del_lote", "un depósito del archivo no paga una factura del lote"),
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("factura_inexistente", "no está registrada con su cliente"),
        ("saldo_distinto", "no es el del diagnóstico"),
        ("cuenta_registrada_distinta", "ya registrada no coincide en moneda, tipo, CCI o estado"),
        ("otra_cuenta_de_cobro", "hay otra cuenta de cobro en soles"),
        ("deposito_con_otra_fecha", "un depósito no se encontró (o hay más de uno)"),
        ("operacion_distinta", "ya tiene otro número de operación u otra observación"),
        ("enlace_de_otro_mes", "no es el del estado de cuenta del banco y mes"),
        ("operacion_de_otro_deposito", "ya tiene el número de operación"),
        ("aplicacion_con_otro_monto", "no tiene su monto anterior ni el nuevo"),
        ("detraccion_con_otro_depositante", "su depositante o su monto depositado anterior"),
        ("depositado_fuera_de_centimos", "su depositante o su monto depositado anterior"),
        ("saldo_nuevo_distinto", "no quedó con su saldo nuevo"),
    ],
)
def test_lote15a_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote15a_de_prueba(db)
    valores = dict(lote["valores"])
    fa, de, n, ruc = lote["facturas"], lote["depositos"], lote["numeros"], lote["rucs"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def deposito(asignacion: str, clave: str) -> None:
        sql = "UPDATE depositosbanco SET {} WHERE IdDepositoBancario = :d"
        ejecutar(sql.format(asignacion), d=de[clave])

    if alterar == "accion_incompleta":
        reemplazar("tmp_l15_deposito", "NULL, NULL, NULL, 'D4')", "NULL, NULL, NULL, NULL)")
    elif alterar == "deposito_sin_factura_del_lote":
        reemplazar("tmp_l15_saldo", f"  ('{ruc['c']}', {n['reparto1']}, -0.20, 0.00),\n", "")
    elif alterar == "falta_un_cliente":
        ejecutar(
            "UPDATE contratantes SET NroDocumento = :r WHERE IdContratante = :c",
            r=f.ruc_valido(),
            c=lote["clientes"]["c"],
        )
    elif alterar == "factura_inexistente":
        valores["tmp_l15_saldo"] += f",\n  ('{ruc['a']}', 9999, 0.00, 0.00)"
    elif alterar == "saldo_distinto":
        f.crear_ajuste(db, fa["fecha"], monto=D("1.00"))
    elif alterar == "cuenta_registrada_distinta":
        numero = _L15_CUENTAS["BBVA"][0]
        f.crear_cuenta_empresa(db, banco=_L15_BBVA, tipo="AHORROS", numero=numero)
    elif alterar == "otra_cuenta_de_cobro":
        f.crear_cuenta_empresa(db, banco=_L15_BCP)
    elif alterar == "deposito_con_otra_fecha":
        deposito("FechaAbono = '2026-03-26'", "fecha")
    elif alterar == "operacion_distinta":
        deposito("NumeroOperacion = 'OTRA'", "truncado")
    elif alterar == "enlace_de_otro_mes":
        deposito("FechaAbono = '2026-03-17'", "autodetraccion")
    elif alterar == "operacion_de_otro_deposito":
        otro = f.crear_deposito_historico(
            db, monto=D("10.00"), fecha=date(2026, 2, 2), banco=_L15_BBVA
        )
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = 'A-1' WHERE IdDepositoBancario = :d",
            d=otro,
        )
    elif alterar == "aplicacion_con_otro_monto":
        reemplazar("tmp_l15_aplicacion", "1038.20, 1038.00", "1038.25, 1038.00")
    elif alterar == "detraccion_con_otro_depositante":
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'CLIENTE' WHERE IdComprobante = :c",
            c=fa["autodetraccion"],
        )
    elif alterar == "depositado_fuera_de_centimos":
        reemplazar("tmp_l15_detraccion", "142.00, 141.60", "142.00, 140.60")
    else:
        reemplazar("tmp_l15_saldo", f"{n['falta']}, 50.00, 0.00", f"{n['falta']}, 50.00, 1.00")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "040", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "040") == []
    assert _eventos_040(db) == []


# ----------------------------------------------------------------------------- 041

_L15B_GLOSA = "Glosa del EECC (prueba 15B)."
_L15B_TRUNCADO = "Céntimos truncados (prueba 15B)."
_L15B_OBS_ANTES = "Constancia no ubicada (prueba)."
_L15B_OBS_NUEVA = "Monto recalculado sobre el total menos la NC (prueba)."


def _eventos_041(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_041' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _evento_041(db: Session, accion: str, entidad: str, id_entidad: int) -> tuple[Any, Any]:
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_041' "
            "AND Accion = :a AND Entidad = :e AND IdEntidad = :i"
        ),
        {"a": accion, "e": entidad, "i": str(id_entidad)},
    ).one()
    return (
        None if antes is None else json.loads(antes),
        None if despues is None else json.loads(despues),
    )


def _deposito_l15b_datos(db: Session, id_deposito: int) -> tuple[Any, ...]:
    fila = db.execute(
        text(
            "SELECT IdBanco, IdCuentaEmpresa, FechaAbono, MontoTotalDepositado, NumeroOperacion, "
            "Canal, HipervinculoVoucher, Observacion FROM depositosbanco "
            "WHERE IdDepositoBancario = :d"
        ),
        {"d": id_deposito},
    ).one_or_none()
    return () if fila is None else tuple(fila)


def _lote15b_de_prueba(db: Session) -> dict[str, Any]:
    """Tres clientes con la forma del lote 15B (facturas de S/ 1,180.00).
    A: un abono que faltaba (factura sin pago, con su detracción de S/ 142.00 depositada por el
    cliente), un depósito que solo recibe su operación, uno con los céntimos truncados
    (S/ 1,037.00) y un abono a cuenta que faltaba en el BCP (factura sin detracción con S/ 500.00
    pagados).
    C: una factura pagada por el total con dos depósitos, uno registrado en el BCP que es del
    BBVA, y su detracción sin depositante, que pasa a depositada por el cliente.
    E: una detracción no ubicada calculada sobre el total antes de su NC (S/ 142.00 en vez de
    S/ 120.00, 12 % de S/ 1,000.00).
    Y las cuentas de cobro de GM y un depósito de otro cliente."""
    clientes = {clave: f.crear_cliente(db) for clave in ("a", "c", "e")}

    def factura(cliente: str, *, detraccion: str | None = "REGISTRADA") -> int:
        id_factura = f.crear_comprobante(db, id_cliente=clientes[cliente])
        if detraccion:
            f.crear_detraccion(db, id_factura, estado=detraccion)
        return id_factura

    facturas = {
        "nueva": factura("a"),
        "operacion": factura("a"),
        "truncado": factura("a"),
        "parcial": factura("a", detraccion=None),
        "sobrepago": factura("c"),
        "no_ubicada": factura("e", detraccion="NO_UBICADA"),
    }
    db.execute(
        text("UPDATE detracciones SET DepositadoPor = NULL WHERE IdComprobante = :c"),
        {"c": facturas["sobrepago"]},
    )
    db.execute(
        text("UPDATE detracciones SET Observacion = :o WHERE IdComprobante = :c"),
        {"o": _L15B_OBS_ANTES, "c": facturas["no_ubicada"]},
    )
    nota = f.crear_comprobante(
        db, id_cliente=clientes["e"], codigo_sunat="07", valor_venta=D("152.54")
    )
    f.crear_nota_credito(
        db, id_nc=nota, id_factura=facturas["no_ubicada"], tipo_afectacion="DESCUENTO"
    )
    ajena = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, ajena)
    cuentas = {
        banco: f.crear_cuenta_empresa(db, banco=id_banco, numero=_L15_CUENTAS[banco][0])
        for banco, id_banco in (("BCP", _L15_BCP), ("BBVA", _L15_BBVA))
    }

    bcp, bbva, fa = _L15_BCP, _L15_BBVA, facturas
    depositos = {
        "operacion": _deposito_l15(db, bbva, "2026-02-02", "1038.00", (fa["operacion"], "1038.00")),
        "truncado": _deposito_l15(db, bbva, "2026-02-03", "1037.00", (fa["truncado"], "1037.00")),
        "parcial": _deposito_l15(db, bcp, "2026-02-04", "500.00", (fa["parcial"], "500.00")),
        "movido": _deposito_l15(db, bcp, "2026-02-10", "600.00", (fa["sobrepago"], "600.00")),
        "bbva": _deposito_l15(db, bbva, "2026-02-11", "580.00", (fa["sobrepago"], "580.00")),
        "no_ubicada": _deposito_l15(db, bbva, "2026-02-12", "880.00", (fa["no_ubicada"], "880.00")),
        "ajeno": _deposito_l15(db, bcp, "2026-02-13", "1038.00", (ajena, "1038.00")),
    }

    n = {clave: _numero(db, id_factura) for clave, id_factura in facturas.items()}
    ruc = {clave: _ruc(db, id_cliente) for clave, id_cliente in clientes.items()}
    constancia = str(
        _valor(
            db,
            "SELECT NumeroConstancia FROM detracciones WHERE IdComprobante = :c",
            c=facturas["sobrepago"],
        )
    )
    a, c, e = ruc["a"], ruc["c"], ruc["e"]
    valores = {
        "tmp_l15b_cliente": f"  ('{a}', 'A'),\n  ('{c}', 'C'),\n  ('{e}', 'E')",
        "tmp_l15b_deposito": ",\n".join(
            [
                f"  ('N1', 'H-38', 'CREAR', '{a}', {n['nueva']}, NULL, NULL, NULL, 'BBVA', "
                f"'2026-02-05', 1038.00, 'A-1', 'TRANSFERENCIA', '{_L15B_GLOSA}')",
                f"  ('D1', 'H-09', 'CORREGIR', '{a}', {n['operacion']}, 'BBVA', '2026-02-02', "
                "1038.00, 'BBVA', '2026-02-02', 1038.00, 'A-2', NULL, NULL)",
                f"  ('D2', 'H-10', 'CORREGIR', '{a}', {n['truncado']}, 'BBVA', '2026-02-03', "
                f"1037.00, 'BBVA', '2026-02-03', 1038.00, 'A-3', NULL, '{_L15B_TRUNCADO}')",
                f"  ('N2', 'H-38', 'CREAR', '{a}', {n['parcial']}, NULL, NULL, NULL, 'BCP', "
                "'2026-02-20', 300.00, 'A-4', NULL, NULL)",
                f"  ('D3', 'H-39', 'CORREGIR', '{c}', {n['sobrepago']}, 'BCP', '2026-02-10', "
                "600.00, 'BBVA', '2026-02-10', 600.00, 'C-1', NULL, NULL)",
                f"  ('D4', 'H-09', 'CORREGIR', '{c}', {n['sobrepago']}, 'BBVA', '2026-02-11', "
                "580.00, 'BBVA', '2026-02-11', 580.00, 'C-2', NULL, NULL)",
            ]
        ),
        "tmp_l15b_aplicacion": ",\n".join(
            [
                f"  ('N1', {n['nueva']}, 'H-38', NULL, 1038.00)",
                f"  ('N2', {n['parcial']}, 'H-38', NULL, 300.00)",
                f"  ('D2', {n['truncado']}, 'H-10', 1037.00, 1038.00)",
            ]
        ),
        "tmp_l15b_detraccion": ",\n".join(
            [
                f"  ('{c}', {n['sobrepago']}, 'H-21', 'REGISTRADA', '{constancia}', NULL, "
                "'CLIENTE', 142.00, 142.00, NULL, NULL)",
                f"  ('{e}', {n['no_ubicada']}, 'H-10', 'NO_UBICADA', NULL, NULL, NULL, 142.00, "
                f"120.00, '{_L15B_OBS_ANTES}', '{_L15B_OBS_NUEVA}')",
            ]
        ),
        "tmp_l15b_saldo": ",\n".join(
            [
                f"  ('{a}', {n['nueva']}, 1038.00, 0.00)",
                f"  ('{a}', {n['operacion']}, 0.00, 0.00)",
                f"  ('{a}', {n['truncado']}, 1.00, 0.00)",
                f"  ('{a}', {n['parcial']}, 680.00, 380.00)",
                f"  ('{c}', {n['sobrepago']}, 0.00, -142.00)",
                f"  ('{e}', {n['no_ubicada']}, -22.00, 0.00)",
            ]
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "facturas": facturas,
        "depositos": depositos,
        "cuentas": cuentas,
        "ajena": ajena,
        "numeros": n,
        "rucs": ruc,
    }


def _bitacora_041_esperada(
    lote: dict[str, Any], nuevos: dict[str, int], pagos: dict[str, int]
) -> list[tuple[str, str, str, str | None, str | None]]:
    """Cada valor que cambia, con su clave natural, en el orden de la migración."""
    de, n, cuentas = lote["depositos"], lote["numeros"], lote["cuentas"]
    bcp, bbva = str(cuentas["BCP"]), str(cuentas["BBVA"])

    def reg(id_deposito: int, clave: str) -> str:
        return f"deposito {id_deposito} (01-E001-{n[clave]})"

    def app(clave: str) -> str:
        return f"aplicacion {pagos[clave]} (01-E001-{n[clave]})"

    operacion, truncado = reg(de["operacion"], "operacion"), reg(de["truncado"], "truncado")
    movido, en_bbva = reg(de["movido"], "sobrepago"), reg(de["bbva"], "sobrepago")
    n1, n2 = reg(nuevos["A-1"], "nueva"), reg(nuevos["A-4"], "parcial")
    return [
        ("H-09", operacion, "IdCuentaEmpresa", None, bbva),
        ("H-09", operacion, "NumeroOperacion", None, "A-2"),
        ("H-09", truncado, "IdCuentaEmpresa", None, bbva),
        ("H-10", truncado, "MontoTotalDepositado", "1037.00", "1038.00"),
        ("H-09", truncado, "NumeroOperacion", None, "A-3"),
        ("H-10", truncado, "Observacion", None, _L15B_TRUNCADO),
        ("H-39", movido, "IdBanco", str(_L15_BCP), str(_L15_BBVA)),
        ("H-39", movido, "IdCuentaEmpresa", None, bbva),
        ("H-09", movido, "NumeroOperacion", None, "C-1"),
        ("H-09", en_bbva, "IdCuentaEmpresa", None, bbva),
        ("H-09", en_bbva, "NumeroOperacion", None, "C-2"),
        ("H-38", n1, "IdBanco", None, str(_L15_BBVA)),
        ("H-38", n1, "IdCuentaEmpresa", None, bbva),
        ("H-38", n1, "FechaAbono", None, "2026-02-05"),
        ("H-38", n1, "MontoTotalDepositado", None, "1038.00"),
        ("H-38", n1, "NumeroOperacion", None, "A-1"),
        ("H-38", n1, "Canal", None, "TRANSFERENCIA"),
        ("H-38", n1, "Observacion", None, _L15B_GLOSA),
        ("H-38", n2, "IdBanco", None, str(_L15_BCP)),
        ("H-38", n2, "IdCuentaEmpresa", None, bcp),
        ("H-38", n2, "FechaAbono", None, "2026-02-20"),
        ("H-38", n2, "MontoTotalDepositado", None, "300.00"),
        ("H-38", n2, "NumeroOperacion", None, "A-4"),
        ("H-10", app("truncado"), "MontoAplicado", "1037.00", "1038.00"),
        ("H-10", app("truncado"), "MontoConsumidoDeposito", "1037.00", "1038.00"),
        ("H-38", app("nueva"), "IdDepositoBancario", None, str(nuevos["A-1"])),
        ("H-38", app("nueva"), "MontoAplicado", None, "1038.00"),
        ("H-38", app("parcial"), "IdDepositoBancario", None, str(nuevos["A-4"])),
        ("H-38", app("parcial"), "MontoAplicado", None, "300.00"),
        ("H-21", f"01-E001-{n['sobrepago']}", "DepositadoPor", None, "CLIENTE"),
        ("H-10", f"01-E001-{n['no_ubicada']}", "MontoDetraccion", "142.00", "120.00"),
        ("H-10", f"01-E001-{n['no_ubicada']}", "Observacion", _L15B_OBS_ANTES, _L15B_OBS_NUEVA),
    ]


def test_lote15b_corrige_depositos_y_detracciones_y_solo_mueve_los_saldos_del_lote(
    db: Session,
) -> None:
    lote = _lote15b_de_prueba(db)
    fa, de, cuentas = lote["facturas"], lote["depositos"], lote["cuentas"]
    saldo_ajena = saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo
    cero = D("0.00")
    assert _saldos_l15(db, fa) == {
        "nueva": D("1038.00"),
        "operacion": cero,
        "truncado": D("1.00"),
        "parcial": D("680.00"),
        "sobrepago": cero,
        "no_ubicada": D("-22.00"),
    }
    pago_truncado = _id_pago(db, de["truncado"], fa["truncado"])
    intactos = {
        clave: _deposito_l15b_datos(db, de[clave]) for clave in ("parcial", "no_ubicada", "ajeno")
    }

    _reaplicar(db, "041", valores=lote["valores"])

    # Saldos: solo cambian los del lote; la ajena no.
    saldos_nuevos = {
        "nueva": cero,
        "operacion": cero,
        "truncado": cero,
        "parcial": D("380.00"),
        "sobrepago": D("-142.00"),
        "no_ubicada": cero,
    }
    assert _saldos_l15(db, fa) == saldos_nuevos
    assert saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo == saldo_ajena

    # Depósitos: corregidos, el del BCP pasa al BBVA y su cuenta, y los dos nuevos.
    sql_nuevo = "SELECT IdDepositoBancario FROM depositosbanco WHERE NumeroOperacion = :o"
    nuevos = {operacion: int(_valor(db, sql_nuevo, o=operacion)) for operacion in ("A-1", "A-4")}
    assert nuevos["A-1"] < nuevos["A-4"]
    bcp, bbva, dia = cuentas["BCP"], cuentas["BBVA"], date.fromisoformat
    datos = {clave: _deposito_l15b_datos(db, id_deposito) for clave, id_deposito in de.items()}
    assert (
        datos
        == {
            "operacion": (
                _L15_BBVA,
                bbva,
                dia("2026-02-02"),
                D("1038.00"),
                "A-2",
                None,
                None,
                None,
            ),
            "truncado": (
                _L15_BBVA,
                bbva,
                dia("2026-02-03"),
                D("1038.00"),
                "A-3",
                None,
                None,
                _L15B_TRUNCADO,
            ),
            "movido": (_L15_BBVA, bbva, dia("2026-02-10"), D("600.00"), "C-1", None, None, None),
            "bbva": (_L15_BBVA, bbva, dia("2026-02-11"), D("580.00"), "C-2", None, None, None),
        }
        | intactos
    )
    assert _deposito_l15b_datos(db, nuevos["A-1"]) == (
        _L15_BBVA,
        bbva,
        dia("2026-02-05"),
        D("1038.00"),
        "A-1",
        "TRANSFERENCIA",
        None,
        _L15B_GLOSA,
    )
    assert _deposito_l15b_datos(db, nuevos["A-4"]) == (
        _L15_BCP,
        bcp,
        dia("2026-02-20"),
        D("300.00"),
        "A-4",
        None,
        None,
        None,
    )

    # Aplicaciones.
    assert {clave: _pagos_l15(db, id_factura) for clave, id_factura in fa.items()} == {
        "nueva": [(nuevos["A-1"], D("1038.00"))],
        "operacion": [(de["operacion"], D("1038.00"))],
        "truncado": [(de["truncado"], D("1038.00"))],
        "parcial": [(de["parcial"], D("500.00")), (nuevos["A-4"], D("300.00"))],
        "sobrepago": [(de["movido"], D("600.00")), (de["bbva"], D("580.00"))],
        "no_ubicada": [(de["no_ubicada"], D("880.00"))],
    }
    pagos = {
        "truncado": pago_truncado,
        "nueva": _id_pago(db, nuevos["A-1"], fa["nueva"]),
        "parcial": _id_pago(db, nuevos["A-4"], fa["parcial"]),
    }

    # Detracciones: el depositante de una y el monto y la observación de la no ubicada.
    detracciones = db.execute(
        text(
            "SELECT IdComprobante, Estado, MontoDetraccion, DepositadoPor, Observacion "
            "FROM detracciones WHERE IdComprobante IN :c ORDER BY IdComprobante"
        ).bindparams(bindparam("c", expanding=True)),
        {"c": [fa["sobrepago"], fa["no_ubicada"]]},
    ).tuples()
    assert list(detracciones.all()) == [
        (fa["sobrepago"], "REGISTRADA", D("142.00"), "CLIENTE", None),
        (fa["no_ubicada"], "NO_UBICADA", D("120.00"), None, _L15B_OBS_NUEVA),
    ]

    bitacora = _bitacora_041_esperada(lote, nuevos, pagos)
    assert _bitacora(db, "041") == bitacora

    # Auditoría con el formato de la API: altas y aplicaciones, y luego un evento por registro
    # actualizado, solo con los campos que cambian.
    detraccion = {clave: _id_detraccion(db, fa[clave]) for clave in ("sobrepago", "no_ubicada")}
    eventos = [
        ("CREAR", "deposito", str(nuevos["A-1"])),
        ("CREAR", "deposito", str(nuevos["A-4"])),
        ("APLICAR", "aplicacion_pago", str(pagos["nueva"])),
        ("APLICAR", "aplicacion_pago", str(pagos["parcial"])),
        *(
            ("ACTUALIZAR", "deposito", str(de[clave]))
            for clave in ("operacion", "truncado", "movido", "bbva")
        ),
        ("ACTUALIZAR", "aplicacion_pago", str(pago_truncado)),
        ("ACTUALIZAR", "detraccion", str(detraccion["sobrepago"])),
        ("ACTUALIZAR", "detraccion", str(detraccion["no_ubicada"])),
    ]
    assert _eventos_041(db) == eventos
    assert _evento_041(db, "ACTUALIZAR", "deposito", de["movido"]) == (
        {"id_banco": _L15_BCP, "id_cuenta_empresa": None, "numero_operacion": None},
        {"id_banco": _L15_BBVA, "id_cuenta_empresa": bbva, "numero_operacion": "C-1"},
    )
    assert _evento_041(db, "CREAR", "deposito", nuevos["A-1"]) == (
        None,
        {
            "id_cuenta_empresa": bbva,
            "id_banco": _L15_BBVA,
            "moneda": "PEN",
            "fecha_abono": "2026-02-05",
            "monto_total": "1038.00",
            "numero_operacion": "A-1",
            "canal": "TRANSFERENCIA",
            "depositado_por": None,
            "hipervinculo_voucher": None,
            "tipo_cambio": None,
            "observacion": _L15B_GLOSA,
            "estado": "VIGENTE",
        },
    )
    assert _evento_041(db, "APLICAR", "aplicacion_pago", pagos["parcial"]) == (
        None,
        {
            "id_deposito": nuevos["A-4"],
            "id_comprobante": fa["parcial"],
            "monto_aplicado": "300.00",
            "monto_consumido": "300.00",
            "tipo_cambio_aplicado": None,
        },
    )
    assert _evento_041(db, "ACTUALIZAR", "detraccion", detraccion["no_ubicada"]) == (
        {"monto_detraccion": "142.00", "observacion": _L15B_OBS_ANTES},
        {"monto_detraccion": "120.00", "observacion": _L15B_OBS_NUEVA},
    )

    # Una segunda ejecución lo encuentra todo con los valores nuevos y no cambia nada.
    _reaplicar(db, "041", valores=lote["valores"])
    assert _bitacora(db, "041") == bitacora
    assert _eventos_041(db) == eventos
    assert {clave: _deposito_l15b_datos(db, id_) for clave, id_ in de.items()} == datos
    sql_operaciones = "SELECT COUNT(*) FROM depositosbanco WHERE NumeroOperacion IN ('A-1', 'A-4')"
    assert _valor(db, sql_operaciones) == 2
    assert _saldos_l15(db, fa) == saldos_nuevos


def test_lote15b_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Un depósito del BCP de otro cliente: con los RUC reales del lote (que no existen en la base
    # de pruebas) no cambia nada, aunque falten las cuentas de GM.
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    deposito = _deposito_l15(db, _L15_BCP, "2026-02-02", "1180.00", (factura, "1180.00"))
    antes = _deposito_l15b_datos(db, deposito)

    _reaplicar(db, "041")

    assert _bitacora(db, "041") == []
    assert _eventos_041(db) == []
    assert _deposito_l15b_datos(db, deposito) == antes


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("accion_incompleta", "no tiene los valores de su acción"),
        ("deposito_sin_factura_del_lote", "un depósito del archivo no paga una factura del lote"),
        ("aplicacion_que_baja", "una aplicación del archivo no es de un depósito"),
        ("detraccion_registrada_con_otro_monto", "no tiene los valores de su estado"),
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("factura_inexistente", "no está registrada con su cliente"),
        ("saldo_distinto", "no es el del diagnóstico"),
        ("cuenta_inactiva", "falta una cuenta corriente en soles de GM"),
        ("otra_cuenta_de_cobro", "hay otra cuenta de cobro en soles"),
        ("deposito_con_otra_fecha", "un depósito no se encontró (o hay más de uno)"),
        ("operacion_distinta", "ya tiene otro número de operación u otra observación"),
        ("deposito_nuevo_ya_registrado", "ya hay otro depósito vigente del mismo banco"),
        ("operacion_de_otro_deposito", "ya tiene el número de operación"),
        ("aplicacion_con_otro_monto", "no tiene su monto anterior ni el nuevo"),
        ("detraccion_con_otro_depositante", "depositante, monto u observación anterior"),
        ("observacion_distinta", "depositante, monto u observación anterior"),
        ("monto_fuera_de_tasa", "no es el de su tasa sobre el total menos las NC"),
        ("saldo_nuevo_distinto", "no quedó con su saldo nuevo"),
    ],
)
def test_lote15b_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote15b_de_prueba(db)
    valores = dict(lote["valores"])
    fa, de, n, ruc = lote["facturas"], lote["depositos"], lote["numeros"], lote["rucs"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def deposito(asignacion: str, clave: str) -> None:
        sql = "UPDATE depositosbanco SET {} WHERE IdDepositoBancario = :d"
        ejecutar(sql.format(asignacion), d=de[clave])

    if alterar == "accion_incompleta":
        reemplazar("tmp_l15b_deposito", "300.00, 'A-4',", "300.00, NULL,")
    elif alterar == "deposito_sin_factura_del_lote":
        reemplazar("tmp_l15b_saldo", f"  ('{ruc['a']}', {n['operacion']}, 0.00, 0.00),\n", "")
    elif alterar == "aplicacion_que_baja":
        reemplazar("tmp_l15b_aplicacion", "1037.00, 1038.00", "1037.00, 1036.00")
    elif alterar == "detraccion_registrada_con_otro_monto":
        reemplazar("tmp_l15b_detraccion", "142.00, 142.00", "142.00, 141.00")
    elif alterar == "falta_un_cliente":
        ejecutar(
            "UPDATE contratantes SET NroDocumento = :r WHERE IdContratante = :c",
            r=f.ruc_valido(),
            c=lote["clientes"]["e"],
        )
    elif alterar == "factura_inexistente":
        valores["tmp_l15b_saldo"] += f",\n  ('{ruc['a']}', 9999, 0.00, 0.00)"
    elif alterar == "saldo_distinto":
        f.crear_ajuste(db, fa["operacion"], monto=D("1.00"))
    elif alterar == "cuenta_inactiva":
        ejecutar(
            "UPDATE tes_cuenta_empresa SET Activa = 0 WHERE IdCuentaEmpresa = :c",
            c=lote["cuentas"]["BBVA"],
        )
    elif alterar == "otra_cuenta_de_cobro":
        f.crear_cuenta_empresa(db, banco=_L15_BCP)
    elif alterar == "deposito_con_otra_fecha":
        deposito("FechaAbono = '2026-02-09'", "movido")
    elif alterar == "operacion_distinta":
        deposito("NumeroOperacion = 'OTRA'", "operacion")
    elif alterar == "deposito_nuevo_ya_registrado":
        _deposito_l15(db, _L15_BBVA, "2026-02-05", "1038.00", (lote["ajena"], "1.00"))
    elif alterar == "operacion_de_otro_deposito":
        otro = _deposito_l15(db, _L15_BCP, "2026-02-20", "10.00")
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = 'A-4' WHERE IdDepositoBancario = :d",
            d=otro,
        )
    elif alterar == "aplicacion_con_otro_monto":
        reemplazar("tmp_l15b_aplicacion", "1037.00, 1038.00", "1036.00, 1038.00")
    elif alterar == "detraccion_con_otro_depositante":
        ejecutar(
            "UPDATE detracciones SET DepositadoPor = 'PROVEEDOR' WHERE IdComprobante = :c",
            c=fa["sobrepago"],
        )
    elif alterar == "observacion_distinta":
        ejecutar(
            "UPDATE detracciones SET Observacion = 'Otra.' WHERE IdComprobante = :c",
            c=fa["no_ubicada"],
        )
    elif alterar == "monto_fuera_de_tasa":
        reemplazar("tmp_l15b_detraccion", "142.00, 120.00", "142.00, 121.00")
    else:
        reemplazar("tmp_l15b_saldo", "680.00, 380.00", "680.00, 381.00")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "041", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "041") == []
    assert _eventos_041(db) == []


# ----------------------------------------------------------------------------- 042

_L15C_OBS_ANTES = "Glosa del EECC (prueba 15C). Sin voucher (prueba)."
_L15C_OBS_NUEVA = "Glosa del EECC (prueba 15C)."
_L15C_OBS_VENTANILLA = "Glosa del EECC: ENTR.EFEC. (prueba 15C)."
_L15C_ARCHIVOS = {
    "truncado": "archivo-truncado-prueba-15c",
    "metadatos": "archivo-metadatos-prueba-15c",
    "ventanilla": "archivo-ventanilla-prueba-15c",
    "compartido": "archivo-compartido-prueba-15c",
}


def _voucher_l15c(clave: str) -> str:
    return f"https://drive.google.com/file/d/{_L15C_ARCHIVOS[clave]}/view?usp=drive_link"


def _eventos_042(db: Session) -> list[tuple[str, str, str]]:
    filas = db.execute(
        text(
            "SELECT Accion, Entidad, IdEntidad FROM aud_evento "
            "WHERE Usuario = 'sistema:migracion_042' ORDER BY IdEvento"
        )
    ).tuples()
    return list(filas.all())


def _evento_042(db: Session, entidad: str, id_entidad: int) -> tuple[Any, Any]:
    antes, despues = db.execute(
        text(
            "SELECT Antes, Despues FROM aud_evento WHERE Usuario = 'sistema:migracion_042' "
            "AND Entidad = :e AND IdEntidad = :i"
        ),
        {"e": entidad, "i": str(id_entidad)},
    ).one()
    return json.loads(antes), json.loads(despues)


def _lote15c_de_prueba(db: Session) -> dict[str, Any]:
    """Dos clientes con la forma del lote 15C (facturas de S/ 1,180.00 con detracción de
    S/ 142.00 depositada por el cliente), con las cuentas de cobro de GM.
    A: un depósito con los céntimos truncados (S/ 1,037.00 es S/ 1,037.55) y uno que recibe su
    operación, canal y voucher y cambia su observación.
    B: un depósito en ventanilla sin operación legible, y uno que paga dos facturas y ya tiene
    operación y canal (solo recibe el voucher).
    Y un depósito de otro cliente."""
    clientes = {clave: f.crear_cliente(db) for clave in ("a", "b")}

    def factura(cliente: str) -> int:
        id_factura = f.crear_comprobante(db, id_cliente=clientes[cliente])
        f.crear_detraccion(db, id_factura)
        return id_factura

    facturas = {
        "truncado": factura("a"),
        "metadatos": factura("a"),
        "ventanilla": factura("b"),
        "compartida_1": factura("b"),
        "compartida_2": factura("b"),
    }
    ajena = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, ajena)
    cuentas = {
        banco: f.crear_cuenta_empresa(db, banco=id_banco, numero=_L15_CUENTAS[banco][0])
        for banco, id_banco in (("BCP", _L15_BCP), ("BBVA", _L15_BBVA))
    }

    bcp, bbva, fa = _L15_BCP, _L15_BBVA, facturas
    depositos = {
        "truncado": _deposito_l15(db, bcp, "2026-03-02", "1037.00", (fa["truncado"], "1037.00")),
        "metadatos": _deposito_l15(db, bbva, "2026-03-03", "1038.00", (fa["metadatos"], "1038.00")),
        "ventanilla": _deposito_l15(
            db, bcp, "2026-03-04", "1038.00", (fa["ventanilla"], "1038.00")
        ),
        "compartido": _deposito_l15(
            db,
            bbva,
            "2026-03-05",
            "2076.00",
            (fa["compartida_1"], "1038.00"),
            (fa["compartida_2"], "1038.00"),
        ),
        "ajeno": _deposito_l15(db, bcp, "2026-03-06", "1038.00", (ajena, "1038.00")),
    }
    for clave, banco in (
        ("truncado", "BCP"),
        ("metadatos", "BBVA"),
        ("ventanilla", "BCP"),
        ("compartido", "BBVA"),
        ("ajeno", "BCP"),
    ):
        db.execute(
            text("UPDATE depositosbanco SET IdCuentaEmpresa = :c WHERE IdDepositoBancario = :d"),
            {"c": cuentas[banco], "d": depositos[clave]},
        )
    db.execute(
        text("UPDATE depositosbanco SET Observacion = :o WHERE IdDepositoBancario = :d"),
        {"o": _L15C_OBS_ANTES, "d": depositos["metadatos"]},
    )
    db.execute(
        text(
            "UPDATE depositosbanco SET NumeroOperacion = 'C-1', Canal = 'TRANSFERENCIA' "
            "WHERE IdDepositoBancario = :d"
        ),
        {"d": depositos["compartido"]},
    )

    n = {clave: _numero(db, id_factura) for clave, id_factura in facturas.items()}
    ruc = {clave: _ruc(db, id_cliente) for clave, id_cliente in clientes.items()}
    a, b, arch = ruc["a"], ruc["b"], _L15C_ARCHIVOS
    valores = {
        "tmp_l15c_cliente": f"  ('{a}', 'A'),\n  ('{b}', 'B')",
        "tmp_l15c_deposito": ",\n".join(
            [
                f"  ('D1', '{a}', {n['truncado']}, 'BCP', '2026-03-02', 1037.00, 1037.55, 'T-1', "
                f"'TRANSFERENCIA', 'eecc.pdf', '{arch['truncado']}', NULL, NULL)",
                f"  ('D2', '{a}', {n['metadatos']}, 'BBVA', '2026-03-03', 1038.00, 1038.00, "
                f"'M-1', 'TRANSFERENCIA', 'eecc.pdf', '{arch['metadatos']}', '{_L15C_OBS_ANTES}', "
                f"'{_L15C_OBS_NUEVA}')",
                f"  ('D3', '{b}', {n['ventanilla']}, 'BCP', '2026-03-04', 1038.00, 1038.00, NULL, "
                f"'DEPOSITO_VENTANILLA', 'eecc.pdf', '{arch['ventanilla']}', NULL, "
                f"'{_L15C_OBS_VENTANILLA}')",
                f"  ('D4', '{b}', {n['compartida_1']}, 'BBVA', '2026-03-05', 2076.00, 2076.00, "
                f"'C-1', 'TRANSFERENCIA', 'eecc.pdf', '{arch['compartido']}', NULL, NULL)",
            ]
        ),
        "tmp_l15c_saldo": ",\n".join(
            [
                f"  ('{a}', {n['truncado']}, 1.00, 0.45)",
                f"  ('{a}', {n['metadatos']}, 0.00, 0.00)",
                f"  ('{b}', {n['ventanilla']}, 0.00, 0.00)",
                f"  ('{b}', {n['compartida_1']}, 0.00, 0.00)",
                f"  ('{b}', {n['compartida_2']}, 0.00, 0.00)",
            ]
        ),
    }
    return {
        "valores": valores,
        "clientes": clientes,
        "facturas": facturas,
        "depositos": depositos,
        "cuentas": cuentas,
        "ajena": ajena,
        "numeros": n,
        "rucs": ruc,
    }


def test_lote15c_completa_depositos_y_centimos_y_solo_mueve_los_saldos_del_lote(
    db: Session,
) -> None:
    lote = _lote15c_de_prueba(db)
    fa, de, n, cuentas = lote["facturas"], lote["depositos"], lote["numeros"], lote["cuentas"]
    saldo_ajena = saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo
    cero = D("0.00")
    saldos_antes = {clave: cero for clave in fa} | {"truncado": D("1.00")}
    assert _saldos_l15(db, fa) == saldos_antes
    pago = _id_pago(db, de["truncado"], fa["truncado"])
    ajeno = _deposito_l15b_datos(db, de["ajeno"])

    _reaplicar(db, "042", valores=lote["valores"])

    # Saldos: solo cambia el del depósito con los céntimos truncados; la ajena no.
    saldos_nuevos = saldos_antes | {"truncado": D("0.45")}
    assert _saldos_l15(db, fa) == saldos_nuevos
    assert saldos.cobranzas(db, ids=[lote["ajena"]])[0].saldo.saldo == saldo_ajena

    bcp, bbva, dia = cuentas["BCP"], cuentas["BBVA"], date.fromisoformat
    datos = {clave: _deposito_l15b_datos(db, id_deposito) for clave, id_deposito in de.items()}
    assert datos == {
        "truncado": (
            _L15_BCP,
            bcp,
            dia("2026-03-02"),
            D("1037.55"),
            "T-1",
            "TRANSFERENCIA",
            _voucher_l15c("truncado"),
            None,
        ),
        "metadatos": (
            _L15_BBVA,
            bbva,
            dia("2026-03-03"),
            D("1038.00"),
            "M-1",
            "TRANSFERENCIA",
            _voucher_l15c("metadatos"),
            _L15C_OBS_NUEVA,
        ),
        "ventanilla": (
            _L15_BCP,
            bcp,
            dia("2026-03-04"),
            D("1038.00"),
            None,
            "DEPOSITO_VENTANILLA",
            _voucher_l15c("ventanilla"),
            _L15C_OBS_VENTANILLA,
        ),
        "compartido": (
            _L15_BBVA,
            bbva,
            dia("2026-03-05"),
            D("2076.00"),
            "C-1",
            "TRANSFERENCIA",
            _voucher_l15c("compartido"),
            None,
        ),
        "ajeno": ajeno,
    }
    assert _pagos_l15(db, fa["truncado"]) == [(de["truncado"], D("1037.55"))]
    consumido = "SELECT MontoConsumidoDeposito FROM pagosfactura WHERE IdPagoFactura = :p"
    assert _valor(db, consumido, p=pago) == D("1037.55")

    def reg(clave: str, *facturas: str) -> str:
        numeros = ", ".join(f"01-E001-{n[factura]}" for factura in facturas or (clave,))
        return f"deposito {de[clave]} ({numeros})"

    truncado, metadatos = reg("truncado"), reg("metadatos")
    ventanilla, compartido = reg("ventanilla"), reg("compartido", "compartida_1", "compartida_2")
    aplicacion = f"aplicacion {pago} (01-E001-{n['truncado']})"
    bitacora = [
        ("H-10", truncado, "MontoTotalDepositado", "1037.00", "1037.55"),
        ("H-09", truncado, "NumeroOperacion", None, "T-1"),
        ("H-09", truncado, "Canal", None, "TRANSFERENCIA"),
        ("H-09", truncado, "HipervinculoVoucher", None, _voucher_l15c("truncado")),
        ("H-09", metadatos, "NumeroOperacion", None, "M-1"),
        ("H-09", metadatos, "Canal", None, "TRANSFERENCIA"),
        ("H-09", metadatos, "HipervinculoVoucher", None, _voucher_l15c("metadatos")),
        ("H-09", metadatos, "Observacion", _L15C_OBS_ANTES, _L15C_OBS_NUEVA),
        ("H-09", ventanilla, "Canal", None, "DEPOSITO_VENTANILLA"),
        ("H-09", ventanilla, "HipervinculoVoucher", None, _voucher_l15c("ventanilla")),
        ("H-09", ventanilla, "Observacion", None, _L15C_OBS_VENTANILLA),
        ("H-09", compartido, "HipervinculoVoucher", None, _voucher_l15c("compartido")),
        ("H-10", aplicacion, "MontoAplicado", "1037.00", "1037.55"),
        ("H-10", aplicacion, "MontoConsumidoDeposito", "1037.00", "1037.55"),
    ]
    assert _bitacora(db, "042") == bitacora

    # Auditoría con el formato de la API: un evento por registro, solo con lo que cambia.
    eventos = [
        *(
            ("ACTUALIZAR", "deposito", str(de[clave]))
            for clave in ("truncado", "metadatos", "ventanilla", "compartido")
        ),
        ("ACTUALIZAR", "aplicacion_pago", str(pago)),
    ]
    assert _eventos_042(db) == eventos
    assert _evento_042(db, "deposito", de["truncado"]) == (
        {
            "monto_total": "1037.00",
            "numero_operacion": None,
            "canal": None,
            "hipervinculo_voucher": None,
        },
        {
            "monto_total": "1037.55",
            "numero_operacion": "T-1",
            "canal": "TRANSFERENCIA",
            "hipervinculo_voucher": _voucher_l15c("truncado"),
        },
    )
    assert _evento_042(db, "aplicacion_pago", pago) == (
        {"monto_aplicado": "1037.00", "monto_consumido": "1037.00"},
        {"monto_aplicado": "1037.55", "monto_consumido": "1037.55"},
    )

    # Una segunda ejecución lo encuentra todo con los valores nuevos y no cambia nada.
    _reaplicar(db, "042", valores=lote["valores"])
    assert _bitacora(db, "042") == bitacora
    assert _eventos_042(db) == eventos
    assert {clave: _deposito_l15b_datos(db, id_) for clave, id_ in de.items()} == datos
    assert _saldos_l15(db, fa) == saldos_nuevos


def test_lote15c_sin_sus_clientes_no_hace_nada(db: Session) -> None:
    # Un depósito del BCP de otro cliente: con los RUC reales del lote (que no existen en la base
    # de pruebas) no cambia nada, aunque falten las cuentas de GM.
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    deposito = _deposito_l15(db, _L15_BCP, "2026-03-02", "1180.00", (factura, "1180.00"))
    antes = _deposito_l15b_datos(db, deposito)

    _reaplicar(db, "042")

    assert _bitacora(db, "042") == []
    assert _eventos_042(db) == []
    assert _deposito_l15b_datos(db, deposito) == antes


@pytest.mark.parametrize(
    ("alterar", "mensaje"),
    [
        ("sube_mas_que_centimos", "baja, sube más que céntimos"),
        ("canal_fuera_del_catalogo", "su canal o voucher no son válidos"),
        ("deposito_sin_factura_del_lote", "un depósito del archivo no paga una factura del lote"),
        ("falta_un_cliente", "falta alguno de los clientes del lote"),
        ("factura_inexistente", "no está registrada con su cliente"),
        ("saldo_distinto", "no es el del diagnóstico"),
        ("deposito_con_otra_fecha", "un depósito no se encontró (o hay más de uno)"),
        ("sin_cuenta", "no tiene la cuenta de cobro de su banco"),
        ("operacion_distinta", "otro número de operación, otro canal u otro voucher"),
        ("voucher_distinto", "otro número de operación, otro canal u otro voucher"),
        ("observacion_distinta", "no tiene su observación anterior"),
        ("operacion_de_otro_deposito", "ya tiene el número de operación"),
        ("dos_aplicaciones", "no tiene una sola aplicación"),
        ("saldo_nuevo_distinto", "no quedó con su saldo nuevo"),
    ],
)
def test_lote15c_se_detiene_si_los_datos_no_coinciden(
    db: Session, alterar: str, mensaje: str
) -> None:
    lote = _lote15c_de_prueba(db)
    valores = dict(lote["valores"])
    fa, de, n, ruc = lote["facturas"], lote["depositos"], lote["numeros"], lote["rucs"]

    def ejecutar(sql: str, **parametros: Any) -> None:
        db.execute(text(sql), parametros)

    def reemplazar(tabla: str, antes: str, despues: str) -> None:
        assert valores[tabla].count(antes) == 1
        valores[tabla] = valores[tabla].replace(antes, despues)

    def deposito(asignacion: str, clave: str) -> None:
        sql = "UPDATE depositosbanco SET {} WHERE IdDepositoBancario = :d"
        ejecutar(sql.format(asignacion), d=de[clave])

    if alterar == "sube_mas_que_centimos":
        reemplazar("tmp_l15c_deposito", "1037.00, 1037.55", "1037.00, 1038.00")
    elif alterar == "canal_fuera_del_catalogo":
        reemplazar("tmp_l15c_deposito", "'T-1', 'TRANSFERENCIA'", "'T-1', 'TELECREDITO'")
    elif alterar == "deposito_sin_factura_del_lote":
        reemplazar("tmp_l15c_saldo", f"  ('{ruc['a']}', {n['metadatos']}, 0.00, 0.00),\n", "")
    elif alterar == "falta_un_cliente":
        ejecutar(
            "UPDATE contratantes SET NroDocumento = :r WHERE IdContratante = :c",
            r=f.ruc_valido(),
            c=lote["clientes"]["b"],
        )
    elif alterar == "factura_inexistente":
        valores["tmp_l15c_saldo"] += f",\n  ('{ruc['a']}', 9999, 0.00, 0.00)"
    elif alterar == "saldo_distinto":
        f.crear_ajuste(db, fa["metadatos"], monto=D("1.00"))
    elif alterar == "deposito_con_otra_fecha":
        deposito("FechaAbono = '2026-03-09'", "ventanilla")
    elif alterar == "sin_cuenta":
        deposito("IdCuentaEmpresa = NULL", "metadatos")
    elif alterar == "operacion_distinta":
        deposito("NumeroOperacion = 'OTRA'", "truncado")
    elif alterar == "voucher_distinto":
        deposito("HipervinculoVoucher = 'https://drive.google.com/file/d/otro/view'", "ventanilla")
    elif alterar == "observacion_distinta":
        deposito("Observacion = 'Otra.'", "metadatos")
    elif alterar == "operacion_de_otro_deposito":
        otro = _deposito_l15(db, _L15_BBVA, "2026-03-03", "10.00")
        ejecutar(
            "UPDATE depositosbanco SET NumeroOperacion = 'M-1' WHERE IdDepositoBancario = :d",
            d=otro,
        )
    elif alterar == "dos_aplicaciones":
        # El depósito truncado paga S/ 1,000.00 a su factura y S/ 37.00 a otra del lote.
        ejecutar(
            "UPDATE pagosfactura SET MontoAplicado = 1000.00 WHERE IdPagoFactura = :p",
            p=_id_pago(db, de["truncado"], fa["truncado"]),
        )
        ejecutar(
            "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
            "VALUES (:d, :c, 37.00)",
            d=de["truncado"],
            c=fa["metadatos"],
        )
        reemplazar("tmp_l15c_saldo", "1.00, 0.45", "38.00, 37.45")
        reemplazar(
            "tmp_l15c_saldo",
            f"{n['metadatos']}, 0.00, 0.00",
            f"{n['metadatos']}, -37.00, -37.00",
        )
    else:
        reemplazar("tmp_l15c_saldo", "1.00, 0.45", "1.00, 0.46")

    with pytest.raises(OperationalError) as error:
        _reaplicar(db, "042", valores=valores)

    assert mensaje in str(error.value.orig.args[1])  # type: ignore[union-attr]
    assert _bitacora(db, "042") == []
    assert _eventos_042(db) == []
