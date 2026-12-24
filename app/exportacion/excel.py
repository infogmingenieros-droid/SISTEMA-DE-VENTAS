"""Reporte a Excel (.xlsx) con la identidad de GM Ingenieros: una hoja por sección, título
combinado al ancho de la tabla, encabezado fijo con autofiltro, formatos de moneda, totales,
notas de la propia sección e impresión horizontal ajustada a una página de ancho.

Seguridad: los textos se escriben siempre como texto, de modo que un dato ingresado por un
usuario que empiece con "=" no se interprete como fórmula al abrir el archivo.
"""

import math
import re
from collections.abc import Mapping, Sequence
from io import BytesIO

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter
from openpyxl.worksheet.page import PageMargins
from openpyxl.worksheet.properties import PageSetupProperties
from openpyxl.worksheet.worksheet import Worksheet

from app.exportacion.tabla import (
    NUMERICOS,
    SIMBOLOS,
    Columna,
    Reporte,
    Seccion,
    Valor,
    texto,
)

VERDE, VERDE_CLARO = "047857", "ECFDF5"
PIZARRA, PIZARRA_2 = "0F172A", "1E293B"
GRIS, FILETE, CEBRA = "475569", "E2E8F0", "F8FAFC"

FORMATOS = {
    "fecha": "dd/mm/yyyy",
    "dinero": "#,##0.00",
    "entero": "#,##0",
    "porcentaje": '0.00" %"',
    "tipo_cambio": "0.0000",
}
MARGEN_FILTRO = 5  # caracteres para que el botón del autofiltro no tape el encabezado
ANCHO_MINIMO = 8
ALTO_LINEA = 15.0
# Ancho mínimo (en caracteres) de las líneas de texto (título, filtros, notas, pie): en una
# tabla angosta se combinan también columnas vacías a la derecha para no partir el título.
ANCHO_TEXTO_MINIMO = 90
ANCHO_COLUMNA_LIBRE = 10

_TITULO = Font(bold=True, size=15, color=VERDE)
_SUBTITULO = Font(size=11, color=PIZARRA_2)
_LINEA = Font(size=9, color=GRIS)
_RESUMEN = Font(size=10, bold=True, color=PIZARRA_2)
_SECCION = Font(bold=True, size=11, color=VERDE)
_CABECERA = Font(bold=True, color="FFFFFF")
_DATO = Font(color=PIZARRA)
_TOTAL = Font(bold=True, color=PIZARRA)
_NOTA = Font(size=9, italic=True, color=GRIS)
_RELLENO_CABECERA = PatternFill("solid", fgColor=PIZARRA_2)
_RELLENO_CEBRA = PatternFill("solid", fgColor=CEBRA)
_RELLENO_TOTAL = PatternFill("solid", fgColor=VERDE_CLARO)
_FILETE = Border(bottom=Side(style="thin", color=FILETE))
_BORDE_TOTAL = Border(top=Side(style="medium", color=VERDE), bottom=Side(style="thin", color=VERDE))
_BORDE_GRUPO = Border(bottom=Side(style="thin", color=VERDE))
_NO_PERMITIDOS = re.compile(r"[\[\]:*?/\\]")


def formato(columna: Columna, moneda: str | None) -> str | None:
    if columna.tipo == "dinero" and moneda in SIMBOLOS:
        return f'"{SIMBOLOS[moneda]} "#,##0.00'
    return FORMATOS.get(columna.tipo)


def _lineas(contenido: str, ancho: float) -> int:
    """Líneas que ocupa un texto con ajuste de línea en una columna de `ancho` caracteres."""
    capacidad = max(1.0, ancho - 1.5)
    total = 0
    for parrafo in contenido.split("\n"):
        lineas, largo = 1, 0.0
        for palabra in parrafo.split():
            if largo == 0:
                largo = len(palabra)
            elif largo + 1 + len(palabra) <= capacidad:
                largo += 1 + len(palabra)
            else:
                lineas, largo = lineas + 1, len(palabra)
            if largo > capacidad:  # una palabra más larga que la columna
                extra = math.ceil(largo / capacidad) - 1
                lineas, largo = lineas + extra, largo - extra * capacidad
        total += lineas
    return max(1, total)


def _anchos(seccion: Seccion, filtro: bool) -> list[float]:
    anchos: list[float] = []
    for columna in seccion.columnas:
        valores = [
            texto(f.get(columna.clave), columna.tipo, seccion.moneda_de(columna, f))
            for f in seccion.filas
        ]
        if seccion.totales:
            valores.append(
                texto(
                    seccion.totales.get(columna.clave),
                    columna.tipo,
                    seccion.moneda_de(columna, seccion.totales),
                )
            )
        titulo = len(columna.titulo) * 1.15 + (MARGEN_FILTRO if filtro else 2)
        lineas = [linea for v in valores for linea in v.split("\n")]
        datos = max((len(linea) for linea in lineas), default=0) * 1.1 + 2
        if columna.envolver:
            palabra = max((len(p) for v in lineas for p in v.split()), default=0) + 2
            ancho = max(titulo, min(datos, columna.maximo), palabra, 14)
        else:
            ancho = max(titulo, datos)
        anchos.append(round(max(ancho, ANCHO_MINIMO), 1))
    # Un encabezado de grupo debe caber sobre sus columnas.
    inicio = 0
    columnas = list(seccion.columnas)
    while inicio < len(columnas):
        fin = inicio
        grupo = columnas[inicio].grupo
        while fin + 1 < len(columnas) and grupo and columnas[fin + 1].grupo == grupo:
            fin += 1
        if grupo:
            falta = len(grupo) * 1.15 + 2 - sum(anchos[inicio : fin + 1])
            if falta > 0:
                for i in range(inicio, fin + 1):
                    anchos[i] += falta / (fin - inicio + 1)
        inicio = fin + 1
    return anchos


