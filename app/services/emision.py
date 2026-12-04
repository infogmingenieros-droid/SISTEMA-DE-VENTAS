"""Emisión de borradores: numeración, tasas, datos del adquirente y comprobante final.

Todo ocurre en UNA transacción: o el comprobante queda registrado con su número, sus
líneas, cuotas, detracción y auditoría, o no queda nada (y el número no se consume).

Numeración: se bloquea la fila de la serie (SELECT ... FOR UPDATE), de modo que dos
emisiones simultáneas se ordenan y nunca obtienen el mismo número. Por defecto se usa el
siguiente correlativo; uno menor solo sirve para registrar un número faltante del pasado.

Fecha de emisión: no puede ser futura ni romper el orden de la serie (no anterior al
comprobante anterior ni posterior al siguiente). Esto detecta errores de digitación como
un año equivocado.

GM emite en el portal de SUNAT (SEE-SOL) con la serie E001: el número asignado aquí es el
que el portal asigna a continuación; si no coincidiera, la numeración sin saltos lo
evidencia y obliga a registrar el faltante.

Corrección: si el borrador corrige un registro, en la misma transacción se retira el
registro original y el nuevo toma su serie, número y (salvo que se indique otra) su fecha.
"""

from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, Prohibido, ReglaNegocio
from app.core.tiempo import ahora_utc, hoy_peru
from app.dominio.facturacion import (
    ANULAN_TOTALMENTE,
    Cuota,
    TipoNotaCredito,
    efecto_nota,
    validar_cuotas,
)
from app.models.borrador import BorradorConceptoDB, BorradorDB, BorradorReferenciaDB
from app.models.comprobante import Comprobante, ComprobanteConcepto, ComprobanteCuota
from app.models.detraccion import Detraccion
from app.models.facturacion import SerieDB
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.referencia import EmpresaEmisoraDB
from app.schemas.comprobante import numero_comprobante
from app.services import comprobantes as registro
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.borradores import (
    FACTURA,
    Calculado,
    calcular,
    codigo_de_tipo,
    conceptos_de,
    credito_disponible,
    cuotas_de,
    esta_anulada,
    obtener_borrador,
    referencias_de,
    tipo_nota,
    validar_cliente,
    validar_conceptos,
    validar_contrato,
    validar_direccion,
    validar_moneda,
    validar_proyecto,
)
from app.services.saldos import saldo_neto_pendiente

OPERACION_SUJETA_A_DETRACCION = "1001"
OPERACION_VENTA_INTERNA = "0101"


# ----------------------------------------------------------------------------- numeración


def _serie_para(db: Session, id_tipo: int, serie: str | None) -> SerieDB:
    consulta = select(SerieDB).where(
        SerieDB.id_tipo_comprobante == id_tipo, SerieDB.activa.is_(True)
    )
    if serie is not None:
        consulta = consulta.where(SerieDB.serie == serie)
    series = db.scalars(consulta.with_for_update()).all()
    if not series:
        raise ReglaNegocio(
            "No hay una serie activa para emitir este tipo de comprobante.",
            codigo="SERIE_NO_DISPONIBLE",
        )
    if len(series) > 1:
        raise ReglaNegocio(
            "Hay varias series activas para este tipo: indique cuál usar.",
            codigo="SERIE_REQUERIDA",
        )
    return series[0]


def _fecha_de(db: Session, serie: SerieDB, correlativo: int) -> date | None:
    if correlativo < 1:
        return None
    return db.scalar(
        select(Comprobante.fecha_emision).where(
            Comprobante.id_tipo_comprobante == serie.id_tipo_comprobante,
            Comprobante.serie == serie.serie,
            Comprobante.correlativo == correlativo,
        )
    )


