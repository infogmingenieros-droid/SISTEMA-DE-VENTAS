"""Migración 001: catálogo, matriz de permisos aprobada, reglas en triggers y modelos ORM."""

import pytest
from sqlalchemy import text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

import app.models  # noqa: F401 - registra todas las tablas en Base
from app.core.database import Base
from app.herramientas.migraciones import descubrir
from app.seguridad.permisos import Permiso, Rol
from tests.integracion import fabricas as f

TODOS = {p.value for p in Permiso}

# Matriz aprobada por Gerencia el 2026-11-20.
MATRIZ_APROBADA: dict[str, set[str]] = {
    "ADMINISTRADOR": TODOS,
    "GERENCIA": TODOS - {"usuarios:gestionar", "parametros:gestionar"},
    "VENTAS": {
        "clientes:leer",
        "clientes:escribir",
        "proyectos:leer",
        "proyectos:escribir",
        "comprobantes:leer",
        "comprobantes:borrador",
        "detracciones:leer",
        "cobranzas:leer",
        "reportes:leer",
    },
    "CONTABILIDAD": {
        "clientes:leer",
        "proyectos:leer",
        "comprobantes:leer",
        "comprobantes:borrador",
        "comprobantes:emitir",
        "comprobantes:anular",
        "detracciones:leer",
        "detracciones:gestionar",
        "cobranzas:leer",
        "cobranzas:registrar",
        "conciliacion:gestionar",
        "ajustes:aprobar_menor",
        "reportes:leer",
    },
    "PRACTICANTE": set(),
}

LECTURA_OPERATIVA = {
    "clientes:leer",
    "proyectos:leer",
    "comprobantes:leer",
    "detracciones:leer",
    "cobranzas:leer",
    "reportes:leer",
}


def _valores(db: Session, sql: str, **parametros: object) -> set[str]:
    return {str(fila[0]) for fila in db.execute(text(sql), parametros)}


def test_catalogo_de_permisos_coincide_con_el_codigo(db: Session) -> None:
    assert _valores(db, "SELECT Codigo FROM iam_permiso") == TODOS
    assert _valores(db, "SELECT Codigo FROM iam_rol") == {r.value for r in Rol}


def test_permisos_de_lectura_operativa(db: Session) -> None:
    assert _valores(db, "SELECT Codigo FROM iam_permiso WHERE EsLecturaOperativa = 1") == (
        LECTURA_OPERATIVA
    )


@pytest.mark.parametrize("rol", list(MATRIZ_APROBADA))
def test_matriz_de_permisos_aprobada(db: Session, rol: str) -> None:
    permisos = _valores(
        db,
        "SELECT p.Codigo FROM iam_rol_permiso rp "
        "JOIN iam_rol r ON r.IdRol = rp.IdRol JOIN iam_permiso p ON p.IdPermiso = rp.IdPermiso "
        "WHERE r.Codigo = :rol",
        rol=rol,
    )
    assert permisos == MATRIZ_APROBADA[rol]


def test_la_tabla_heredada_usuarios_no_se_modifica(db: Session) -> None:
    columnas = _valores(
        db,
        "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'usuarios'",
    )
    assert columnas == {"IdUsuario", "username", "pass", "estado", "codigoempresa"}


def test_migraciones_registradas_con_su_checksum(db: Session) -> None:
    registradas = dict(
        db.execute(text("SELECT Version, Checksum FROM sis_migracion")).tuples().all()
    )
    assert registradas == {m.version: m.checksum for m in descubrir()}


@pytest.mark.parametrize(
    "tabla",
    [
        t
        for t in Base.metadata.tables
        if t.startswith(("iam_", "aud_", "cat_", "par_", "fac_", "tes_"))
        or t
        in {
            "notacredito_referencia",
            "proyecto_ubicacion",
            "comprobante_cuota",
            "depositosbanco",
            "pagosfactura",
            "regularizacionesfactura",
        }
    ],
)
def test_modelos_orm_de_tablas_propias_coinciden_con_la_base(db: Session, tabla: str) -> None:
    en_base = _valores(
        db,
        "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :tabla",
        tabla=tabla,
    )
    en_modelo = {c.name for c in Base.metadata.tables[tabla].columns}
    assert en_modelo == en_base


# ----------------------------------------------------------------------------- triggers


def _signal(db: Session, sql: str, **parametros: object) -> str:
    with pytest.raises(OperationalError) as error, db.begin_nested():
        db.execute(text(sql), parametros)
    codigo, mensaje = error.value.orig.args  # type: ignore[union-attr]
    assert codigo == 1644
    return str(mensaje)


def test_auditoria_inmutable(db: Session) -> None:
    db.execute(text("INSERT INTO aud_evento (Accion, Entidad) VALUES ('CREAR', 'prueba')"))

    assert "no se puede modificar" in _signal(db, "UPDATE aud_evento SET Accion = 'X'")
    assert "no se puede eliminar" in _signal(db, "DELETE FROM aud_evento")


def test_permiso_individual_solo_de_lectura(db: Session) -> None:
    id_usuario, _ = f.crear_usuario(db, roles=["PRACTICANTE"])

    mensaje = _signal(
        db,
        "INSERT INTO iam_usuario_permiso (IdUsuario, IdPermiso) "
        "SELECT :u, IdPermiso FROM iam_permiso WHERE Codigo = 'comprobantes:emitir'",
        u=id_usuario,
    )
    assert "lectura" in mensaje


def test_rol_practicante_solo_lectura(db: Session) -> None:
    mensaje = _signal(
        db,
        "INSERT INTO iam_rol_permiso (IdRol, IdPermiso) "
        "SELECT 5, IdPermiso FROM iam_permiso WHERE Codigo = 'auditoria:leer'",
    )
    assert "Practicante" in mensaje


def test_rol_administrador_conserva_sus_permisos(db: Session) -> None:
    assert "Administrador" in _signal(db, "DELETE FROM iam_rol_permiso WHERE IdRol = 1")


def test_nombre_de_usuario_en_minusculas(db: Session) -> None:
    with pytest.raises(OperationalError), db.begin_nested():
        db.execute(
            text(
                "INSERT INTO iam_usuario (Usuario, Correo, NombreCompleto, HashClave) "
                "VALUES ('Mayusculas', 'm@x.pe', 'Nombre', 'hash')"
            )
        )
