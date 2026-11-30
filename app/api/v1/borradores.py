"""Borradores de facturas y notas de crédito, y su emisión.

Lectura: `comprobantes:leer`. Preparar, reemplazar y descartar: `comprobantes:borrador`.
Emitir: `comprobantes:emitir` (una anulación además exige `comprobantes:anular`).
"""

from decimal import Decimal
from typing import Annotated, Literal

from fastapi import APIRouter, Body, Depends, Path, Query, Response, status
from sqlalchemy.orm import Session

from app.api.v1.comprobantes import detalle as detalle_comprobante
from app.core.database import get_db
from app.core.errores import respuestas_error
from app.dominio.facturacion import Linea
from app.schemas.borrador import (
    BorradorResumen,
    BorradorSalida,
    Calculo,
    ClienteDelBorrador,
    ConceptoSalida,
    ContenidoBorrador,
    CorreccionDelBorrador,
    CorreccionEntrada,
    CuotaSalida,
    Descarte,
    DetraccionCalculada,
    Emision,
    FacturaModificadaSalida,
)
from app.schemas.comprobante import ComprobanteDetalle, numero_comprobante
from app.schemas.comun import Pagina
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import borradores as servicio
from app.services import comprobantes, emision

router = APIRouter(
    prefix="/borradores",
    tags=["Facturación"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COMPROBANTES_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Preparador = Annotated[UsuarioActual, Depends(requiere(Permiso.COMPROBANTES_BORRADOR))]
Emisor = Annotated[UsuarioActual, Depends(requiere(Permiso.COMPROBANTES_EMITIR))]
IdBorrador = Annotated[int, Path(ge=1)]


def _cliente(datos: servicio.DetalleBorrador) -> ClienteDelBorrador:
    return ClienteDelBorrador(
        id_contratante=datos.cliente.id_contratante,
        nombre_empresa=datos.cliente.nombre_empresa,
        nro_documento=datos.cliente.nro_documento,
    )


def _calculo(datos: servicio.DetalleBorrador) -> Calculo | None:
    calculo = datos.calculo
    if calculo is None:
        return None
    detraccion = calculo.detraccion
    return Calculo(
        fecha_referencia=calculo.fecha,
        valor_venta=calculo.totales.valor_venta,
        tasa_igv=calculo.totales.tasa_igv,
        igv=calculo.totales.igv,
        total=calculo.totales.total,
        detraccion=(
            DetraccionCalculada(
                aplica=detraccion.aplica,
                codigo_bien_servicio=calculo.codigo_detraccion,
                porcentaje=detraccion.porcentaje,
                monto_soles=detraccion.monto_soles,
            )
            if detraccion is not None
            else None
        ),
        neto_pendiente=calculo.neto,
    )


def _salida(datos: servicio.DetalleBorrador) -> BorradorSalida:
    b = datos.borrador
    return BorradorSalida(
        id_borrador=b.id_borrador,
        tipo=datos.tipo,
        estado=b.estado,
        cliente=_cliente(datos),
        id_direccion=b.id_direccion,
        id_proyecto=b.id_proyecto,
        id_contrato=b.id_contrato,
        moneda=b.moneda,
        tipo_cambio=b.tipo_cambio,
        condicion_pago=b.condicion_pago,
        codigo_detraccion=b.codigo_detraccion,
        observacion=b.observacion,
        codigo_tipo_nota=b.codigo_tipo_nota,
        motivo=b.motivo_nota,
        sustento_multiple=b.sustento_multiple,
        conceptos=[
            ConceptoSalida(
                orden=c.orden,
                id_tipo_entregable=c.id_tipo_entregable,
                descripcion=c.descripcion,
                cantidad=c.cantidad,
                unidad_medida=c.unidad_medida,
                valor_unitario=c.valor_unitario,
                importe=Linea(cantidad=c.cantidad, valor_unitario=c.valor_unitario).importe,
            )
            for c in datos.conceptos
        ],
        cuotas=[
            CuotaSalida(numero=c.numero, vencimiento=c.vencimiento, monto=c.monto)
            for c in datos.cuotas
        ],
        facturas=[
            FacturaModificadaSalida(
                id_factura=f.id_factura,
                numero_comprobante=f.numero,
                total_factura=f.total,
                monto_afectado=f.monto_afectado,
            )
            for f in datos.facturas
        ],
        calculo=_calculo(datos),
        id_comprobante=b.id_comprobante,
        creado_por=b.creado_por,
        creado_en=b.creado_en,
        actualizado_en=b.actualizado_en,
        cerrado_en=b.cerrado_en,
        motivo_descarte=b.motivo_descarte,
        correccion=_correccion(datos),
    )


def _correccion(datos: servicio.DetalleBorrador) -> CorreccionDelBorrador | None:
    b, original = datos.borrador, datos.corregido
    if b.motivo_correccion is None:
        return None
    return CorreccionDelBorrador(
        id_comprobante=original.id_comprobante if original is not None else None,
        numero_comprobante=(
            numero_comprobante(original.serie, original.correlativo)
            if original is not None
            else None
        ),
        fecha_emision=original.fecha_emision if original is not None else None,
        motivo=b.motivo_correccion,
    )


@router.get("", response_model=Pagina[BorradorResumen], summary="Listar borradores")
def listar(
    db: BaseDatos,
    estado: Literal["BORRADOR", "EMITIDO", "DESCARTADO"] | None = "BORRADOR",
    tipo: Literal["FACTURA", "NOTA_CREDITO"] | None = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
    desplazamiento: Annotated[int, Query(ge=0)] = 0,
) -> Pagina[BorradorResumen]:
    detalles, total = servicio.listar(
        db,
        estado=estado,
        tipo=tipo,
        id_contratante=id_contratante,
        limite=limite,
        desplazamiento=desplazamiento,
    )
    return Pagina(
        items=[
            BorradorResumen(
                id_borrador=d.borrador.id_borrador,
                tipo=d.tipo,
                estado=d.borrador.estado,
                cliente=_cliente(d),
                moneda=d.borrador.moneda,
                total_estimado=d.calculo.totales.total if d.calculo else Decimal("0.00"),
                id_comprobante=d.borrador.id_comprobante,
                creado_en=d.borrador.creado_en,
                correccion_de=(
                    numero_comprobante(d.corregido.serie, d.corregido.correlativo)
                    if d.corregido is not None
                    else None
                ),
            )
            for d in detalles
        ],
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
    )


@router.post(
    "",
    response_model=BorradorSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Preparar una factura o nota de crédito",
)
def crear(
    datos: Annotated[ContenidoBorrador, Body()],
    actual: Preparador,
    db: BaseDatos,
    respuesta: Response,
) -> BorradorSalida:
    """Indique `tipo`: FACTURA o NOTA_CREDITO. Incluye una vista previa de totales."""
    borrador = servicio.crear(db, actual.actor, datos)
    respuesta.headers["Location"] = f"/api/v1/borradores/{borrador.id_borrador}"
    return _salida(servicio.detalle(db, borrador.id_borrador))


@router.post(
    "/correcciones",
    response_model=BorradorSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Corregir el registro de un comprobante",
    responses=respuestas_error(404),
)
def corregir(
    datos: CorreccionEntrada, actual: Emisor, db: BaseDatos, respuesta: Response
) -> BorradorSalida:
    """Abre un borrador con los datos del comprobante. Al emitirse, lo reemplaza con la misma
    serie y número (y su fecha, salvo que se indique otra). Solo si nada depende del registro:
    pagos, notas de crédito, ajustes, detracción registrada u otros borradores en curso. Lo
    emitido en SUNAT se corrige con una nota de crédito; esto corrige el registro interno."""
    borrador = comprobantes.corregir(db, actual.actor, datos.id_comprobante, datos.motivo)
    respuesta.headers["Location"] = f"/api/v1/borradores/{borrador.id_borrador}"
    return _salida(servicio.detalle(db, borrador.id_borrador))


@router.get(
    "/{id_borrador}",
    response_model=BorradorSalida,
    summary="Obtener un borrador con su vista previa",
    responses=respuestas_error(404),
)
def obtener(id_borrador: IdBorrador, db: BaseDatos) -> BorradorSalida:
    return _salida(servicio.detalle(db, id_borrador))


@router.put(
    "/{id_borrador}",
    response_model=BorradorSalida,
    summary="Reemplazar el contenido de un borrador",
    responses=respuestas_error(404),
)
def reemplazar(
    id_borrador: IdBorrador,
    datos: Annotated[ContenidoBorrador, Body()],
    actual: Preparador,
    db: BaseDatos,
) -> BorradorSalida:
    servicio.reemplazar(db, actual.actor, id_borrador, datos)
    return _salida(servicio.detalle(db, id_borrador))


@router.post(
    "/{id_borrador}/descartar",
    response_model=BorradorSalida,
    summary="Descartar un borrador",
    responses=respuestas_error(404),
)
def descartar(
    id_borrador: IdBorrador, datos: Descarte, actual: Preparador, db: BaseDatos
) -> BorradorSalida:
    servicio.descartar(db, actual.actor, id_borrador, datos.motivo)
    return _salida(servicio.detalle(db, id_borrador))


@router.post(
    "/{id_borrador}/emitir",
    response_model=ComprobanteDetalle,
    status_code=status.HTTP_201_CREATED,
    summary="Emitir: asigna serie y correlativo y registra el comprobante",
    responses=respuestas_error(404, 409),
)
def emitir(
    id_borrador: IdBorrador,
    datos: Emision,
    actual: Emisor,
    db: BaseDatos,
    respuesta: Response,
) -> ComprobanteDetalle:
    """Usa las tasas vigentes en la fecha de emisión, copia los datos del cliente y, en una
    factura, registra sus cuotas y la detracción (PENDIENTE o NO_APLICA)."""
    comprobante = emision.emitir(
        db,
        actual.actor,
        id_borrador,
        fecha_emision=datos.fecha_emision,
        serie=datos.serie,
        correlativo=datos.correlativo,
        puede_anular=actual.tiene(Permiso.COMPROBANTES_ANULAR),
    )
    respuesta.headers["Location"] = f"/api/v1/comprobantes/{comprobante.id_comprobante}"
    return detalle_comprobante(db, comprobante.id_comprobante)
