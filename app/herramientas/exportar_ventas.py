"""Respaldo limpio del sistema de ventas para una base MySQL nueva (Railway o un esquema propio).

Uso:
    uv run python -m app.herramientas.exportar_ventas               # genera el .sql en respaldos/
    uv run python -m app.herramientas.exportar_ventas --verificar   # además lo prueba en una
                                                                    # base temporal local
    uv run python -m app.herramientas.exportar_ventas --salida RUTA

Lee la base de `.env` con el usuario de migraciones (como `migrar`) y nunca corre con
ENTORNO=produccion: el respaldo se genera desde la base local ya migrada y revisada.

El archivo contiene solo lo del sistema de ventas:
- Las tablas de `TABLAS_VENTAS` (propias, heredadas que usa la API y catálogos compartidos que
  lee) con sus datos, sus triggers y los procedimientos propios de `PROCEDIMIENTOS`, que los
  triggers y las migraciones invocan. Incluye `sis_migracion`, así el ejecutor de migraciones
  de la base nueva sabe qué versiones ya están aplicadas.
- Sin las tablas de otros sistemas de GM ni las heredadas sin uso, sin cláusulas DEFINER (los
  objetos quedan a nombre de quien importa) y sin sesiones (`iam_sesion` va vacía).
- Los usuarios del sistema se conservan, porque la auditoría y los registros los referencian,
  pero sin credencial: hash inutilizable, inactivos y con cambio de clave obligatorio. En la base
  nueva se crea el Administrador real con `python -m app.herramientas.crear_admin`.

Se importa solo en una base vacía: la primera sentencia detiene la importación si la base de
destino ya tiene tablas (así nunca se mezcla con una base compartida).

    mysql --host=<host> --port=<puerto> --user=<usuario> -p <base_nueva> < respaldo.sql
"""

from __future__ import annotations

import argparse
import re
import secrets
import sys
from collections.abc import Iterator, Sequence
from contextlib import contextmanager
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, TextIO

import pymysql

from app.core.config import Settings, settings
from app.herramientas.migraciones import ErrorMigracion, descubrir, pendientes
from app.herramientas.migrar import conectar
from app.herramientas.sql import quitar_definer, sentencias_sql

type Conexion = pymysql.connections.Connection[pymysql.cursors.Cursor]

RAIZ = Path(__file__).resolve().parents[2]
CARPETA_RESPALDOS = RAIZ / "respaldos"  # ignorada por .gitignore: nunca se versiona

# 45 tablas: 23 propias (prefijos de migrations/README.md), 17 heredadas que usa la API y
# 5 catálogos compartidos que la API lee.
TABLAS_PROPIAS: tuple[str, ...] = (
    "aud_evento",
    "cat_linea_servicio",
    "cat_tipo_entregable",
    "fac_borrador",
    "fac_borrador_concepto",
    "fac_borrador_cuota",
    "fac_borrador_referencia",
    "fac_serie",
    "iam_permiso",
    "iam_rol",
    "iam_rol_permiso",
    "iam_sesion",
    "iam_usuario",
    "iam_usuario_permiso",
    "iam_usuario_rol",
    "par_feriado",
    "par_parametro",
    "par_tasa",
    "sis_correccion_historica",
    "sis_migracion",
    "tes_cuenta_empresa",
    "tes_movimiento_bancario",
    "tes_movimiento_detraccion",
)
TABLAS_HEREDADAS: tuple[str, ...] = (
    "comprobante_cuota",
    "comprobanteconceptos",
    "comprobantespago",
    "comprobantesrelacionados",
    "contratantedirecciones",
    "contratantes",
    "contratodocumentos",
    "contratosdeproyectos",
    "depositosbanco",
    "detracciones",
    "notacredito_referencia",
    "notascredito",
    "pagosfactura",
    "proyecto_ubicacion",
    "proyectos",
    "proyectoxcontratante",
    "regularizacionesfactura",
)
CATALOGOS_COMPARTIDOS: tuple[str, ...] = (
    "bancos",
    "empresaemisora",
    "monedas",
    "tiposcomprobante",
    "ubigeo",
)
TABLAS_VENTAS: tuple[str, ...] = tuple(
    sorted(TABLAS_PROPIAS + TABLAS_HEREDADAS + CATALOGOS_COMPARTIDOS)
)
PREFIJOS_PROPIOS: tuple[str, ...] = ("aud_", "cat_", "fac_", "iam_", "par_", "sis_", "tes_")

