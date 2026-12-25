"""Migraciones 008 (corrección del catálogo) y 009 (maestros comerciales)."""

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


# ----------------------------------------------------------------------------- 008


def test_catalogo_corregido(db: Session) -> None:
    filas = dict(
        db.execute(
            text(
                "SELECT CONCAT(l.Codigo, '/', e.Codigo), e.Nombre FROM cat_tipo_entregable e "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio"
            )
        )
        .tuples()
        .all()
    )

    assert filas["SST/SPCI"] == "Sistema de protección contra incendios (SPCI)"
    assert filas["PAC/LOCACION_SERVICIOS"] == "Locación de servicios"
    assert "SST/SISTEMA_CONTRA_INCENDIOS" not in filas
    assert "PAC/LOCALIZACION_SERVICIOS" not in filas


# ----------------------------------------------------------------------------- clientes

_CLIENTE = (
    "INSERT INTO contratantes (NombreEmpresa, TipoDocumento, NroDocumento) VALUES (:n, :t, :d)"
)


def test_la_base_valida_el_digito_verificador_del_ruc(db: Session) -> None:
    db.execute(text(_CLIENTE), {"n": "GM", "t": "6", "d": "20555841095"})

    for invalido in ("20555841094", "30555841095", "2055584109"):
        assert "chk_contratantes_ruc" in _rechazo(db, _CLIENTE, n="X", t="6", d=invalido)


def test_formatos_de_otros_documentos(db: Session) -> None:
    db.execute(text(_CLIENTE), {"n": "PERSONA", "t": "1", "d": "45678912"})
    db.execute(text(_CLIENTE), {"n": "EXTRANJERO", "t": "7", "d": "AB-12345"})

    assert "chk_contratantes_dni" in _rechazo(db, _CLIENTE, n="X", t="1", d="1234")
    assert "chk_contratantes_tipo_documento" in _rechazo(db, _CLIENTE, n="X", t="9", d="1234")
    assert "chk_contratantes_nombre" in _rechazo(db, _CLIENTE, n="  ", t="1", d="87654321")


def test_documento_unico_por_tipo(db: Session) -> None:
    db.execute(text(_CLIENTE), {"n": "UNO", "t": "1", "d": "45678912"})

    assert "Duplicate" in _rechazo(db, _CLIENTE, n="DOS", t="1", d="45678912")


def test_columna_tipo_libre_retirada(db: Session) -> None:
    columnas = {
        fila[0]
        for fila in db.execute(
            text(
                "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
                "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contratantes'"
            )
        )
    }
    assert "Tipo" not in columnas
    assert {"TipoDocumento", "Activo"} <= columnas


# ----------------------------------------------------------------------------- direcciones


def test_una_sola_direccion_principal(db: Session) -> None:
    cliente = f.crear_cliente(db)
    f.crear_direccion(db, cliente, principal=True)
    f.crear_direccion(db, cliente, principal=False)
    otro_cliente = f.crear_cliente(db)
    f.crear_direccion(db, otro_cliente, principal=True)  # cada cliente tiene la suya

    assert "Duplicate" in _rechazo(
        db,
        "INSERT INTO contratantedirecciones (IdContratante, Direccion, EsPrincipal) "
        "VALUES (:c, 'OTRA PRINCIPAL', 1)",
        c=cliente,
    )


def test_la_principal_debe_estar_activa(db: Session) -> None:
    cliente = f.crear_cliente(db)
    principal = f.crear_direccion(db, cliente, principal=True)

    assert "chk_contratantedirecciones_principal_activa" in _rechazo(
        db,
        "UPDATE contratantedirecciones SET Activa = 0 WHERE IdDireccion = :d",
        d=principal,
    )


# ----------------------------------------------------------------------------- proyectos


def test_ubicacion_valida_contra_el_ubigeo(db: Session) -> None:
    f.cargar_ubigeos(db)
    proyecto = f.crear_proyecto(db, f.crear_cliente(db))
    sql = "INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, :c)"

    for codigo in ("08", "0813", "150101"):  # departamento, provincia y distrito
        db.execute(text(sql), {"p": proyecto, "c": codigo})

    assert "no existe en el catálogo" in _signal(db, sql, p=proyecto, c="99")
    assert "chk_proyecto_ubicacion_codigo" in _rechazo(db, sql, p=proyecto, c="081")


def test_ubicacion_modificada_valida_contra_el_ubigeo(db: Session) -> None:
    """Migración 043: el trigger de UPDATE es espejo del de INSERT."""
    f.cargar_ubigeos(db)
    proyecto = f.crear_proyecto(db, f.crear_cliente(db))
    db.execute(
        text("INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo) VALUES (:p, '08')"),
        {"p": proyecto},
    )
    sql = (
        "UPDATE proyecto_ubicacion SET CodigoUbigeo = :c "
        "WHERE IdProyecto = :p AND CodigoUbigeo = '08'"
    )

    assert "no existe en el catálogo" in _signal(db, sql, p=proyecto, c="99")
    db.execute(text(sql), {"p": proyecto, "c": "0813"})
    codigos = db.scalars(
        text("SELECT CodigoUbigeo FROM proyecto_ubicacion WHERE IdProyecto = :p"), {"p": proyecto}
    ).all()
    assert codigos == ["0813"]


def test_linea_de_servicio_del_proyecto(db: Session) -> None:
    proyecto = f.crear_proyecto(db, f.crear_cliente(db))

    db.execute(
        text("UPDATE proyectos SET IdLineaServicio = 1 WHERE IdProyecto = :p"), {"p": proyecto}
    )
    assert "foreign key" in _rechazo(
        db, "UPDATE proyectos SET IdLineaServicio = 999 WHERE IdProyecto = :p", p=proyecto
    )


# ----------------------------------------------------------------------------- contratos

_CONTRATO = (
    "INSERT INTO contratosdeproyectos (IdProyecto, NroDocumentoProyecto, IdContratante1, "
    "NombreConsorcio, PorcentajeParticipacion, TipoContrato) "
    "VALUES (:p, :n, :c, :consorcio, :porcentaje, 'PRINCIPAL')"
)


def test_datos_de_consorcio_completos(db: Session) -> None:
    cliente = f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente)
    base = {"p": proyecto, "c": cliente}

    db.execute(text(_CONTRATO), {**base, "n": "C-1", "consorcio": "CONSORCIO GM", "porcentaje": 60})
    assert "chk_contrato_consorcio" in _rechazo(
        db, _CONTRATO, **base, n="C-2", consorcio="CONSORCIO GM", porcentaje=None
    )
    assert "chk_contrato_participacion" in _rechazo(
        db, _CONTRATO, **base, n="C-3", consorcio="CONSORCIO GM", porcentaje=100
    )


def test_enlaces_de_documentos_por_https(db: Session) -> None:
    cliente = f.crear_cliente(db)
    proyecto = f.crear_proyecto(db, cliente)
    db.execute(
        text(_CONTRATO),
        {"p": proyecto, "c": cliente, "n": "C-1", "consorcio": None, "porcentaje": None},
    )
    contrato = db.execute(text("SELECT MAX(IdContratoProyecto) FROM contratosdeproyectos")).scalar()
    sql = (
        "INSERT INTO contratodocumentos (IdContratoProyecto, TipoDocumento, Hipervinculo) "
        "VALUES (:c, 'INSTRUMENTO', :h)"
    )

    db.execute(text(sql), {"c": contrato, "h": "https://drive.google.com/file/d/abc/view"})
    assert "chk_contratodocumentos_enlace" in _rechazo(
        db, sql, c=contrato, h="http://drive.google.com/x"
    )
