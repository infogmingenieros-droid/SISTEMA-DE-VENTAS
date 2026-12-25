"""Herramientas de línea de comandos: migraciones, primer administrador y respaldo limpio."""

import re
from collections.abc import Callable, Iterator
from contextlib import nullcontext
from pathlib import Path

import pymysql
import pytest
from pydantic import SecretStr
from sqlalchemy import Engine, select
from sqlalchemy.orm import Session

from app.core.config import Entorno, Settings, settings
from app.herramientas import crear_admin, exportar_ventas, migrar
from app.models.identidad import UsuarioDB
from app.seguridad import claves
from tests.integracion import fabricas as f
from tests.integracion.conftest import _credencial_admin


@pytest.fixture
def config_migraciones(motor_pruebas: Engine) -> Iterator[Settings]:
    usuario, clave = _credencial_admin()
    yield settings.model_copy(
        update={"MIGRACIONES_DB_USER": usuario, "MIGRACIONES_DB_PASSWORD": SecretStr(clave)}
    )


def test_estado_de_migraciones(
    config_migraciones: Settings, capsys: pytest.CaptureFixture[str]
) -> None:
    codigo = migrar.main([], config=config_migraciones)

    salida = capsys.readouterr().out
    assert codigo == 0
    assert "gmingenieros_test" in salida
    assert "pendientes: 0" in salida


def test_aplicar_sin_pendientes(
    config_migraciones: Settings, capsys: pytest.CaptureFixture[str]
) -> None:
    codigo = migrar.main(["--aplicar"], config=config_migraciones)

    assert codigo == 0
    assert "0 migración(es) aplicada(s)" in capsys.readouterr().out


def test_produccion_exige_confirmacion(
    config_migraciones: Settings, capsys: pytest.CaptureFixture[str]
) -> None:
    produccion = config_migraciones.model_copy(update={"ENTORNO": Entorno.PRODUCCION})

    codigo = migrar.main(["--aplicar"], config=produccion)

    assert codigo == 2
    assert "--confirmar-produccion" in capsys.readouterr().err


# ----------------------------------------------------------------------------- crear_admin

CLAVE = "Clave-Admin-Inicial-2026"


def _lector(*respuestas: str) -> Callable[[str], str]:
    pendientes = list(respuestas)
    return lambda _: pendientes.pop(0)


@pytest.fixture
def sesion_herramienta(db: Session, monkeypatch: pytest.MonkeyPatch) -> Session:
    monkeypatch.setattr(crear_admin, "SessionLocal", lambda: nullcontext(db))
    monkeypatch.delenv("ADMIN_CLAVE_INICIAL", raising=False)
    return db


ARGUMENTOS = ["--usuario", "eleazar", "--correo", "eleazar@gm.com.pe", "--nombre", "Eleazar"]


def test_crea_el_primer_administrador(
    sesion_herramienta: Session, capsys: pytest.CaptureFixture[str]
) -> None:
    codigo = crear_admin.main(ARGUMENTOS, leer=_lector(CLAVE, CLAVE))

    assert codigo == 0
    assert "Administrador creado" in capsys.readouterr().out
    usuario = sesion_herramienta.scalars(
        select(UsuarioDB).where(UsuarioDB.usuario == "eleazar")
    ).one()
    assert usuario.debe_cambiar_clave is False
    assert CLAVE not in usuario.hash_clave


def test_no_crea_un_segundo_administrador(
    sesion_herramienta: Session, capsys: pytest.CaptureFixture[str]
) -> None:
    f.crear_usuario(sesion_herramienta, roles=["ADMINISTRADOR"])

    codigo = crear_admin.main(ARGUMENTOS, leer=_lector(CLAVE, CLAVE))

    assert codigo == 1
    assert "Ya existe un Administrador" in capsys.readouterr().err


def test_claves_que_no_coinciden(
    sesion_herramienta: Session, capsys: pytest.CaptureFixture[str]
) -> None:
    codigo = crear_admin.main(ARGUMENTOS, leer=_lector(CLAVE, "otra"))

    assert codigo == 1
    assert "no coinciden" in capsys.readouterr().err


