"""Reporte a PDF con la identidad de GM Ingenieros: membrete con logo, RUC, título y ficha de
parámetros, tarjetas de resumen, tablas de estilo APA (filetes finos, cebra suave, totales con
filete superior grueso) y pie con el usuario y «Página X de Y».

Las columnas que no envuelven (RUC, fechas, montos, comprobantes, monedas, conteos) se dibujan
como texto de una sola línea con el ancho medido sobre su contenido: nunca se parten. Si la
tabla no entra en el ancho de la hoja, se reduce el tamaño de la fuente antes que partir datos.
"""

from collections.abc import Sequence
from io import BytesIO
from pathlib import Path
from typing import Any
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_RIGHT
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import cm
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas
from reportlab.platypus import (
    CondPageBreak,
    Flowable,
    HRFlowable,
    Image,
    KeepTogether,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from app.exportacion.tabla import NUMERICOS, SIMBOLOS, Columna, Indicador, Reporte, Seccion, texto

# Identidad de GM Ingenieros.
VERDE = colors.HexColor("#047857")
VERDE_CLARO = colors.HexColor("#ECFDF5")
PIZARRA = colors.HexColor("#0F172A")
PIZARRA_2 = colors.HexColor("#1E293B")
GRIS = colors.HexColor("#475569")
GRIS_CLARO = colors.HexColor("#94A3B8")
FILETE = colors.HexColor("#E2E8F0")
CEBRA = colors.HexColor("#F8FAFC")

LOGO = Path(__file__).parent / "recursos" / "logo-gm.png"
LOGO_PROPORCION = 96 / 507  # alto / ancho del archivo
MARGEN = 1.0 * cm
MARGEN_SUPERIOR = 1.5 * cm
MARGEN_INFERIOR = 1.5 * cm
RELLENO = 2.5  # relleno horizontal de cada celda (pt)
HOLGURA = 1.5  # margen de seguridad al medir un texto que no debe partirse
FUENTE, NEGRITA = "Helvetica", "Helvetica-Bold"
TAMANO_MINIMO = 6.0


def _estilo(nombre: str, **opciones: Any) -> ParagraphStyle:
    if "parent" in opciones:  # hereda todo de su estilo padre
        return ParagraphStyle(nombre, **opciones)
    base: dict[str, Any] = {"fontName": FUENTE, "fontSize": 8, "leading": 10, "textColor": PIZARRA}
    return ParagraphStyle(nombre, **(base | opciones))


_TITULO = _estilo(
    "titulo", fontName=NEGRITA, fontSize=15, leading=18, alignment=TA_RIGHT, textColor=PIZARRA
)
_SUBTITULO = _estilo("subtitulo", fontSize=9, leading=11, alignment=TA_RIGHT, textColor=VERDE)
_EMISOR = _estilo("emisor", fontSize=7.5, leading=9.5, textColor=GRIS)
_ETIQUETA = _estilo("etiqueta", fontSize=7.5, leading=9.5, textColor=GRIS)
_DATO = _estilo("dato", fontName=NEGRITA, fontSize=7.5, leading=9.5)
_SECCION = _estilo(
    "seccion",
    fontName=NEGRITA,
    fontSize=10,
    leading=12,
    textColor=VERDE,
    spaceBefore=2,
    spaceAfter=4,
)
_NOTA = _estilo("nota", fontSize=7.5, leading=9.5, textColor=GRIS)
_VACIA = _estilo(
    "vacia", fontName="Helvetica-Oblique", fontSize=8.5, leading=11, textColor=PIZARRA_2
)
_KPI_TITULO = _estilo("kpi_titulo", fontName=NEGRITA, fontSize=6.5, leading=8, textColor=GRIS)
_KPI_DETALLE = _estilo("kpi_detalle", fontSize=7, leading=8.5, textColor=GRIS)


# ----------------------------------------------------------------------------- medidas


def _ancho(contenido: str, fuente: str, tamano: float) -> float:
    return max((stringWidth(linea, fuente, tamano) for linea in contenido.split("\n")), default=0)


def _palabra_mas_larga(contenido: str, fuente: str, tamano: float) -> float:
    return max((stringWidth(p, fuente, tamano) for p in contenido.split()), default=0)


def _textos(seccion: Seccion, columna: Columna) -> list[tuple[str, bool]]:
    """(texto, es_total) de cada celda de la columna."""
    # En las filas, la moneda va en el título de la sección; el símbolo, solo en el total.
    celdas = [(texto(f.get(columna.clave), columna.tipo), False) for f in seccion.filas]
    if seccion.totales:
        valor = seccion.totales.get(columna.clave)
        moneda = seccion.moneda_de(columna, seccion.totales)
        if moneda and f"({SIMBOLOS.get(moneda)})" in columna.titulo:
            moneda = None  # el encabezado ya dice «(S/)»
        celdas.append((texto(valor, columna.tipo, moneda), True))
    return celdas


def _medidas(seccion: Seccion, columna: Columna, tamano: float, tope: float) -> tuple[float, float]:
    """(mínimo, preferido) de una columna: el mínimo nunca parte un dato ni una palabra del
    encabezado; el preferido deja el encabezado en una línea (o el texto largo sin envolver)."""
    extra = 2 * RELLENO + HOLGURA
    celdas = _textos(seccion, columna)
    palabra_titulo = _palabra_mas_larga(columna.titulo, NEGRITA, tamano)
    titulo = _ancho(columna.titulo, NEGRITA, tamano)
    if columna.envolver:
        palabras = [
            _palabra_mas_larga(t, NEGRITA if total else FUENTE, tamano) for t, total in celdas
        ]
        lineas = [_ancho(t, NEGRITA if total else FUENTE, tamano) for t, total in celdas]
        # Una palabra de más de ~19 caracteres (códigos con guiones) puede partirse en un
        # texto largo; los datos que nunca se parten van en columnas que no envuelven.
        minimo = max(palabra_titulo, min(max(palabras, default=0), tamano * 10.5))
        return minimo + extra, max(minimo, min(max([titulo, *lineas]), tope)) + extra
    datos = max((_ancho(t, NEGRITA if total else FUENTE, tamano) for t, total in celdas), default=0)
    return max(datos, palabra_titulo) + extra, max(datos, titulo) + extra


def _repartir(
    columnas: Sequence[Columna], minimos: list[float], preferidos: list[float], disponible: float
) -> list[float]:
    """Reparte el ancho sobrante: primero un mínimo cómodo para los textos largos, luego los
    encabezados de las columnas cortas en una línea, luego los textos largos hasta su parte
    proporcional y al final, lo que quede, a los que aún envuelven."""
    anchos = list(minimos)
    sobra = disponible - sum(anchos)
    envuelven = [i for i, c in enumerate(columnas) if c.envolver]
    cortas = [i for i in range(len(columnas)) if i not in envuelven]
    pesos = {i: float(c.ancho) for i, c in enumerate(columnas)}
    total = sum(pesos.values()) or 1
    cuota = {i: disponible * pesos[i] / total for i in envuelven}
    comodo = {i: min(preferidos[i], cuota[i] * 0.6) for i in envuelven}
    sobra = _llenar(anchos, envuelven, pesos, comodo, sobra)
    una_linea = {i: preferidos[i] for i in cortas}
    sobra = _llenar(anchos, cortas, dict.fromkeys(cortas, 1.0), una_linea, sobra)
    proporcional = {i: min(preferidos[i], cuota[i]) for i in envuelven}
    sobra = _llenar(anchos, envuelven, pesos, proporcional, sobra)
    sobra = _llenar(anchos, envuelven, pesos, {i: preferidos[i] for i in envuelven}, sobra)
    if sobra > 0.01:  # todo cabe sin envolver: el resto, en proporción
        destino = envuelven or list(range(len(columnas)))
        _llenar(anchos, destino, pesos, dict.fromkeys(destino, disponible), sobra)
    return anchos


def _llenar(
    anchos: list[float],
    indices: Sequence[int],
    pesos: dict[int, float],
    topes: dict[int, float],
    sobra: float,
) -> float:
    """Reparte `sobra` entre `indices` en proporción a su peso, sin pasar de su tope."""
    activos = [i for i in indices if anchos[i] < topes[i] - 0.01]
    while sobra > 0.01 and activos:
        peso = sum(pesos[i] for i in activos) or 1
        resto = 0.0
        for i in activos:
            deseado = anchos[i] + sobra * pesos[i] / peso
            anchos[i] = min(topes[i], deseado)
            resto += deseado - anchos[i]
        sobra = resto
        activos = [i for i in activos if anchos[i] < topes[i] - 0.01]
    return sobra


def _anchos(seccion: Seccion, disponible: float, base: float) -> tuple[list[float], float]:
    """Anchos de columna y tamaño de fuente: el mayor tamaño (desde `base`, de medio en medio
    punto) con el que ningún dato ni palabra del encabezado se parte."""
    tope = disponible * 0.4
    tamano = base
    while True:
        medidas = [_medidas(seccion, c, tamano, tope) for c in seccion.columnas]
        minimos = [m for m, _ in medidas]
        if sum(minimos) <= disponible or tamano <= TAMANO_MINIMO:
            break
        tamano -= 0.5
    preferidos = [p for _, p in medidas]
    if sum(minimos) > disponible:  # pragma: no cover - solo con tablas fuera de toda medida
        factor = disponible / sum(minimos)
        return [m * factor for m in minimos], tamano
    return _repartir(seccion.columnas, minimos, preferidos, disponible), tamano


# ----------------------------------------------------------------------------- tablas


def _contenido(valor: str, columna: Columna, estilo: ParagraphStyle) -> Any:
    if columna.envolver:
        return Paragraph(escape(valor).replace("\n", "<br/>"), estilo)
    return valor  # texto simple: una sola línea, nunca se parte


def _tabla(seccion: Seccion, disponible: float, base: float) -> Table:
    anchos, tamano = _anchos(seccion, disponible, base)
    interlineado = tamano * 1.25
    celda = _estilo("celda", fontSize=tamano, leading=interlineado)
    celda_total = _estilo("celda_total", fontName=NEGRITA, fontSize=tamano, leading=interlineado)
    cabecera = _estilo(
        "cabecera",
        fontName=NEGRITA,
        fontSize=tamano,
        leading=interlineado,
        textColor=colors.white,
        splitLongWords=0,
    )
    cabecera_derecha = _estilo("cabecera_derecha", parent=cabecera, alignment=TA_RIGHT)
    grupo_estilo = _estilo("grupo", parent=cabecera, alignment=TA_CENTER)
    columnas = list(seccion.columnas)
    con_grupo = any(c.grupo for c in columnas)
    filas_cabecera = 2 if con_grupo else 1

    datos: list[list[Any]] = []
    estilo: list[Any] = []
    if con_grupo:
        fila_grupo: list[Any] = []
        inicio = 0
        while inicio < len(columnas):
            grupo = columnas[inicio].grupo
            fin = inicio
            while fin + 1 < len(columnas) and grupo and columnas[fin + 1].grupo == grupo:
                fin += 1
            if grupo:
                fila_grupo.append(Paragraph(escape(grupo), grupo_estilo))
                fila_grupo += [""] * (fin - inicio)
                estilo += [
                    ("SPAN", (inicio, 0), (fin, 0)),
                    ("LINEBELOW", (inicio, 0), (fin, 0), 0.8, VERDE),
                ]
            else:
                fila_grupo.append("")
                estilo.append(("SPAN", (inicio, 0), (inicio, 1)))
            inicio = fin + 1
        datos.append(fila_grupo)
    datos.append(
        [
            Paragraph(escape(c.titulo), cabecera_derecha if c.tipo in NUMERICOS else cabecera)
            for c in columnas
        ]
    )
    if con_grupo:  # el título de las columnas sin grupo ocupa las dos filas
        for i, c in enumerate(columnas):
            if not c.grupo:
                datos[0][i] = datos[1][i]

    textos = [_textos(seccion, c) for c in columnas]
    for numero in range(len(seccion.filas)):
        datos.append([_contenido(textos[i][numero][0], c, celda) for i, c in enumerate(columnas)])
    if seccion.totales:
        datos.append([_contenido(textos[i][-1][0], c, celda_total) for i, c in enumerate(columnas)])

    ultima = len(datos) - 1
    ultima_fila = ultima - (1 if seccion.totales else 0)
    estilo += [
        ("BACKGROUND", (0, 0), (-1, filas_cabecera - 1), PIZARRA_2),
        ("VALIGN", (0, 0), (-1, filas_cabecera - 1), "BOTTOM"),
        ("VALIGN", (0, filas_cabecera), (-1, -1), "TOP"),
        ("FONT", (0, filas_cabecera), (-1, -1), FUENTE, tamano, interlineado),
        ("TEXTCOLOR", (0, filas_cabecera), (-1, -1), PIZARRA),
        ("LEFTPADDING", (0, 0), (-1, -1), RELLENO),
        ("RIGHTPADDING", (0, 0), (-1, -1), RELLENO),
        ("TOPPADDING", (0, 0), (-1, -1), 2.2),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 2.2),
        ("LINEABOVE", (0, 0), (-1, 0), 1.2, PIZARRA),
    ]
    estilo += [
        ("ALIGN", (i, filas_cabecera), (i, -1), "RIGHT")
        for i, c in enumerate(columnas)
        if c.tipo in NUMERICOS
    ]
    if ultima_fila >= filas_cabecera:
        estilo += [
            ("ROWBACKGROUNDS", (0, filas_cabecera), (-1, ultima_fila), [colors.white, CEBRA]),
            ("LINEBELOW", (0, filas_cabecera), (-1, ultima_fila), 0.25, FILETE),
        ]
    if seccion.totales:
        estilo += [
            ("BACKGROUND", (0, ultima), (-1, ultima), VERDE_CLARO),
            ("LINEABOVE", (0, ultima), (-1, ultima), 1.4, VERDE),
            ("LINEBELOW", (0, ultima), (-1, ultima), 0.6, VERDE),
            ("FONT", (0, ultima), (-1, ultima), NEGRITA, tamano, interlineado),
        ]
    tabla = Table(datos, colWidths=anchos, repeatRows=filas_cabecera, hAlign="LEFT")
    tabla.setStyle(TableStyle(estilo))
    return tabla