def _numero_y_fecha(
    db: Session, serie: SerieDB, correlativo_pedido: int | None, fecha: date
) -> int:
    siguiente = serie.ultimo_correlativo + 1
    correlativo = correlativo_pedido or siguiente
    if correlativo > siguiente:
        raise ReglaNegocio(
            f"El correlativo debe ser el siguiente de la serie ({siguiente}): no se saltan "
            "números.",
            codigo="CORRELATIVO_INVALIDO",
        )
    if correlativo < siguiente and _fecha_de(db, serie, correlativo) is not None:
        raise Conflicto(
            f"El número {numero_comprobante(serie.serie, correlativo)} ya está registrado.",
            codigo="CORRELATIVO_USADO",
        )
    if fecha > hoy_peru():
        raise ReglaNegocio("La fecha de emisión no puede ser futura.", codigo="FECHA_FUTURA")
    anterior = _fecha_de(db, serie, correlativo - 1)
    if anterior is not None and fecha < anterior:
        raise ReglaNegocio(
            "La fecha de emisión no puede ser anterior a la del comprobante anterior de la "
            f"serie ({anterior.isoformat()}).",
            codigo="FECHA_FUERA_DE_ORDEN",
        )
    posterior = _fecha_de(db, serie, correlativo + 1)
    if posterior is not None and fecha > posterior:
        raise ReglaNegocio(
            "La fecha de emisión no puede ser posterior a la del comprobante siguiente de la "
            f"serie ({posterior.isoformat()}).",
            codigo="FECHA_FUERA_DE_ORDEN",
        )
    return correlativo


# ----------------------------------------------------------------------------- notas de crédito


@dataclass(frozen=True)
class Afectacion:
    factura: Comprobante
    monto: Decimal


def _afectaciones(
    db: Session,
    borrador: BorradorDB,
    referencias: list[BorradorReferenciaDB],
    total_nota: Decimal,
    fecha: date,
    *,
    corrige: tuple[date, int] | None = None,
) -> list[Afectacion]:
    """`corrige`: fecha y número de la nota cuyo registro se corrige (ver `esta_anulada`)."""
    if not referencias:
        raise ReglaNegocio(
            "La nota de crédito debe indicar la factura que modifica.", codigo="FACTURA_REQUERIDA"
        )
    tipo = tipo_nota(borrador)
    afectaciones: list[Afectacion] = []
    for referencia in referencias:
        factura = db.get(Comprobante, referencia.id_factura, with_for_update=True)
        if factura is None:  # pragma: no cover - la FK lo impide
            raise ReglaNegocio("La factura no existe.", codigo="FACTURA_INEXISTENTE")
        numero = numero_comprobante(factura.serie, factura.correlativo)
        if esta_anulada(db, factura.id_comprobante, antes_de=corrige):
            raise ReglaNegocio(f"La factura {numero} ya está anulada.", codigo="FACTURA_ANULADA")
        if fecha < factura.fecha_emision:
            raise ReglaNegocio(
                f"La nota no puede ser anterior a la factura {numero}.", codigo="FECHA_ANTERIOR"
            )
        monto = total_nota if len(referencias) == 1 else referencia.monto_afectado
        if monto is None:  # pragma: no cover - lo exige la validación del borrador
            raise ReglaNegocio("Falta el importe afectado.", codigo="MONTO_AFECTADO_REQUERIDO")
        disponible = credito_disponible(db, factura.id_comprobante)
        if monto > disponible:
            raise ReglaNegocio(
                f"La factura {numero} solo admite S/ o US$ {disponible} más de crédito.",
                codigo="CREDITO_INSUFICIENTE",
            )
        if tipo in ANULAN_TOTALMENTE and monto != disponible:
            raise ReglaNegocio(
                f"Una anulación debe cubrir todo lo pendiente de la factura {numero} "
                f"({disponible}); la nota suma {monto}.",
                codigo="ANULACION_PARCIAL",
            )
        afectaciones.append(Afectacion(factura=factura, monto=monto))
    if len(afectaciones) > 1 and sum(a.monto for a in afectaciones) != total_nota:
        raise ReglaNegocio(
            f"Los importes afectados deben sumar el total de la nota de crédito ({total_nota}).",
            codigo="MONTOS_NO_CUADRAN",
        )
    return afectaciones


