"""Experiencia de la empresa en la especialidad, para acreditarla en las licitaciones.

Con la Ley 32069 y su Reglamento, la experiencia del postor se acredita con contratos y su
conformidad, o con comprobantes de pago cuya cancelación conste documentalmente (voucher,
nota de abono o estado de cuenta). Este reporte lista los comprobantes que la sustentan con
los datos del anexo de experiencia de las bases estándar:

- Monto: lo facturado neto de notas de crédito. Si se filtra una línea de servicio o un
  entregable, solo la parte de los conceptos de esa especialidad (proporcional a su valor de
  venta). La clasificación es la del entregable de cada concepto o, si no tiene, la línea del
  proyecto; lo histórico aún sin clasificar se reclasifica en la migración histórica (Fase 9).
- Cancelación: saldo cero o dentro de la tolerancia de Contabilidad. La fecha de cancelación
  es la del último pago, y se listan los depósitos (y la constancia de detracción) que la
  acreditan.
- Moneda extranjera: se informa el tipo de cambio del comprobante. Las bases piden el tipo de
  cambio venta de la SBS de la fecha de cancelación, que se verifica al declararlo.
- Contrato, objeto, consorcio y porcentaje de participación: del contrato principal vinculado
  a la factura. La fecha de conformidad es la de su última constancia registrada.
"""

from collections import defaultdict
from collections.abc import Sequence
from dataclasses import dataclass, field
from datetime import date
from decimal import Decimal
from typing import Literal

from sqlalchemy import and_, select
from sqlalchemy.orm import Session

from app.dominio.cobranza import EstadoCobranza
from app.dominio.facturacion import redondear
from app.models.catalogo import TipoEntregableDB
from app.models.cobranza import DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante, ComprobanteConcepto, TipoComprobante
from app.models.detraccion import Detraccion
from app.models.proyecto import Contrato, ContratoDocumento, Proyecto
from app.models.referencia import BancoDB
from app.schemas.comprobante import numero_comprobante
from app.services import saldos

CERO = Decimal("0.00")
Orden = Literal["FECHA", "MONTO"]


@dataclass(frozen=True)
class Concepto:
    importe: Decimal
    id_tipo_entregable: int | None
    id_linea_servicio: int | None
    descripcion: str


@dataclass(frozen=True)
class Evidencia:
    fecha: date
    banco: str
    numero_operacion: str | None
    monto: Decimal
    voucher: str | None


@dataclass
class FilaExperiencia:
    numero: int
    id_comprobante: int
    cliente: str
    ruc: str
    objeto: str
    contrato: str | None
    comprobante: str
    fecha_emision: date
    fecha_cancelacion: date | None
    fecha_conformidad: date | None
    experiencia_proveniente_de: str | None
    porcentaje_participacion: Decimal | None
    moneda: str
    importe: Decimal
    tipo_cambio: Decimal | None
    monto_soles: Decimal
    acumulado_soles: Decimal
    cancelada: bool
    saldo: Decimal
    evidencia: list[Evidencia] = field(default_factory=list)
    constancia_detraccion: str | None = None
    enlace_comprobante: str | None = None
    enlace_conformidad: str | None = None


@dataclass(frozen=True)
class Experiencia:
    desde: date
    hasta: date
    filas: list[FilaExperiencia]

    @property
    def total_soles(self) -> Decimal:
        return sum((f.monto_soles for f in self.filas), CERO)


def _conceptos(db: Session, ids: Sequence[int]) -> dict[int, list[Concepto]]:
    conceptos: dict[int, list[Concepto]] = defaultdict(list)
    for concepto, id_linea in db.execute(
        select(ComprobanteConcepto, TipoEntregableDB.id_linea_servicio)
        .outerjoin(
            TipoEntregableDB,
            TipoEntregableDB.id_tipo_entregable == ComprobanteConcepto.id_tipo_entregable,
        )
        .where(ComprobanteConcepto.id_comprobante.in_(ids))
        .order_by(ComprobanteConcepto.id_comprobante, ComprobanteConcepto.orden_detalle)
    ).tuples():
        conceptos[concepto.id_comprobante].append(
            Concepto(
                importe=concepto.importe or CERO,
                id_tipo_entregable=concepto.id_tipo_entregable,
                id_linea_servicio=id_linea,
                descripcion=concepto.descripcion,
            )
        )
    return conceptos


