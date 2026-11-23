"""Exportación de reportes a Excel y PDF."""

from datetime import date, datetime
from decimal import Decimal
from io import BytesIO

from openpyxl import load_workbook

from app.exportacion.excel import a_excel
from app.exportacion.pdf import a_pdf
from app.exportacion.tabla import Columna, Reporte, Seccion, Valor, texto

COLUMNAS = [
    Columna("numero", "N°", "entero", 5),
    Columna("cliente", "Cliente", ancho=40),
    Columna("fecha", "Fecha", "fecha", 11),
    Columna("monto", "Monto", "dinero", 14),
    Columna("porcentaje", "Participación", "porcentaje", 10),
    Columna("tipo_cambio", "Tipo de cambio", "tipo_cambio", 10),
]


def _reporte(filas: int = 3, secciones: int = 1) -> Reporte:
    datos: list[dict[str, Valor]] = [
        {
            "numero": i,
            "cliente": f"Cliente «{i}» & Cía. <S.A.C.>",
            "fecha": date(2026, 1, 1 + i % 28),
            "monto": Decimal("1234.50") * i,
            "porcentaje": Decimal("60.00"),
            "tipo_cambio": Decimal("3.7500"),
        }
        for i in range(1, filas + 1)
    ]
    return Reporte(
        titulo="Reporte de prueba",
        nombre_archivo="prueba",
        encabezado=["GM INGENIEROS Y CONSULTORES S.A.C. - RUC 20555841095"],
        secciones=[
            Seccion(
                f"Sección {n}" if n else "Detalle: [principal]",
                COLUMNAS,
                datos,
                {"cliente": "TOTAL", "monto": Decimal("1.00")},
            )
            for n in range(secciones)
        ],
        generado_por="usuario1",
        generado_en=datetime(2026, 11, 22, 20, 30),
        notas=["Nota al pie."],
    )


def test_texto_para_mostrar() -> None:
    assert texto(Decimal("1234567.5"), "dinero") == "1,234,567.50"
    assert texto(date(2026, 3, 5), "fecha") == "05/03/2026"
    assert texto(Decimal("60"), "porcentaje") == "60.00 %"
    assert texto(Decimal("3.755"), "tipo_cambio") == "3.7550"
    assert texto(None, "dinero") == ""
    assert texto(7, "entero") == "7"
    assert _reporte().pie == "Generado el 22/11/2026 15:30 (hora de Perú) por usuario1"


def test_excel_con_formatos_y_hojas_por_seccion() -> None:
    libro = load_workbook(BytesIO(a_excel(_reporte(secciones=2))))

    assert libro.sheetnames == ["Detalle   principal", "Sección 1"]
    hoja = libro.worksheets[0]
    assert hoja["A1"].value == "Reporte de prueba"
    cabecera = next(f[0].row for f in hoja.iter_rows() if f[0].value == "N°")
    assert cabecera is not None
    assert hoja.freeze_panes == f"A{cabecera + 1}"
    primera = hoja.cell(row=cabecera + 1, column=4)
    assert (primera.value, primera.number_format) == (1234.5, "#,##0.00")
    assert hoja.cell(row=cabecera + 1, column=3).number_format == "dd/mm/yyyy"
    total = hoja.cell(row=cabecera + 4, column=2)
    assert (total.value, total.font.bold) == ("TOTAL", True)
    assert libro.properties.creator == "usuario1"


def test_excel_nunca_escribe_formulas() -> None:
    reporte = _reporte()
    peligrosa = Seccion("Datos", COLUMNAS, [{"cliente": '=HYPERLINK("http://x","clic")'}])
    libro = load_workbook(
        BytesIO(a_excel(Reporte(**{**reporte.__dict__, "secciones": [peligrosa]})))
    )

    celda = next(
        c
        for fila in libro.worksheets[0].iter_rows()
        for c in fila
        if isinstance(c.value, str) and c.value.startswith("=")
    )
    assert celda.data_type == "s"


def test_pdf_con_varias_paginas() -> None:
    contenido = a_pdf(_reporte(filas=120, secciones=2))

    assert contenido.startswith(b"%PDF-")
    assert contenido.count(b"/Type /Page") - contenido.count(b"/Type /Pages") >= 3


def test_pdf_de_una_seccion_vacia() -> None:
    reporte = _reporte()
    vacio = Reporte(**{**reporte.__dict__, "secciones": [Seccion("Sin datos", COLUMNAS, [])]})

    assert a_pdf(vacio).startswith(b"%PDF-")
    assert load_workbook(BytesIO(a_excel(vacio))).worksheets[0].auto_filter.ref is None