def _liberar_detraccion(db: Session, actor: Actor, factura: Comprobante, numero_nota: str) -> None:
    """Si la factura anulada aún no tenía la detracción depositada, deja de aplicar."""
    detraccion = db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == factura.id_comprobante)
    ).first()
    if detraccion is None or detraccion.estado != "PENDIENTE":
        return
    antes = {"estado": detraccion.estado, "monto": detraccion.monto_detraccion}
    detraccion.estado = "NO_APLICA"
    detraccion.monto_detraccion = None
    detraccion.porcentaje_detraccion = None
    detraccion.codigo_bien_servicio = None
    detraccion.observacion = f"Factura anulada por la nota de crédito {numero_nota}."
    registrar(
        db,
        actor,
        accion=Accion.ACTUALIZAR,
        entidad=Entidad.DETRACCION,
        id_entidad=detraccion.id_detraccion,
        antes=antes,
        despues={"estado": "NO_APLICA", "motivo": detraccion.observacion},
    )


def _validar_nuevo_cronograma(
    db: Session, borrador: BorradorDB, total_nota: Decimal, fecha: date
) -> None:
    """Tipo 13: importe 0.00 y cuotas que cubren exactamente el saldo neto pendiente."""
    if total_nota != 0:
        raise ReglaNegocio(
            "Una nota tipo 13 no altera el valor de venta ni el IGV: su total es 0.00.",
            codigo="IMPORTE_EN_AJUSTE",
        )
    referencias = referencias_de(db, borrador.id_borrador)
    factura = db.get(Comprobante, referencias[0].id_factura) if len(referencias) == 1 else None
    if factura is None or factura.condicion_pago != "CREDITO":
        raise ReglaNegocio(
            "Una nota tipo 13 modifica una sola factura emitida al crédito.",
            codigo="FACTURA_AL_CONTADO",
        )
    saldo = saldo_neto_pendiente(db, factura)
    if saldo <= 0:
        raise ReglaNegocio(
            "La factura no tiene saldo pendiente que reprogramar.", codigo="SIN_SALDO_PENDIENTE"
        )
    validar_cuotas(
        [
            Cuota(numero=c.numero, vencimiento=c.vencimiento, monto=c.monto)
            for c in cuotas_de(db, borrador.id_borrador)
        ],
        condicion_pago="CREDITO",
        fecha_emision=fecha,
        neto=saldo,
    )


# ----------------------------------------------------------------------------- emisión


def _original_a_corregir(
    db: Session, borrador: BorradorDB, serie: str | None, correlativo: int | None
) -> Comprobante | None:
    """El registro que reemplaza una corrección, ya verificado y bloqueado."""
    if borrador.id_comprobante_corregido is None:
        return None
    original = db.get(Comprobante, borrador.id_comprobante_corregido, with_for_update=True)
    if original is None:  # pragma: no cover - la FK lo impide
        raise ReglaNegocio(
            "El comprobante que se corrige ya no existe.", codigo="CORRECCION_SIN_ORIGINAL"
        )
    numero = numero_comprobante(original.serie, original.correlativo)
    if (serie is not None and serie != original.serie) or (
        correlativo is not None and correlativo != original.correlativo
    ):
        raise ReglaNegocio(
            f"La corrección conserva el número {numero}.", codigo="NUMERO_DE_CORRECCION"
        )
    registro.exigir_sin_bloqueos(db, original, excepto_borrador=borrador.id_borrador)
    return original


def _validar_contenido(
    db: Session, borrador: BorradorDB, conceptos: list[BorradorConceptoDB], es_factura: bool
) -> tuple[Any, Any]:
    if not conceptos:
        raise ReglaNegocio("El borrador no tiene líneas.", codigo="CONCEPTOS_REQUERIDOS")
    cliente = validar_cliente(db, borrador.id_contratante)
    direccion = validar_direccion(db, borrador.id_contratante, borrador.id_direccion)
    if es_factura:
        if borrador.id_proyecto is None:
            raise ReglaNegocio("Una factura debe indicar el proyecto.", codigo="PROYECTO_REQUERIDO")
        validar_proyecto(db, borrador.id_contratante, borrador.id_proyecto)
        validar_contrato(db, borrador.id_contratante, borrador.id_proyecto, borrador.id_contrato)
    validar_conceptos(db, conceptos, exigir_entregable=es_factura)
    validar_moneda(borrador.moneda, borrador.tipo_cambio)
    return cliente, direccion


