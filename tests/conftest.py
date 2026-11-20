"""Configuración global de pruebas.

Fuerza el entorno de pruebas ANTES de importar la aplicación: la configuración rechaza
cualquier base que no sea local y cuyo nombre no termine en `_test`.
"""

import os
from pathlib import Path

import pytest

os.environ["ENTORNO"] = "pruebas"
os.environ["DB_NAME"] = "gmingenieros_test"
os.environ.setdefault("LOG_NIVEL", "WARNING")

_DIR_INTEGRACION = Path(__file__).parent / "integracion"


def pytest_collection_modifyitems(items: list[pytest.Item]) -> None:
    """Todo lo que está en tests/integracion/ lleva el marcador `integracion`."""
    for item in items:
        if _DIR_INTEGRACION in Path(item.path).parents:
            item.add_marker(pytest.mark.integracion)
