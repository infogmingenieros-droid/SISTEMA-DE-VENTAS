"""Creación de la base de datos de pruebas a partir del esquema de referencia.

Interpreta el volcado de mysqldump (incluidos bloques `DELIMITER ;;` de triggers y
procedimientos) y lo ejecuta sentencia por sentencia, sin depender del cliente `mysql`.
"""

import re
from collections.abc import Iterator
from pathlib import Path

import pymysql

from app.core.config import HOSTS_LOCALES

RUTA_ESQUEMA = Path(__file__).resolve().parents[2] / "docs" / "db" / "esquema.sql"

# Los objetos se crean con el usuario que ejecuta la carga, no con root@'%'.
# Algunos procedimientos del volcado usan comillas dobles (sql_mode ANSI_QUOTES).
_DEFINER = re.compile(r"DEFINER=([`\"])[^`\"]+\1@([`\"])[^`\"]+\2\s*")

CATALOGOS_BASE = [
    "INSERT INTO tiposcomprobante (IdTipoComprobante, CodigoSunat, Descripcion) VALUES "
    "(1, '01', 'FACTURA'), (2, '07', 'NOTA DE CREDITO'), (3, '03', 'BOLETA DE VENTA')",
    "INSERT INTO monedas (CodigoMoneda, Nombre, Simbolo) VALUES "
    "('PEN', 'SOL', 'S/'), ('USD', 'DOLAR AMERICANO', 'US$')",
    "INSERT INTO bancos (IdBanco, descripcion) VALUES "
    "(1, 'BCP'), (2, 'BBVA'), (3, 'IBK'), (4, 'BN'), (5, 'OTRO')",
    "INSERT INTO empresaemisora (IdEmpresaEmisora, RUC, RazonSocial, DireccionFiscal, EsActual) "
    "VALUES (1, '20555841095', 'GM INGENIEROS Y CONSULTORES S.A.C.', 'LIMA', 1)",
]


def sentencias_sql(sql: str) -> Iterator[str]:
    """Divide un volcado de mysqldump en sentencias, respetando `DELIMITER`."""
    delimitador = ";"
    bloque: list[str] = []
    for linea in sql.splitlines():
        limpia = linea.strip()
        if not bloque and (not limpia or limpia.startswith("--")):
            continue
        if limpia.upper().startswith("DELIMITER "):
            delimitador = limpia.split(maxsplit=1)[1]
            continue
        bloque.append(linea)
        if limpia.endswith(delimitador):
            sentencia = "\n".join(bloque).rstrip()[: -len(delimitador)].strip()
            bloque = []
            if sentencia:
                yield _DEFINER.sub("", sentencia)
    resto = "\n".join(bloque).strip()
    if resto:
        yield _DEFINER.sub("", resto)


def recrear_base_pruebas(
    *, host: str, puerto: int, usuario: str, clave: str, nombre_bd: str
) -> int:
    """Elimina y vuelve a crear la base de pruebas. Devuelve el número de sentencias."""
    if host.strip().lower() not in HOSTS_LOCALES:
        raise RuntimeError(f"La base de pruebas solo puede crearse en un host local, no {host!r}.")
    if not re.fullmatch(r"[a-z0-9_]+_test", nombre_bd):
        raise RuntimeError(f"Nombre de base de pruebas no permitido: {nombre_bd!r}.")

    conexion = pymysql.connect(
        host=host, port=puerto, user=usuario, password=clave, charset="utf8mb4", autocommit=True
    )
    total = 0
    try:
        with conexion.cursor() as cursor:
            cursor.execute(f"DROP DATABASE IF EXISTS `{nombre_bd}`")
            cursor.execute(
                f"CREATE DATABASE `{nombre_bd}` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci"
            )
            cursor.execute(f"USE `{nombre_bd}`")
            for sentencia in sentencias_sql(RUTA_ESQUEMA.read_text(encoding="utf-8")):
                cursor.execute(sentencia)
                total += 1
            for sentencia in CATALOGOS_BASE:
                cursor.execute(sentencia)
    finally:
        conexion.close()
    return total