PROCEDIMIENTOS: tuple[str, ...] = (
    "sis_exigir",
    "sp_validar_ajuste_saldo",
    "sp_validar_cuenta_deposito",
    "sp_validar_fecha_abono",
    "sp_validar_fecha_detraccion",
    "sp_validar_referencia_nc",
    "sp_validar_vigencia_tasa",
)

SIN_DATOS: frozenset[str] = frozenset({"iam_sesion"})

# No es un hash Argon2: `claves.verificar` lo trata como clave incorrecta.
HASH_SIN_CREDENCIAL = "!sin-credencial: retirada al generar el respaldo"
USUARIO_SIN_CREDENCIAL: dict[str, Any] = {
    "HashClave": HASH_SIN_CREDENCIAL,
    "Activo": 0,
    "DebeCambiarClave": 1,
    "IntentosFallidos": 0,
    "BloqueadoHasta": None,
}
REEMPLAZOS: dict[str, dict[str, Any]] = {"iam_usuario": USUARIO_SIN_CREDENCIAL}

FILAS_POR_INSERT = 200
_CALL = re.compile(r"\bCALL\s+`?(\w+)`?", re.IGNORECASE)
_BASE_TEMPORAL = re.compile(r"gmventas_verificacion_[0-9a-f]{8}")

# Si la base de destino tiene tablas, PREPARE falla con «Table '…ERROR: la base de destino no
# está vacía' doesn't exist» y la importación se detiene antes de crear nada.
SALVAGUARDA = (
    "SET @respaldo_tablas = (SELECT COUNT(*) FROM information_schema.TABLES "
    "WHERE TABLE_SCHEMA = DATABASE());\n"
    "SET @respaldo_guardia = IF(@respaldo_tablas = 0, 'DO 0', "
    "'SELECT * FROM `ERROR: la base de destino no está vacía`');\n"
    "PREPARE respaldo_guardia FROM @respaldo_guardia;\n"
    "EXECUTE respaldo_guardia;\n"
    "DEALLOCATE PREPARE respaldo_guardia;\n"
)


class ErrorExportacion(Exception):
    """El respaldo no se puede generar o no pasó la verificación."""


@dataclass
class Resumen:
    archivo: Path
    version: str
    filas: dict[str, int] = field(default_factory=dict)
    triggers: list[str] = field(default_factory=list)
    procedimientos: list[str] = field(default_factory=list)

    @property
    def total_filas(self) -> int:
        return sum(self.filas.values())


# ----------------------------------------------------------------------------- lectura


def _filas(cursor: pymysql.cursors.Cursor, sql: str, *args: Any) -> list[tuple[Any, ...]]:
    cursor.execute(sql, args or None)
    return list(cursor.fetchall())


def _validar_origen(cursor: pymysql.cursors.Cursor) -> None:
    """Las tablas existen, la lista está completa y sus llaves no salen del sistema de ventas."""
    tablas = {
        str(t)
        for (t,) in _filas(
            cursor,
            "SELECT TABLE_NAME FROM information_schema.TABLES "
            "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE'",
        )
    }
    faltan = sorted(set(TABLAS_VENTAS) - tablas)
    if faltan:
        raise ErrorExportacion(f"Faltan tablas del sistema de ventas: {', '.join(faltan)}.")
    nuevas = sorted(t for t in tablas - set(TABLAS_VENTAS) if t.startswith(PREFIJOS_PROPIOS))
    if nuevas:
        raise ErrorExportacion(
            f"Tablas propias que no están en TABLAS_VENTAS: {', '.join(nuevas)}. "
            "Agréguelas a la herramienta."
        )
    fuera = _filas(
        cursor,
        "SELECT DISTINCT TABLE_NAME, REFERENCED_TABLE_NAME "
        "FROM information_schema.KEY_COLUMN_USAGE "
        "WHERE TABLE_SCHEMA = DATABASE() AND REFERENCED_TABLE_NAME IS NOT NULL",
    )
    externas = sorted(
        f"{t} → {r}" for t, r in fuera if t in TABLAS_VENTAS and r not in TABLAS_VENTAS
    )
    if externas:
        raise ErrorExportacion(f"Llaves foráneas fuera del respaldo: {', '.join(externas)}.")


def _columnas(cursor: pymysql.cursors.Cursor, tabla: str) -> list[str]:
    """Columnas que se insertan: las generadas las vuelve a calcular la base."""
    return [
        str(c)
        for (c,) in _filas(
            cursor,
            "SELECT COLUMN_NAME FROM information_schema.COLUMNS "
            "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = %s AND GENERATION_EXPRESSION = '' "
            "ORDER BY ORDINAL_POSITION",
            tabla,
        )
    ]