def _nota_vacia(mensaje: str, ancho: float) -> Table:
    tabla = Table([[Paragraph(escape(mensaje), _VACIA)]], colWidths=[ancho], hAlign="LEFT")
    tabla.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), CEBRA),
                ("LINEBEFORE", (0, 0), (0, -1), 2.5, VERDE),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
                ("LEFTPADDING", (0, 0), (-1, -1), 10),
            ]
        )
    )
    return tabla


FILAS_CORTAS = 10  # una tabla de hasta 10 filas no se parte: pasa entera con su título


def _seccion(seccion: Seccion, ancho: float, base: float, *, suelta: bool = True) -> list[Flowable]:
    titulo = Paragraph(escape(seccion.titulo), _SECCION)
    cuerpo: list[Flowable] = []
    if seccion.filas or not seccion.nota_vacia:
        cuerpo.append(_tabla(seccion, ancho, base))
    else:
        cuerpo.append(_nota_vacia(seccion.nota_vacia, ancho))
    if seccion.notas:
        cuerpo.append(Spacer(1, 3))
        cuerpo += [Paragraph(escape(n), _NOTA) for n in seccion.notas]
    if not suelta:  # dentro de una celda (lado a lado)
        return [titulo, *cuerpo]
    if len(seccion.filas) <= FILAS_CORTAS:
        return [KeepTogether([titulo, *cuerpo])]
    # El título nunca queda solo al pie de una página: debe caber con unas filas.
    return [CondPageBreak(2.5 * cm), titulo, *cuerpo]


