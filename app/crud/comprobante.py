from typing import Any
from sqlalchemy import case, select
from sqlalchemy.orm import Session
from app.models.comprobante import Comprobante, TipoComprobante

def _base_select():
    return (
        select(
            Comprobante.id_comprobante,
            TipoComprobante.codigo_sunat,
            case(
                (TipoComprobante.codigo_sunat == "01", "FACTURA"),
                else_="NC",
            ).label("tipo_comprobante"),
            Comprobante.serie,
            Comprobante.correlativo,
            Comprobante.fecha_emision,
            Comprobante.valor_venta,
            Comprobante.tasa_igv,
            Comprobante.igv,
            Comprobante.total,
            Comprobante.moneda,
        )
        .join(
            TipoComprobante,
            TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante,
        )
    )


def listar_comprobantes(
    db: Session,
    tipo: str,
    limite: int,
    desplazamiento: int,
) -> list[dict[str, Any]]:
    consulta = (
        _base_select()
        .where(TipoComprobante.codigo_sunat == tipo)
        .order_by(
            Comprobante.fecha_emision.desc(),
            Comprobante.id_comprobante.desc(),
        )
        .limit(limite)
        .offset(desplazamiento)
    )
    return [dict(fila) for fila in db.execute(consulta).mappings().all()]


def obtener_comprobante_por_id(
    db: Session,
    id_comprobante: int,
) -> dict[str, Any] | None:
    consulta = _base_select().where(
        Comprobante.id_comprobante == id_comprobante
    )
    fila = db.execute(consulta).mappings().first()
    return dict(fila) if fila else None