def _llave(cursor: pymysql.cursors.Cursor, tabla: str) -> list[str]:
    return [
        str(c)
        for (c,) in _filas(
            cursor,
            "SELECT COLUMN_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() "
            "AND TABLE_NAME = %s AND INDEX_NAME = 'PRIMARY' ORDER BY SEQ_IN_INDEX",
            tabla,
        )
    ]


def _identificador(nombre: str) -> str:
    return "`" + nombre.replace("`", "``") + "`"


def _triggers(cursor: pymysql.cursors.Cursor) -> list[str]:
    """Triggers de las tablas del respaldo, en su orden de ejecución."""
    filas = _filas(
        cursor,
        "SELECT TRIGGER_NAME, EVENT_OBJECT_TABLE FROM information_schema.TRIGGERS "
        "WHERE TRIGGER_SCHEMA = DATABASE() "
        "ORDER BY EVENT_OBJECT_TABLE, ACTION_TIMING, EVENT_MANIPULATION, ACTION_ORDER",
    )
    return [str(n) for n, tabla in filas if tabla in TABLAS_VENTAS]


def _sesion_del_objeto(sql_mode: str, juego: str, intercalacion: str) -> str:
    return (
        f"SET SESSION sql_mode = '{sql_mode}';\n"
        f"SET SESSION character_set_client = {juego};\n"
        f"SET SESSION collation_connection = {intercalacion};\n"
    )


def _bloque(sentencia: str) -> str:
    return f"DELIMITER ;;\n{quitar_definer(sentencia).strip()};;\nDELIMITER ;\n"


@contextmanager
def _instantanea(conexion: Conexion) -> Iterator[pymysql.cursors.Cursor]:
    """Lectura coherente de todas las tablas, sin escribir nada."""
    with conexion.cursor() as cursor:
        cursor.execute("SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ")
        cursor.execute("START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY")
        try:
            yield cursor
        finally:
            cursor.execute("ROLLBACK")


# ----------------------------------------------------------------------------- escritura


def _escribir_datos(
    salida: TextIO,
    conexion: Conexion,
    cursor: pymysql.cursors.Cursor,
    tabla: str,
) -> int:
    if tabla in SIN_DATOS:
        return 0
    columnas = _columnas(cursor, tabla)
    orden = _llave(cursor, tabla) or columnas
    reemplazos = REEMPLAZOS.get(tabla, {})
    lista = ", ".join(_identificador(c) for c in columnas)
    cursor.execute(
        f"SELECT {lista} FROM {_identificador(tabla)} "  # noqa: S608 - nombres de information_schema
        f"ORDER BY {', '.join(_identificador(c) for c in orden)}"
    )
    total = 0
    while lote := cursor.fetchmany(FILAS_POR_INSERT):
        valores = []
        for fila in lote:
            datos = dict(zip(columnas, fila, strict=True)) | reemplazos
            valores.append("(" + ", ".join(conexion.escape(datos[c]) for c in columnas) + ")")
        salida.write(f"INSERT INTO {_identificador(tabla)} ({lista}) VALUES\n")
        salida.write(",\n".join(valores) + ";\n")
        total += len(lote)
    return total