def _lado_a_lado(secciones: Sequence[Seccion], ancho: float, base: float) -> Table:
    """Dos o tres secciones compactas en columnas, en vez de estirar tablas angostas."""
    separacion = 0.7 * cm
    columna = (ancho - separacion * (len(secciones) - 1)) / len(secciones)
    celdas: list[Any] = []
    anchos: list[float] = []
    for indice, seccion in enumerate(secciones):
        if indice:
            celdas.append("")
            anchos.append(separacion)
        celdas.append(_seccion(seccion, columna, base, suelta=False))
        anchos.append(columna)
    tabla = Table([celdas], colWidths=anchos, hAlign="LEFT")
    tabla.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                ("TOPPADDING", (0, 0), (-1, -1), 0),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 0),
            ]
        )
    )
    return tabla


# ----------------------------------------------------------------------------- membrete


def _logo(ancho: float) -> Flowable:
    if LOGO.exists():
        return Image(str(LOGO), width=ancho, height=ancho * LOGO_PROPORCION, hAlign="LEFT")
    return Paragraph(  # pragma: no cover - el logo se versiona con el código
        "GM INGENIEROS Y CONSULTORES", _estilo("logo", fontName=NEGRITA, fontSize=13)
    )


def _ficha(parametros: Sequence[tuple[str, str]], ancho: float) -> Table:
    etiqueta = min(
        max(stringWidth(e, FUENTE, 7.5) for e, _ in parametros) + 2 * 5 + HOLGURA, ancho * 0.4
    )
    filas = [[Paragraph(escape(e), _ETIQUETA), Paragraph(escape(v), _DATO)] for e, v in parametros]
    tabla = Table(filas, colWidths=[etiqueta, ancho - etiqueta], hAlign="RIGHT")
    tabla.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), CEBRA),
                ("LINEBEFORE", (0, 0), (0, -1), 2.5, VERDE),
                ("LINEBELOW", (0, 0), (-1, -2), 0.25, FILETE),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("TOPPADDING", (0, 0), (-1, -1), 2.2),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 2.2),
                ("LEFTPADDING", (0, 0), (-1, -1), 5),
                ("RIGHTPADDING", (0, 0), (-1, -1), 5),
            ]
        )
    )
    return tabla


