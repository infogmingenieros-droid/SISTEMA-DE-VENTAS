"""Borradores de facturas y notas de crédito.

Un borrador también puede ser la corrección de un comprobante registrado
(`IdComprobanteCorregido`): al emitirse lo reemplaza conservando su serie y número
(ver `services.comprobantes` y `services.emision`).

Un borrador se prepara (Ventas, Contabilidad) y se emite (Contabilidad). Mientras está
en BORRADOR se puede reemplazar o descartar; emitido o descartado ya no cambia.

Al guardar se valida el contenido (cliente, dirección, proyecto, contrato, catálogo,
facturas que modifica una nota) para detectar errores temprano; la emisión vuelve a
validar todo con la fecha de emisión y asigna el número.
"""

from collections import defaultdict
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import and_, delete, func, or_, select
from sqlalchemy.orm import Session

from app.core.errores import ErrorAplicacion, NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc, hoy_peru
from app.dominio.facturacion import (
    ANULAN_TOTALMENTE,
    Detraccion,
    Linea,
    TipoNotaCredito,
    Totales,
    calcular_detraccion,
    calcular_totales,
    neto_pendiente,
)
from app.models.borrador import (
    BorradorConceptoDB,
    BorradorCuotaDB,
    BorradorDB,
    BorradorReferenciaDB,
)
from app.models.catalogo import TipoEntregableDB
from app.models.comprobante import Comprobante, ComprobanteConcepto, TipoComprobante
from app.models.contratante import Contratante, ContratanteDireccion
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.parametros import ParametroDB
from app.models.proyecto import Contrato, ProyectoContratante
from app.schemas.borrador import ConceptoEntrada, FacturaBorrador, NotaCreditoBorrador
from app.schemas.comprobante import numero_comprobante
from app.services import parametros as tasas
from app.services.auditoria import Accion, Actor, Entidad, registrar

FACTURA = "01"
NOTA_CREDITO = "07"
CODIGO_IGV = "1000"
PARAMETRO_MINIMO_DETRACCION = "DETRACCION_MONTO_MINIMO"


# ----------------------------------------------------------------------------- lectura


@dataclass(frozen=True)
class FacturaReferida:
    id_factura: int
    numero: str
    total: Decimal
    monto_afectado: Decimal | None


@dataclass(frozen=True)
class Calculado:
    fecha: date
    totales: Totales
    codigo_detraccion: str | None
    detraccion: Detraccion | None
    neto: Decimal | None


@dataclass(frozen=True)
class DetalleBorrador:
    borrador: BorradorDB
    tipo: str  # FACTURA | NOTA_CREDITO
    cliente: Contratante
    conceptos: list[BorradorConceptoDB]
    cuotas: list[BorradorCuotaDB]
    facturas: list[FacturaReferida]
    calculo: Calculado | None
    corregido: Comprobante | None = None  # registro que reemplazará al emitirse


def codigo_de_tipo(db: Session, id_tipo: int) -> str:
    return str(
        db.scalar(
            select(TipoComprobante.codigo_sunat).where(
                TipoComprobante.id_tipo_comprobante == id_tipo
            )
        )
    )


def id_de_tipo(db: Session, codigo: str) -> int:
    return int(
        db.scalars(
            select(TipoComprobante.id_tipo_comprobante).where(
                TipoComprobante.codigo_sunat == codigo
            )
        ).one()
    )


def obtener_borrador(db: Session, id_borrador: int, *, bloquear: bool = False) -> BorradorDB:
    borrador = db.get(BorradorDB, id_borrador, with_for_update=bloquear)
    if borrador is None:
        raise NoEncontrado("Borrador no encontrado.")
    return borrador


def conceptos_de(db: Session, id_borrador: int) -> list[BorradorConceptoDB]:
    return list(
        db.scalars(
            select(BorradorConceptoDB)
            .where(BorradorConceptoDB.id_borrador == id_borrador)
            .order_by(BorradorConceptoDB.orden)
        ).all()
    )