def _texto_combinado(
    hoja: Worksheet, fila: int, contenido: str, fuente: Font, columnas: int, ancho: float
) -> None:
    """Una línea de texto combinada al ancho de la tabla, con ajuste de línea y alto calculado."""
    celda = hoja.cell(row=fila, column=1, value=contenido)
    celda.data_type = "s"
    celda.font = fuente
    celda.alignment = Alignment(wrap_text=True, vertical="top")
    if columnas > 1:
        hoja.merge_cells(start_row=fila, start_column=1, end_row=fila, end_column=columnas)
    tamano = fuente.sz or 11
    lineas = _lineas(contenido, ancho * 11 / tamano)
    hoja.row_dimensions[fila].height = max(ALTO_LINEA, lineas * tamano * 1.35 + 2)


def _escribir(
    hoja: Worksheet, fila: int, numero: int, valor: Valor, columna: Columna, moneda: str | None
) -> None:
    celda = hoja.cell(row=fila, column=numero, value=valor)
    if isinstance(valor, str):
        celda.data_type = "s"  # nunca una fórmula
    elif (codigo := formato(columna, moneda)) is not None:
        celda.number_format = codigo
    celda.alignment = Alignment(
        horizontal="right" if columna.tipo in NUMERICOS else "left",
        vertical="top",
        wrap_text=columna.envolver,
    )


def _alto(seccion: Seccion, datos: Mapping[str, Valor], anchos: Sequence[float]) -> float:
    lineas = 1
    for columna, ancho in zip(seccion.columnas, anchos, strict=True):
        valor = datos.get(columna.clave)
        if isinstance(valor, str) and (columna.envolver or "\n" in valor):
            lineas = max(lineas, _lineas(valor, ancho))
    return max(ALTO_LINEA, lineas * 13.5 + 3)