def _membrete(reporte: Reporte, ancho: float) -> list[Flowable]:
    izquierda = ancho * (0.42 if reporte.horizontal else 0.40)
    derecha = ancho - izquierda
    marca: list[Flowable] = [
        _logo(min(5.6 * cm, izquierda * 0.9)),
        Spacer(1, 4),
        Paragraph(
            f"{escape(reporte.emisor.razon_social)}<br/>RUC {escape(reporte.emisor.ruc)}", _EMISOR
        ),
    ]
    titulo: list[Flowable] = [Paragraph(escape(reporte.titulo), _TITULO)]
    if reporte.subtitulo:
        titulo.append(Paragraph(escape(reporte.subtitulo), _SUBTITULO))
    if reporte.parametros:
        titulo += [Spacer(1, 5), _ficha(reporte.parametros, min(derecha, 9.5 * cm))]
    cabecera = Table([[marca, titulo]], colWidths=[izquierda, derecha], hAlign="LEFT")
    cabecera.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("ALIGN", (1, 0), (1, 0), "RIGHT"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                ("TOPPADDING", (0, 0), (-1, -1), 0),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 0),
            ]
        )
    )
    return [
        cabecera,
        Spacer(1, 5),
        HRFlowable(width="100%", thickness=1.6, color=VERDE, spaceAfter=7),
    ]


