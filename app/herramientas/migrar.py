"""Aplica las migraciones de esquema pendientes sobre la base configurada.

Uso:
    uv run python -m app.herramientas.migrar              # muestra el estado
    uv run python -m app.herramientas.migrar --aplicar    # aplica lo pendiente

La base es la de `.env` (DB_HOST, DB_PORT, DB_NAME). Las credenciales son las de
MIGRACIONES_DB_USER / MIGRACIONES_DB_PASSWORD o, en su defecto, las de la API.
Fuera de producción la configuración solo admite bases locales; en producción además
se exige `--confirmar-produccion`.
"""

from __future__ import annotations

import argparse
import sys
from typing import Any

import pymysql

from app.core.config import Settings, settings
from app.herramientas.migraciones import ErrorMigracion, Migracion, aplicar, descubrir, pendientes


def conectar(config: Settings) -> pymysql.connections.Connection[pymysql.cursors.Cursor]:
    usuario = config.MIGRACIONES_DB_USER or config.DB_USER
    clave = config.MIGRACIONES_DB_PASSWORD.get_secret_value() or config.DB_PASSWORD
    opciones: dict[str, Any] = {}
    ruta_ca = config.ruta_ssl_ca
    if ruta_ca is not None and ruta_ca.is_file():
        opciones["ssl"] = {"ca": str(ruta_ca)}
        opciones["ssl_verify_cert"] = True
        opciones["ssl_verify_identity"] = True
    return pymysql.connect(
        host=config.DB_HOST,
        port=config.DB_PORT,
        user=usuario,
        password=clave,
        database=config.DB_NAME,
        charset="utf8mb4",
        autocommit=True,
        connect_timeout=10,
        **opciones,
    )


def main(argv: list[str] | None = None, config: Settings = settings) -> int:
    parser = argparse.ArgumentParser(description="Migraciones de esquema numeradas.")
    parser.add_argument("--aplicar", action="store_true", help="aplica las pendientes")
    parser.add_argument(
        "--confirmar-produccion",
        action="store_true",
        help="obligatorio para aplicar con ENTORNO=produccion",
    )
    args = parser.parse_args(argv)

    destino = f"{config.DB_NAME} en {config.DB_HOST}:{config.DB_PORT} ({config.ENTORNO})"
    if args.aplicar and config.es_produccion and not args.confirmar_produccion:
        print(f"Destino: {destino}. Use --confirmar-produccion para aplicar.", file=sys.stderr)
        return 2

    def informar(migracion: Migracion, duracion_ms: int) -> None:
        print(f"  aplicada {migracion.archivo} ({duracion_ms} ms)")

    try:
        migraciones = descubrir()
        conexion = conectar(config)
        try:
            if not args.aplicar:
                faltan = pendientes(conexion, migraciones)
                print(f"Destino: {destino}")
                print(f"Migraciones: {len(migraciones)}, pendientes: {len(faltan)}")
                for migracion in faltan:
                    print(f"  pendiente {migracion.archivo}")
                return 0
            print(f"Aplicando en {destino}")
            aplicadas = aplicar(conexion, migraciones, al_aplicar=informar)
            print(f"Listo: {len(aplicadas)} migración(es) aplicada(s).")
            return 0
        finally:
            conexion.close()
    except ErrorMigracion as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
