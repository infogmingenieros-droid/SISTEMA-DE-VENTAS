"""Detracciones (SPOT): consulta, constancias, vencimientos y conciliación con el extracto.

Lectura: `detracciones:leer`. Registro de constancias, importación del extracto y
conciliación: `detracciones:gestionar`.
"""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.comprobante import numero_comprobante
from app.schemas.comun import Pagina
from app.schemas.detraccion import (
    Conciliacion,
    Constancia,
    Desconciliacion,
    DetraccionSalida,
    EstadoDetraccion,
    EstadoMovimiento,
    ImportacionMovimientos,
    MovimientoSalida,
    NoUbicada,
    Plazo,
    ResultadoImportacion,
    ResultadoMovimiento,
    ResumenDetracciones,
    ResumenEstado,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import detracciones as servicio

router = APIRouter(
    prefix="/detracciones",
    tags=["Detracciones"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.DETRACCIONES_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Gestor = Annotated[UsuarioActual, Depends(requiere(Permiso.DETRACCIONES_GESTIONAR))]
IdComprobante = Annotated[int, Path(ge=1, description="Factura a la que corresponde.")]
Limite = Annotated[int, Query(ge=1, le=100)]
Desplazamiento = Annotated[int, Query(ge=0)]


def _salida(datos: servicio.DetalleDetraccion) -> DetraccionSalida:
    d, f = datos.detraccion, datos.factura
    return DetraccionSalida(
        id_detraccion=d.id_detraccion,
        id_comprobante=f.id_comprobante,
        numero_comprobante=numero_comprobante(f.serie, f.correlativo),
        fecha_emision=f.fecha_emision,
        cliente_razon_social=datos.razon_social,
        cliente_numero_documento=datos.numero_documento,
        moneda=f.moneda,
        total_factura=f.total or 0,
        pagado=datos.pagado,
        estado=d.estado,
        codigo_bien_servicio=d.codigo_bien_servicio,
        porcentaje=d.porcentaje_detraccion,
        monto_detraccion=d.monto_detraccion,
        monto_depositado=d.monto_depositado,
        numero_constancia=d.numero_constancia,
        fecha_deposito=d.fecha_detraccion,
        depositado_por=d.depositado_por,
        hipervinculo=d.hipervinculo_detraccion,
        observacion=d.observacion,
        conciliada=datos.conciliada,
        plazo=(
            Plazo(
                obligado=datos.plazo.obligado,
                vencimiento=datos.plazo.fecha,
                dias_atraso=datos.dias_atraso,
                vencida=datos.dias_atraso > 0,
                fundamento=datos.plazo.fundamento,
                aviso=datos.plazo.aviso,
            )
            if datos.plazo is not None
            else None
        ),
    )


def _pagina(
    detalles: list[servicio.DetalleDetraccion], total: int, limite: int, desplazamiento: int
) -> Pagina[DetraccionSalida]:
    return Pagina(
        items=[_salida(d) for d in detalles],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


# ----------------------------------------------------------------------------- consulta


@router.get("", response_model=Pagina[DetraccionSalida], summary="Listar detracciones")
def listar(
    db: BaseDatos,
    estado: EstadoDetraccion | None = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    desde: Annotated[date | None, Query(description="Emisión de la factura desde.")] = None,
    hasta: Annotated[date | None, Query(description="Emisión de la factura hasta.")] = None,
    limite: Limite = 20,
    desplazamiento: Desplazamiento = 0,
) -> Pagina[DetraccionSalida]:
    detalles, total = servicio.listar(
        db,
        estado=estado,
        id_contratante=id_contratante,
        desde=desde,
        hasta=hasta,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return _pagina(detalles, total, limite, desplazamiento)


@router.get("/resumen", response_model=ResumenDetracciones, summary="Resumen y alertas")
def resumen(db: BaseDatos) -> ResumenDetracciones:
    datos = servicio.resumen(db)
    return ResumenDetracciones(
        por_estado=[ResumenEstado(estado=e, cantidad=n, monto=m) for e, n, m in datos.por_estado],
        vencidas=datos.vencidas,
        monto_vencido=datos.monto_vencido,
        autodetracciones_requeridas=datos.autodetracciones_requeridas,
        movimientos_por_estado=datos.movimientos_por_estado,
        registradas_sin_extracto=datos.registradas_sin_extracto,
    )


@router.get(
    "/vencimientos",
    response_model=Pagina[DetraccionSalida],
    summary="Control de vencimientos de las detracciones por depositar",
)
def vencimientos(
    db: BaseDatos,
    solo_vencidas: bool = False,
    vencen_hasta: Annotated[date | None, Query(description="Vencen hasta esta fecha.")] = None,
    obligado: Annotated[str | None, Query(pattern="^(CLIENTE|PROVEEDOR)$")] = None,
    limite: Limite = 50,
    desplazamiento: Desplazamiento = 0,
) -> Pagina[DetraccionSalida]:
    """Ordenadas por vencimiento. Obligado PROVEEDOR = autodetracción que GM debe depositar."""
    seleccion = [
        d
        for d in servicio.pendientes(db)
        if d.plazo is not None
        and (not solo_vencidas or d.dias_atraso > 0)
        and (vencen_hasta is None or d.plazo.fecha <= vencen_hasta)
        and (obligado is None or d.plazo.obligado == obligado)
    ]
    pagina = seleccion[desplazamiento : desplazamiento + limite]
    return _pagina(pagina, len(seleccion), limite, desplazamiento)


# ----------------------------------------------------------------------------- extracto


@router.get(
    "/movimientos",
    response_model=Pagina[MovimientoSalida],
    summary="Depósitos del extracto de la cuenta de detracciones",
)
def listar_movimientos(
    db: BaseDatos,
    estado: EstadoMovimiento | None = None,
    limite: Limite = 50,
    desplazamiento: Desplazamiento = 0,
) -> Pagina[MovimientoSalida]:
    movimientos, total = servicio.listar_movimientos(
        db, estado=estado, limite=limite, desplazamiento=desplazamiento
    )
    return Pagina(
        items=[MovimientoSalida.model_validate(m) for m in movimientos],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "/movimientos",
    response_model=ResultadoImportacion,
    summary="Importar el extracto y conciliar automáticamente",
)
def importar_movimientos(
    datos: ImportacionMovimientos, actual: Gestor, db: BaseDatos
) -> ResultadoImportacion:
    """Las constancias ya importadas se informan como DUPLICADO y no se repiten.

    Concilia automáticamente por número de constancia, por el comprobante informado en el
    depósito o por un único candidato del cliente con el mismo monto; registra la constancia
    en la detracción cuando aún no lo estaba.
    """
    resultados = servicio.importar_movimientos(
        db,
        actual.actor,
        id_cuenta=datos.id_cuenta_empresa,
        movimientos=[m.model_dump() for m in datos.movimientos],
    )
    detalle = [
        ResultadoMovimiento(
            numero_constancia=r.numero_constancia,
            resultado=r.resultado,
            id_movimiento=r.id_movimiento,
            id_comprobante=r.id_comprobante,
            observacion=r.observacion,
        )
        for r in resultados
    ]
    return ResultadoImportacion(
        importados=sum(1 for r in resultados if r.resultado != "DUPLICADO"),
        duplicados=sum(1 for r in resultados if r.resultado == "DUPLICADO"),
        conciliados=sum(1 for r in resultados if r.resultado == "CONCILIADO"),
        observados=sum(1 for r in resultados if r.resultado == "OBSERVADO"),
        pendientes=sum(1 for r in resultados if r.resultado == "PENDIENTE"),
        detalle=detalle,
    )


@router.post(
    "/movimientos/{id_movimiento}/conciliar",
    response_model=MovimientoSalida,
    summary="Conciliar manualmente un depósito con una factura",
    responses=respuestas_error(404),
)
def conciliar(
    id_movimiento: Annotated[int, Path(ge=1)],
    datos: Conciliacion,
    actual: Gestor,
    db: BaseDatos,
) -> MovimientoSalida:
    movimiento = servicio.conciliar(
        db,
        actual.actor,
        id_movimiento,
        id_comprobante=datos.id_comprobante,
        depositado_por=datos.depositado_por,
    )
    return MovimientoSalida.model_validate(movimiento)


@router.post(
    "/movimientos/{id_movimiento}/desconciliar",
    response_model=MovimientoSalida,
    summary="Deshacer una conciliación",
    responses=respuestas_error(404),
)
def desconciliar(
    id_movimiento: Annotated[int, Path(ge=1)],
    datos: Desconciliacion,
    actual: Gestor,
    db: BaseDatos,
) -> MovimientoSalida:
    """La constancia registrada en la detracción se conserva; solo se quita el enlace."""
    movimiento = servicio.desconciliar(db, actual.actor, id_movimiento, datos.motivo)
    return MovimientoSalida.model_validate(movimiento)


# ----------------------------------------------------------------------------- por factura


@router.get(
    "/{id_comprobante}",
    response_model=DetraccionSalida,
    summary="Detracción de una factura",
    responses=respuestas_error(404),
)
def obtener(id_comprobante: IdComprobante, db: BaseDatos) -> DetraccionSalida:
    return _salida(servicio.detalle(db, id_comprobante))


@router.post(
    "/{id_comprobante}/constancia",
    response_model=DetraccionSalida,
    summary="Registrar o corregir la constancia de depósito",
    responses=respuestas_error(404, 409),
)
def registrar_constancia(
    id_comprobante: IdComprobante, datos: Constancia, actual: Gestor, db: BaseDatos
) -> DetraccionSalida:
    """`depositado_por` = PROVEEDOR registra una autodetracción (GM depositó)."""
    servicio.registrar_constancia(db, actual.actor, id_comprobante, datos.model_dump())
    return _salida(servicio.detalle(db, id_comprobante))


@router.post(
    "/{id_comprobante}/no-ubicada",
    response_model=DetraccionSalida,
    summary="Marcar la constancia como no ubicada",
    responses=respuestas_error(404),
)
def marcar_no_ubicada(
    id_comprobante: IdComprobante, datos: NoUbicada, actual: Gestor, db: BaseDatos
) -> DetraccionSalida:
    servicio.marcar_no_ubicada(db, actual.actor, id_comprobante, datos.observacion)
    return _salida(servicio.detalle(db, id_comprobante))
