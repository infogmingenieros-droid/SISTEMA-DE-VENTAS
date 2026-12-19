"""Cobranzas: depósitos, aplicación de pagos a facturas y estado de cobranza.

Lectura: `cobranzas:leer`. Registro, corrección y anulación de depósitos, aplicación y
reversión de pagos: `cobranzas:registrar`.
"""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.schemas.cobranza import (
    AjusteResumen,
    Aplicaciones,
    AplicacionSalida,
    CobranzaDetalle,
    CobranzaSalida,
    DepositoActualizar,
    DepositoCrear,
    DepositoDetalle,
    DepositoSalida,
    EstadoAplicacion,
    EstadoCobranza,
    EstadoDeposito,
    Motivo,
)
from app.schemas.comprobante import numero_comprobante
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import cobranzas as servicio
from app.services.saldos import CobranzaFactura, cobranza_de

router = APIRouter(
    prefix="/cobranzas",
    tags=["Cobranzas"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COBRANZAS_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Registrador = Annotated[UsuarioActual, Depends(requiere(Permiso.COBRANZAS_REGISTRAR))]
IdDeposito = Annotated[int, Path(ge=1)]
Limite = Annotated[int, Query(ge=1, le=100)]
Desplazamiento = Annotated[int, Query(ge=0)]


# ----------------------------------------------------------------------------- armado


def aplicacion_salida(a: servicio.DetalleAplicacion) -> AplicacionSalida:
    return AplicacionSalida(
        id_aplicacion=a.pago.id_pago,
        id_deposito=a.deposito.id_deposito,
        id_comprobante=a.factura.id_comprobante,
        numero_comprobante=numero_comprobante(a.factura.serie, a.factura.correlativo),
        cliente_razon_social=a.razon_social,
        moneda_factura=a.factura.moneda,
        monto_aplicado=a.pago.monto_aplicado,
        monto_consumido=a.pago.monto_consumido or a.pago.monto_aplicado,
        tipo_cambio=a.pago.tipo_cambio_aplicado,
        fecha_abono=a.deposito.fecha_abono,
        numero_operacion=a.deposito.numero_operacion,
        banco=a.banco,
        aplicado_por=a.aplicado_por,
        aplicado_en=a.pago.aplicado_en,
        aviso=a.aviso,
    )


def _deposito_salida(d: servicio.DetalleDeposito) -> DepositoSalida:
    deposito = d.deposito
    return DepositoSalida(
        id_deposito=deposito.id_deposito,
        id_cuenta_empresa=deposito.id_cuenta_empresa,
        id_banco=deposito.id_banco,
        banco=d.banco,
        numero_cuenta=d.numero_cuenta,
        moneda=deposito.moneda,
        fecha_abono=deposito.fecha_abono,
        monto=deposito.monto_total,
        aplicado=d.aplicado,
        disponible=d.disponible,
        estado_aplicacion=d.estado_aplicacion,
        numero_operacion=deposito.numero_operacion,
        canal=deposito.canal,
        depositado_por=deposito.depositado_por,
        hipervinculo_voucher=deposito.hipervinculo_voucher,
        tipo_cambio=deposito.tipo_cambio,
        observacion=deposito.observacion,
        estado=deposito.estado,
        motivo_anulacion=deposito.motivo_anulacion,
        conciliado=d.id_movimiento is not None,
        id_movimiento=d.id_movimiento,
        registrado_por=d.registrado_por,
        registrado_en=deposito.registrado_en,
    )


def _deposito_detalle(db: Session, id_deposito: int) -> DepositoDetalle:
    detalle = servicio.detalle_deposito(db, id_deposito)
    return DepositoDetalle(
        **_deposito_salida(detalle).model_dump(),
        aplicaciones=[aplicacion_salida(a) for a in detalle.aplicaciones],
    )


def cobranza_salida(c: CobranzaFactura) -> CobranzaSalida:
    factura, movimientos, saldo = c.factura, c.movimientos, c.saldo
    return CobranzaSalida(
        id_comprobante=factura.id_comprobante,
        numero_comprobante=numero_comprobante(factura.serie, factura.correlativo),
        fecha_emision=factura.fecha_emision,
        id_contratante=factura.id_contratante,
        cliente_razon_social=c.razon_social,
        cliente_numero_documento=c.numero_documento,
        moneda=factura.moneda,
        condicion_pago=factura.condicion_pago,
        total=movimientos.total,
        notas_credito=movimientos.creditos,
        estado_detraccion=c.estado_detraccion,
        detraccion=movimientos.detraccion.monto,
        detraccion_estimada=c.detraccion_estimada,
        detraccion_a_cargo=saldo.detraccion_a_cargo,
        importe_neto=saldo.importe_neto,
        pagado=movimientos.pagado,
        ajustes_faltante=movimientos.ajustes_faltante,
        ajustes_excedente=movimientos.ajustes_excedente,
        saldo=saldo.saldo,
        estado=saldo.estado.value,
        tolerancia=c.tolerancia,
        diferencia_en_tolerancia=saldo.saldo != 0 and abs(saldo.saldo) <= c.tolerancia,
        tope_pago=saldo.tope_pago,
    )


def _cobranza_detalle(db: Session, id_factura: int) -> CobranzaDetalle:
    cobranza = cobranza_de(db, id_factura)
    return CobranzaDetalle(
        **cobranza_salida(cobranza).model_dump(),
        pagos=[aplicacion_salida(a) for a in servicio.aplicaciones(db, id_factura=id_factura)],
        ajustes=[
            AjusteResumen(
                id_ajuste=a.id_ajuste,
                tipo=a.tipo,
                naturaleza=a.naturaleza,
                monto=a.monto,
                fecha=a.fecha,
                estado=a.estado,
            )
            for a in servicio.ajustes_de_factura(db, id_factura)
        ],
    )


# ----------------------------------------------------------------------------- depósitos


@router.get("/depositos", response_model=Pagina[DepositoSalida], summary="Listar depósitos")
def listar_depositos(
    db: BaseDatos,
    id_cuenta_empresa: Annotated[int | None, Query(ge=1)] = None,
    id_banco: Annotated[int | None, Query(ge=1)] = None,
    id_contratante: Annotated[
        int | None, Query(ge=1, description="Con pagos aplicados a facturas del cliente.")
    ] = None,
    desde: Annotated[date | None, Query(description="Fecha de abono desde.")] = None,
    hasta: Annotated[date | None, Query(description="Fecha de abono hasta.")] = None,
    estado: EstadoDeposito | None = None,
    aplicacion: EstadoAplicacion | None = None,
    conciliado: bool | None = None,
    numero_operacion: Annotated[str | None, Query(max_length=100)] = None,
    limite: Limite = 20,
    desplazamiento: Desplazamiento = 0,
) -> Pagina[DepositoSalida]:
    detalles, total = servicio.listar_depositos(
        db,
        id_cuenta_empresa=id_cuenta_empresa,
        id_banco=id_banco,
        id_contratante=id_contratante,
        desde=desde,
        hasta=hasta,
        estado=estado,
        aplicacion=aplicacion,
        conciliado=conciliado,
        numero_operacion=numero_operacion,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[_deposito_salida(d) for d in detalles],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "/depositos",
    response_model=DepositoDetalle,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un depósito (y aplicarlo a facturas)",
    responses=respuestas_error(409),
)
def registrar_deposito(datos: DepositoCrear, actual: Registrador, db: BaseDatos) -> DepositoDetalle:
    """El banco y la moneda son los de la cuenta. Los pagos indicados se aplican en la misma
    transacción: si alguno no procede, no se registra nada."""
    id_deposito = servicio.registrar_deposito(
        db,
        actual.actor,
        datos.model_dump(exclude={"aplicaciones"}),
        [a.model_dump() for a in datos.aplicaciones],
    )
    return _deposito_detalle(db, id_deposito)


@router.get(
    "/depositos/{id_deposito}",
    response_model=DepositoDetalle,
    summary="Depósito con sus pagos aplicados",
    responses=respuestas_error(404),
)
def obtener_deposito(id_deposito: IdDeposito, db: BaseDatos) -> DepositoDetalle:
    return _deposito_detalle(db, id_deposito)


@router.patch(
    "/depositos/{id_deposito}",
    response_model=DepositoDetalle,
    summary="Corregir un depósito",
    responses=respuestas_error(404, 409),
)
def actualizar_deposito(
    id_deposito: IdDeposito, datos: DepositoActualizar, actual: Registrador, db: BaseDatos
) -> DepositoDetalle:
    """Un depósito conciliado no cambia su cuenta, fecha, monto ni número de operación sin
    antes reabrir su abono; el monto no baja de lo ya aplicado."""
    servicio.actualizar_deposito(db, actual.actor, id_deposito, datos.cambios())
    return _deposito_detalle(db, id_deposito)


@router.post(
    "/depositos/{id_deposito}/anular",
    response_model=DepositoDetalle,
    summary="Anular un depósito registrado por error",
    responses=respuestas_error(404),
)
def anular_deposito(
    id_deposito: IdDeposito, datos: Motivo, actual: Registrador, db: BaseDatos
) -> DepositoDetalle:
    """Solo sin pagos aplicados ni conciliación. El depósito anulado se conserva."""
    servicio.anular_deposito(db, actual.actor, id_deposito, datos.motivo)
    return _deposito_detalle(db, id_deposito)


@router.post(
    "/depositos/{id_deposito}/aplicaciones",
    response_model=DepositoDetalle,
    summary="Aplicar el depósito a una o varias facturas",
    responses=respuestas_error(404, 409),
)
def aplicar(
    id_deposito: IdDeposito, datos: Aplicaciones, actual: Registrador, db: BaseDatos
) -> DepositoDetalle:
    """Facturas de un mismo cliente. Cada pago, en la moneda de la factura, no supera su
    tope (`tope_pago` del estado de cobranza) ni lo disponible en el depósito."""
    servicio.aplicar(db, actual.actor, id_deposito, [a.model_dump() for a in datos.aplicaciones])
    return _deposito_detalle(db, id_deposito)


@router.post(
    "/aplicaciones/{id_aplicacion}/revertir",
    response_model=CobranzaDetalle,
    summary="Revertir un pago aplicado por error",
    responses=respuestas_error(404),
)
def revertir_aplicacion(
    id_aplicacion: Annotated[int, Path(ge=1)], datos: Motivo, actual: Registrador, db: BaseDatos
) -> CobranzaDetalle:
    """Devuelve el estado de cobranza de la factura. La auditoría conserva el pago revertido."""
    id_factura = servicio.revertir_aplicacion(db, actual.actor, id_aplicacion, datos.motivo)
    return _cobranza_detalle(db, id_factura)


# ----------------------------------------------------------------------------- facturas


@router.get(
    "/facturas",
    response_model=Pagina[CobranzaSalida],
    summary="Estado de cobranza de las facturas",
)
def listar_facturas(
    db: BaseDatos,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    moneda: Annotated[str | None, Query(pattern="^(PEN|USD)$")] = None,
    estado: EstadoCobranza | None = None,
    con_saldo: Annotated[
        bool | None, Query(description="true: saldo distinto de cero (por cobrar o de más).")
    ] = None,
    desde: Annotated[date | None, Query(description="Emisión desde.")] = None,
    hasta: Annotated[date | None, Query(description="Emisión hasta.")] = None,
    limite: Limite = 20,
    desplazamiento: Desplazamiento = 0,
) -> Pagina[CobranzaSalida]:
    """De la más reciente a la más antigua. Con `id_contratante` y `con_saldo=true` lista las
    facturas a las que se puede aplicar un depósito del cliente."""
    cobranzas, total = servicio.listar_facturas(
        db,
        id_contratante=id_contratante,
        moneda=moneda,
        desde=desde,
        hasta=hasta,
        estado=estado,
        con_saldo=con_saldo,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[cobranza_salida(c) for c in cobranzas],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.get(
    "/facturas/{id_comprobante}",
    response_model=CobranzaDetalle,
    summary="Estado de cobranza de una factura, con sus pagos y ajustes",
    responses=respuestas_error(404),
)
def obtener_factura(id_comprobante: Annotated[int, Path(ge=1)], db: BaseDatos) -> CobranzaDetalle:
    return _cobranza_detalle(db, id_comprobante)
