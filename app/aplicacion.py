"""Fábrica de la aplicación FastAPI."""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api import salud
from app.api.v1 import (
    ajustes,
    auditoria,
    autenticacion,
    borradores,
    catalogo,
    clientes,
    cobranzas,
    comprobantes,
    conciliacion,
    detracciones,
    parametros,
    proyectos,
    referencias,
    reportes,
    roles,
    tesoreria,
    usuarios,
)
from app.core.config import VERSION, Settings, settings
from app.core.errores import registrar_manejadores
from app.core.middleware import CABECERA_REQUEST_ID, MiddlewareTrazabilidad
from app.core.registro import configurar_registro

DESCRIPCION = """
API del sistema de ventas y facturación de **GM Ingenieros y Consultores S.A.C.**

**Errores:** todas las respuestas de error usan el formato estándar
[RFC 9457](https://www.rfc-editor.org/rfc/rfc9457) (`application/problem+json`) e incluyen
un `request_id` que también se devuelve en la cabecera `X-Request-ID`.

**Autenticación:** `POST /api/v1/auth/login` devuelve un token de acceso de vida corta
(cabecera `Authorization: Bearer <token>`) y fija una cookie `httpOnly` con el token de
refresco, que se canjea en `POST /api/v1/auth/refrescar`. Cada endpoint exige un permiso
(`modulo:accion`); los permisos del usuario se consultan en `GET /api/v1/auth/yo`.
"""


def crear_app(config: Settings = settings) -> FastAPI:
    configurar_registro(config)

    app = FastAPI(
        title="GM Ventas Backend",
        version=VERSION,
        description=DESCRIPCION,
        docs_url="/docs" if config.DOCS_HABILITADA else None,
        redoc_url="/redoc" if config.DOCS_HABILITADA else None,
        openapi_url="/openapi.json" if config.DOCS_HABILITADA else None,
    )

    # Orden: el último middleware agregado es el más externo.
    app.add_middleware(
        CORSMiddleware,
        allow_origins=config.CORS_ORIGENES,
        # Credenciales: la cookie httpOnly del token de refresco.
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
        allow_headers=["Authorization", "Content-Type", CABECERA_REQUEST_ID],
        # Content-Disposition: el nombre de los reportes que se descargan.
        expose_headers=[CABECERA_REQUEST_ID, "Content-Disposition"],
    )
    app.add_middleware(MiddlewareTrazabilidad)

    registrar_manejadores(app)

    @app.get("/", include_in_schema=False)
    def raiz() -> dict[str, str]:
        return {"sistema": "GM Ventas Backend", "estado": "activo"}

    app.include_router(salud.router)
    app.include_router(autenticacion.router, prefix="/api/v1")
    app.include_router(usuarios.router, prefix="/api/v1")
    app.include_router(roles.router, prefix="/api/v1")
    app.include_router(auditoria.router, prefix="/api/v1")
    app.include_router(clientes.router, prefix="/api/v1")
    app.include_router(proyectos.router, prefix="/api/v1")
    app.include_router(proyectos.router_contratos, prefix="/api/v1")
    app.include_router(catalogo.router, prefix="/api/v1")
    app.include_router(parametros.router, prefix="/api/v1")
    app.include_router(tesoreria.router, prefix="/api/v1")
    app.include_router(referencias.router, prefix="/api/v1")
    app.include_router(borradores.router, prefix="/api/v1")
    app.include_router(comprobantes.router, prefix="/api/v1")
    app.include_router(detracciones.router, prefix="/api/v1")
    app.include_router(cobranzas.router, prefix="/api/v1")
    app.include_router(ajustes.router, prefix="/api/v1")
    app.include_router(conciliacion.router, prefix="/api/v1")
    app.include_router(reportes.router, prefix="/api/v1")
    return app
