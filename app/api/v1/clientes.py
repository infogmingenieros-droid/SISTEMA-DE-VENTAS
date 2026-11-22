"""Clientes (contratantes) y sus direcciones.

Lectura: `clientes:leer`. Alta y edición: `clientes:escribir`.
"""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, Response, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.cliente import (
    ClienteActualizar,
    ClienteCrear,
    ClienteDetalle,
    ClienteResumen,
    DireccionActualizar,
    DireccionCrear,
    DireccionResumen,
)
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import clientes as servicio

router = APIRouter(
    prefix="/clientes",
    tags=["Clientes"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.CLIENTES_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Editor = Annotated[UsuarioActual, Depends(requiere(Permiso.CLIENTES_ESCRIBIR))]
IdCliente = Annotated[int, Path(ge=1)]
IdDireccion = Annotated[int, Path(ge=1)]


def _detalle(db: Session, id_cliente: int) -> ClienteDetalle:
    datos = servicio.detalle(db, id_cliente)
    return ClienteDetalle(
        **ClienteResumen.model_validate(datos.cliente).model_dump(),
        direcciones=[DireccionResumen.model_validate(d) for d in datos.direcciones],
        total_proyectos=datos.total_proyectos,
        total_comprobantes=datos.total_comprobantes,
    )


@router.get("", response_model=Pagina[ClienteResumen], summary="Listar clientes")
def listar(
    db: BaseDatos,
    texto: Annotated[
        str | None, Query(max_length=100, description="Busca en razón social y documento.")
    ] = None,
    numero_documento: Annotated[str | None, Query(max_length=20)] = None,
    activo: bool | None = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[ClienteResumen]:
    clientes, total = servicio.listar(
        db,
        texto=texto,
        numero_documento=numero_documento,
        activo=activo,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[ClienteResumen.model_validate(c) for c in clientes],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "",
    response_model=ClienteDetalle,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un cliente",
    responses=respuestas_error(409),
)
def crear(
    datos: ClienteCrear, actual: Editor, db: BaseDatos, respuesta: Response
) -> ClienteDetalle:
    """Valida el documento (RUC con dígito verificador) y no admite duplicados."""
    cliente = servicio.crear(
        db,
        actual.actor,
        nombre_empresa=datos.nombre_empresa,
        tipo_documento=datos.tipo_documento,
        nro_documento=datos.nro_documento,
        direccion=datos.direccion,
    )
    respuesta.headers["Location"] = f"/api/v1/clientes/{cliente.id_contratante}"
    return _detalle(db, cliente.id_contratante)


@router.get(
    "/{id_contratante}",
    response_model=ClienteDetalle,
    summary="Obtener un cliente",
    responses=respuestas_error(404),
)
def obtener(id_contratante: IdCliente, db: BaseDatos) -> ClienteDetalle:
    return _detalle(db, id_contratante)


@router.patch(
    "/{id_contratante}",
    response_model=ClienteDetalle,
    summary="Actualizar un cliente",
    responses=respuestas_error(404, 409),
)
def actualizar(
    id_contratante: IdCliente, datos: ClienteActualizar, actual: Editor, db: BaseDatos
) -> ClienteDetalle:
    """El documento no se modifica si el cliente ya tiene comprobantes."""
    servicio.actualizar(db, actual.actor, id_contratante, datos.cambios())
    return _detalle(db, id_contratante)


@router.get(
    "/{id_contratante}/direcciones",
    response_model=list[DireccionResumen],
    summary="Listar las direcciones de un cliente",
    responses=respuestas_error(404),
)
def listar_direcciones(id_contratante: IdCliente, db: BaseDatos) -> list[DireccionResumen]:
    servicio.obtener_cliente(db, id_contratante)
    return [DireccionResumen.model_validate(d) for d in servicio.direcciones(db, id_contratante)]


@router.post(
    "/{id_contratante}/direcciones",
    response_model=DireccionResumen,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar una dirección",
    responses=respuestas_error(404, 409),
)
def agregar_direccion(
    id_contratante: IdCliente, datos: DireccionCrear, actual: Editor, db: BaseDatos
) -> DireccionResumen:
    """Si se marca como principal, la anterior deja de serlo."""
    fila = servicio.agregar_direccion(
        db, actual.actor, id_contratante, direccion=datos.direccion, es_principal=datos.es_principal
    )
    return DireccionResumen.model_validate(fila)


@router.patch(
    "/{id_contratante}/direcciones/{id_direccion}",
    response_model=DireccionResumen,
    summary="Actualizar, activar o marcar como principal una dirección",
    responses=respuestas_error(404, 409),
)
def actualizar_direccion(
    id_contratante: IdCliente,
    id_direccion: IdDireccion,
    datos: DireccionActualizar,
    actual: Editor,
    db: BaseDatos,
) -> DireccionResumen:
    fila = servicio.actualizar_direccion(
        db, actual.actor, id_contratante, id_direccion, datos.cambios()
    )
    return DireccionResumen.model_validate(fila)
