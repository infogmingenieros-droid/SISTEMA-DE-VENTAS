"""Errores de la aplicación y su representación HTTP estándar (RFC 9457, Problem Details).

Toda respuesta de error tiene el tipo de contenido `application/problem+json` y la forma:

    {
      "type": "urn:gm-ventas:error:no-encontrado",
      "title": "Recurso no encontrado",
      "status": 404,
      "detail": "Comprobante no encontrado.",
      "instance": "/api/v1/comprobante/99",
      "codigo": "NO_ENCONTRADO",
      "request_id": "4f1c...",
      "errores": [...]            # solo en errores de validación
    }

Los routers no capturan excepciones de base de datos: lanzan errores de dominio y los
manejadores registrados aquí los traducen de forma uniforme y sin filtrar detalles internos.
"""

import logging
from http import HTTPStatus
from typing import Any, cast

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from sqlalchemy.exc import DBAPIError, IntegrityError, SQLAlchemyError
from starlette.exceptions import HTTPException as StarletteHTTPException

from app.core.middleware import CABECERA_REQUEST_ID, CABECERAS_SEGURIDAD

logger = logging.getLogger(__name__)

TIPO_CONTENIDO_PROBLEMA = "application/problem+json"

# Código MySQL de SIGNAL SQLSTATE '45000' (reglas de negocio de los triggers).
_MYSQL_SIGNAL = 1644

# Datos que la base rechaza por su contenido: restricción CHECK (3819), texto demasiado
# largo (1406), número fuera de rango (1264) o valor incorrecto (1366, 1292). PyMySQL los
# informa como OperationalError/DataError, pero no son fallas de disponibilidad.
_MYSQL_DATOS_INVALIDOS = frozenset({3819, 1406, 1264, 1366, 1292})


# ----------------------------------------------------------------------------- contrato


class DetalleValidacion(BaseModel):
    campo: str = Field(description="Ubicación del dato inválido, p. ej. 'query.limite'.")
    mensaje: str
    tipo: str


class Problema(BaseModel):
    """Cuerpo de error estándar (RFC 9457) con extensiones del sistema."""

    type: str = Field(examples=["urn:gm-ventas:error:no-encontrado"])
    title: str = Field(examples=["Recurso no encontrado"])
    status: int = Field(examples=[404])
    detail: str | None = Field(default=None, examples=["Comprobante no encontrado."])
    instance: str | None = Field(default=None, examples=["/api/v1/comprobante/99"])
    codigo: str = Field(examples=["NO_ENCONTRADO"])
    request_id: str | None = None
    errores: list[DetalleValidacion] | None = None


def respuestas_error(*estados: int) -> dict[int | str, dict[str, Any]]:
    """Documenta en OpenAPI las respuestas de error de un endpoint."""
    return {
        estado: {
            "model": Problema,
            "description": HTTPStatus(estado).phrase,
            "content": {TIPO_CONTENIDO_PROBLEMA: {}},
        }
        for estado in estados
    }


# ----------------------------------------------------------------------------- dominio


class ErrorAplicacion(Exception):
    """Base de los errores de negocio esperables."""

    estado: int = 400
    codigo: str = "SOLICITUD_INVALIDA"
    titulo: str = "Solicitud inválida"
    cabeceras: dict[str, str] | None = None

    def __init__(self, detalle: str, *, codigo: str | None = None) -> None:
        super().__init__(detalle)
        self.detalle = detalle
        if codigo is not None:
            # Código específico y estable para el frontend (p. ej. USUARIO_BLOQUEADO).
            self.codigo = codigo


class NoAutenticado(ErrorAplicacion):
    estado = 401
    codigo = "NO_AUTENTICADO"
    titulo = "Autenticación requerida"
    cabeceras = {"WWW-Authenticate": "Bearer"}  # noqa: RUF012 - constante de clase


class Prohibido(ErrorAplicacion):
    estado = 403
    codigo = "PROHIBIDO"
    titulo = "Acceso denegado"


class NoEncontrado(ErrorAplicacion):
    estado = 404
    codigo = "NO_ENCONTRADO"
    titulo = "Recurso no encontrado"


class Conflicto(ErrorAplicacion):
    estado = 409
    codigo = "CONFLICTO"
    titulo = "Conflicto con el estado actual"


class ReglaNegocio(ErrorAplicacion):
    estado = 422
    codigo = "REGLA_NEGOCIO"
    titulo = "Regla de negocio incumplida"


class ServicioNoDisponible(ErrorAplicacion):
    estado = 503
    codigo = "SERVICIO_NO_DISPONIBLE"
    titulo = "Servicio no disponible"


# ----------------------------------------------------------------------------- respuesta


def _slug(codigo: str) -> str:
    return codigo.lower().replace("_", "-")


