"""Conciliación de los depósitos con los estados de cuenta de las cuentas de GM.

Lectura: `cobranzas:leer`. Importación y conciliación: `conciliacion:gestionar` (registrar un
depósito desde un abono también exige `cobranzas:registrar`).
"""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.comun import Pagina
from app.schemas.conciliacion import (
    ConciliacionManual,
    DepositoDesdeMovimiento,
    EstadoMovimiento,
    Exclusion,
    ImportacionExtracto,
    MovimientoSalida,
    Reapertura,
    Reproceso,
    ResultadoExtracto,
    ResultadoMovimiento,
    ResultadoReproceso,
    ResumenConciliacion,
    Totales,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import conciliacion as servicio

router = APIRouter(
    prefix="/cobranzas",
    tags=["Conciliación bancaria"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COBRANZAS_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Conciliador = Annotated[UsuarioActual, Depends(requiere(Permiso.CONCILIACION_GESTIONAR))]
IdMovimiento = Annotated[int, Path(ge=1)]


def _resultados(resultados: list[servicio.ResultadoMovimiento]) -> list[ResultadoMovimiento]:
    return [
        ResultadoMovimiento(
            fecha_operacion=r.fecha_operacion,
            numero_operacion=r.numero_operacion,
            monto=r.monto,
            resultado=r.resultado,
            id_movimiento=r.id_movimiento,
            id_deposito=r.id_deposito,
            observacion=r.observacion,
        )
        for r in resultados
    ]


def _cuenta(resultados: list[servicio.ResultadoMovimiento], resultado: str) -> int:
    return sum(1 for r in resultados if r.resultado == resultado)


@router.get(
    "/movimientos",
    response_model=Pagina[MovimientoSalida],
    summary="Abonos de los estados de cuenta",
)
def listar(
    db: BaseDatos,
    id_cuenta_empresa: Annotated[int | None, Query(ge=1)] = None,
    estado: EstadoMovimiento | None = None,
    desde: date | None = None,
    hasta: date | None = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 50,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[MovimientoSalida]:
    movimientos, total = servicio.listar(
        db,
        id_cuenta=id_cuenta_empresa,
        estado=estado,
        desde=desde,
        hasta=hasta,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[MovimientoSalida.model_validate(m) for m in movimientos],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "/movimientos",
    response_model=ResultadoExtracto,
    summary="Importar los abonos de un estado de cuenta y conciliar automáticamente",
)
def importar(datos: ImportacionExtracto, actual: Conciliador, db: BaseDatos) -> ResultadoExtracto:
    """Los abonos ya importados se informan como DUPLICADO. Concilia automáticamente por
    número de operación y monto, o por una única coincidencia de fecha y monto."""
    resultados = servicio.importar(
        db,
        actual.actor,
        id_cuenta=datos.id_cuenta_empresa,
        movimientos=[m.model_dump() for m in datos.movimientos],
    )
    return ResultadoExtracto(
        importados=sum(1 for r in resultados if r.resultado != "DUPLICADO"),
        duplicados=_cuenta(resultados, "DUPLICADO"),
        conciliados=_cuenta(resultados, "CONCILIADO"),
        observados=_cuenta(resultados, "OBSERVADO"),
        pendientes=_cuenta(resultados, "PENDIENTE"),
        detalle=_resultados(resultados),
    )


@router.post(
    "/movimientos/reprocesar",
    response_model=ResultadoReproceso,
    summary="Reintentar la conciliación automática de los abonos por identificar",
)
def reprocesar(datos: Reproceso, actual: Conciliador, db: BaseDatos) -> ResultadoReproceso:
    """Útil después de registrar depósitos que faltaban."""
    resultados = servicio.reprocesar(db, actual.actor, datos.id_cuenta_empresa)
    return ResultadoReproceso(
        revisados=len(resultados),
        conciliados=_cuenta(resultados, "CONCILIADO"),
        observados=_cuenta(resultados, "OBSERVADO"),
        pendientes=_cuenta(resultados, "PENDIENTE"),
        detalle=_resultados(resultados),
    )


@router.post(
    "/movimientos/{id_movimiento}/conciliar",
    response_model=MovimientoSalida,
    summary="Conciliar un abono con un depósito registrado",
    responses=respuestas_error(404),
)
def conciliar(
    id_movimiento: IdMovimiento, datos: ConciliacionManual, actual: Conciliador, db: BaseDatos
) -> MovimientoSalida:
    """Mismo monto y misma cuenta (o un depósito histórico sin cuenta del mismo banco)."""
    movimiento = servicio.conciliar(db, actual.actor, id_movimiento, datos.id_deposito)
    return MovimientoSalida.model_validate(movimiento)


@router.post(
    "/movimientos/{id_movimiento}/registrar-deposito",
    response_model=MovimientoSalida,
    summary="Registrar el depósito de un abono no registrado",
    responses=respuestas_error(404, 409),
    dependencies=[Depends(requiere(Permiso.COBRANZAS_REGISTRAR))],
)
def registrar_deposito(
    id_movimiento: IdMovimiento,
    datos: DepositoDesdeMovimiento,
    actual: Conciliador,
    db: BaseDatos,
) -> MovimientoSalida:
    """Toma la cuenta, la fecha, el monto y el número de operación del abono; puede aplicarlo
    a facturas en la misma operación."""
    movimiento = servicio.registrar_deposito(
        db,
        actual.actor,
        id_movimiento,
        datos.model_dump(exclude={"aplicaciones"}),
        [a.model_dump() for a in datos.aplicaciones],
    )
    return MovimientoSalida.model_validate(movimiento)


@router.post(
    "/movimientos/{id_movimiento}/excluir",
    response_model=MovimientoSalida,
    summary="Marcar un abono que no es una cobranza",
    responses=respuestas_error(404),
)
def excluir(
    id_movimiento: IdMovimiento, datos: Exclusion, actual: Conciliador, db: BaseDatos
) -> MovimientoSalida:
    movimiento = servicio.excluir(db, actual.actor, id_movimiento, datos.motivo)
    return MovimientoSalida.model_validate(movimiento)


@router.post(
    "/movimientos/{id_movimiento}/reabrir",
    response_model=MovimientoSalida,
    summary="Deshacer la conciliación o la exclusión de un abono",
    responses=respuestas_error(404),
)
def reabrir(
    id_movimiento: IdMovimiento, datos: Reapertura, actual: Conciliador, db: BaseDatos
) -> MovimientoSalida:
    movimiento = servicio.reabrir(db, actual.actor, id_movimiento, datos.motivo)
    return MovimientoSalida.model_validate(movimiento)


@router.get(
    "/conciliacion",
    response_model=ResumenConciliacion,
    summary="Resumen de la conciliación de una cuenta en un periodo",
    responses=respuestas_error(404),
)
def resumen(
    db: BaseDatos,
    id_cuenta_empresa: Annotated[int, Query(ge=1)],
    desde: date,
    hasta: date,
) -> ResumenConciliacion:
    datos = servicio.resumen(db, id_cuenta_empresa, desde=desde, hasta=hasta)

    def totales(t: servicio.Totales) -> Totales:
        return Totales(cantidad=t.cantidad, monto=t.monto)

    return ResumenConciliacion(
        id_cuenta_empresa=datos.cuenta.id_cuenta_empresa,
        banco=datos.banco,
        numero_cuenta=datos.cuenta.numero_cuenta,
        moneda=datos.cuenta.moneda,
        desde=datos.desde,
        hasta=datos.hasta,
        abonos_por_estado={e: totales(t) for e, t in datos.abonos_por_estado.items()},
        depositos_registrados=totales(datos.depositos_registrados),
        depositos_conciliados=totales(datos.depositos_conciliados),
        depositos_sin_estado_de_cuenta=totales(datos.depositos_sin_estado_de_cuenta),
        abonos_por_identificar=totales(datos.abonos_por_identificar),
        depositos_historicos_sin_cuenta=totales(datos.depositos_historicos_sin_cuenta),
        conciliado=datos.conciliado,
    )
