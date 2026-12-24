"""Exportación de reportes a Excel y PDF."""

import base64
import re
import zlib
from dataclasses import replace
from datetime import date, datetime
from decimal import Decimal
from io import BytesIO

import pytest
from openpyxl import load_workbook
from reportlab.pdfbase.pdfmetrics import stringWidth

from app.api.v1.reportes import descarga
from app.exportacion.excel import a_excel
from app.exportacion.pdf import _anchos, a_pdf
from app.exportacion.tabla import (
    Columna,
    Emisor,
    Indicador,
    Reporte,
    Seccion,
    Valor,
    ascii_de,
    monto,
    nombre_de_archivo,
    texto,
)

COLUMNAS = [
    Columna("numero", "N.º", "entero", 5),
    Columna("cliente", "Cliente", ancho=40, envolver=True),
    Columna("ruc", "RUC", ancho=11),
    Columna("fecha", "Fecha", "fecha", 11),
    Columna("monto", "Monto", "dinero", 14),
    Columna("porcentaje", "Participación", "porcentaje", 10),
    Columna("tipo_cambio", "Tipo de cambio", "tipo_cambio", 10),
]


def _filas(cantidad: int) -> list[dict[str, Valor]]:
    return [
        {
            "numero": i,
            "cliente": f"Cliente «{i}» & Cía. <S.A.C.> con una razón social bastante larga",
            "ruc": "20555841095",
            "fecha": date(2026, 1, 1 + i % 28),
            "monto": Decimal("1234.50") * i,
            "porcentaje": Decimal("60.00"),
            "tipo_cambio": Decimal("3.7500"),
        }
        for i in range(1, cantidad + 1)
    ]


def _reporte(filas: int = 3, secciones: int = 1, **opciones: object) -> Reporte:
    base = Reporte(
        titulo="Reporte de prueba",
        nombre_archivo="prueba",
        secciones=[
            Seccion(
                f"Sección {n}" if n else "Detalle: [principal]",
                COLUMNAS,
                _filas(filas),
                {"cliente": "TOTAL", "monto": Decimal("1.00")},
                moneda="PEN" if n == 0 else "USD",
                notas=[f"Nota de la sección {n}."],
            )
            for n in range(secciones)
        ],
        generado_por="Eleazar Tamara",
        generado_en=datetime(2026, 11, 22, 20, 30),
        subtitulo="Subtítulo",
        parametros=[("Saldos al", "22/11/2026"), ("Agrupación", "Por cliente")],
        indicadores=[
            Indicador("Total", Decimal("1234.50"), moneda="PEN", destacado=True),
            Indicador("Clientes", 3, "entero", detalle="con saldo"),
        ],
        notas=["Nota del reporte."],
    )
    return replace(base, **opciones)  # type: ignore[arg-type]


def _textos(hoja: object) -> list[object]:
    return [c.value for fila in hoja.iter_rows() for c in fila]  # type: ignore[attr-defined]


def _texto_pdf(contenido: bytes) -> bytes:
    """Contenido de las páginas (reportlab las guarda en ASCII85 + Flate)."""
    flujos = re.findall(
        rb"/ASCII85Decode /FlateDecode \] /Length \d+\s*>>\s*stream\r?\n(.*?)endstream",
        contenido,
        re.S,
    )
    return b"".join(zlib.decompress(base64.a85decode(f.strip(), adobe=True)) for f in flujos)


def test_texto_para_mostrar() -> None:
    assert texto(Decimal("1234567.5"), "dinero") == "1,234,567.50"
    assert texto(Decimal("1234567.5"), "dinero", "PEN") == "S/ 1,234,567.50"
    assert monto(10, "USD") == "USD 10.00"
    assert texto(date(2026, 3, 5), "fecha") == "05/03/2026"
    assert texto(Decimal("60"), "porcentaje") == "60.00 %"
    assert texto(Decimal("3.755"), "tipo_cambio") == "3.7550"
    assert texto(None, "dinero") == ""
    assert texto(12345, "entero") == "12,345"
    assert _reporte().pie == "Generado el 22/11/2026 15:30 (hora de Perú) por Eleazar Tamara"


