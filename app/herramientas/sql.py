"""Lectura de scripts SQL de MySQL sin depender del cliente de línea de comandos `mysql`."""

import re
from collections.abc import Iterator

# Los objetos se crean con el usuario que ejecuta el script, no con el DEFINER original.
# Algunos procedimientos del volcado usan comillas dobles (sql_mode ANSI_QUOTES).
_DEFINER = re.compile(r"DEFINER=([`\"])[^`\"]+\1@([`\"])[^`\"]+\2\s*")


def quitar_definer(sentencia: str) -> str:
    """Elimina la cláusula DEFINER: el objeto queda a nombre de quien ejecuta el script."""
    return _DEFINER.sub("", sentencia)


def sentencias_sql(sql: str) -> Iterator[str]:
    """Divide un script (volcado de mysqldump o migración) en sentencias.

    Respeta los bloques `DELIMITER` de triggers y procedimientos, omite las líneas de
    comentario entre sentencias y elimina las cláusulas `DEFINER`.
    """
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
                yield quitar_definer(sentencia)
    resto = "\n".join(bloque).strip()
    if resto:
        yield quitar_definer(resto)
