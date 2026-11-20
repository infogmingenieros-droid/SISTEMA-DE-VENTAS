"""Registro (logging) estructurado con identificador de solicitud.

Cada línea de log incluye el `request_id` de la solicitud en curso, lo que permite
seguir una operación completa de extremo a extremo (trazabilidad).
"""

import json
import logging
import logging.config
from contextvars import ContextVar
from datetime import UTC, datetime
from typing import Any

from app.core.config import Settings

_request_id: ContextVar[str | None] = ContextVar("request_id", default=None)

# Atributos estándar de LogRecord que no se repiten como campos extra.
_ATRIBUTOS_ESTANDAR = frozenset(vars(logging.makeLogRecord({})).keys()) | {"message", "asctime"}


def obtener_request_id() -> str | None:
    return _request_id.get()


def fijar_request_id(valor: str | None) -> object:
    """Fija el request_id del contexto actual y devuelve el token para restaurarlo."""
    return _request_id.set(valor)


def restaurar_request_id(token: object) -> None:
    _request_id.reset(token)  # type: ignore[arg-type]


class FiltroRequestId(logging.Filter):
    """Agrega `request_id` a cada registro."""

    def filter(self, record: logging.LogRecord) -> bool:
        record.request_id = obtener_request_id() or "-"
        return True


class FormateadorJson(logging.Formatter):
    """Una línea JSON por evento, apta para agregadores de logs."""

    def format(self, record: logging.LogRecord) -> str:
        evento: dict[str, Any] = {
            "ts": datetime.fromtimestamp(record.created, UTC).isoformat(timespec="milliseconds"),
            "nivel": record.levelname,
            "logger": record.name,
            "mensaje": record.getMessage(),
            "request_id": getattr(record, "request_id", "-"),
        }
        for clave, valor in vars(record).items():
            if clave not in _ATRIBUTOS_ESTANDAR and clave not in evento:
                evento[clave] = valor
        if record.exc_info:
            evento["excepcion"] = self.formatException(record.exc_info)
        return json.dumps(evento, ensure_ascii=False, default=str)


def configurar_registro(config: Settings) -> None:
    formateadores: dict[str, Any] = {
        "json": {"()": FormateadorJson},
        "texto": {
            "format": "%(asctime)s %(levelname)-7s [%(request_id)s] %(name)s: %(message)s",
        },
    }
    logging.config.dictConfig(
        {
            "version": 1,
            "disable_existing_loggers": False,
            "filters": {"request_id": {"()": FiltroRequestId}},
            "formatters": formateadores,
            "handlers": {
                "consola": {
                    "class": "logging.StreamHandler",
                    "formatter": config.LOG_FORMATO,
                    "filters": ["request_id"],
                }
            },
            "root": {"level": config.LOG_NIVEL, "handlers": ["consola"]},
            "loggers": {
                # El acceso HTTP lo registra nuestro middleware (con request_id y duración).
                "uvicorn.access": {"handlers": [], "propagate": False},
                "uvicorn.error": {"level": config.LOG_NIVEL},
                "sqlalchemy.engine": {"level": "WARNING"},
                "httpx": {"level": "WARNING"},
            },
        }
    )