def cuotas_de(db: Session, id_borrador: int) -> list[BorradorCuotaDB]:
    return list(
        db.scalars(
            select(BorradorCuotaDB)
            .where(BorradorCuotaDB.id_borrador == id_borrador)
            .order_by(BorradorCuotaDB.numero)
        ).all()
    )


def referencias_de(db: Session, id_borrador: int) -> list[BorradorReferenciaDB]:
    return list(
        db.scalars(
            select(BorradorReferenciaDB)
            .where(BorradorReferenciaDB.id_borrador == id_borrador)
            .order_by(BorradorReferenciaDB.id_factura)
        ).all()
    )


def _facturas_referidas(
    comprobantes: dict[int, Comprobante], referencias: list[BorradorReferenciaDB]
) -> list[FacturaReferida]:
    resultado = []
    for referencia in referencias:
        factura = comprobantes.get(referencia.id_factura)
        if factura is None:  # pragma: no cover - la FK lo impide
            continue
        resultado.append(
            FacturaReferida(
                id_factura=factura.id_comprobante,
                numero=numero_comprobante(factura.serie, factura.correlativo),
                total=factura.total or Decimal("0"),
                monto_afectado=referencia.monto_afectado,
            )
        )
    return resultado


def monto_minimo_detraccion(db: Session) -> Decimal:
    parametro = db.get(ParametroDB, PARAMETRO_MINIMO_DETRACCION)
    if parametro is None:  # pragma: no cover - lo siembra la migración 006
        raise ReglaNegocio("Falta el parámetro del monto mínimo de detracción.")
    return parametro.valor


class MemoCalculo:
    """Tasas, monto mínimo de detracción y tipos de comprobante leídos una sola vez.

    Un listado calcula varios borradores con la misma fecha: así no repite las mismas
    consultas por cada uno. Una tasa inexistente se recuerda como tal.
    """

    def __init__(self, db: Session) -> None:
        self._db = db
        self._tasas: dict[tuple[str, str, date], Decimal | NoEncontrado] = {}
        self._minimo: Decimal | None = None
        self._tipos: dict[int, str] | None = None

    def tasa(self, *, tributo: str, codigo: str, fecha: date) -> Decimal:
        clave = (tributo, codigo, fecha)
        if clave not in self._tasas:
            try:
                self._tasas[clave] = tasas.tasa_vigente(
                    self._db, tributo=tributo, codigo=codigo, fecha=fecha
                ).porcentaje
            except NoEncontrado as exc:
                self._tasas[clave] = exc
        valor = self._tasas[clave]
        if isinstance(valor, NoEncontrado):
            raise valor
        return valor

    def monto_minimo_detraccion(self) -> Decimal:
        if self._minimo is None:
            self._minimo = monto_minimo_detraccion(self._db)
        return self._minimo

    def codigo_de_tipo(self, id_tipo: int) -> str:
        if self._tipos is None:
            self._tipos = {
                int(i): str(c)
                for i, c in self._db.execute(
                    select(TipoComprobante.id_tipo_comprobante, TipoComprobante.codigo_sunat)
                ).tuples()
            }
        return self._tipos.get(id_tipo, str(None))


def calcular(
    db: Session,
    borrador: BorradorDB,
    conceptos: list[BorradorConceptoDB],
    fecha: date,
    *,
    memo: MemoCalculo | None = None,
) -> Calculado:
    """Totales, detracción y neto con las tasas vigentes en `fecha`. Lanza si falta una tasa."""
    memo = memo or MemoCalculo(db)
    tasa_igv = memo.tasa(tributo="IGV", codigo=CODIGO_IGV, fecha=fecha)
    totales = calcular_totales(
        [Linea(cantidad=c.cantidad, valor_unitario=c.valor_unitario) for c in conceptos], tasa_igv
    )
    if memo.codigo_de_tipo(borrador.id_tipo_comprobante) != FACTURA:
        return Calculado(
            fecha=fecha, totales=totales, codigo_detraccion=None, detraccion=None, neto=None
        )

    porcentaje = None
    if borrador.codigo_detraccion:
        try:
            porcentaje = memo.tasa(
                tributo="DETRACCION", codigo=borrador.codigo_detraccion, fecha=fecha
            )
        except NoEncontrado:
            porcentaje = None
    detraccion = calcular_detraccion(
        total=totales.total,
        moneda=borrador.moneda,
        tipo_cambio=borrador.tipo_cambio,
        sujeta=borrador.codigo_detraccion is not None,
        porcentaje=porcentaje,
        monto_minimo_soles=memo.monto_minimo_detraccion(),
    )
    return Calculado(
        fecha=fecha,
        totales=totales,
        codigo_detraccion=borrador.codigo_detraccion if detraccion.aplica else None,
        detraccion=detraccion,
        neto=neto_pendiente(totales.total, detraccion),
    )


