"""Documentos de identidad de clientes (catálogo SUNAT 06).

Reglas puras, sin base de datos. La base aplica las mismas reglas con restricciones
CHECK (migración 009): la API valida primero para responder con mensajes claros.
"""

import re
from enum import StrEnum

from app.core.errores import ReglaNegocio


class TipoDocumento(StrEnum):
    """Códigos del catálogo SUNAT 06 admitidos para clientes."""

    NO_DOMICILIADO = "0"
    DNI = "1"
    CARNE_EXTRANJERIA = "4"
    RUC = "6"
    PASAPORTE = "7"


DESCRIPCION_TIPO_DOCUMENTO: dict[TipoDocumento, str] = {
    TipoDocumento.NO_DOMICILIADO: "Doc. tributario de no domiciliado",
    TipoDocumento.DNI: "DNI",
    TipoDocumento.CARNE_EXTRANJERIA: "Carné de extranjería",
    TipoDocumento.RUC: "RUC",
    TipoDocumento.PASAPORTE: "Pasaporte",
}

_PESOS_RUC = (5, 4, 3, 2, 7, 6, 5, 4, 3, 2)
_RUC = re.compile(r"^(10|15|16|17|20)\d{9}$")
_DNI = re.compile(r"^\d{8}$")
_OTRO = re.compile(r"^[A-Za-z0-9-]{4,15}$")


def digito_verificador_ruc(primeros_diez: str) -> int:
    """Dígito verificador del RUC (módulo 11)."""
    suma = sum(int(d) * p for d, p in zip(primeros_diez, _PESOS_RUC, strict=True))
    return (11 - suma % 11) % 10


def es_ruc_valido(numero: str) -> bool:
    return bool(_RUC.fullmatch(numero)) and digito_verificador_ruc(numero[:10]) == int(numero[10])


def normalizar_documento(tipo: TipoDocumento, numero: str) -> str:
    """Devuelve el número normalizado o lanza `ReglaNegocio` (código DOCUMENTO_INVALIDO)."""
    limpio = numero.strip().upper()
    if tipo is TipoDocumento.RUC:
        if not es_ruc_valido(limpio):
            raise ReglaNegocio(
                "El RUC no es válido: debe tener 11 dígitos, empezar en 10, 15, 16, 17 o 20 "
                "y su dígito verificador debe ser correcto.",
                codigo="DOCUMENTO_INVALIDO",
            )
    elif tipo is TipoDocumento.DNI:
        if not _DNI.fullmatch(limpio):
            raise ReglaNegocio("El DNI debe tener 8 dígitos.", codigo="DOCUMENTO_INVALIDO")
    elif not _OTRO.fullmatch(limpio):
        raise ReglaNegocio(
            "El documento debe tener de 4 a 15 caracteres alfanuméricos.",
            codigo="DOCUMENTO_INVALIDO",
        )
    return limpio
