"""Herramientas de línea de comandos: migraciones y creación del primer administrador."""

from collections.abc import Callable, Iterator
from contextlib import nullcontext

import pytest
from pydantic import SecretStr
from sqlalchemy import Engine, select
from sqlalchemy.orm import Session

from app.core.config import Entorno, Settings, settings
from app.herramientas import crear_admin, migrar
from app.models.identidad import UsuarioDB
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
