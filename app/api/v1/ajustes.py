"""Ajustes de saldo de las facturas (redondeo, comisiones, diferencias de cambio, etc.).

Lectura: `cobranzas:leer`. Solicitud: `cobranzas:registrar`. Aprobación y anulación:
`ajustes:aprobar_menor` (Contabilidad, hasta S/ 5.00 o US$ 2.00 acumulados por factura) o
`ajustes:aprobar_mayor` (Gerencia, montos mayores).
"""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.ajuste import AjusteCrear, AjusteSalida, EstadoAjuste, Rechazo, TipoAjuste
from app.schemas.comprobante import numero_comprobante
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere, requiere_alguno
from app.seguridad.permisos import Permiso
from app.services import ajustes as servicio

router = APIRouter(
    prefix="/cobranzas/ajustes",
    tags=["Ajustes de saldo"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COBRANZAS_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Solicitante = Annotated[UsuarioActual, Depends(requiere(Permiso.COBRANZAS_REGISTRAR))]
Aprobador = Annotated[
    UsuarioActual,
    Depends(requiere_alguno(Permiso.AJUSTES_APROBAR_MENOR, Permiso.AJUSTES_APROBAR_MAYOR)),
]
IdAjuste = Annotated[int, Path(ge=1)]


def _salida(d: servicio.DetalleAjuste) -> AjusteSalida:
    a, f = d.ajuste, d.factura
    return AjusteSalida(
        id_ajuste=a.id_ajuste,
        id_comprobante=f.id_comprobante,
        numero_comprobante=numero_comprobante(f.serie, f.correlativo),
        cliente_razon_social=d.razon_social,
        moneda=f.moneda,
        tipo=a.tipo,
        naturaleza=a.naturaleza,
        monto=a.monto,
        fecha=a.fecha,
        observacion=a.observacion,
        hipervinculo_documento=a.hipervinculo_documento,
        estado=a.estado,
        nivel_aprobacion=d.nivel.value,
        solicitado_por=d.nombre(a.solicitado_por),
        solicitado_en=a.solicitado_en,
        resuelto_por=d.nombre(a.resuelto_por),
        resuelto_en=a.resuelto_en,
        motivo_rechazo=a.motivo_rechazo,
        anulado_por=d.nombre(a.anulado_por),
        anulado_en=a.anulado_en,
        motivo_anulacion=a.motivo_anulacion,
    )


@router.get("", response_model=Pagina[AjusteSalida], summary="Listar ajustes de saldo")
def listar(
    db: BaseDatos,
    estado: Annotated[
        EstadoAjuste | None, Query(description="PENDIENTE: bandeja de aprobación.")
    ] = None,
    tipo: TipoAjuste | None = None,
    id_comprobante: Annotated[int | None, Query(ge=1)] = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    desde: date | None = None,
    hasta: date | None = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[AjusteSalida]:
    detalles, total = servicio.listar(
        db,
        estado=estado,
        tipo=tipo,
        id_comprobante=id_comprobante,
        id_contratante=id_contratante,
        desde=desde,
        hasta=hasta,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[_salida(d) for d in detalles],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "",
    response_model=AjusteSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un ajuste de saldo",
    responses=respuestas_error(409),
)
def solicitar(datos: AjusteCrear, actual: Solicitante, db: BaseDatos) -> AjusteSalida:
    """Queda APROBADO si quien lo registra tiene el nivel requerido; si no, PENDIENTE hasta
    que lo apruebe Contabilidad (dentro de la tolerancia) o Gerencia (por encima)."""
    id_ajuste = servicio.solicitar(db, actual.actor, actual.permisos, datos.model_dump())
    return _salida(servicio.detalle(db, id_ajuste))


@router.get(
    "/{id_ajuste}",
    response_model=AjusteSalida,
    summary="Ajuste de saldo",
    responses=respuestas_error(404),
)
def obtener(id_ajuste: IdAjuste, db: BaseDatos) -> AjusteSalida:
    return _salida(servicio.detalle(db, id_ajuste))


@router.post(
    "/{id_ajuste}/aprobar",
    response_model=AjusteSalida,
    summary="Aprobar un ajuste pendiente",
    responses=respuestas_error(404),
)
def aprobar(id_ajuste: IdAjuste, actual: Aprobador, db: BaseDatos) -> AjusteSalida:
    servicio.aprobar(db, actual.actor, actual.permisos, id_ajuste)
    return _salida(servicio.detalle(db, id_ajuste))


@router.post(
    "/{id_ajuste}/rechazar",
    response_model=AjusteSalida,
    summary="Rechazar (o retirar) un ajuste pendiente",
    responses=respuestas_error(404),
)
def rechazar(
    id_ajuste: IdAjuste, datos: Rechazo, actual: Solicitante, db: BaseDatos
) -> AjusteSalida:
    """Lo rechaza quien tiene el nivel para aprobarlo, o lo retira quien lo solicitó."""
    servicio.rechazar(db, actual.actor, actual.permisos, id_ajuste, datos.motivo)
    return _salida(servicio.detalle(db, id_ajuste))


@router.post(
    "/{id_ajuste}/anular",
    response_model=AjusteSalida,
    summary="Anular un ajuste aprobado",
    responses=respuestas_error(404),
)
def anular(id_ajuste: IdAjuste, datos: Rechazo, actual: Aprobador, db: BaseDatos) -> AjusteSalida:
    servicio.anular(db, actual.actor, actual.permisos, id_ajuste, datos.motivo)
    return _salida(servicio.detalle(db, id_ajuste))