def _proporcion(
    conceptos: Sequence[Concepto],
    linea_proyecto: int | None,
    *,
    id_linea_servicio: int | None,
    id_tipo_entregable: int | None,
) -> Decimal:
    """Parte de la factura que corresponde a la especialidad pedida (entre 0 y 1)."""
    if id_linea_servicio is None and id_tipo_entregable is None:
        return Decimal(1)

    def corresponde(concepto: Concepto | None) -> bool:
        if id_tipo_entregable is not None:
            return concepto is not None and concepto.id_tipo_entregable == id_tipo_entregable
        linea = concepto.id_linea_servicio if concepto and concepto.id_linea_servicio else None
        return (linea or linea_proyecto) == id_linea_servicio

    total = sum((c.importe for c in conceptos), CERO)
    if not conceptos or total <= 0:
        return Decimal(1) if corresponde(None) else Decimal(0)
    return sum((c.importe for c in conceptos if corresponde(c)), CERO) / total


def _evidencias(db: Session, ids: Sequence[int]) -> dict[int, list[Evidencia]]:
    evidencias: dict[int, list[Evidencia]] = defaultdict(list)
    for id_factura, fecha, banco, operacion, monto, voucher in db.execute(
        select(
            PagoFacturaDB.id_comprobante,
            DepositoBancoDB.fecha_abono,
            BancoDB.descripcion,
            DepositoBancoDB.numero_operacion,
            PagoFacturaDB.monto_aplicado,
            DepositoBancoDB.hipervinculo_voucher,
        )
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .join(BancoDB, BancoDB.id_banco == DepositoBancoDB.id_banco)
        .where(PagoFacturaDB.id_comprobante.in_(ids))
        .order_by(DepositoBancoDB.fecha_abono, PagoFacturaDB.id_pago)
    ).tuples():
        evidencias[id_factura].append(
            Evidencia(
                fecha=fecha,
                banco=banco,
                numero_operacion=operacion,
                monto=monto,
                voucher=voucher,
            )
        )
    return evidencias


@dataclass(frozen=True)
class _DatosContrato:
    numero: str | None
    objeto: str | None
    consorcio: str | None
    porcentaje: Decimal | None
    fecha_conformidad: date | None
    enlace_conformidad: str | None


def _contratos(db: Session, ids: set[int]) -> dict[int, _DatosContrato]:
    if not ids:
        return {}
    contratos = {
        c.id_contrato: c for c in db.scalars(select(Contrato).where(Contrato.id_contrato.in_(ids)))
    }
    padres = {c.id_contrato_padre for c in contratos.values() if c.id_contrato_padre} - set(
        contratos
    )
    if padres:
        contratos.update(
            {
                c.id_contrato: c
                for c in db.scalars(select(Contrato).where(Contrato.id_contrato.in_(padres)))
            }
        )
    constancias: dict[int, ContratoDocumento] = {}
    for documento in db.scalars(
        select(ContratoDocumento)
        .where(
            ContratoDocumento.id_contrato.in_(set(contratos)),
            ContratoDocumento.tipo_documento == "CONSTANCIA",
            ContratoDocumento.estado == "A",
        )
        .order_by(ContratoDocumento.fecha_documento, ContratoDocumento.id_documento)
    ):
        constancias[documento.id_contrato] = documento  # la última registrada
    resultado: dict[int, _DatosContrato] = {}
    for id_contrato in ids:
        contrato = contratos.get(id_contrato)
        if contrato is None:
            continue
        principal = contratos.get(contrato.id_contrato_padre or contrato.id_contrato, contrato)
        constancia = constancias.get(contrato.id_contrato) or constancias.get(principal.id_contrato)
        resultado[id_contrato] = _DatosContrato(
            numero=principal.numero_documento,
            objeto=principal.objeto,
            consorcio=principal.nombre_consorcio,
            porcentaje=principal.porcentaje_participacion,
            fecha_conformidad=constancia.fecha_documento if constancia else None,
            enlace_conformidad=constancia.hipervinculo if constancia else None,
        )
    return resultado


