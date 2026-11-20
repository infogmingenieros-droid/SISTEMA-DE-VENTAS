"""Creación de la base de datos de pruebas.

Carga el esquema de referencia (volcado de mysqldump con tablas, vistas, triggers y
procedimientos), los catálogos base y luego aplica las migraciones numeradas, igual que
se hará en desarrollo y producción.
"""

import re
from pathlib import Path

import pymysql

from app.core.config import HOSTS_LOCALES
from app.herramientas.migraciones import aplicar, descubrir
from app.herramientas.sql import sentencias_sql

RUTA_ESQUEMA = Path(__file__).resolve().parents[2] / "docs" / "db" / "esquema.sql"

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
            # La base de pruebas es desechable: no se replica ni necesita binlog, y así
            # cada sentencia DDL evita una escritura sincrónica a disco.
            cursor.execute("SET SESSION sql_log_bin = 0")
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
        # Mismas migraciones numeradas que se aplican en desarrollo y producción.
        aplicar(conexion, descubrir())
    finally:
        conexion.close()
    return total
