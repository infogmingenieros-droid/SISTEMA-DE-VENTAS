"""Consultas de comprobantes emitidos (facturas 01 y notas de crédito 07).

Los datos del adquirente se toman de la copia hecha al emitir; en los comprobantes
históricos (sin copia) se usan los datos actuales del maestro de clientes.
"""

from datetime import date
from typing import Any

from sqlalchemy import Select, case, func, select
from sqlalchemy.orm import Session

from app.models.comprobante import (
    Comprobante,
    ComprobanteConcepto,
    ComprobanteCuota,
    TipoComprobante,
)
from app.models.contratante import Contratante, ContratanteDireccion
from app.models.detraccion import Detraccion
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.proyecto import Proyecto

_TIPO = case((TipoComprobante.codigo_sunat == "01", "FACTURA"), else_="NC").label(
    "tipo_comprobante"
)
_RAZON_SOCIAL = func.coalesce(Comprobante.cliente_razon_social, Contratante.nombre_empresa).label(
    "cliente_razon_social"
)
_NUMERO_DOCUMENTO = func.coalesce(
    Comprobante.cliente_numero_documento, Contratante.nro_documento
).label("cliente_numero_documento")


def _base_select() -> Select[Any]:
    return (
        select(
            Comprobante.id_comprobante,
            TipoComprobante.codigo_sunat,
            _TIPO,
            Comprobante.serie,
            Comprobante.correlativo,
            Comprobante.fecha_emision,
            _RAZON_SOCIAL,
            _NUMERO_DOCUMENTO,
            Comprobante.valor_venta,
            Comprobante.tasa_igv,
            Comprobante.igv,
            Comprobante.total,
            Comprobante.moneda,
        )
        .join(
            TipoComprobante, TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante
        )
        .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
    )


def listar_comprobantes(
    db: Session,
    *,
    tipo: str | None,
    id_contratante: int | None,
    id_proyecto: int | None,
    desde: date | None,
    hasta: date | None,
    correlativo: int | None,
    limite: int,
    id_contrato: int | None = None,
    desplazamiento: int,
) -> tuple[list[dict[str, Any]], int]:
    """Más recientes primero. `hasta` es inclusive."""
    primera_linea = (
        select(ComprobanteConcepto.descripcion)
        .where(ComprobanteConcepto.id_comprobante == Comprobante.id_comprobante)
        .order_by(ComprobanteConcepto.orden_detalle, ComprobanteConcepto.id_comprobante_concepto)
        .limit(1)
        .correlate(Comprobante)
        .scalar_subquery()
    )
    lineas = (
        select(func.count())
        .select_from(ComprobanteConcepto)
        .where(ComprobanteConcepto.id_comprobante == Comprobante.id_comprobante)
        .correlate(Comprobante)
        .scalar_subquery()
    )
    consulta = _base_select().add_columns(
        Comprobante.id_proyecto,
        Comprobante.id_contrato_proyecto.label("id_contrato"),
        primera_linea.label("primera_linea"),
        lineas.label("lineas"),
    )
    if tipo is not None:
        consulta = consulta.where(TipoComprobante.codigo_sunat == tipo)
    if id_contratante is not None:
        consulta = consulta.where(Comprobante.id_contratante == id_contratante)
    if id_proyecto is not None:
        consulta = consulta.where(Comprobante.id_proyecto == id_proyecto)
    if id_contrato is not None:
        consulta = consulta.where(Comprobante.id_contrato_proyecto == id_contrato)
    if desde is not None:
        consulta = consulta.where(Comprobante.fecha_emision >= desde)
    if hasta is not None:
        consulta = consulta.where(Comprobante.fecha_emision <= hasta)
    if correlativo is not None:
        consulta = consulta.where(Comprobante.correlativo == correlativo)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    filas = db.execute(
        consulta.order_by(Comprobante.fecha_emision.desc(), Comprobante.id_comprobante.desc())
        .limit(limite)
        .offset(desplazamiento)
    ).mappings()
    return [_con_descripcion(dict(f)) for f in filas], int(total or 0)