def experiencia(
    db: Session,
    *,
    desde: date,
    hasta: date,
    id_linea_servicio: int | None = None,
    id_tipo_entregable: int | None = None,
    id_contratante: int | None = None,
    solo_canceladas: bool = True,
    orden: Orden = "FECHA",
    limite: int | None = None,
) -> Experiencia:
    consulta = (
        select(Comprobante.id_comprobante)
        .join(
            TipoComprobante,
            and_(
                TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante,
                TipoComprobante.codigo_sunat == "01",
            ),
        )
        .where(Comprobante.fecha_emision.between(desde, hasta))
    )
    if id_contratante is not None:
        consulta = consulta.where(Comprobante.id_contratante == id_contratante)
    ids = list(db.scalars(consulta))
    if not ids:
        return Experiencia(desde=desde, hasta=hasta, filas=[])
    cobranzas = saldos.cobranzas(db, ids=ids)
    conceptos = _conceptos(db, ids)
    evidencias = _evidencias(db, ids)
    proyectos = {
        p.id_proyecto: p
        for p in db.scalars(
            select(Proyecto).where(
                Proyecto.id_proyecto.in_(
                    {c.factura.id_proyecto for c in cobranzas if c.factura.id_proyecto}
                )
            )
        )
    }
    contratos = _contratos(
        db, {c.factura.id_contrato_proyecto for c in cobranzas if c.factura.id_contrato_proyecto}
    )
    constancias = dict(
        db.execute(
            select(Detraccion.id_comprobante, Detraccion.numero_constancia).where(
                Detraccion.id_comprobante.in_(ids), Detraccion.estado == "REGISTRADA"
            )
        )
        .tuples()
        .all()
    )
    filas: list[FilaExperiencia] = []
    for cobranza in cobranzas:
        factura = cobranza.factura
        if cobranza.saldo.estado == EstadoCobranza.ANULADA:
            continue
        cancelada = cobranza.saldo.saldo <= cobranza.tolerancia
        if solo_canceladas and not cancelada:
            continue
        proyecto = proyectos.get(factura.id_proyecto or 0)
        de_la_factura = conceptos.get(factura.id_comprobante, [])
        proporcion = _proporcion(
            de_la_factura,
            proyecto.id_linea_servicio if proyecto else None,
            id_linea_servicio=id_linea_servicio,
            id_tipo_entregable=id_tipo_entregable,
        )
        importe = redondear(
            (cobranza.movimientos.total - cobranza.movimientos.creditos) * proporcion
        )
        if importe <= 0:
            continue
        tipo_cambio = factura.tipo_cambio if factura.moneda != "PEN" else None
        contrato = contratos.get(factura.id_contrato_proyecto or 0)
        pagos = evidencias.get(factura.id_comprobante, [])
        filas.append(
            FilaExperiencia(
                numero=0,
                id_comprobante=factura.id_comprobante,
                cliente=cobranza.razon_social,
                ruc=cobranza.numero_documento,
                objeto=(
                    (contrato.objeto if contrato and contrato.objeto else None)
                    or (proyecto.nombre if proyecto else None)
                    or (de_la_factura[0].descripcion if de_la_factura else "")
                ),
                contrato=contrato.numero if contrato else None,
                comprobante=numero_comprobante(factura.serie, factura.correlativo),
                fecha_emision=factura.fecha_emision,
                fecha_cancelacion=max((p.fecha for p in pagos), default=None)
                if cancelada
                else None,
                fecha_conformidad=contrato.fecha_conformidad if contrato else None,
                experiencia_proveniente_de=contrato.consorcio if contrato else None,
                porcentaje_participacion=contrato.porcentaje if contrato else None,
                moneda=factura.moneda,
                importe=importe,
                tipo_cambio=tipo_cambio,
                monto_soles=redondear(importe * tipo_cambio) if tipo_cambio else importe,
                acumulado_soles=CERO,
                cancelada=cancelada,
                saldo=cobranza.saldo.saldo,
                evidencia=pagos,
                constancia_detraccion=constancias.get(factura.id_comprobante),
                enlace_comprobante=factura.hipervinculo_pdf,
                enlace_conformidad=contrato.enlace_conformidad if contrato else None,
            )
        )
    if orden == "MONTO":
        filas.sort(key=lambda f: (-f.monto_soles, f.fecha_emision, f.id_comprobante))
    else:
        filas.sort(key=lambda f: (f.fecha_emision, f.id_comprobante))
    if limite is not None:
        filas = filas[:limite]
    acumulado = CERO
    for numero, fila in enumerate(filas, start=1):
        acumulado += fila.monto_soles
        fila.numero = numero
        fila.acumulado_soles = acumulado
    return Experiencia(desde=desde, hasta=hasta, filas=filas)
