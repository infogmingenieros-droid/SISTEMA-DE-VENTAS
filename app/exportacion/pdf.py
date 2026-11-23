"""Reporte a PDF: A4 horizontal, encabezado repetido en cada página y pie numerado."""

from io import BytesIO
from typing import Any
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_RIGHT
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.pdfgen.canvas import Canvas
from reportlab.platypus import (
    Flowable,
    PageBreak,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from app.exportacion.tabla import Columna, Reporte, Seccion, Valor, texto

AZUL = colors.HexColor("#1F3864")
FRANJA = colors.HexColor("#EEF2F8")
MARGEN = 1.2 * cm
_ESTILOS = getSampleStyleSheet()
_TITULO = ParagraphStyle("titulo", parent=_ESTILOS["Title"], fontSize=13, spaceAfter=4)
_LINEA = ParagraphStyle("linea", parent=_ESTILOS["Normal"], fontSize=8, leading=10)
_SECCION = ParagraphStyle("seccion", parent=_ESTILOS["Heading3"], fontSize=10, spaceBefore=6)
_CELDA = ParagraphStyle("celda", parent=_ESTILOS["Normal"], fontSize=7, leading=8.5)
_NUMERO = ParagraphStyle("numero", parent=_CELDA, alignment=TA_RIGHT)
_CABECERA = ParagraphStyle(
    "cabecera", parent=_CELDA, textColor=colors.white, fontName="Helvetica-Bold"
)
_TOTAL = ParagraphStyle("total", parent=_NUMERO, fontName="Helvetica-Bold")


def _parrafo(valor: Valor, columna: Columna, *, total: bool = False) -> Paragraph:
    numerico = columna.tipo != "texto" and columna.tipo != "fecha"
    estilo = (_TOTAL if total else _NUMERO) if numerico else _CELDA
    contenido = escape(texto(valor, columna.tipo))
    return Paragraph(f"<b>{contenido}</b>" if total and not numerico else contenido, estilo)


def _tabla(seccion: Seccion, ancho_disponible: float) -> Table:
    unidades = sum(c.ancho for c in seccion.columnas)
    anchos = [ancho_disponible * c.ancho / unidades for c in seccion.columnas]
    datos: list[list[Any]] = [
        [Paragraph(escape(c.titulo), _CABECERA) for c in seccion.columnas],
        *([_parrafo(fila.get(c.clave), c) for c in seccion.columnas] for fila in seccion.filas),
    ]
    if seccion.totales:
        datos.append(
            [_parrafo(seccion.totales.get(c.clave), c, total=True) for c in seccion.columnas]
        )
    tabla = Table(datos, colWidths=anchos, repeatRows=1)
    estilo: list[Any] = [
        ("BACKGROUND", (0, 0), (-1, 0), AZUL),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("GRID", (0, 0), (-1, -1), 0.25, colors.HexColor("#B4C0D3")),
        ("TOPPADDING", (0, 0), (-1, -1), 2),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
    ]
    estilo += [("BACKGROUND", (0, i), (-1, i), FRANJA) for i in range(2, len(seccion.filas) + 1, 2)]
    if seccion.totales:
        estilo.append(("LINEABOVE", (0, -1), (-1, -1), 0.8, AZUL))
    tabla.setStyle(TableStyle(estilo))
    return tabla


def _elementos(reporte: Reporte, ancho: float) -> list[Flowable]:
    elementos: list[Flowable] = [Paragraph(escape(reporte.titulo), _TITULO)]
    elementos += [Paragraph(escape(linea), _LINEA) for linea in reporte.encabezado]
    for indice, seccion in enumerate(reporte.secciones):
        if indice and len(seccion.columnas) > 8:
            elementos.append(PageBreak())
        elementos.append(Paragraph(escape(seccion.titulo), _SECCION))
        elementos.append(_tabla(seccion, ancho))
        elementos.append(Spacer(1, 0.3 * cm))
    elementos += [Paragraph(escape(nota), _LINEA) for nota in reporte.notas]
    return elementos


def _construir(reporte: Reporte, total_paginas: int | None) -> tuple[bytes, int]:
    salida = BytesIO()
    documento = SimpleDocTemplate(
        salida,
        pagesize=landscape(A4),
        leftMargin=MARGEN,
        rightMargin=MARGEN,
        topMargin=MARGEN,
        bottomMargin=1.4 * cm,
        title=reporte.titulo,
        author=reporte.generado_por,
    )

    def pie(lienzo: Canvas, _documento: SimpleDocTemplate) -> None:
        pagina = lienzo.getPageNumber()
        numeracion = f"Página {pagina} de {total_paginas}" if total_paginas else f"Página {pagina}"
        ancho, _ = landscape(A4)
        lienzo.saveState()
        lienzo.setFont("Helvetica", 7)
        lienzo.setFillColor(colors.grey)
        lienzo.drawString(MARGEN, 0.7 * cm, reporte.pie)
        lienzo.drawRightString(ancho - MARGEN, 0.7 * cm, numeracion)
        lienzo.restoreState()

    documento.build(_elementos(reporte, documento.width), onFirstPage=pie, onLaterPages=pie)
    return salida.getvalue(), documento.page


def a_pdf(reporte: Reporte) -> bytes:
    """Se construye dos veces: la primera solo para conocer el total de páginas."""
    _, paginas = _construir(reporte, None)
    contenido, _ = _construir(reporte, paginas)
    return contenido
