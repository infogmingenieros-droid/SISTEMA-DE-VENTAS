"""Consultas de detracciones existentes.

Este módulo es de solo lectura.
No realiza INSERT, UPDATE ni DELETE.
"""

from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.comprobante import Comprobante, TipoComprobante
from app.models.detraccion import Detraccion


# ============================================================
# LISTAR DETRACCIONES
# ============================================================

def listar_detracciones(
    db: Session,
    estado: str | None = None,
    id_comprobante: int | None = None,
    limite: int = 20,
    desplazamiento: int = 0,
) -> list[dict[str, Any]]:

    consulta = (
        select(
            Detraccion.id_detraccion,
            Detraccion.id_comprobante,
            Detraccion.numero_constancia,
            Detraccion.monto_detraccion,
            Detraccion.fecha_detraccion,
            Detraccion.porcentaje_detraccion,
            Detraccion.hipervinculo_detraccion,
            Detraccion.estado,
            Detraccion.observacion,
        )
        .join(
            Comprobante,
            Comprobante.id_comprobante
            == Detraccion.id_comprobante,
        )
        .join(
            TipoComprobante,
            TipoComprobante.id_tipo_comprobante
            == Comprobante.id_tipo_comprobante,
        )
        # Una detracción solamente corresponde a una factura.
        .where(
            TipoComprobante.codigo_sunat == "01"
        )
    )

    if estado is not None:
        consulta = consulta.where(
            Detraccion.estado == estado
        )

    if id_comprobante is not None:
        consulta = consulta.where(
            Detraccion.id_comprobante
            == id_comprobante
        )

    consulta = (
        consulta
        .order_by(
            Detraccion.id_detraccion.desc()
        )
        .limit(limite)
        .offset(desplazamiento)
    )

    filas = (
        db.execute(consulta)
        .mappings()
        .all()
    )

    return [
        dict(fila)
        for fila in filas
    ]


# ============================================================
# OBTENER DETRACCIÓN DE UN COMPROBANTE
# ============================================================

def obtener_detraccion_por_comprobante(
    db: Session,
    id_comprobante: int,
) -> dict[str, Any] | None:

    consulta = (
        select(
            Detraccion.id_detraccion,
            Detraccion.id_comprobante,
            Detraccion.numero_constancia,
            Detraccion.monto_detraccion,
            Detraccion.fecha_detraccion,
            Detraccion.porcentaje_detraccion,
            Detraccion.hipervinculo_detraccion,
            Detraccion.estado,
            Detraccion.observacion,
        )
        .join(
            Comprobante,
            Comprobante.id_comprobante
            == Detraccion.id_comprobante,
        )
        .join(
            TipoComprobante,
            TipoComprobante.id_tipo_comprobante
            == Comprobante.id_tipo_comprobante,
        )
        .where(
            Detraccion.id_comprobante
            == id_comprobante,
            TipoComprobante.codigo_sunat == "01",
        )
    )

    fila = (
        db.execute(consulta)
        .mappings()
        .first()
    )

    return dict(fila) if fila else None