def respuesta_problema(
    request: Request,
    *,
    estado: int,
    codigo: str,
    titulo: str,
    detalle: str | None,
    errores: list[DetalleValidacion] | None = None,
    cabeceras: dict[str, str] | None = None,
) -> JSONResponse:
    request_id = getattr(request.state, "request_id", None)
    problema = Problema(
        type=f"urn:gm-ventas:error:{_slug(codigo)}",
        title=titulo,
        status=estado,
        detail=detalle,
        instance=request.url.path,
        codigo=codigo,
        request_id=request_id,
        errores=errores,
    )
    todas = dict(cabeceras or {})
    if request_id:
        # Necesario cuando la respuesta la genera el middleware externo de errores 500.
        todas[CABECERA_REQUEST_ID] = request_id
        todas.update(CABECERAS_SEGURIDAD)
    return JSONResponse(
        problema.model_dump(exclude_none=True),
        status_code=estado,
        media_type=TIPO_CONTENIDO_PROBLEMA,
        headers=todas,
    )


# ----------------------------------------------------------------------------- manejadores


async def _manejar_error_aplicacion(request: Request, exc: Exception) -> JSONResponse:
    exc = cast(ErrorAplicacion, exc)
    return respuesta_problema(
        request,
        estado=exc.estado,
        codigo=exc.codigo,
        titulo=exc.titulo,
        detalle=exc.detalle,
        cabeceras=exc.cabeceras,
    )


async def _manejar_http(request: Request, exc: Exception) -> JSONResponse:
    exc = cast(StarletteHTTPException, exc)
    estado = HTTPStatus(exc.status_code)
    return respuesta_problema(
        request,
        estado=exc.status_code,
        codigo=estado.name,
        titulo=estado.phrase,
        detalle=exc.detail if isinstance(exc.detail, str) else None,
        cabeceras=dict(exc.headers) if exc.headers else None,
    )


async def _manejar_validacion(request: Request, exc: Exception) -> JSONResponse:
    exc = cast(RequestValidationError, exc)
    errores = [
        DetalleValidacion(
            campo=".".join(str(parte) for parte in error.get("loc", ())),
            mensaje=str(error.get("msg", "")),
            tipo=str(error.get("type", "")),
        )
        for error in exc.errors()
    ]
    return respuesta_problema(
        request,
        estado=422,
        codigo="VALIDACION",
        titulo="Datos de entrada inválidos",
        detalle="Uno o más datos de la solicitud no son válidos.",
        errores=errores,
    )


def _args_mysql(exc: SQLAlchemyError) -> tuple[Any, ...]:
    """Argumentos del error original del driver: (código, mensaje)."""
    if isinstance(exc, DBAPIError) and exc.orig is not None:
        return tuple(exc.orig.args)
    return ()


async def _manejar_bd(request: Request, exc: Exception) -> JSONResponse:
    exc = cast(SQLAlchemyError, exc)
    args = _args_mysql(exc)
    if args and args[0] == _MYSQL_SIGNAL:
        # Regla de negocio protegida por un trigger: su mensaje lo redactamos nosotros
        # y es seguro mostrarlo al usuario.
        mensaje = str(args[1]) if len(args) > 1 else None
        return respuesta_problema(
            request,
            estado=ReglaNegocio.estado,
            codigo=ReglaNegocio.codigo,
            titulo=ReglaNegocio.titulo,
            detalle=mensaje,
        )
    if args and args[0] in _MYSQL_DATOS_INVALIDOS:
        logger.warning("Datos rechazados por la base: error MySQL %s", args[0])
        return respuesta_problema(
            request,
            estado=422,
            codigo="DATOS_INVALIDOS",
            titulo="Datos inválidos",
            detalle="Los datos no cumplen una restricción de la base de datos.",
        )
    if isinstance(exc, IntegrityError):
        logger.warning("Violación de integridad: %s", type(exc.orig).__name__)
        return respuesta_problema(
            request,
            estado=409,
            codigo="INTEGRIDAD",
            titulo="Conflicto de integridad de datos",
            detalle="La operación viola una restricción de integridad de los datos.",
        )
    # Nunca exponer el detalle técnico: solo el tipo de excepción va al log.
    logger.error("Fallo de base de datos: %s", type(exc).__name__)
    return respuesta_problema(
        request,
        estado=503,
        codigo="BASE_DATOS_NO_DISPONIBLE",
        titulo="Servicio no disponible",
        detalle="No se pudo consultar la base de datos.",
    )


async def _manejar_inesperado(request: Request, exc: Exception) -> JSONResponse:
    logger.exception("Error no controlado: %s", type(exc).__name__)
    return respuesta_problema(
        request,
        estado=500,
        codigo="ERROR_INTERNO",
        titulo="Error interno",
        detalle="Ocurrió un error inesperado. Informe el request_id a soporte.",
    )


def registrar_manejadores(app: FastAPI) -> None:
    app.add_exception_handler(ErrorAplicacion, _manejar_error_aplicacion)
    app.add_exception_handler(StarletteHTTPException, _manejar_http)
    app.add_exception_handler(RequestValidationError, _manejar_validacion)
    app.add_exception_handler(SQLAlchemyError, _manejar_bd)
    app.add_exception_handler(Exception, _manejar_inesperado)
