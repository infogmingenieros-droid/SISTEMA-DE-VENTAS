"""Descubrimiento y validación de migraciones (sin base de datos)."""

from pathlib import Path
from types import TracebackType
from typing import Any, Self

import pytest

from app.herramientas.migraciones import ErrorMigracion, Migracion, descubrir, pendientes


def _crear(directorio: Path, *nombres: str) -> None:
    for nombre in nombres:
        (directorio / nombre).write_text("SELECT 1;\n", encoding="utf-8")


def test_las_migraciones_del_repositorio_son_validas() -> None:
    migraciones = descubrir()

    assert migraciones[0].archivo == "001_identidad_y_auditoria.sql"
    assert all(len(m.checksum) == 64 for m in migraciones)


def test_ordena_por_version(tmp_path: Path) -> None:
    _crear(tmp_path, "002_b.sql", "001_a.sql")

    assert [m.version for m in descubrir(tmp_path)] == ["001", "002"]


@pytest.mark.parametrize(
    "nombres",
    [("001_a.sql", "003_c.sql"), ("002_b.sql",), ("1_a.sql",), ("001_Mayusculas.sql",)],
    ids=["salto", "no-empieza-en-001", "sin-tres-digitos", "mayusculas"],
)
def test_rechaza_numeracion_o_nombres_invalidos(tmp_path: Path, nombres: tuple[str, ...]) -> None:
    _crear(tmp_path, *nombres)

    with pytest.raises(ErrorMigracion):
        descubrir(tmp_path)


def test_checksum_independiente_de_saltos_de_linea(tmp_path: Path) -> None:
    (tmp_path / "001_lf.sql").write_bytes(b"SELECT 1;\nSELECT 2;\n")
    otra = tmp_path / "otra"
    otra.mkdir()
    (otra / "001_lf.sql").write_bytes(b"SELECT 1;\r\nSELECT 2;\r\n")

    assert descubrir(tmp_path)[0].checksum == descubrir(otra)[0].checksum


class _CursorFalso:
    def __init__(self, aplicadas: list[tuple[str, str]]) -> None:
        self._aplicadas = aplicadas

    def __enter__(self) -> Self:
        return self

    def __exit__(
        self,
        tipo: type[BaseException] | None,
        exc: BaseException | None,
        traza: TracebackType | None,
    ) -> None:
        return None

    def execute(self, *_: Any) -> None:
        return None

    def fetchall(self) -> list[tuple[str, str]]:
        return self._aplicadas


class _ConexionFalsa:
    def __init__(self, aplicadas: list[tuple[str, str]]) -> None:
        self._aplicadas = aplicadas

    def cursor(self) -> _CursorFalso:
        return _CursorFalso(self._aplicadas)


def _migracion(tmp_path: Path) -> Migracion:
    _crear(tmp_path, "001_a.sql")
    return descubrir(tmp_path)[0]


def test_pendientes_omite_lo_aplicado(tmp_path: Path) -> None:
    migracion = _migracion(tmp_path)
    conexion = _ConexionFalsa([("001", migracion.checksum)])

    assert pendientes(conexion, [migracion]) == []  # type: ignore[arg-type]


def test_detecta_migracion_editada_despues_de_aplicarse(tmp_path: Path) -> None:
    migracion = _migracion(tmp_path)
    conexion = _ConexionFalsa([("001", "0" * 64)])

    with pytest.raises(ErrorMigracion, match="cambió después de aplicarse"):
        pendientes(conexion, [migracion])  # type: ignore[arg-type]


def test_detecta_version_aplicada_sin_archivo(tmp_path: Path) -> None:
    migracion = _migracion(tmp_path)
    conexion = _ConexionFalsa([("001", migracion.checksum), ("002", "0" * 64)])

    with pytest.raises(ErrorMigracion, match="no existe su archivo"):
        pendientes(conexion, [migracion])  # type: ignore[arg-type]