def _hoja(hoja: Worksheet, reporte: Reporte, seccion: Seccion, *, primera: bool) -> None:
    columnas = list(seccion.columnas)
    filtro = bool(seccion.filas)
    anchos = _anchos(seccion, filtro)
    total_columnas = len(columnas)
    libres = max(0, math.ceil((ANCHO_TEXTO_MINIMO - sum(anchos)) / ANCHO_COLUMNA_LIBRE))
    for numero, ancho in enumerate([*anchos, *[ANCHO_COLUMNA_LIBRE] * libres], start=1):
        hoja.column_dimensions[get_column_letter(numero)].width = ancho
    ancho_tabla = sum(anchos) + libres * ANCHO_COLUMNA_LIBRE
    columnas_texto = total_columnas + libres

    fila = 1
    _texto_combinado(hoja, fila, reporte.titulo, _TITULO, columnas_texto, ancho_tabla)
    hoja.row_dimensions[fila].height = max(hoja.row_dimensions[fila].height or 0, 24)
    lineas: list[tuple[str, Font]] = []
    if reporte.subtitulo:
        lineas.append((reporte.subtitulo, _SUBTITULO))
    lineas.append((f"{reporte.emisor.razon_social} · RUC {reporte.emisor.ruc}", _LINEA))
    lineas += [(f"{etiqueta}: {valor}", _LINEA) for etiqueta, valor in reporte.parametros]
    if primera and reporte.indicadores:
        if reporte.titulo_indicadores:
            lineas.append((reporte.titulo_indicadores, _RESUMEN))
        for kpi in reporte.indicadores:
            valor = texto(kpi.valor, kpi.tipo, kpi.moneda) or "—"
            detalle = f" ({kpi.detalle})" if kpi.detalle else ""
            lineas.append(
                (f"{kpi.titulo}: {valor}{detalle}", _RESUMEN if kpi.destacado else _LINEA)
            )
    for contenido, fuente in lineas:
        fila += 1
        _texto_combinado(hoja, fila, contenido, fuente, columnas_texto, ancho_tabla)
    fila += 2
    _texto_combinado(hoja, fila, seccion.titulo, _SECCION, columnas_texto, ancho_tabla)

    if not seccion.filas and seccion.nota_vacia:
        fila += 1
        _texto_combinado(hoja, fila, seccion.nota_vacia, _NOTA, columnas_texto, ancho_tabla)
        hoja.cell(row=fila, column=1).fill = _RELLENO_CEBRA
        cabecera = primera_cabecera = 0
    else:
        fila += 1
        primera_cabecera = fila
        if any(c.grupo for c in columnas):
            _grupos(hoja, fila, columnas)
            fila += 1
        cabecera = fila
        for numero, columna in enumerate(columnas, start=1):
            titulo = hoja.cell(row=cabecera, column=numero, value=columna.titulo)
            titulo.font, titulo.fill = _CABECERA, _RELLENO_CABECERA
            titulo.alignment = Alignment(
                horizontal="right" if columna.tipo in NUMERICOS else "left",
                vertical="center",
            )
        hoja.row_dimensions[cabecera].height = 22
        for indice, datos in enumerate(seccion.filas):
            fila += 1
            for numero, columna in enumerate(columnas, start=1):
                _escribir(
                    hoja,
                    fila,
                    numero,
                    datos.get(columna.clave),
                    columna,
                    seccion.moneda_de(columna, datos),
                )
                celda = hoja.cell(row=fila, column=numero)
                celda.font, celda.border = _DATO, _FILETE
                if indice % 2:
                    celda.fill = _RELLENO_CEBRA
            hoja.row_dimensions[fila].height = _alto(seccion, datos, anchos)
        ultima = fila
        if seccion.totales:
            fila += 1
            for numero, columna in enumerate(columnas, start=1):
                _escribir(
                    hoja,
                    fila,
                    numero,
                    seccion.totales.get(columna.clave),
                    columna,
                    seccion.moneda_de(columna, seccion.totales),
                )
                total = hoja.cell(row=fila, column=numero)
                total.font, total.border, total.fill = _TOTAL, _BORDE_TOTAL, _RELLENO_TOTAL
            hoja.row_dimensions[fila].height = _alto(seccion, seccion.totales, anchos)
        hoja.freeze_panes = f"A{cabecera + 1}"
        if filtro:
            hoja.auto_filter.ref = f"A{cabecera}:{get_column_letter(total_columnas)}{ultima}"

    notas = [*seccion.notas, *reporte.notas]
    if notas:
        fila += 1
    for nota in notas:
        fila += 1
        _texto_combinado(hoja, fila, nota, _NOTA, columnas_texto, ancho_tabla)
    fila += 2
    _texto_combinado(hoja, fila, reporte.pie, _LINEA, columnas_texto, ancho_tabla)
    _impresion(hoja, reporte, primera_cabecera, cabecera)


def _grupos(hoja: Worksheet, fila: int, columnas: Sequence[Columna]) -> None:
    inicio = 0
    while inicio < len(columnas):
        grupo = columnas[inicio].grupo
        fin = inicio
        while fin + 1 < len(columnas) and grupo and columnas[fin + 1].grupo == grupo:
            fin += 1
        for numero in range(inicio + 1, fin + 2):
            celda = hoja.cell(row=fila, column=numero)
            celda.fill = _RELLENO_CABECERA
            if grupo:
                celda.border = _BORDE_GRUPO
        if grupo:
            celda = hoja.cell(row=fila, column=inicio + 1, value=grupo)
            celda.font = _CABECERA
            celda.alignment = Alignment(horizontal="center", vertical="center")
            if fin > inicio:
                hoja.merge_cells(
                    start_row=fila, start_column=inicio + 1, end_row=fila, end_column=fin + 1
                )
        inicio = fin + 1
    hoja.row_dimensions[fila].height = 18


def _impresion(hoja: Worksheet, reporte: Reporte, desde: int, hasta: int) -> None:
    configuracion = hoja.page_setup
    configuracion.orientation = "landscape" if reporte.horizontal else "portrait"
    configuracion.paperSize = hoja.PAPERSIZE_A4
    configuracion.fitToWidth = 1
    configuracion.fitToHeight = 0
    hoja.sheet_properties.pageSetUpPr = PageSetupProperties(fitToPage=True)
    if desde:  # filas de encabezado repetidas al imprimir (no hay si la hoja no tiene tabla)
        hoja.print_title_rows = f"{desde}:{hasta}"
    hoja.page_margins = PageMargins(left=0.4, right=0.4, top=0.6, bottom=0.7, footer=0.3)
    hoja.print_options.horizontalCentered = True
    hoja.sheet_view.showGridLines = False
    pie = hoja.oddFooter
    if pie is not None:
        pie.left.text, pie.left.size = reporte.pie, 8
        pie.right.text, pie.right.size = "Página &P de &N", 8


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
    for indice, seccion in enumerate(reporte.secciones):
        hoja = libro.create_sheet(_nombre_de_hoja(seccion.titulo, usados))
        hoja.sheet_properties.tabColor = VERDE
        _hoja(hoja, reporte, seccion, primera=indice == 0)
    libro.properties.title = reporte.titulo
    libro.properties.subject = reporte.subtitulo or reporte.titulo
    libro.properties.creator = reporte.generado_por
    libro.properties.company = reporte.emisor.razon_social
    salida = BytesIO()
    libro.save(salida)
    return salida.getvalue()