def exportar(conexion: Conexion, archivo: Path) -> Resumen:
    """Escribe el respaldo de la base de `conexion` (sin pendientes de migrar) en `archivo`."""
    migraciones = descubrir()
    try:
        por_aplicar = pendientes(conexion, migraciones)
    except ErrorMigracion as exc:
        raise ErrorExportacion(str(exc)) from exc
    if por_aplicar:
        raise ErrorExportacion(
            f"Hay {len(por_aplicar)} migración(es) pendiente(s): aplíquelas antes del respaldo."
        )
    resumen = Resumen(archivo=archivo, version=migraciones[-1].version if migraciones else "000")

    with _instantanea(conexion) as cursor:
        _validar_origen(cursor)
        cursor.execute("SELECT DATABASE()")
        fila = cursor.fetchone()
        origen = str(fila[0]) if fila else "?"
        resumen.triggers = _triggers(cursor)
        archivo.parent.mkdir(parents=True, exist_ok=True)
        with archivo.open("w", encoding="utf-8", newline="\n") as salida:
            salida.write(
                "-- Respaldo limpio del sistema de ventas de GM Ingenieros y Consultores S.A.C.\n"
                f"-- Generado: {datetime.now(UTC):%Y-%m-%d %H:%M:%S} UTC desde la base «{origen}»"
                f" (migración {resumen.version}).\n"
                f"-- {len(TABLAS_VENTAS)} tablas, {len(resumen.triggers)} triggers y "
                f"{len(PROCEDIMIENTOS)} procedimientos; sin DEFINER, sin sesiones y sin "
                "credenciales.\n"
                "-- Contiene datos reales de la empresa: no versionarlo ni compartirlo.\n"
                "-- Importar solo en una base vacía (la primera sentencia lo verifica).\n\n"
            )
            salida.write(SALVAGUARDA)
            salida.write(
                "\nSET NAMES utf8mb4;\n"
                "SET @respaldo_sql_mode = @@SESSION.sql_mode;\n"
                "SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';\n"
                "SET SESSION time_zone = '+00:00';\n"
                "SET SESSION foreign_key_checks = 0;\n"
                "SET SESSION unique_checks = 0;\n"
            )
            for tabla in TABLAS_VENTAS:
                cursor.execute(f"SHOW CREATE TABLE {_identificador(tabla)}")
                definicion = cursor.fetchone()
                assert definicion is not None  # noqa: S101 - la tabla se validó arriba
                salida.write(f"\n-- Tabla {tabla}\n{definicion[1]};\n")
                resumen.filas[tabla] = _escribir_datos(salida, conexion, cursor, tabla)

            salida.write("\nSET SESSION foreign_key_checks = 1;\nSET SESSION unique_checks = 1;\n")
            llamados: set[str] = set()
            for nombre in PROCEDIMIENTOS:
                cursor.execute(f"SHOW CREATE PROCEDURE {_identificador(nombre)}")
                procedimiento = cursor.fetchone()
                if procedimiento is None or procedimiento[2] is None:
                    raise ErrorExportacion(f"No se puede leer el procedimiento {nombre}.")
                salida.write(f"\n-- Procedimiento {nombre}\n")
                salida.write(_sesion_del_objeto(procedimiento[1], *procedimiento[3:5]))
                salida.write(_bloque(procedimiento[2]))
                llamados |= {c.lower() for c in _CALL.findall(procedimiento[2])}
                resumen.procedimientos.append(nombre)
            for nombre in resumen.triggers:
                cursor.execute(f"SHOW CREATE TRIGGER {_identificador(nombre)}")
                trigger = cursor.fetchone()
                if trigger is None or trigger[2] is None:
                    raise ErrorExportacion(f"No se puede leer el trigger {nombre}.")
                salida.write(f"\n-- Trigger {nombre}\n")
                salida.write(_sesion_del_objeto(trigger[1], *trigger[3:5]))
                salida.write(_bloque(trigger[2]))
                llamados |= {c.lower() for c in _CALL.findall(trigger[2])}
            sin_incluir = sorted(llamados - set(PROCEDIMIENTOS))
            if sin_incluir:
                raise ErrorExportacion(
                    f"Los triggers llaman a procedimientos fuera del respaldo: {sin_incluir}."
                )
            salida.write(
                "\nSET SESSION sql_mode = @respaldo_sql_mode;\nSET NAMES utf8mb4;\n"
                "-- Fin del respaldo.\n"
            )
    return resumen


# ----------------------------------------------------------------------------- verificación


def importar(conexion: Conexion, archivo: Path) -> int:
    """Ejecuta el respaldo en la base actual de `conexion`. Devuelve las sentencias ejecutadas."""
    total = 0
    with conexion.cursor() as cursor:
        for sentencia in sentencias_sql(archivo.read_text(encoding="utf-8")):
            cursor.execute(sentencia)
            total += 1
    return total


def _conteos(cursor: pymysql.cursors.Cursor, base: str) -> dict[str, Any]:
    nombre = _identificador(base)
    filas: dict[str, int] = {}
    sumas: dict[str, int] = {}
    for tabla in TABLAS_VENTAS:
        cursor.execute(f"SELECT COUNT(*) FROM {nombre}.{_identificador(tabla)}")  # noqa: S608
        filas[tabla] = int(cursor.fetchone()[0])  # type: ignore[index]
        cursor.execute(f"CHECKSUM TABLE {nombre}.{_identificador(tabla)}")
        sumas[tabla] = int(cursor.fetchone()[1] or 0)  # type: ignore[index]
    objetos = {
        "tablas": "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = %s",
        "triggers": "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = %s",
        "rutinas": "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = %s",
    }
    resultado: dict[str, Any] = {"filas": filas, "sumas": sumas}
    for clave, sql in objetos.items():
        cursor.execute(sql, (base,))
        resultado[clave] = int(cursor.fetchone()[0])  # type: ignore[index]
    return resultado


