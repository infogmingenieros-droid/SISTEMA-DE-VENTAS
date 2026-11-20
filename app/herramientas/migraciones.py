"""Migraciones de esquema versionadas (`migrations/NNN_descripcion.sql`).

Cada migración aplicada queda registrada en `sis_migracion` con su checksum SHA-256.
Si un archivo ya aplicado cambia, el ejecutor se detiene: una migración aplicada nunca
se edita, se corrige con una nueva.

MySQL confirma implícitamente cada sentencia DDL, por lo que una migración no es
atómica: si falla a mitad, se informa la sentencia y se corrige manualmente antes de
volver a ejecutar.
"""

from __future__ import annotations

import hashlib
import re
import time
from collections.abc import Callable
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path

from pymysql.connections import Connection
from pymysql.cursors import Cursor

from app.core.config import PROJECT_ROOT
from app.herramientas.sql import sentencias_sql

RUTA_MIGRACIONES = PROJECT_ROOT / "migrations"

_NOMBRE_VALIDO = re.compile(r"^(\d{3})_[a-z0-9_]+\.sql$")

DDL_CONTROL = """
CREATE TABLE IF NOT EXISTS sis_migracion (
  Version     CHAR(3)      NOT NULL,
  Archivo     VARCHAR(120) NOT NULL,
  Checksum    CHAR(64)     NOT NULL COMMENT 'SHA-256 del archivo (saltos de línea normalizados)',
  AplicadaEn  DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  AplicadaPor VARCHAR(100) NOT NULL,
  DuracionMs  INT UNSIGNED NOT NULL,
  PRIMARY KEY (Version)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Control de migraciones de esquema aplicadas'
"""


class ErrorMigracion(RuntimeError):
    """El conjunto de migraciones es inconsistente o una migración falló."""


@dataclass(frozen=True)
class Migracion:
    version: str
    ruta: Path

    @property
    def archivo(self) -> str:
        return self.ruta.name

    @cached_property
    def contenido(self) -> str:
        # Normalizado para que el checksum no dependa de la plataforma (CRLF/LF).
        return self.ruta.read_text(encoding="utf-8").replace("\r\n", "\n")

    @cached_property
    def checksum(self) -> str:
        return hashlib.sha256(self.contenido.encode("utf-8")).hexdigest()


def descubrir(directorio: Path = RUTA_MIGRACIONES) -> list[Migracion]:
    """Migraciones del directorio, en orden y sin saltos de numeración."""
    migraciones: list[Migracion] = []
    for ruta in sorted(directorio.glob("*.sql")):
        coincidencia = _NOMBRE_VALIDO.fullmatch(ruta.name)
        if coincidencia is None:
            raise ErrorMigracion(f"Nombre de migración inválido: {ruta.name}")
        migraciones.append(Migracion(version=coincidencia.group(1), ruta=ruta))

    for esperado, migracion in enumerate(migraciones, start=1):
        if migracion.version != f"{esperado:03d}":
            raise ErrorMigracion(
                f"Numeración inconsistente: se esperaba {esperado:03d} y se encontró "
                f"{migracion.archivo}."
            )
    return migraciones


def _aplicadas(cursor: Cursor) -> dict[str, str]:
    cursor.execute(DDL_CONTROL)
    cursor.execute("SELECT Version, Checksum FROM sis_migracion ORDER BY Version")
    return {str(version): str(checksum) for version, checksum in cursor.fetchall()}


def pendientes(conexion: Connection[Cursor], migraciones: list[Migracion]) -> list[Migracion]:
    """Valida lo ya aplicado contra los archivos y devuelve lo pendiente."""
    with conexion.cursor() as cursor:
        aplicadas = _aplicadas(cursor)

    por_version = {m.version: m for m in migraciones}
    for version, checksum in aplicadas.items():
        migracion = por_version.get(version)
        if migracion is None:
            raise ErrorMigracion(
                f"La base tiene aplicada la versión {version} y no existe su archivo."
            )
        if migracion.checksum != checksum:
            raise ErrorMigracion(
                f"{migracion.archivo} cambió después de aplicarse. "
                "Una migración aplicada no se edita: cree una nueva."
            )
    return [m for m in migraciones if m.version not in aplicadas]


def aplicar(
    conexion: Connection[Cursor],
    migraciones: list[Migracion],
    *,
    al_aplicar: Callable[[Migracion, int], None] | None = None,
) -> list[Migracion]:
    """Aplica en orden las migraciones pendientes. La conexión debe ser `autocommit`."""
    por_aplicar = pendientes(conexion, migraciones)
    with conexion.cursor() as cursor:
        cursor.execute("SELECT CURRENT_USER()")
        fila = cursor.fetchone()
        actor = str(fila[0]) if fila else "desconocido"
        for migracion in por_aplicar:
            inicio = time.perf_counter()
            for indice, sentencia in enumerate(sentencias_sql(migracion.contenido), start=1):
                try:
                    cursor.execute(sentencia)
                except Exception as exc:
                    raise ErrorMigracion(
                        f"{migracion.archivo}: falló la sentencia {indice}: {exc}"
                    ) from exc
            duracion_ms = round((time.perf_counter() - inicio) * 1000)
            cursor.execute(
                "INSERT INTO sis_migracion (Version, Archivo, Checksum, AplicadaPor, DuracionMs) "
                "VALUES (%s, %s, %s, %s, %s)",
                (migracion.version, migracion.archivo, migracion.checksum, actor, duracion_ms),
            )
            if al_aplicar is not None:
                al_aplicar(migracion, duracion_ms)
    return por_aplicar
