"""Reporte a Excel (.xlsx): una hoja por sección, encabezado fijo, filtros y totales.

Seguridad: los textos se escriben siempre como texto, de modo que un dato ingresado por un
usuario que empiece con "=" no se interprete como fórmula al abrir el archivo.
"""

import re
from io import BytesIO

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.worksheet import Worksheet

from app.exportacion.tabla import Columna, Reporte, Seccion, Valor

FORMATOS = {
    "fecha": "dd/mm/yyyy",
    "dinero": "#,##0.00",
    "entero": "0",
    "porcentaje": '0.00" %"',
    "tipo_cambio": "0.0000",
}
_TITULO = Font(bold=True, size=13)
_CABECERA = Font(bold=True, color="FFFFFF")
_RELLENO = PatternFill("solid", fgColor="1F3864")
_NEGRITA = Font(bold=True)
_LINEA = Border(top=Side(style="thin"))
_NO_PERMITIDOS = re.compile(r"[\[\]:*?/\\]")


def _escribir(hoja: Worksheet, fila: int, columna: int, valor: Valor, definicion: Columna) -> None:
    celda = hoja.cell(row=fila, column=columna, value=valor)
    if isinstance(valor, str):
        celda.data_type = "s"  # nunca una fórmula
    elif definicion.tipo in FORMATOS:
        celda.number_format = FORMATOS[definicion.tipo]


def _hoja(hoja: Worksheet, reporte: Reporte, seccion: Seccion) -> None:
    hoja.cell(row=1, column=1, value=reporte.titulo).font = _TITULO
    fila = 2
    for linea in (*reporte.encabezado, seccion.titulo):
        hoja.cell(row=fila, column=1, value=linea).data_type = "s"
        fila += 1
    fila += 1
    cabecera = fila
    for numero, columna in enumerate(seccion.columnas, start=1):
        titulo = hoja.cell(row=cabecera, column=numero, value=columna.titulo)
        titulo.font, titulo.fill = _CABECERA, _RELLENO
        titulo.alignment = Alignment(wrap_text=True, vertical="center")
        hoja.column_dimensions[get_column_letter(numero)].width = columna.ancho
    for datos in seccion.filas:
        fila += 1
        for numero, columna in enumerate(seccion.columnas, start=1):
            _escribir(hoja, fila, numero, datos.get(columna.clave), columna)
    ultima = fila
    if seccion.totales:
        fila += 1
        for numero, columna in enumerate(seccion.columnas, start=1):
            _escribir(hoja, fila, numero, seccion.totales.get(columna.clave), columna)
            total = hoja.cell(row=fila, column=numero)
            total.font, total.border = _NEGRITA, _LINEA
    fila += 2
    for nota in (*reporte.notas, reporte.pie):
        hoja.cell(row=fila, column=1, value=nota).data_type = "s"
        fila += 1
    hoja.freeze_panes = f"A{cabecera + 1}"
    if seccion.filas:
        hoja.auto_filter.ref = f"A{cabecera}:{get_column_letter(len(seccion.columnas))}{ultima}"


def _nombre_de_hoja(titulo: str, usados: set[str]) -> str:
    base = _NO_PERMITIDOS.sub(" ", titulo).strip()[:31] or "Hoja"
    nombre, n = base, 2
    while nombre in usados:
        sufijo = f" ({n})"
        nombre, n = base[: 31 - len(sufijo)] + sufijo, n + 1
    usados.add(nombre)
    return nombre


def a_excel(reporte: Reporte) -> bytes:
    libro = Workbook()
    libro.remove(libro.worksheets[0])  # se crea una hoja por sección
    usados: set[str] = set()
    for seccion in reporte.secciones:
        hoja = libro.create_sheet(_nombre_de_hoja(seccion.titulo, usados))
        _hoja(hoja, reporte, seccion)
    libro.properties.title = reporte.titulo
    libro.properties.creator = reporte.generado_por
    salida = BytesIO()
    libro.save(salida)
    return salida.getvalue()