@pytest.mark.parametrize(
    ("nombre", "esperado"),
    [
        (
            'Estado de cuenta - A/B: "C" * ? <D> | E (PEN) - 01-01-2026 al 31-03-2026',
            "Estado de cuenta - A B C D E (PEN) - 01-01-2026 al 31-03-2026",
        ),
        ("Cuentas por cobrar - 24-12-2026", "Cuentas por cobrar - 24-12-2026"),
        ("Cía. 100% S.A.C.", "Cía. 100 S.A.C"),
        ("a;b\r\nc", "a b c"),
        (" ... ", "reporte"),
    ],
)
def test_nombre_de_archivo_valido_en_todo_sistema(nombre: str, esperado: str) -> None:
    assert nombre_de_archivo(nombre) == esperado
    assert len(nombre_de_archivo("x" * 400)) == 180


def test_descarga_con_nombre_natural() -> None:
    cabecera = descarga("Estado de cuenta - Ñandú Cía. (PEN)", "pdf")

    # filename* primero (el frontend toma el primer nombre) y filename en ASCII.
    assert cabecera == (
        "attachment; filename*=UTF-8''Estado%20de%20cuenta%20-%20%C3%91and%C3%BA%20C%C3%ADa.%20"
        '%28PEN%29.pdf; filename="Estado de cuenta - Nandu Cia. (PEN).pdf"'
    )
    assert ascii_de("Resumen gerencial 2026") == "Resumen gerencial 2026"
    assert "_" not in descarga("Cuentas por cobrar - 24-12-2026", "xlsx")


def test_excel_con_formatos_de_moneda_y_hojas_por_seccion() -> None:
    libro = load_workbook(BytesIO(a_excel(_reporte(secciones=2))))

    assert libro.sheetnames == ["Detalle   principal", "Sección 1"]
    assert libro.properties.creator == "Eleazar Tamara"
    hoja = libro.worksheets[0]
    assert hoja["A1"].value == "Reporte de prueba"
    combinado = next(str(r) for r in hoja.merged_cells.ranges if str(r).startswith("A1:"))
    assert combinado == "A1:G1"  # el título ocupa el ancho de la tabla
    textos = _textos(hoja)
    assert "Saldos al: 22/11/2026" in textos and "Total: S/ 1,234.50" in textos
    cabecera = next(f[0].row for f in hoja.iter_rows() if f[0].value == "N.º")
    assert hoja.freeze_panes == f"A{cabecera + 1}"
    assert hoja.auto_filter.ref == f"A{cabecera}:G{cabecera + 3}"
    primera = hoja.cell(row=cabecera + 1, column=5)
    assert (primera.value, primera.number_format) == (1234.5, '"S/ "#,##0.00')
    assert hoja.cell(row=cabecera + 1, column=1).number_format == "#,##0"
    assert hoja.cell(row=cabecera + 1, column=4).number_format == "dd/mm/yyyy"
    assert hoja.cell(row=cabecera + 1, column=3).value == "20555841095"
    assert hoja.cell(row=cabecera + 1, column=2).alignment.wrap_text
    total = hoja.cell(row=cabecera + 4, column=2)
    assert (total.value, total.font.bold) == ("TOTAL", True)
    # Ancho = encabezado o dato más largo, con espacio para el botón del autofiltro.
    assert hoja.column_dimensions["G"].width >= len("Tipo de cambio") + 5
    configuracion = hoja.page_setup
    assert (configuracion.orientation, configuracion.fitToWidth, configuracion.fitToHeight) == (
        "landscape",
        1,
        0,
    )
    propiedades = hoja.sheet_properties.pageSetUpPr
    assert propiedades is not None and propiedades.fitToPage
    assert hoja.print_title_rows == f"${cabecera}:${cabecera}"
    assert not hoja.sheet_view.showGridLines

    # Cada hoja trae solo las notas de su sección (y las del reporte).
    assert "Nota de la sección 0." in textos and "Nota de la sección 1." not in textos
    dolares = libro.worksheets[1]
    assert "Nota de la sección 0." not in _textos(dolares)
    cabecera_usd = next(f[0].row for f in dolares.iter_rows() if f[0].value == "N.º")
    assert dolares.cell(row=cabecera_usd + 1, column=5).number_format == '"USD "#,##0.00'
    assert "Total: S/ 1,234.50" not in _textos(dolares)  # indicadores solo en la primera hoja