def verificar(conexion: Conexion, resumen: Resumen) -> list[str]:
    """Importa el respaldo en una base temporal del mismo servidor, lo compara y la borra.

    Devuelve las diferencias encontradas (vacía si el respaldo es fiel).
    """
    cursor = conexion.cursor()
    cursor.execute("SELECT DATABASE()")
    origen = str(cursor.fetchone()[0])  # type: ignore[index]
    temporal = f"gmventas_verificacion_{secrets.token_hex(4)}"
    if not _BASE_TEMPORAL.fullmatch(temporal):  # pragma: no cover - defensa del nombre
        raise ErrorExportacion("Nombre de base temporal no permitido.")
    cursor.execute(
        f"CREATE DATABASE {_identificador(temporal)} "
        "CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci"
    )
    problemas: list[str] = []
    try:
        cursor.execute(f"USE {_identificador(temporal)}")
        importar(conexion, resumen.archivo)
        esperado, obtenido = _conteos(cursor, origen), _conteos(cursor, temporal)
        if obtenido["tablas"] != len(TABLAS_VENTAS):
            problemas.append(f"Tablas: {obtenido['tablas']} en vez de {len(TABLAS_VENTAS)}.")
        if obtenido["triggers"] != len(resumen.triggers):
            problemas.append(f"Triggers: {obtenido['triggers']} en vez de {len(resumen.triggers)}.")
        if obtenido["rutinas"] != len(PROCEDIMIENTOS):
            problemas.append(f"Rutinas: {obtenido['rutinas']} en vez de {len(PROCEDIMIENTOS)}.")
        for tabla in TABLAS_VENTAS:
            filas_origen = 0 if tabla in SIN_DATOS else esperado["filas"][tabla]
            if obtenido["filas"][tabla] != filas_origen:
                problemas.append(
                    f"{tabla}: {obtenido['filas'][tabla]} filas en vez de {filas_origen}."
                )
            elif (
                tabla not in SIN_DATOS
                and tabla not in REEMPLAZOS
                and obtenido["sumas"][tabla] != esperado["sumas"][tabla]
            ):
                problemas.append(f"{tabla}: el contenido difiere del origen (CHECKSUM TABLE).")
        cursor.execute(
            "SELECT COUNT(*) FROM iam_usuario WHERE HashClave <> %s OR Activo <> 0",
            (HASH_SIN_CREDENCIAL,),
        )
        if int(cursor.fetchone()[0]):  # type: ignore[index]
            problemas.append("iam_usuario conserva credenciales o usuarios activos.")
    finally:
        cursor.execute(f"DROP DATABASE IF EXISTS {_identificador(temporal)}")
        cursor.execute(f"USE {_identificador(origen)}")
        cursor.close()
    return problemas


# ----------------------------------------------------------------------------- línea de comandos


def archivo_por_defecto(ahora: datetime | None = None) -> Path:
    momento = ahora or datetime.now(UTC)
    return CARPETA_RESPALDOS / f"ventas_limpio_{momento:%Y%m%d_%H%M%S}.sql"


def main(argv: Sequence[str] | None = None, config: Settings = settings) -> int:
    parser = argparse.ArgumentParser(description="Respaldo limpio del sistema de ventas.")
    parser.add_argument("--salida", type=Path, help="archivo .sql (por defecto, en respaldos/)")
    parser.add_argument(
        "--verificar",
        action="store_true",
        help="importa el respaldo en una base temporal local, lo compara y la borra",
    )
    args = parser.parse_args(argv)

    if config.es_produccion:
        print(
            "ERROR: el respaldo se genera desde la base local, nunca con ENTORNO=produccion.",
            file=sys.stderr,
        )
        return 2
    archivo: Path = args.salida or archivo_por_defecto()
    try:
        conexion = conectar(config)
        try:
            resumen = exportar(conexion, archivo)
            print(f"Respaldo: {resumen.archivo} ({resumen.archivo.stat().st_size:,} bytes)")
            print(
                f"  migración {resumen.version}; {len(resumen.filas)} tablas, "
                f"{resumen.total_filas:,} filas; {len(resumen.triggers)} triggers; "
                f"{len(resumen.procedimientos)} procedimientos"
            )
            if args.verificar:
                problemas = verificar(conexion, resumen)
                if problemas:
                    print("ERROR: el respaldo no pasó la verificación:", file=sys.stderr)
                    for problema in problemas:
                        print(f"  - {problema}", file=sys.stderr)
                    return 1
                print("  verificado: se importó en una base temporal vacía, idéntico al origen")
                print("  (filas y CHECKSUM por tabla, triggers y procedimientos); base borrada.")
        finally:
            conexion.close()
    except (ErrorExportacion, pymysql.MySQLError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