def _indicadores(reporte: Reporte, ancho: float) -> list[Flowable]:
    tarjetas: Sequence[Indicador] = reporte.indicadores
    separacion = 6.0
    tarjeta = (ancho - separacion * (len(tarjetas) - 1)) / len(tarjetas)
    celdas: list[Any] = []
    anchos: list[float] = []
    estilo: list[Any] = [
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 5),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
        ("LEFTPADDING", (0, 0), (-1, -1), 7),
        ("RIGHTPADDING", (0, 0), (-1, -1), 5),
    ]
    for indice, kpi in enumerate(tarjetas):
        columna = len(celdas)
        valor = texto(kpi.valor, kpi.tipo, kpi.moneda) or "—"
        tamano = 13.0
        while tamano > 8 and stringWidth(valor, NEGRITA, tamano) > tarjeta - 14:
            tamano -= 0.5
        cifra = _estilo(
            f"kpi{indice}",
            fontName=NEGRITA,
            fontSize=tamano,
            leading=tamano * 1.25,
            textColor=VERDE if kpi.destacado else PIZARRA,
        )
        contenido = [Paragraph(escape(kpi.titulo.upper()), _KPI_TITULO), Paragraph(valor, cifra)]
        if kpi.detalle:
            contenido.append(Paragraph(escape(kpi.detalle), _KPI_DETALLE))
        celdas.append(contenido)
        anchos.append(tarjeta)
        estilo += [
            ("BACKGROUND", (columna, 0), (columna, 0), VERDE_CLARO if kpi.destacado else CEBRA),
            ("LINEBEFORE", (columna, 0), (columna, 0), 2.5, VERDE if kpi.destacado else PIZARRA_2),
        ]
        if indice < len(tarjetas) - 1:
            celdas.append("")
            anchos.append(separacion)
    tabla = Table([celdas], colWidths=anchos, hAlign="LEFT")
    tabla.setStyle(TableStyle(estilo))
    elementos: list[Flowable] = []
    if reporte.titulo_indicadores:
        elementos.append(Paragraph(escape(reporte.titulo_indicadores), _SECCION))
    return [*elementos, tabla, Spacer(1, 7)]


