"""Proyectos, contratos (y adendas) y documentos de contrato.

Lectura: `proyectos:leer`. Alta y edición: `proyectos:escribir`.
"""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, Response, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.models.proyecto import ContratoDocumento
from app.schemas.comun import Pagina
from app.schemas.proyecto import (
    AsociacionCliente,
    ClienteDelProyecto,
    ContratoActualizar,
    ContratoCrear,
    ContratoSalida,
    DocumentoContratoActualizar,
    DocumentoContratoCrear,
    DocumentoContratoSalida,
    LineaDelProyecto,
    ProyectoActualizar,
    ProyectoCrear,
    ProyectoDetalle,
    ProyectoResumen,
    UbicacionSalida,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import proyectos as servicio

_RESPUESTAS = respuestas_error(401, 403, 422, 503)
_LECTURA = [Depends(requiere(Permiso.PROYECTOS_LEER))]

router = APIRouter(
    prefix="/proyectos", tags=["Proyectos"], responses=_RESPUESTAS, dependencies=_LECTURA
)
router_contratos = APIRouter(
    prefix="/contratos", tags=["Contratos"], responses=_RESPUESTAS, dependencies=_LECTURA
)

BaseDatos = Annotated[Session, Depends(get_db)]
Editor = Annotated[UsuarioActual, Depends(requiere(Permiso.PROYECTOS_ESCRIBIR))]
IdProyecto = Annotated[int, Path(ge=1)]
IdContrato = Annotated[int, Path(ge=1)]


# ----------------------------------------------------------------------------- conversión


def _documento(documento: ContratoDocumento) -> DocumentoContratoSalida:
    return DocumentoContratoSalida(
        id_documento=documento.id_documento,
        tipo_documento=documento.tipo_documento,
        numero_documento=documento.numero_documento,
        fecha_documento=documento.fecha_documento,
        hipervinculo=documento.hipervinculo,
        observacion=documento.observacion,
        activo=documento.estado == "A",
    )


def _contrato(nodo: servicio.NodoContrato) -> ContratoSalida:
    c = nodo.contrato
    return ContratoSalida(
        id_contrato=c.id_contrato,
        id_proyecto=c.id_proyecto,
        id_contratante=c.id_contratante,
        tipo_contrato=c.tipo_contrato,
        id_contrato_padre=c.id_contrato_padre,
        numero_documento=c.numero_documento,
        objeto=c.objeto,
        fecha_suscripcion=c.fecha_suscripcion,
        fecha_inicio=c.fecha_inicio,
        fecha_fin=c.fecha_fin,
        importe_total=c.importe_total,
        variacion_importe=c.variacion_importe,
        importe_vigente=nodo.importe_vigente,
        facturas=nodo.facturas,
        facturado_neto=nodo.facturado_neto,
        facturado_acumulado=nodo.facturado_acumulado,
        saldo_por_facturar=nodo.saldo_por_facturar,
        moneda=c.moneda,
        nombre_consorcio=c.nombre_consorcio,
        porcentaje_participacion=c.porcentaje_participacion,
        observacion=c.observacion,
        activo=c.estado == "A",
        documentos=[_documento(d) for d in nodo.documentos],
        modificaciones=[_contrato(m) for m in nodo.modificaciones],
    )


def _resumen(datos: servicio.ResumenProyecto) -> ProyectoResumen:
    return ProyectoResumen(
        id_proyecto=datos.proyecto.id_proyecto,
        nombre=datos.proyecto.nombre,
        linea_servicio=(
            LineaDelProyecto(
                id_linea_servicio=datos.linea.id_linea_servicio,
                codigo=datos.linea.codigo,
                nombre=datos.linea.nombre,
            )
            if datos.linea
            else None
        ),
        clientes=[
            ClienteDelProyecto(
                id_contratante=c.id_contratante,
                nombre_empresa=c.nombre_empresa,
                nro_documento=c.nro_documento,
            )
            for c in datos.clientes
        ],
    )


def _detalle(db: Session, id_proyecto: int) -> ProyectoDetalle:
    datos = servicio.detalle(db, id_proyecto)
    return ProyectoDetalle(
        **_resumen(datos).model_dump(),
        ubicaciones=[
            UbicacionSalida(
                codigo_ubigeo=u.codigo_ubigeo,
                nivel=u.nivel,
                departamento=u.departamento,
                provincia=u.provincia,
                distrito=u.distrito,
            )
            for u in datos.ubicaciones
        ],
        contratos=[_contrato(n) for n in datos.contratos],
    )


# ----------------------------------------------------------------------------- proyectos


@router.get("", response_model=Pagina[ProyectoResumen], summary="Listar proyectos")
def listar(
    db: BaseDatos,
    texto: Annotated[str | None, Query(max_length=100)] = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    id_linea_servicio: Annotated[int | None, Query(ge=1)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[ProyectoResumen]:
    proyectos, total = servicio.listar(
        db,
        texto=texto,
        id_contratante=id_contratante,
        id_linea_servicio=id_linea_servicio,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[_resumen(p) for p in proyectos],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "",
    response_model=ProyectoDetalle,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un proyecto",
)
def crear(
    datos: ProyectoCrear, actual: Editor, db: BaseDatos, respuesta: Response
) -> ProyectoDetalle:
    proyecto = servicio.crear(
        db,
        actual.actor,
        nombre=datos.nombre,
        id_linea_servicio=datos.id_linea_servicio,
        clientes=datos.clientes,
        codigos_ubicacion=datos.ubicaciones,
    )
    respuesta.headers["Location"] = f"/api/v1/proyectos/{proyecto.id_proyecto}"
    return _detalle(db, proyecto.id_proyecto)


@router.get(
    "/{id_proyecto}",
    response_model=ProyectoDetalle,
    summary="Obtener un proyecto con su ámbito y contratos",
    responses=respuestas_error(404),
)
def obtener(id_proyecto: IdProyecto, db: BaseDatos) -> ProyectoDetalle:
    return _detalle(db, id_proyecto)


@router.patch(
    "/{id_proyecto}",
    response_model=ProyectoDetalle,
    summary="Actualizar un proyecto",
    responses=respuestas_error(404),
)
def actualizar(
    id_proyecto: IdProyecto, datos: ProyectoActualizar, actual: Editor, db: BaseDatos
) -> ProyectoDetalle:
    servicio.actualizar(db, actual.actor, id_proyecto, datos.cambios())
    return _detalle(db, id_proyecto)


@router.post(
    "/{id_proyecto}/clientes",
    response_model=ProyectoDetalle,
    summary="Asociar un cliente al proyecto",
    responses=respuestas_error(404, 409),
)
def asociar_cliente(
    id_proyecto: IdProyecto, datos: AsociacionCliente, actual: Editor, db: BaseDatos
) -> ProyectoDetalle:
    servicio.asociar_cliente(db, actual.actor, id_proyecto, datos.id_contratante)
    return _detalle(db, id_proyecto)


@router.delete(
    "/{id_proyecto}/clientes/{id_contratante}",
    response_model=ProyectoDetalle,
    summary="Desvincular un cliente del proyecto",
    responses=respuestas_error(404),
)
def desasociar_cliente(
    id_proyecto: IdProyecto,
    id_contratante: Annotated[int, Path(ge=1)],
    actual: Editor,
    db: BaseDatos,
) -> ProyectoDetalle:
    """Solo si el cliente no tiene comprobantes ni contratos en el proyecto."""
    servicio.desasociar_cliente(db, actual.actor, id_proyecto, id_contratante)
    return _detalle(db, id_proyecto)


@router.post(
    "/{id_proyecto}/contratos",
    response_model=ContratoSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un contrato, adenda o modificatoria",
    responses=respuestas_error(404, 409),
)
def crear_contrato(
    id_proyecto: IdProyecto,
    datos: ContratoCrear,
    actual: Editor,
    db: BaseDatos,
    respuesta: Response,
) -> ContratoSalida:
    contrato = servicio.crear_contrato(db, actual.actor, id_proyecto, datos.model_dump())
    respuesta.headers["Location"] = f"/api/v1/contratos/{contrato.id_contrato}"
    return _contrato(servicio.nodo_contrato(db, contrato.id_contrato))


# ----------------------------------------------------------------------------- contratos


@router_contratos.get(
    "/{id_contrato}",
    response_model=ContratoSalida,
    summary="Obtener un contrato",
    responses=respuestas_error(404),
)
def obtener_contrato(id_contrato: IdContrato, db: BaseDatos) -> ContratoSalida:
    return _contrato(servicio.nodo_contrato(db, id_contrato))


@router_contratos.patch(
    "/{id_contrato}",
    response_model=ContratoSalida,
    summary="Actualizar o desactivar un contrato",
    responses=respuestas_error(404, 409),
)
def actualizar_contrato(
    id_contrato: IdContrato, datos: ContratoActualizar, actual: Editor, db: BaseDatos
) -> ContratoSalida:
    servicio.actualizar_contrato(db, actual.actor, id_contrato, datos.cambios())
    return _contrato(servicio.nodo_contrato(db, id_contrato))


@router_contratos.post(
    "/{id_contrato}/documentos",
    response_model=DocumentoContratoSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un documento del contrato",
    responses=respuestas_error(404),
)
def agregar_documento(
    id_contrato: IdContrato, datos: DocumentoContratoCrear, actual: Editor, db: BaseDatos
) -> DocumentoContratoSalida:
    """Contrato firmado, constancia de conformidad, expediente u otro, con su enlace."""
    return _documento(servicio.agregar_documento(db, actual.actor, id_contrato, datos.model_dump()))


@router_contratos.patch(
    "/{id_contrato}/documentos/{id_documento}",
    response_model=DocumentoContratoSalida,
    summary="Actualizar o desactivar un documento del contrato",
    responses=respuestas_error(404),
)
def actualizar_documento(
    id_contrato: IdContrato,
    id_documento: Annotated[int, Path(ge=1)],
    datos: DocumentoContratoActualizar,
    actual: Editor,
    db: BaseDatos,
) -> DocumentoContratoSalida:
    return _documento(
        servicio.actualizar_documento(db, actual.actor, id_contrato, id_documento, datos.cambios())
    )
