"""Definición neutra de un reporte tabular: la misma para Excel y para PDF."""

from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import Literal

TipoColumna = Literal["texto", "fecha", "dinero", "entero", "porcentaje", "tipo_cambio"]
Valor = str | int | Decimal | date | None


@dataclass(frozen=True)
class Columna:
    clave: str
    titulo: str
    tipo: TipoColumna = "texto"
    ancho: int = 14  # en caracteres; en PDF se reparte en proporción


@dataclass(frozen=True)
class Seccion:
    titulo: str
    columnas: Sequence[Columna]
    filas: Sequence[Mapping[str, Valor]]
    totales: Mapping[str, Valor] | None = None


@dataclass(frozen=True)
class Reporte:
    titulo: str
    nombre_archivo: str  # sin extensión ni espacios
    encabezado: Sequence[str]  # empresa, filtros, fecha de corte
    secciones: Sequence[Seccion]
    generado_por: str
    generado_en: datetime  # UTC sin zona, como en la base
    notas: Sequence[str] = field(default_factory=tuple)

    @property
    def pie(self) -> str:
        hora_peru = self.generado_en - timedelta(hours=5)
        return f"Generado el {hora_peru:%d/%m/%Y %H:%M} (hora de Perú) por {self.generado_por}"


def texto(valor: Valor, tipo: TipoColumna) -> str:
    """Valor formateado para mostrarlo (PDF): montos 1,234.56 y fechas dd/mm/aaaa."""
    if valor is None:
        return ""
    if isinstance(valor, date):
        return f"{valor:%d/%m/%Y}"
    if isinstance(valor, Decimal | int) and not isinstance(valor, bool):
        if tipo == "dinero":
            return f"{Decimal(valor):,.2f}"
        if tipo == "porcentaje":
            return f"{Decimal(valor):.2f} %"
        if tipo == "tipo_cambio":
            return f"{Decimal(valor):.4f}"
        return str(valor)
    return str(valor)