def detalle(db: Session, id_borrador: int) -> DetalleBorrador:
    return detalles(db, [id_borrador])[0]


def _agrupar[T](filas: Sequence[T], clave: Callable[[T], int]) -> dict[int, list[T]]:
    """Agrupa conservando el orden de la consulta."""
    grupos: dict[int, list[T]] = defaultdict(list)
    for fila in filas:
        grupos[clave(fila)].append(fila)
    return grupos


def detalles(db: Session, ids: Sequence[int]) -> list[DetalleBorrador]:
    """Detalle de varios borradores, en el orden de `ids`, con un número fijo de consultas."""
    if not ids:
        return []
    borradores = {
        b.id_borrador: b
        for b in db.scalars(select(BorradorDB).where(BorradorDB.id_borrador.in_(ids)))
    }
    faltantes = [i for i in ids if i not in borradores]
    if faltantes:
        raise NoEncontrado("Borrador no encontrado.")
    conceptos = _agrupar(
        db.scalars(
            select(BorradorConceptoDB)
            .where(BorradorConceptoDB.id_borrador.in_(ids))
            .order_by(BorradorConceptoDB.id_borrador, BorradorConceptoDB.orden)
        ).all(),
        lambda c: c.id_borrador,
    )
    cuotas = _agrupar(
        db.scalars(
            select(BorradorCuotaDB)
            .where(BorradorCuotaDB.id_borrador.in_(ids))
            .order_by(BorradorCuotaDB.id_borrador, BorradorCuotaDB.numero)
        ).all(),
        lambda c: c.id_borrador,
    )
    referencias = _agrupar(
        db.scalars(
            select(BorradorReferenciaDB)
            .where(BorradorReferenciaDB.id_borrador.in_(ids))
            .order_by(BorradorReferenciaDB.id_borrador, BorradorReferenciaDB.id_factura)
        ).all(),
        lambda r: r.id_borrador,
    )
    ids_comprobantes = {r.id_factura for grupo in referencias.values() for r in grupo} | {
        b.id_comprobante_corregido
        for b in borradores.values()
        if b.id_comprobante_corregido is not None
    }
    comprobantes = (
        {
            c.id_comprobante: c
            for c in db.scalars(
                select(Comprobante).where(Comprobante.id_comprobante.in_(ids_comprobantes))
            )
        }
        if ids_comprobantes
        else {}
    )
    clientes = {
        c.id_contratante: c
        for c in db.scalars(
            select(Contratante).where(
                Contratante.id_contratante.in_({b.id_contratante for b in borradores.values()})
            )
        )
    }
    memo = MemoCalculo(db)
    hoy = hoy_peru()
    resultado = []
    for id_borrador in ids:
        borrador = borradores[id_borrador]
        sus_conceptos = conceptos.get(id_borrador, [])
        try:
            calculo: Calculado | None = (
                calcular(db, borrador, sus_conceptos, hoy, memo=memo) if sus_conceptos else None
            )
        except ErrorAplicacion:
            calculo = None
        cliente = clientes.get(borrador.id_contratante)
        if cliente is None:  # pragma: no cover - la FK lo impide
            raise NoEncontrado("Cliente no encontrado.")
        resultado.append(
            DetalleBorrador(
                borrador=borrador,
                tipo="FACTURA"
                if memo.codigo_de_tipo(borrador.id_tipo_comprobante) == FACTURA
                else "NOTA_CREDITO",
                cliente=cliente,
                conceptos=sus_conceptos,
                cuotas=cuotas.get(id_borrador, []),
                facturas=_facturas_referidas(comprobantes, referencias.get(id_borrador, [])),
                calculo=calculo,
                corregido=(
                    comprobantes.get(borrador.id_comprobante_corregido)
                    if borrador.id_comprobante_corregido is not None
                    else None
                ),
            )
        )
    return resultado


