"""Consulta de clientes (contratantes) y sus direcciones."""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import NoEncontrado, respuestas_error
from app.crud.cliente import listar_clientes, listar_direcciones, obtener_cliente_por_id
from app.schemas.cliente import ClienteResumen, DireccionResumen
from app.seguridad.dependencias import requiere
from app.seguridad.permisos import Permiso

router = APIRouter(
    prefix="/clientes",
    tags=["Clientes"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.CLIENTES_LEER))],
)


@router.get("", response_model=list[ClienteResumen], summary="Listar clientes")
def listar(
    db: Annotated[Session, Depends(get_db)],
    numero_documento: Annotated[str | None, Query(max_length=20)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> list[ClienteResumen]:
    filas = listar_clientes(db, numero_documento, limite, desplazamiento)
    return [ClienteResumen.model_validate(fila) for fila in filas]


@router.get(
    "/{id_contratante}",
    response_model=ClienteResumen,
    summary="Obtener un cliente",
    responses=respuestas_error(404),
)
def obtener(
    id_contratante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)],
) -> ClienteResumen:
    fila = obtener_cliente_por_id(db, id_contratante)
    if fila is None:
        raise NoEncontrado("Cliente no encontrado.")
    return ClienteResumen.model_validate(fila)


@router.get(
    "/{id_contratante}/direcciones",
    response_model=list[DireccionResumen],
    summary="Listar las direcciones de un cliente",
    responses=respuestas_error(404),
)
def obtener_direcciones(
    id_contratante: Annotated[int, Path(ge=1)],
    db: Annotated[Session, Depends(get_db)],
) -> list[DireccionResumen]:
    if obtener_cliente_por_id(db, id_contratante) is None:
        raise NoEncontrado("Cliente no encontrado.")
    return [
        DireccionResumen.model_validate(fila) for fila in listar_direcciones(db, id_contratante)
    ]