def emitir(
    db: Session,
    actor: Actor,
    id_borrador: int,
    *,
    fecha_emision: date | None,
    serie: str | None,
    correlativo: int | None,
    puede_anular: bool,
) -> Comprobante:
    borrador = obtener_borrador(db, id_borrador, bloquear=True)
    if borrador.estado != "BORRADOR":
        raise ReglaNegocio(
            f"El borrador está {borrador.estado.lower()} y no puede emitirse.",
            codigo="BORRADOR_CERRADO",
        )
    es_factura = codigo_de_tipo(db, borrador.id_tipo_comprobante) == FACTURA
    if not es_factura and tipo_nota(borrador) in ANULAN_TOTALMENTE and not puede_anular:
        raise Prohibido(
            "Emitir una anulación requiere el permiso comprobantes:anular.",
            codigo="PERMISO_DENEGADO",
        )
    original = _original_a_corregir(db, borrador, serie, correlativo)
    if original is not None:
        serie, correlativo = original.serie, original.correlativo
        fecha_emision = fecha_emision or original.fecha_emision
    fecha = fecha_emision or hoy_peru()
    conceptos = conceptos_de(db, id_borrador)
    cliente, direccion = _validar_contenido(db, borrador, conceptos, es_factura)

    reemplazado: dict[str, Any] | None = None
    if original is not None:
        reemplazado = registro.instantanea(db, original)
        registro.retirar_registro(
            db,
            original,
            motivo=f"Reemplazado por la corrección emitida desde el borrador {id_borrador}.",
        )

    serie_db = _serie_para(db, borrador.id_tipo_comprobante, serie)
    numero = _numero_y_fecha(db, serie_db, correlativo, fecha)
    calculo: Calculado = calcular(db, borrador, conceptos, fecha)
    totales = calculo.totales

    afectaciones: list[Afectacion] = []
    if es_factura:
        if calculo.detraccion is None or calculo.neto is None:  # pragma: no cover
            raise RuntimeError("El cálculo de una factura siempre incluye detracción y neto.")
        validar_cuotas(
            [
                Cuota(numero=c.numero, vencimiento=c.vencimiento, monto=c.monto)
                for c in cuotas_de(db, id_borrador)
            ],
            condicion_pago=borrador.condicion_pago or "CREDITO",
            fecha_emision=fecha,
            neto=calculo.neto,
        )
        tipo_operacion: str | None = (
            OPERACION_SUJETA_A_DETRACCION if calculo.detraccion.aplica else OPERACION_VENTA_INTERNA
        )
    else:
        tipo_operacion = None
        if tipo_nota(borrador) == TipoNotaCredito.AJUSTE_CUOTAS:
            _validar_nuevo_cronograma(db, borrador, totales.total, fecha)
        afectaciones = _afectaciones(
            db,
            borrador,
            referencias_de(db, id_borrador),
            totales.total,
            fecha,
            corrige=(fecha, correlativo) if original is not None and correlativo else None,
        )

    emisor = db.scalar(
        select(EmpresaEmisoraDB.id_empresa_emisora).where(EmpresaEmisoraDB.es_actual.is_(True))
    )
    comprobante = Comprobante(
        id_empresa_emisora=emisor,
        id_tipo_comprobante=borrador.id_tipo_comprobante,
        id_contratante=cliente.id_contratante,
        cliente_tipo_documento=cliente.tipo_documento,
        cliente_numero_documento=cliente.nro_documento,
        cliente_razon_social=cliente.nombre_empresa,
        cliente_direccion=direccion.direccion if direccion is not None else None,
        id_direccion=borrador.id_direccion,
        id_proyecto=borrador.id_proyecto,
        id_contrato_proyecto=borrador.id_contrato,
        tipo_operacion=tipo_operacion,
        serie=serie_db.serie,
        correlativo=numero,
        fecha_emision=fecha,
        valor_venta=totales.valor_venta,
        tasa_igv=totales.tasa_igv,
        moneda=borrador.moneda,
        tipo_cambio=borrador.tipo_cambio,
        condicion_pago=borrador.condicion_pago if es_factura else None,
        observacion=borrador.observacion,
        emitido_por=actor.id_usuario,
        emitido_en=ahora_utc(),
    )
    db.add(comprobante)
    db.flush()  # triggers de numeración y de contrato
    db.refresh(comprobante, ["igv", "total"])
    if comprobante.total != totales.total:  # pragma: no cover - mismo redondeo que MySQL
        raise ReglaNegocio("El total calculado no coincide con el de la base.")
    texto_numero = numero_comprobante(serie_db.serie, numero)

    for concepto in conceptos:
        db.add(
            ComprobanteConcepto(
                id_comprobante=comprobante.id_comprobante,
                orden_detalle=concepto.orden,
                id_tipo_entregable=concepto.id_tipo_entregable,
                descripcion=concepto.descripcion,
                cantidad=concepto.cantidad,
                unidad_medida=concepto.unidad_medida,
                valor_unitario=concepto.valor_unitario,
            )
        )

    if es_factura:
        for cuota in cuotas_de(db, id_borrador):
            db.add(
                ComprobanteCuota(
                    id_comprobante=comprobante.id_comprobante,
                    numero=cuota.numero,
                    vencimiento=cuota.vencimiento,
                    monto=cuota.monto,
                )
            )
        detraccion = calculo.detraccion
        if detraccion is None:  # pragma: no cover
            raise RuntimeError("El cálculo de una factura siempre incluye la detracción.")
        db.add(
            Detraccion(
                id_comprobante=comprobante.id_comprobante,
                estado="PENDIENTE" if detraccion.aplica else "NO_APLICA",
                monto_detraccion=detraccion.monto_soles,
                porcentaje_detraccion=detraccion.porcentaje,
                codigo_bien_servicio=calculo.codigo_detraccion,
            )
        )
    else:
        tipo_de_nota = tipo_nota(borrador)
        tipo_afectacion, afecta_saldo = efecto_nota(tipo_de_nota)
        db.add(
            NotaCredito(
                id_comprobante_nc=comprobante.id_comprobante,
                codigo_tipo_nota=tipo_de_nota.value,
                tipo_afectacion=tipo_afectacion,
                afecta_saldo=afecta_saldo,
                motivo=borrador.motivo_nota,
                sustento_multiple=borrador.sustento_multiple,
            )
        )
        db.flush()
        for afectacion in afectaciones:
            db.add(
                NotaCreditoReferencia(
                    id_comprobante_nc=comprobante.id_comprobante,
                    id_comprobante_factura=afectacion.factura.id_comprobante,
                    monto_afectado=afectacion.monto,
                )
            )
            if tipo_de_nota in ANULAN_TOTALMENTE:
                _liberar_detraccion(db, actor, afectacion.factura, texto_numero)
        if tipo_de_nota == TipoNotaCredito.AJUSTE_CUOTAS:
            db.flush()  # el trigger de cuotas verifica que la nota sea tipo 13
            for cuota in cuotas_de(db, id_borrador):
                db.add(
                    ComprobanteCuota(
                        id_comprobante=comprobante.id_comprobante,
                        numero=cuota.numero,
                        vencimiento=cuota.vencimiento,
                        monto=cuota.monto,
                    )
                )

    borrador.estado = "EMITIDO"
    borrador.id_comprobante = comprobante.id_comprobante
    borrador.cerrado_por = actor.id_usuario
    borrador.cerrado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.EMITIR if reemplazado is None else Accion.CORREGIR,
        entidad=Entidad.COMPROBANTE,
        id_entidad=comprobante.id_comprobante,
        antes=reemplazado,
        despues={
            **({"motivo_correccion": borrador.motivo_correccion} if reemplazado else {}),
            "numero": texto_numero,
            "tipo": "FACTURA" if es_factura else "NOTA_CREDITO",
            "id_borrador": id_borrador,
            "id_cliente": cliente.id_contratante,
            "fecha_emision": fecha,
            "moneda": borrador.moneda,
            "valor_venta": totales.valor_venta,
            "igv": totales.igv,
            "total": totales.total,
            "tipo_operacion": tipo_operacion,
            "detraccion": calculo.detraccion.monto_soles if calculo.detraccion else None,
            "facturas": [a.factura.id_comprobante for a in afectaciones],
        },
    )
    db.commit()
    return comprobante
