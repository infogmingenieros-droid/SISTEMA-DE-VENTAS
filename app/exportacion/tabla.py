"""Definición neutra de un reporte: la misma para Excel y para PDF.

Solo describe qué se muestra y cómo se presenta (títulos, columnas, indicadores, notas); los
importes llegan calculados por los servicios y aquí no se recalcula nada.
"""

import re
import unicodedata
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import Literal

TipoColumna = Literal["texto", "fecha", "dinero", "entero", "porcentaje", "tipo_cambio"]
Valor = str | int | Decimal | date | None
NUMERICOS: frozenset[str] = frozenset({"dinero", "entero", "porcentaje", "tipo_cambio"})
SIMBOLOS = {"PEN": "S/", "USD": "USD"}

RUC_GM = "20555841095"
RAZON_SOCIAL_GM = "GM INGENIEROS Y CONSULTORES S.A.C."


@dataclass(frozen=True)
class Emisor:
    razon_social: str = RAZON_SOCIAL_GM
    ruc: str = RUC_GM


@dataclass(frozen=True)
class Columna:
    clave: str
    titulo: str
    tipo: TipoColumna = "texto"
    ancho: int = 14  # peso relativo (en caracteres) para repartir el espacio sobrante
    envolver: bool = False  # textos largos: varias líneas; el resto nunca se parte
    moneda: str | None = None  # dinero en una moneda fija (si no, la de la sección o la fila)
    grupo: str | None = None  # encabezado común de columnas contiguas (p. ej. tramos)
    maximo: int = 48  # ancho máximo en Excel (caracteres) de una columna que envuelve


@dataclass(frozen=True)
class Indicador:
    """Tarjeta de resumen (KPI) del membrete."""

    titulo: str
    valor: Valor
    tipo: TipoColumna = "dinero"
    moneda: str | None = None
    detalle: str | None = None
    destacado: bool = False


@dataclass(frozen=True)
class Seccion:
    titulo: str
    columnas: Sequence[Columna]
    filas: Sequence[Mapping[str, Valor]]
    totales: Mapping[str, Valor] | None = None
    moneda: str | None = None  # moneda de las columnas de dinero sin moneda propia
    clave_moneda: str | None = None  # o la de cada fila, en esta columna
    notas: Sequence[str] = ()  # notas propias de la sección (p. ej. de su moneda)
    nota_vacia: str | None = None  # sin filas, este texto reemplaza a la tabla
    compacta: bool = False  # en PDF, dos secciones compactas seguidas van lado a lado

    def moneda_de(self, columna: Columna, fila: Mapping[str, Valor] | None) -> str | None:
        if columna.tipo != "dinero":
            return None
        if columna.moneda:
            return columna.moneda
        if self.clave_moneda and fila is not None:
            valor = fila.get(self.clave_moneda)
            if isinstance(valor, str) and valor in SIMBOLOS:
                return valor
        return self.moneda


@dataclass(frozen=True)
class Reporte:
    titulo: str
    nombre_archivo: str  # sin extensión; se limpia con nombre_de_archivo()
    secciones: Sequence[Seccion]
    generado_por: str  # nombre completo de quien lo generó
    generado_en: datetime  # UTC sin zona, como en la base
    subtitulo: str | None = None
    emisor: Emisor = field(default_factory=Emisor)
    parametros: Sequence[tuple[str, str]] = ()  # filtros o ficha del cliente: (etiqueta, valor)
    indicadores: Sequence[Indicador] = ()
    titulo_indicadores: str | None = None
    notas: Sequence[str] = ()
    horizontal: bool = True
    tamano_fuente: float = 8.0  # tamaño base de las tablas en PDF (se reduce si no entra)

    @property
    def pie(self) -> str:
        hora_peru = self.generado_en - timedelta(hours=5)
        return f"Generado el {hora_peru:%d/%m/%Y %H:%M} (hora de Perú) por {self.generado_por}"


def monto(valor: Decimal | int, moneda: str | None) -> str:
    """Importe con el símbolo de su moneda: «S/ 1,234.56», «USD 10.00» o «1,234.56»."""
    cifra = f"{Decimal(valor):,.2f}"
    simbolo = SIMBOLOS.get(moneda or "")
    return f"{simbolo} {cifra}" if simbolo else cifra


def texto(valor: Valor, tipo: TipoColumna, moneda: str | None = None) -> str:
    """Valor formateado para mostrarlo: montos 1,234.56 y fechas dd/mm/aaaa."""
    if valor is None:
        return ""
    if isinstance(valor, date):
        return f"{valor:%d/%m/%Y}"
    if isinstance(valor, Decimal | int) and not isinstance(valor, bool):
        if tipo == "dinero":
            return monto(valor, moneda)
        if tipo == "porcentaje":
            return f"{Decimal(valor):.2f} %"
        if tipo == "tipo_cambio":
            return f"{Decimal(valor):.4f}"
        if tipo == "entero":
            return f"{int(valor):,}"
        return str(valor)
    return str(valor)


# ----------------------------------------------------------------------------- archivo

_PROHIBIDOS = re.compile(r'[\\/:*?"<>|\x00-\x1f%;]+')


def nombre_de_archivo(nombre: str) -> str:
    """Nombre de archivo válido en Windows, macOS y Linux: sin / \\ : * ? " < > | ni
    controles (y sin % ni ;, que confunden a la cabecera de descarga), espacios simples y sin
    punto ni espacio al final."""
    limpio = _PROHIBIDOS.sub(" ", nombre)
    limpio = re.sub(r"\s+", " ", limpio).strip(" .")
    return limpio[:180].rstrip(" .") or "reporte"


def ascii_de(nombre: str) -> str:
    """Versión ASCII (sin tildes) para el parámetro `filename` de los navegadores antiguos."""
    sin_tildes = unicodedata.normalize("NFKD", nombre).encode("ascii", "ignore").decode("ascii")
    return nombre_de_archivo(sin_tildes)