def listar(
    db: Session,
    *,
    estado: str | None,
    tipo: str | None,
    id_contratante: int | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[DetalleBorrador], int]:
    consulta = select(BorradorDB)
    if estado:
        consulta = consulta.where(BorradorDB.estado == estado)
    if tipo:
        consulta = consulta.where(
            BorradorDB.id_tipo_comprobante
            == id_de_tipo(db, FACTURA if tipo == "FACTURA" else NOTA_CREDITO)
        )
    if id_contratante is not None:
        consulta = consulta.where(BorradorDB.id_contratante == id_contratante)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    ids = db.scalars(
        consulta.with_only_columns(BorradorDB.id_borrador)
        .order_by(BorradorDB.id_borrador.desc())
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return detalles(db, ids), int(total or 0)


# ----------------------------------------------------------------------------- validaciones


def validar_cliente(db: Session, id_cliente: int) -> Contratante:
    cliente = db.get(Contratante, id_cliente)
    if cliente is None:
        raise ReglaNegocio("El cliente no existe.", codigo="CLIENTE_INEXISTENTE")
    if not cliente.activo:
        raise ReglaNegocio(
            "El cliente está inactivo: no se le emiten comprobantes.", codigo="CLIENTE_INACTIVO"
        )
    return cliente


def validar_direccion(
    db: Session, id_cliente: int, id_direccion: int | None
) -> ContratanteDireccion | None:
    if id_direccion is None:
        return None
    direccion = db.get(ContratanteDireccion, id_direccion)
    if direccion is None or direccion.id_contratante != id_cliente:
        raise ReglaNegocio("La dirección no pertenece al cliente.", codigo="DIRECCION_AJENA")
    if not direccion.activa:
        raise ReglaNegocio("La dirección está inactiva.", codigo="DIRECCION_INACTIVA")
    return direccion


def validar_proyecto(db: Session, id_cliente: int, id_proyecto: int | None) -> None:
    if id_proyecto is None:
        return
    relacion = db.scalar(
        select(ProyectoContratante.id_proyecto_contratante).where(
            ProyectoContratante.id_contratante == id_cliente,
            ProyectoContratante.id_proyecto == id_proyecto,
        )
    )
    if relacion is None:
        raise ReglaNegocio(
            "El proyecto no está asociado al cliente.", codigo="PROYECTO_NO_ASOCIADO"
        )


def validar_contrato(
    db: Session, id_cliente: int, id_proyecto: int | None, id_contrato: int | None
) -> None:
    if id_contrato is None:
        return
    contrato = db.get(Contrato, id_contrato)
    if (
        contrato is None
        or contrato.id_contratante != id_cliente
        or contrato.id_proyecto != id_proyecto
    ):
        raise ReglaNegocio(
            "El contrato no corresponde al cliente y proyecto del comprobante.",
            codigo="CONTRATO_AJENO",
        )
    if contrato.estado != "A":
        raise ReglaNegocio("El contrato está inactivo.", codigo="CONTRATO_INACTIVO")


def validar_conceptos(db: Session, conceptos: Sequence[Any], *, exigir_entregable: bool) -> None:
    for concepto in conceptos:
        if concepto.id_tipo_entregable is None:
            if exigir_entregable:
                raise ReglaNegocio(
                    "Cada línea de una factura debe indicar el servicio del catálogo "
                    "(tipo de entregable).",
                    codigo="ENTREGABLE_REQUERIDO",
                )
            continue
        entregable = db.get(TipoEntregableDB, concepto.id_tipo_entregable)
        if entregable is None or not entregable.activo:
            raise ReglaNegocio(
                f"El tipo de entregable {concepto.id_tipo_entregable} no existe o está inactivo.",
                codigo="ENTREGABLE_INVALIDO",
            )


def validar_moneda(moneda: str, tipo_cambio: Decimal | None) -> None:
    if moneda != "PEN" and tipo_cambio is None:
        raise ReglaNegocio(
            "Un comprobante en dólares requiere el tipo de cambio.", codigo="TIPO_CAMBIO_REQUERIDO"
        )
    if moneda == "PEN" and tipo_cambio is not None:
        raise ReglaNegocio(
            "Un comprobante en soles no lleva tipo de cambio.", codigo="TIPO_CAMBIO_INNECESARIO"
        )


def credito_disponible(db: Session, id_factura: int, *, excepto_nc: int | None = None) -> Decimal:
    """Total de la factura menos lo ya afectado por notas de crédito emitidas."""
    factura = db.get(Comprobante, id_factura)
    total = factura.total if factura is not None and factura.total is not None else Decimal("0")
    consulta = select(func.coalesce(func.sum(NotaCreditoReferencia.monto_afectado), 0)).where(
        NotaCreditoReferencia.id_comprobante_factura == id_factura
    )
    if excepto_nc is not None:
        consulta = consulta.where(NotaCreditoReferencia.id_comprobante_nc != excepto_nc)
    return total - Decimal(db.scalar(consulta) or 0)


def esta_anulada(
    db: Session,
    id_factura: int,
    *,
    excepto_nc: int | None = None,
    antes_de: tuple[date, int] | None = None,
) -> bool:
    """Si una nota de anulación la afecta (sin contar la nota que se está corrigiendo).

    `antes_de` (fecha y número de la nota que se corrige): solo cuentan las anulaciones
    emitidas antes que ella. Una anulación posterior no impide corregir el registro de una
    nota que ya existía cuando la factura estaba vigente (p. ej., una NC 03 anterior).
    """
    consulta = (
        select(func.count())
        .select_from(NotaCreditoReferencia)
        .join(NotaCredito, NotaCredito.id_comprobante_nc == NotaCreditoReferencia.id_comprobante_nc)
        .where(
            NotaCreditoReferencia.id_comprobante_factura == id_factura,
            NotaCredito.tipo_afectacion == "ANULACION",
        )
    )
    if excepto_nc is not None:
        consulta = consulta.where(NotaCreditoReferencia.id_comprobante_nc != excepto_nc)
    if antes_de is not None:
        fecha, correlativo = antes_de
        consulta = consulta.join(
            Comprobante, Comprobante.id_comprobante == NotaCreditoReferencia.id_comprobante_nc
        ).where(
            or_(
                Comprobante.fecha_emision < fecha,
                and_(Comprobante.fecha_emision == fecha, Comprobante.correlativo < correlativo),
            )
        )
    return bool(db.scalar(consulta))


def emitida_como(db: Session, id_comprobante: int | None) -> tuple[date, int] | None:
    """Fecha y número del comprobante que se corrige (None si no es una corrección)."""
    if id_comprobante is None:
        return None
    original = db.get(Comprobante, id_comprobante)
    return None if original is None else (original.fecha_emision, original.correlativo)


def _validar_ajuste_de_cuotas(
    factura: Comprobante, datos: NotaCreditoBorrador, *, cantidad_facturas: int
) -> None:
    """Tipo 13: una sola factura al crédito, nuevo cronograma y sin importes."""
    if cantidad_facturas > 1:
        raise ReglaNegocio(
            "Una nota tipo 13 reprograma las cuotas de una sola factura.",
            codigo="AJUSTE_MULTIPLE",
        )
    if factura.condicion_pago != "CREDITO":
        raise ReglaNegocio(
            "Una nota tipo 13 solo modifica facturas emitidas al crédito.",
            codigo="FACTURA_AL_CONTADO",
        )
    if not datos.cuotas:
        raise ReglaNegocio("Indique el nuevo cronograma de cuotas.", codigo="CUOTAS_REQUERIDAS")
    if any(c.valor_unitario != 0 for c in datos.conceptos):
        raise ReglaNegocio(
            "Una nota tipo 13 no altera el valor de venta ni el IGV: sus líneas van en 0.00.",
            codigo="IMPORTE_EN_AJUSTE",
        )


def facturas_de_la_nota(
    db: Session, datos: NotaCreditoBorrador, *, excepto_nc: int | None = None
) -> list[Comprobante]:
    """Valida las facturas que modificará una nota y las devuelve en orden.

    `excepto_nc`: en la corrección de una nota, la nota original no cuenta como anulación, y
    tampoco las anulaciones emitidas después de ella.
    """
    ids = [f.id_factura for f in datos.facturas]
    antes_de = emitida_como(db, excepto_nc)
    if len(set(ids)) != len(ids):
        raise ReglaNegocio("Una factura figura más de una vez.", codigo="FACTURA_REPETIDA")
    facturas: list[Comprobante] = []
    for id_factura in ids:
        factura = db.get(Comprobante, id_factura)
        if factura is None or codigo_de_tipo(db, factura.id_tipo_comprobante) != FACTURA:
            raise ReglaNegocio(
                f"El comprobante {id_factura} no es una factura emitida.",
                codigo="FACTURA_INEXISTENTE",
            )
        if esta_anulada(db, id_factura, excepto_nc=excepto_nc, antes_de=antes_de):
            raise ReglaNegocio(
                f"La factura {numero_comprobante(factura.serie, factura.correlativo)} ya está "
                "anulada.",
                codigo="FACTURA_ANULADA",
            )
        facturas.append(factura)
    primera = facturas[0]
    for factura in facturas[1:]:
        if factura.id_contratante != primera.id_contratante or factura.moneda != primera.moneda:
            raise ReglaNegocio(
                "Todas las facturas de una nota deben ser del mismo cliente y moneda.",
                codigo="FACTURAS_INCOMPATIBLES",
            )
    if datos.codigo_tipo_nota == TipoNotaCredito.AJUSTE_CUOTAS:
        _validar_ajuste_de_cuotas(primera, datos, cantidad_facturas=len(facturas))
    elif datos.cuotas:
        raise ReglaNegocio(
            "Solo una nota tipo 13 (ajuste de montos y/o fechas de pago) registra cuotas.",
            codigo="CUOTAS_EN_NOTA",
        )
    if len(facturas) > 1:
        if datos.codigo_tipo_nota in ANULAN_TOTALMENTE:
            raise ReglaNegocio(
                "Una anulación o devolución total modifica una sola factura.",
                codigo="ANULACION_MULTIPLE",
            )
        if not datos.sustento_multiple:
            raise ReglaNegocio(
                "Si la nota modifica varias facturas, indique el sustento (exigencia SUNAT).",
                codigo="SUSTENTO_REQUERIDO",
            )
        if any(f.monto_afectado is None for f in datos.facturas):
            raise ReglaNegocio(
                "Con varias facturas, indique el importe afectado en cada una.",
                codigo="MONTO_AFECTADO_REQUERIDO",
            )
    return facturas


# ----------------------------------------------------------------------------- escritura


def _escribir_detalle(
    db: Session,
    borrador: BorradorDB,
    conceptos: Sequence[Any],
    cuotas: list[Any],
    referencias: list[tuple[int, Decimal | None]],
) -> None:
    for modelo in (BorradorConceptoDB, BorradorCuotaDB, BorradorReferenciaDB):
        db.execute(delete(modelo).where(modelo.id_borrador == borrador.id_borrador))
    for orden, concepto in enumerate(conceptos, start=1):
        db.add(
            BorradorConceptoDB(
                id_borrador=borrador.id_borrador,
                orden=orden,
                id_tipo_entregable=concepto.id_tipo_entregable,
                descripcion=" ".join(str(concepto.descripcion).split()),
                cantidad=concepto.cantidad,
                unidad_medida=concepto.unidad_medida
                if concepto.unidad_medida in ("ZZ", "NIU")
                else "ZZ",
                valor_unitario=concepto.valor_unitario,
            )
        )
    for cuota in cuotas:
        db.add(
            BorradorCuotaDB(
                id_borrador=borrador.id_borrador,
                numero=cuota.numero,
                vencimiento=cuota.vencimiento,
                monto=cuota.monto,
            )
        )
    for id_factura, monto in referencias:
        db.add(
            BorradorReferenciaDB(
                id_borrador=borrador.id_borrador, id_factura=id_factura, monto_afectado=monto
            )
        )


def _aplicar_factura(db: Session, borrador: BorradorDB, datos: FacturaBorrador) -> None:
    validar_cliente(db, datos.id_contratante)
    validar_direccion(db, datos.id_contratante, datos.id_direccion)
    validar_proyecto(db, datos.id_contratante, datos.id_proyecto)
    validar_contrato(db, datos.id_contratante, datos.id_proyecto, datos.id_contrato)
    validar_conceptos(db, datos.conceptos, exigir_entregable=True)
    validar_moneda(datos.moneda, datos.tipo_cambio)
    borrador.id_tipo_comprobante = id_de_tipo(db, FACTURA)
    borrador.id_contratante = datos.id_contratante
    borrador.id_direccion = datos.id_direccion
    borrador.id_proyecto = datos.id_proyecto
    borrador.id_contrato = datos.id_contrato
    borrador.moneda = datos.moneda
    borrador.tipo_cambio = datos.tipo_cambio
    borrador.condicion_pago = datos.condicion_pago
    borrador.codigo_detraccion = datos.codigo_detraccion
    borrador.observacion = datos.observacion
    borrador.codigo_tipo_nota = None
    borrador.motivo_nota = None
    borrador.sustento_multiple = None
    db.flush()
    _escribir_detalle(db, borrador, datos.conceptos, datos.cuotas, [])


def _aplicar_nota(db: Session, borrador: BorradorDB, datos: NotaCreditoBorrador) -> None:
    facturas = facturas_de_la_nota(db, datos, excepto_nc=borrador.id_comprobante_corregido)
    primera = facturas[0]
    validar_cliente(db, primera.id_contratante)
    conceptos: Sequence[ConceptoEntrada | ComprobanteConcepto] = datos.conceptos
    es_ajuste = datos.codigo_tipo_nota == TipoNotaCredito.AJUSTE_CUOTAS
    if not conceptos and es_ajuste:
        conceptos = [
            ConceptoEntrada(
                descripcion="Ajuste de montos y/o fechas de pago", valor_unitario=Decimal("0")
            )
        ]
    if not conceptos:
        if datos.codigo_tipo_nota not in ANULAN_TOTALMENTE:
            raise ReglaNegocio(
                "Indique las líneas de la nota de crédito.", codigo="CONCEPTOS_REQUERIDOS"
            )
        conceptos = list(
            db.scalars(
                select(ComprobanteConcepto)
                .where(ComprobanteConcepto.id_comprobante == primera.id_comprobante)
                .order_by(ComprobanteConcepto.orden_detalle)
            ).all()
        )
        incompletas = any(c.cantidad is None or c.valor_unitario is None for c in conceptos)
        if not conceptos or incompletas:
            raise ReglaNegocio(
                "La factura no tiene líneas completas registradas: indique las de la nota.",
                codigo="CONCEPTOS_REQUERIDOS",
            )
    validar_conceptos(db, conceptos, exigir_entregable=False)
    borrador.id_tipo_comprobante = id_de_tipo(db, NOTA_CREDITO)
    borrador.id_contratante = primera.id_contratante
    borrador.id_direccion = primera.id_direccion
    borrador.id_proyecto = primera.id_proyecto
    borrador.id_contrato = None
    borrador.moneda = primera.moneda
    borrador.tipo_cambio = primera.tipo_cambio
    borrador.condicion_pago = None
    borrador.codigo_detraccion = None
    borrador.observacion = datos.observacion
    borrador.codigo_tipo_nota = TipoNotaCredito(datos.codigo_tipo_nota).value
    borrador.motivo_nota = datos.motivo
    borrador.sustento_multiple = datos.sustento_multiple if len(facturas) > 1 else None
    db.flush()
    referencias = [(f.id_factura, f.monto_afectado) for f in datos.facturas]
    _escribir_detalle(db, borrador, conceptos, datos.cuotas if es_ajuste else [], referencias)


def _resumen_auditoria(borrador: BorradorDB, tipo: str, conceptos: int) -> dict[str, Any]:
    return {
        "tipo": tipo,
        "id_cliente": borrador.id_contratante,
        "id_proyecto": borrador.id_proyecto,
        "moneda": borrador.moneda,
        "conceptos": conceptos,
        "codigo_tipo_nota": borrador.codigo_tipo_nota,
    }


def crear(db: Session, actor: Actor, datos: FacturaBorrador | NotaCreditoBorrador) -> BorradorDB:
    borrador = BorradorDB(
        estado="BORRADOR",
        id_tipo_comprobante=id_de_tipo(db, FACTURA),
        id_contratante=0,
        moneda="PEN",
        creado_por=actor.id_usuario,
        creado_en=ahora_utc(),
    )
    if isinstance(datos, FacturaBorrador):
        borrador.id_contratante = datos.id_contratante
        validar_cliente(db, datos.id_contratante)
        db.add(borrador)
        _aplicar_factura(db, borrador, datos)
    else:
        facturas = facturas_de_la_nota(db, datos)
        borrador.id_contratante = facturas[0].id_contratante
        db.add(borrador)
        _aplicar_nota(db, borrador, datos)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.BORRADOR,
        id_entidad=borrador.id_borrador,
        despues=_resumen_auditoria(
            borrador, datos.tipo, len(conceptos_de(db, borrador.id_borrador))
        ),
    )
    db.commit()
    return borrador