def test_clave_desde_variable_de_entorno_y_politica(
    sesion_herramienta: Session, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.setenv("ADMIN_CLAVE_INICIAL", "corta")

    codigo = crear_admin.main(ARGUMENTOS, leer=_lector())

    assert codigo == 1
    assert "al menos 12" in capsys.readouterr().err


# ----------------------------------------------------------------------------- exportar_ventas


@pytest.fixture
def usuario_con_clave(config_migraciones: Settings) -> Iterator[str]:
    """Usuario confirmado en la base (el respaldo solo ve datos confirmados); se borra al final."""
    hash_real = claves.hashear(CLAVE)
    conexion = migrar.conectar(config_migraciones)
    try:
        with conexion.cursor() as cursor:
            cursor.execute(
                "INSERT INTO iam_usuario (Usuario, Correo, NombreCompleto, HashClave, Activo, "
                "DebeCambiarClave) VALUES ('respaldo', 'respaldo@gm.com.pe', 'Respaldo', %s, 1, 0)",
                (hash_real,),
            )
        yield hash_real
    finally:
        with conexion.cursor() as cursor:
            cursor.execute("DELETE FROM iam_usuario WHERE Usuario = 'respaldo'")
        conexion.close()


def _triggers_de_ventas(config: Settings) -> int:
    conexion = migrar.conectar(config)
    try:
        with conexion.cursor() as cursor:
            cursor.execute(
                "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()"
            )
            fila = cursor.fetchone()
            return int(fila[0]) if fila else 0
    finally:
        conexion.close()


def test_respaldo_limpio_se_importa_identico(
    config_migraciones: Settings,
    usuario_con_clave: str,
    tmp_path: Path,
    capsys: pytest.CaptureFixture[str],
) -> None:
    archivo = tmp_path / "ventas.sql"

    codigo = exportar_ventas.main(
        ["--salida", str(archivo), "--verificar"], config=config_migraciones
    )

    salida = capsys.readouterr()
    assert codigo == 0, salida.err
    assert "verificado" in salida.out
    texto = archivo.read_text(encoding="utf-8")
    creadas = re.findall(r"^CREATE TABLE `(\w+)`", texto, flags=re.MULTILINE)
    assert creadas == list(exportar_ventas.TABLAS_VENTAS)
    assert len(creadas) == 45
    assert not {"empleados", "cuentasbancarias", "clientes", "usuarios", "credenciales"} & set(
        creadas
    )
    # Todos los triggers de la base de pruebas son del sistema de ventas.
    assert len(re.findall(r"^CREATE TRIGGER", texto, flags=re.MULTILINE)) == _triggers_de_ventas(
        config_migraciones
    )
    assert len(re.findall(r"^CREATE PROCEDURE", texto, flags=re.MULTILINE)) == 7
    assert "DEFINER=" not in texto
    assert "INSERT INTO `iam_sesion`" not in texto
    assert usuario_con_clave not in texto
    assert exportar_ventas.HASH_SIN_CREDENCIAL in texto
    assert "INSERT INTO `sis_migracion`" in texto


def test_respaldo_solo_se_importa_en_una_base_vacia(
    config_migraciones: Settings, tmp_path: Path
) -> None:
    conexion = migrar.conectar(config_migraciones)
    resumen = exportar_ventas.exportar(conexion, tmp_path / "ventas.sql")
    base = "gmventas_verificacion_0000test"
    try:
        with conexion.cursor() as cursor:
            cursor.execute(f"CREATE DATABASE `{base}`")
            cursor.execute(f"USE `{base}`")
        assert exportar_ventas.importar(conexion, resumen.archivo) > 0

        with pytest.raises(pymysql.MySQLError, match="no está vacía"):
            exportar_ventas.importar(conexion, resumen.archivo)
    finally:
        with conexion.cursor() as cursor:
            cursor.execute(f"DROP DATABASE IF EXISTS `{base}`")
        conexion.close()


def test_respaldo_nunca_desde_produccion(
    config_migraciones: Settings, tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    produccion = config_migraciones.model_copy(update={"ENTORNO": Entorno.PRODUCCION})

    codigo = exportar_ventas.main(["--salida", str(tmp_path / "x.sql")], config=produccion)

    assert codigo == 2
    assert "nunca con ENTORNO=produccion" in capsys.readouterr().err
    assert not (tmp_path / "x.sql").exists()