def _con_descripcion(fila: dict[str, Any]) -> dict[str, Any]:
    primera, lineas = fila.pop("primera_linea"), int(fila.pop("lineas") or 0)
    fila["descripcion"] = (
        None if primera is None else primera if lineas <= 1 else f"{primera} (+{lineas - 1})"
    )
    return fila


def listar_tipos_comprobante(db: Session) -> list[dict[str, Any]]:
    consulta = select(
        TipoComprobante.id_tipo_comprobante,
        TipoComprobante.codigo_sunat,
        TipoComprobante.descripcion,
    ).order_by(TipoComprobante.codigo_sunat)
    return [dict(f) for f in db.execute(consulta).mappings()]


def _vinculados(db: Session, columna: Any, condicion: Any) -> list[dict[str, Any]]:
    """Comprobantes vinculados por una nota de crédito, con el importe afectado."""
    consulta = (
        select(
            Comprobante.id_comprobante,
            Comprobante.serie,
            Comprobante.correlativo,
            Comprobante.fecha_emision,
            NotaCreditoReferencia.monto_afectado,
        )
        .join(NotaCreditoReferencia, columna == Comprobante.id_comprobante)
        .where(condicion)
        .order_by(Comprobante.fecha_emision, Comprobante.id_comprobante)
    )
    return [dict(f) for f in db.execute(consulta).mappings()]


def _cuotas_de(db: Session, id_comprobante: int) -> list[dict[str, Any]]:
    cuotas = db.scalars(
        select(ComprobanteCuota)
        .where(ComprobanteCuota.id_comprobante == id_comprobante)
        .order_by(ComprobanteCuota.numero)
    ).all()
    return [{"numero": c.numero, "vencimiento": c.vencimiento, "monto": c.monto} for c in cuotas]


def cronograma_vigente(db: Session, factura: Comprobante) -> dict[str, Any] | None:
    """Cuotas de la última nota tipo 13 que reprogramó la factura o, si no hay, las suyas."""
    if factura.condicion_pago != "CREDITO":
        return None
    ajuste = db.execute(
        select(Comprobante.id_comprobante, Comprobante.serie, Comprobante.correlativo)
        .join(NotaCredito, NotaCredito.id_comprobante_nc == Comprobante.id_comprobante)
        .join(
            NotaCreditoReferencia,
            NotaCreditoReferencia.id_comprobante_nc == Comprobante.id_comprobante,
        )
        .where(
            NotaCreditoReferencia.id_comprobante_factura == factura.id_comprobante,
            NotaCredito.codigo_tipo_nota == "13",
        )
        .order_by(Comprobante.fecha_emision.desc(), Comprobante.id_comprobante.desc())
        .limit(1)
    ).first()
    origen = (
        (ajuste.id_comprobante, ajuste.serie, ajuste.correlativo)
        if ajuste
        else (
            factura.id_comprobante,
            factura.serie,
            factura.correlativo,
        )
    )
    return {
        "origen_id_comprobante": origen[0],
        "origen_numero": f"{origen[1]}-{origen[2]:08d}",
        "cuotas": _cuotas_de(db, origen[0]),
    }