def _exigir_editable(borrador: BorradorDB) -> None:
    if borrador.estado != "BORRADOR":
        raise ReglaNegocio(
            f"El borrador está {borrador.estado.lower()} y ya no puede modificarse.",
            codigo="BORRADOR_CERRADO",
        )


def tipo_nota(borrador: BorradorDB) -> TipoNotaCredito:
    if borrador.codigo_tipo_nota is None:  # pragma: no cover - lo exige el borrador de nota
        raise ReglaNegocio("La nota de crédito no indica su tipo.", codigo="TIPO_NOTA_REQUERIDO")
    return TipoNotaCredito(borrador.codigo_tipo_nota)


def reemplazar(
    db: Session, actor: Actor, id_borrador: int, datos: FacturaBorrador | NotaCreditoBorrador
) -> BorradorDB:
    borrador = obtener_borrador(db, id_borrador, bloquear=True)
    _exigir_editable(borrador)
    tipo_actual = (
        "FACTURA" if codigo_de_tipo(db, borrador.id_tipo_comprobante) == FACTURA else "NOTA_CREDITO"
    )
    if datos.tipo != tipo_actual:
        raise ReglaNegocio("Un borrador no cambia de tipo: cree uno nuevo.", codigo="TIPO_DISTINTO")
    if isinstance(datos, FacturaBorrador):
        _aplicar_factura(db, borrador, datos)
    else:
        _aplicar_nota(db, borrador, datos)
    borrador.actualizado_por = actor.id_usuario
    borrador.actualizado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.ACTUALIZAR,
        entidad=Entidad.BORRADOR,
        id_entidad=id_borrador,
        despues=_resumen_auditoria(borrador, datos.tipo, len(conceptos_de(db, id_borrador))),
    )
    db.commit()
    return borrador


def descartar(db: Session, actor: Actor, id_borrador: int, motivo: str) -> BorradorDB:
    borrador = obtener_borrador(db, id_borrador, bloquear=True)
    _exigir_editable(borrador)
    borrador.estado = "DESCARTADO"
    borrador.motivo_descarte = motivo
    borrador.cerrado_por = actor.id_usuario
    borrador.cerrado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.DESCARTAR,
        entidad=Entidad.BORRADOR,
        id_entidad=id_borrador,
        despues={"motivo": motivo},
    )
    db.commit()
    return borrador
