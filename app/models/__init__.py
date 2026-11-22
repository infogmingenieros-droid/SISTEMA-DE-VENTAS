"""Modelos ORM. Se importan todos para que las llaves foráneas entre ellos se resuelvan."""

from app.models import (
    auditoria,
    borrador,
    catalogo,
    comprobante,
    contratante,
    detraccion,
    facturacion,
    identidad,
    notacredito,
    parametros,
    proyecto,
    referencia,
    tesoreria,
)

__all__ = [
    "auditoria",
    "borrador",
    "catalogo",
    "comprobante",
    "contratante",
    "detraccion",
    "facturacion",
    "identidad",
    "notacredito",
    "parametros",
    "proyecto",
    "referencia",
    "tesoreria",
]