def _elementos(reporte: Reporte, ancho: float) -> list[Flowable]:
    elementos = _membrete(reporte, ancho)
    if reporte.indicadores:
        elementos += _indicadores(reporte, ancho)
    secciones = list(reporte.secciones)
    indice = 0
    while indice < len(secciones):
        grupo = [secciones[indice]]
        while (
            grupo[0].compacta
            and len(grupo) < 3
            and indice + len(grupo) < len(secciones)
            and secciones[indice + len(grupo)].compacta
        ):
            grupo.append(secciones[indice + len(grupo)])
        if len(grupo) > 1:
            elementos.append(_lado_a_lado(grupo, ancho, reporte.tamano_fuente))
        else:
            elementos += _seccion(grupo[0], ancho, reporte.tamano_fuente)
        indice += len(grupo)
        elementos.append(Spacer(1, 8))
    if reporte.notas:
        notas: list[Flowable] = [
            Paragraph("Notas", _estilo("notas", fontName=NEGRITA, fontSize=8, textColor=GRIS))
        ]
        notas += [Paragraph(f"•&nbsp;&nbsp;{escape(n)}", _NOTA) for n in reporte.notas]
        elementos.append(KeepTogether(notas))
    return elementos


# ----------------------------------------------------------------------------- documento


def _construir(reporte: Reporte, total_paginas: int | None) -> tuple[bytes, int]:
    salida = BytesIO()
    hoja = landscape(A4) if reporte.horizontal else A4
    documento = SimpleDocTemplate(
        salida,
        pagesize=hoja,
        leftMargin=MARGEN,
        rightMargin=MARGEN,
        topMargin=MARGEN_SUPERIOR,
        bottomMargin=MARGEN_INFERIOR,
        title=reporte.titulo,
        author=reporte.generado_por,
        subject=reporte.subtitulo or reporte.titulo,
        creator=f"{reporte.emisor.razon_social} - Sistema de ventas",
    )
    ancho, alto = hoja

    def marco(lienzo: Canvas, _documento: SimpleDocTemplate, *, primera: bool) -> None:
        pagina = lienzo.getPageNumber()
        numeracion = f"Página {pagina} de {total_paginas}" if total_paginas else f"Página {pagina}"
        lienzo.saveState()
        lienzo.setFillColor(VERDE)  # franja de acento superior
        lienzo.rect(0, alto - 5, ancho, 5, stroke=0, fill=1)
        if not primera:  # encabezado corrido de las páginas siguientes
            alto_logo = 0.5 * cm
            if LOGO.exists():
                lienzo.drawImage(
                    str(LOGO),
                    MARGEN,
                    alto - 1.15 * cm,
                    width=alto_logo / LOGO_PROPORCION,
                    height=alto_logo,
                    mask="auto",
                )
            lienzo.setFont(NEGRITA, 8)
            lienzo.setFillColor(PIZARRA_2)
            lienzo.drawRightString(ancho - MARGEN, alto - 1.0 * cm, reporte.titulo)
            lienzo.setStrokeColor(FILETE)
            lienzo.setLineWidth(0.6)
            lienzo.line(MARGEN, alto - 1.3 * cm, ancho - MARGEN, alto - 1.3 * cm)
        lienzo.setStrokeColor(FILETE)
        lienzo.setLineWidth(0.6)
        lienzo.line(MARGEN, 1.05 * cm, ancho - MARGEN, 1.05 * cm)
        lienzo.setFont(FUENTE, 7)
        lienzo.setFillColor(GRIS)
        lienzo.drawString(MARGEN, 0.65 * cm, reporte.pie)
        if reporte.horizontal:  # en vertical no entra junto al pie
            lienzo.drawCentredString(
                ancho / 2, 0.65 * cm, f"{reporte.emisor.razon_social} · RUC {reporte.emisor.ruc}"
            )
        lienzo.setFont(NEGRITA, 7)
        lienzo.drawRightString(ancho - MARGEN, 0.65 * cm, numeracion)
        lienzo.restoreState()

    documento.build(
        _elementos(reporte, documento.width - 12),  # el marco tiene 6 pt de relleno
        onFirstPage=lambda c, d: marco(c, d, primera=True),
        onLaterPages=lambda c, d: marco(c, d, primera=False),
    )
    return salida.getvalue(), documento.page


def a_pdf(reporte: Reporte) -> bytes:
    """Se construye dos veces: la primera solo para conocer el total de páginas."""
    _, paginas = _construir(reporte, None)
    contenido, _ = _construir(reporte, paginas)
    return contenido