def obtener_comprobante_por_id(db: Session, id_comprobante: int) -> dict[str, Any] | None:
    fila = db.execute(
        select(Comprobante, TipoComprobante.codigo_sunat, Contratante)
        .join(
            TipoComprobante, TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante
        )
        .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
        .where(Comprobante.id_comprobante == id_comprobante)
    ).first()
    if fila is None:
        return None
    cp: Comprobante = fila[0]
    codigo_sunat: str = fila[1]
    maestro: Contratante = fila[2]
    copia = cp.cliente_numero_documento is not None

    direccion_maestro = (
        db.get(ContratanteDireccion, cp.id_direccion) if cp.id_direccion is not None else None
    )
    texto_direccion = cp.cliente_direccion or (
        direccion_maestro.direccion if direccion_maestro is not None else None
    )
    proyecto = db.get(Proyecto, cp.id_proyecto) if cp.id_proyecto is not None else None
    detraccion = db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == id_comprobante)
    ).first()
    nota = db.get(NotaCredito, id_comprobante) if codigo_sunat == "07" else None

    conceptos = db.scalars(
        select(ComprobanteConcepto)
        .where(ComprobanteConcepto.id_comprobante == id_comprobante)
        .order_by(ComprobanteConcepto.orden_detalle, ComprobanteConcepto.id_comprobante_concepto)
    ).all()
    return {
        "id_comprobante": cp.id_comprobante,
        "codigo_sunat": codigo_sunat,
        "tipo_comprobante": "FACTURA" if codigo_sunat == "01" else "NC",
        "serie": cp.serie,
        "correlativo": cp.correlativo,
        "fecha_emision": cp.fecha_emision,
        "cliente_razon_social": cp.cliente_razon_social or maestro.nombre_empresa,
        "cliente_numero_documento": cp.cliente_numero_documento or maestro.nro_documento,
        "valor_venta": cp.valor_venta,
        "tasa_igv": cp.tasa_igv,
        "igv": cp.igv,
        "total": cp.total,
        "moneda": cp.moneda,
        "tipo_operacion": cp.tipo_operacion,
        "tipo_cambio": cp.tipo_cambio,
        "condicion_pago": cp.condicion_pago,
        "observacion": cp.observacion,
        "emitido_en": cp.emitido_en,
        "cliente": {
            "id_contratante": maestro.id_contratante,
            "nombre_empresa": cp.cliente_razon_social if copia else maestro.nombre_empresa,
            "tipo_documento": cp.cliente_tipo_documento if copia else maestro.tipo_documento,
            "nro_documento": cp.cliente_numero_documento if copia else maestro.nro_documento,
            "fuente": "EMISION" if copia else "MAESTRO",
        },
        "direccion": (
            {"id_direccion": cp.id_direccion, "direccion": texto_direccion}
            if texto_direccion is not None
            else None
        ),
        "proyecto": (
            {
                "id_proyecto": proyecto.id_proyecto,
                "nombre": proyecto.nombre,
                "id_linea_servicio": proyecto.id_linea_servicio,
            }
            if proyecto is not None
            else None
        ),
        "id_contrato": cp.id_contrato_proyecto,
        "conceptos": [
            {
                "id_comprobante_concepto": c.id_comprobante_concepto,
                "orden_detalle": c.orden_detalle,
                "clasificacion_servicio": c.clasificacion_servicio,
                "id_tipo_entregable": c.id_tipo_entregable,
                "descripcion": c.descripcion,
                "cantidad": c.cantidad,
                "unidad_medida": c.unidad_medida,
                "valor_unitario": c.valor_unitario,
                "importe": c.importe,
            }
            for c in conceptos
        ],
        "cuotas": _cuotas_de(db, id_comprobante),
        "cronograma_vigente": cronograma_vigente(db, cp) if codigo_sunat == "01" else None,
        "detraccion": (
            {
                "estado": detraccion.estado,
                "codigo_bien_servicio": detraccion.codigo_bien_servicio,
                "porcentaje": detraccion.porcentaje_detraccion,
                "monto": detraccion.monto_detraccion,
                "numero_constancia": detraccion.numero_constancia,
                "fecha": detraccion.fecha_detraccion,
            }
            if detraccion is not None
            else None
        ),
        "enlaces": {
            "pdf": cp.hipervinculo_pdf,
            "xml": cp.hipervinculo_xml,
            "cdr": cp.hipervinculo_cdr,
        },
        "nota_credito": (
            {
                "codigo_tipo_nota": nota.codigo_tipo_nota,
                "tipo_afectacion": nota.tipo_afectacion,
                "afecta_saldo": nota.afecta_saldo,
                "motivo": nota.motivo,
                "sustento_multiple": nota.sustento_multiple,
                "facturas": _vinculados(
                    db,
                    NotaCreditoReferencia.id_comprobante_factura,
                    NotaCreditoReferencia.id_comprobante_nc == id_comprobante,
                ),
            }
            if nota is not None
            else None
        ),
        "notas_credito": (
            _vinculados(
                db,
                NotaCreditoReferencia.id_comprobante_nc,
                NotaCreditoReferencia.id_comprobante_factura == id_comprobante,
            )
            if codigo_sunat == "01"
            else []
        ),
    }
