"""Comprobantes registrados: consulta y mantenimiento del registro.

Lectura: `comprobantes:leer`. Datos internos (proyecto, contrato, observación):
`comprobantes:borrador` o `comprobantes:emitir`. Enlaces a PDF, XML y CDR:
`comprobantes:emitir`. Eliminar un registro: `comprobantes:anular`. La corrección se
prepara como borrador (`POST /api/v1/borradores/correcciones`).
"""

from datetime import date
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Path, Query, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import NoEncontrado, respuestas_error
from app.crud.comprobante import (
    listar_comprobantes,
    listar_tipos_comprobante,
    obtener_comprobante_por_id,
)
from app.models.comprobante import Comprobante
from app.schemas.comprobante import (
    ComprobanteCambios,
    ComprobanteDetalle,
    ComprobanteResumen,
    EnlacesActualizar,
    Motivo,
    TipoComprobanteResumen,
)
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere, requiere_alguno
from app.seguridad.permisos import Permiso
from app.services import comprobantes as servicio

router = APIRouter(
    prefix="/comprobantes",
    tags=["Comprobantes"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COMPROBANTES_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]


def detalle(db: Session, id_comprobante: int) -> ComprobanteDetalle:
    fila = obtener_comprobante_por_id(db, id_comprobante)
    comprobante = db.get(Comprobante, id_comprobante)
    if fila is None or comprobante is None:
        raise NoEncontrado("Comprobante no encontrado.")
    facturas = [id_comprobante] if fila["codigo_sunat"] == "01" else []
    return ComprobanteDetalle.model_validate(
        {
            **fila,
            "descripcion": servicio.descripcion(db, id_comprobante),
            "estado_cobranza": servicio.estados_de_cobranza(db, facturas).get(id_comprobante),
            "bloqueos": servicio.bloqueos(db, comprobante),
            "id_borrador_correccion": servicio.correccion_abierta(db, id_comprobante),
        }
    )


@router.get("", response_model=Pagina[ComprobanteResumen], summary="Listar comprobantes")
def listar(
    db: BaseDatos,
    tipo: Literal["01", "07"] | None = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    id_proyecto: Annotated[int | None, Query(ge=1)] = None,
    id_contrato: Annotated[
        int | None, Query(ge=1, description="Facturas vinculadas a este contrato o adenda.")
    ] = None,
    desde: Annotated[date | None, Query(description="Fecha de emisión inicial.")] = None,
    hasta: Annotated[date | None, Query(description="Fecha de emisión final (inclusive).")] = None,
    correlativo: Annotated[int | None, Query(ge=1)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[ComprobanteResumen]:
    filas, total = listar_comprobantes(
        db,
        tipo=tipo,
        id_contratante=id_contratante,
        id_proyecto=id_proyecto,
        id_contrato=id_contrato,
        desde=desde,
        hasta=hasta,
        correlativo=correlativo,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    estados = servicio.estados_de_cobranza(
        db, [f["id_comprobante"] for f in filas if f["codigo_sunat"] == "01"]
    )
    return Pagina(
        items=[
            ComprobanteResumen.model_validate(
                {**f, "estado_cobranza": estados.get(f["id_comprobante"])}
            )
            for f in filas
        ],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.get("/tipos", response_model=list[TipoComprobanteResumen], summary="Tipos de comprobante")
def tipos(db: BaseDatos) -> list[TipoComprobanteResumen]:
    return [TipoComprobanteResumen.model_validate(f) for f in listar_tipos_comprobante(db)]


@router.get(
    "/{id_comprobante}",
    response_model=ComprobanteDetalle,
    summary="Detalle de un comprobante",
    responses=respuestas_error(404),
)
def obtener(id_comprobante: Annotated[int, Path(ge=1)], db: BaseDatos) -> ComprobanteDetalle:
    return detalle(db, id_comprobante)


@router.patch(
    "/{id_comprobante}/enlaces",
    response_model=ComprobanteDetalle,
    summary="Registrar los enlaces al PDF, XML y CDR",
    responses=respuestas_error(404),
)
def registrar_enlaces(
    id_comprobante: Annotated[int, Path(ge=1)],
    datos: EnlacesActualizar,
    actual: Annotated[UsuarioActual, Depends(requiere(Permiso.COMPROBANTES_EMITIR))],
    db: BaseDatos,
) -> ComprobanteDetalle:
    """El comprobante emitido no se modifica; solo se enlazan sus archivos (https)."""
    servicio.registrar_enlaces(db, actual.actor, id_comprobante, datos.cambios())
    return detalle(db, id_comprobante)


@router.patch(
    "/{id_comprobante}",
    response_model=ComprobanteDetalle,
    summary="Editar los datos internos del registro (proyecto, contrato, observación)",
    responses=respuestas_error(404),
)
def actualizar(
    id_comprobante: Annotated[int, Path(ge=1)],
    datos: ComprobanteCambios,
    actual: Annotated[
        UsuarioActual,
        Depends(requiere_alguno(Permiso.COMPROBANTES_BORRADOR, Permiso.COMPROBANTES_EMITIR)),
    ],
    db: BaseDatos,
) -> ComprobanteDetalle:
    """No altera lo declarado a SUNAT. Sirve, por ejemplo, para reasignar facturas cuando un
    proyecto se divide en dos."""
    servicio.actualizar(db, actual.actor, id_comprobante, datos.cambios())
    return detalle(db, id_comprobante)


@router.post(
    "/{id_comprobante}/eliminar",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Eliminar un registro hecho por error",
    responses=respuestas_error(404),
)
def eliminar(
    id_comprobante: Annotated[int, Path(ge=1)],
    datos: Motivo,
    actual: Annotated[UsuarioActual, Depends(requiere(Permiso.COMPROBANTES_ANULAR))],
    db: BaseDatos,
) -> None:
    """Solo si nada depende del registro (pagos, notas de crédito, ajustes, detracción
    registrada, borradores en curso). Su número queda libre para registrarlo de nuevo. Lo
    emitido en SUNAT se corrige con una nota de crédito."""
    servicio.eliminar(db, actual.actor, id_comprobante, datos.motivo)
