"""Utilidades compartidas por los casos de uso."""

from typing import Any

from sqlalchemy.orm import Session

from app.core.errores import NoEncontrado
from app.services.auditoria import diferencias


def obtener[T](
    db: Session, modelo: type[T], identificador: object, mensaje: str, *, bloquear: bool = False
) -> T:
    """Fila por clave primaria o `NoEncontrado`. `bloquear` la reserva hasta el commit."""
    fila = db.get(modelo, identificador, with_for_update=bloquear)
    if fila is None:
        raise NoEncontrado(mensaje)
    return fila


def aplicar_cambios(
    objeto: object, cambios: dict[str, Any]
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Asigna los atributos indicados y devuelve (antes, después) de lo que cambió."""
    antes = {campo: getattr(objeto, campo) for campo in cambios}
    for campo, valor in cambios.items():
        setattr(objeto, campo, valor)
    return diferencias(antes, {campo: getattr(objeto, campo) for campo in cambios})
