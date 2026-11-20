"""Middleware ASGI de trazabilidad y cabeceras de seguridad."""

import logging
import re
import time
import uuid

from starlette.datastructures import MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.core.registro import fijar_request_id, restaurar_request_id

logger = logging.getLogger("app.acceso")

CABECERA_REQUEST_ID = "X-Request-ID"
_REQUEST_ID_VALIDO = re.compile(r"^[A-Za-z0-9._-]{1,64}$")

CABECERAS_SEGURIDAD: dict[str, str] = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
}


def _request_id_entrante(scope: Scope) -> str:
    """Reutiliza el X-Request-ID del cliente si es seguro; si no, genera uno nuevo."""
    for nombre, valor in scope.get("headers", []):
        if nombre.lower() == b"x-request-id":
            candidato: str = valor.decode("latin-1")
            if _REQUEST_ID_VALIDO.fullmatch(candidato):
                return candidato
            break
    return uuid.uuid4().hex


class MiddlewareTrazabilidad:
    """Asigna un request_id, lo propaga a logs y respuesta, y registra el acceso."""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        request_id = _request_id_entrante(scope)
        # Disponible para los manejadores de error vía request.state.request_id.
        scope.setdefault("state", {})["request_id"] = request_id
        token = fijar_request_id(request_id)
        inicio = time.perf_counter()
        estado = 500

        async def enviar(mensaje: Message) -> None:
            nonlocal estado
            if mensaje["type"] == "http.response.start":
                estado = mensaje["status"]
                cabeceras = MutableHeaders(scope=mensaje)
                cabeceras[CABECERA_REQUEST_ID] = request_id
                for nombre, valor in CABECERAS_SEGURIDAD.items():
                    cabeceras.setdefault(nombre, valor)
            await send(mensaje)

        try:
            await self.app(scope, receive, enviar)
        finally:
            logger.info(
                "%s %s -> %s",
                scope["method"],
                scope["path"],
                estado,
                extra={
                    "metodo": scope["method"],
                    "ruta": scope["path"],
                    "estado": estado,
                    "duracion_ms": round((time.perf_counter() - inicio) * 1000, 2),
                },
            )
            restaurar_request_id(token)