def test_excel_angosto_ensancha_el_titulo_y_agrupa_columnas() -> None:
    columnas = [
        Columna("banco", "Banco", ancho=8),
        Columna("a", "1 a 30", "dinero", 8, grupo="Saldo por días de atraso"),
        Columna("b", "31 a 60", "dinero", 8, grupo="Saldo por días de atraso"),
    ]
    reporte = _reporte(secciones=0, indicadores=(), horizontal=False)
    seccion = Seccion("Bancos", columnas, [{"banco": "BCP", "a": Decimal(1), "b": Decimal(2)}])
    hoja = load_workbook(BytesIO(a_excel(replace(reporte, secciones=[seccion])))).worksheets[0]

    rangos = {str(r) for r in hoja.merged_cells.ranges}
    titulo = next(r for r in rangos if r.startswith("A1:"))
    assert titulo != "A1:C1"  # una tabla angosta no parte el título en varias líneas
    grupo = next(
        c for fila in hoja.iter_rows() for c in fila if c.value == "Saldo por días de atraso"
    )
    assert f"B{grupo.row}:C{grupo.row}" in rangos
    assert hoja.page_setup.orientation == "portrait"


def test_excel_nunca_escribe_formulas() -> None:
    peligrosa = Seccion("Datos", COLUMNAS, [{"cliente": '=HYPERLINK("http://x","clic")'}])
    libro = load_workbook(BytesIO(a_excel(replace(_reporte(), secciones=[peligrosa]))))

    celda = next(
        c
        for fila in libro.worksheets[0].iter_rows()
        for c in fila
        if isinstance(c.value, str) and c.value.startswith("=")
    )
    assert celda.data_type == "s"


def test_seccion_vacia_con_nota_en_lugar_de_tabla() -> None:
    vacia = Seccion("Pendientes", COLUMNAS, [], nota_vacia="No registra comprobantes pendientes.")
    reporte = replace(_reporte(), secciones=[vacia])

    hoja = load_workbook(BytesIO(a_excel(reporte))).worksheets[0]
    assert hoja.auto_filter.ref is None and hoja.freeze_panes is None
    assert hoja.print_title_rows is None
    textos = _textos(hoja)
    assert "No registra comprobantes pendientes." in textos and "N.º" not in textos
    assert a_pdf(reporte).startswith(b"%PDF-")


def test_pdf_con_varias_paginas_y_pie() -> None:
    contenido = a_pdf(_reporte(filas=120, secciones=2))

    assert contenido.startswith(b"%PDF-")
    paginas = contenido.count(b"/Type /Page") - contenido.count(b"/Type /Pages")
    assert paginas >= 3
    assert f"de {paginas}".encode() in _texto_pdf(contenido)  # «Página X de Y» con el total real
    assert b"Eleazar Tamara" in _texto_pdf(contenido)


def test_pdf_vertical_con_secciones_compactas_lado_a_lado() -> None:
    compacta = [Columna("nombre", "Banco", ancho=10), Columna("monto", "Cobrado", "dinero", 8)]
    secciones = [
        Seccion(f"Compacta {n}", compacta, [{"nombre": "BCP", "monto": Decimal(5)}], compacta=True)
        for n in range(3)
    ]
    reporte = replace(
        _reporte(),
        secciones=[*secciones, Seccion("Vacía", COLUMNAS, [])],
        horizontal=False,
        emisor=Emisor("OTRA EMPRESA S.A.C.", "20100000001"),
    )

    contenido = a_pdf(reporte)
    assert contenido.startswith(b"%PDF-") and b"20100000001" in _texto_pdf(contenido)


def test_pdf_nunca_parte_identificadores_ni_encabezados() -> None:
    seccion = Seccion("Detalle", COLUMNAS, _filas(5), moneda="PEN")

    anchos, tamano = _anchos(seccion, 500, 8.0)
    assert tamano >= 7.0
    assert sum(anchos) <= 500.01
    # El RUC (11 dígitos), la fecha y los encabezados caben en una sola línea.
    assert anchos[2] >= stringWidth("20555841095", "Helvetica", tamano)
    assert anchos[3] >= stringWidth("31/12/2026", "Helvetica", tamano)
    assert anchos[5] >= stringWidth("Participación", "Helvetica-Bold", tamano)
