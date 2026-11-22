"""Cálculos de facturación: importes, IGV, detracción, neto pendiente, cuotas y notas."""

from datetime import date
from decimal import Decimal

import pytest

from app.core.errores import ReglaNegocio
from app.dominio.facturacion import (
    ANULAN_TOTALMENTE,
    Cuota,
    Linea,
    TipoNotaCredito,
    calcular_detraccion,
    calcular_totales,
    efecto_nota,
    neto_pendiente,
    redondear,
    validar_cuotas,
)

D = Decimal
IGV = D("18.00")


def test_redondeo_mitad_hacia_arriba_como_mysql() -> None:
    assert redondear(D("0.125")) == D("0.13")  # el redondeo bancario daría 0.12
    assert redondear(D("141.6"), D("1")) == D("142")
    assert redondear(D("2.5"), D("1")) == D("3")


def test_totales_de_una_factura() -> None:
    totales = calcular_totales([Linea(D("1"), D("10000")), Linea(D("2"), D("2500"))], IGV)

    assert totales.valor_venta == D("15000.00")
    assert totales.igv == D("2700.00")
    assert totales.total == D("17700.00")


def test_importe_de_linea_a_dos_decimales() -> None:
    assert Linea(D("3"), D("33.333333")).importe == D("100.00")
    assert Linea(D("0.5"), D("0.25")).importe == D("0.13")


def _detraccion(total: str, **cambios: object):  # type: ignore[no-untyped-def]
    datos: dict[str, object] = {
        "total": D(total),
        "moneda": "PEN",
        "tipo_cambio": None,
        "sujeta": True,
        "porcentaje": D("12.00"),
        "monto_minimo_soles": D("700"),
        **cambios,
    }
    return calcular_detraccion(**datos)  # type: ignore[arg-type]


def test_detraccion_en_soles_redondeada_a_soles_enteros() -> None:
    detraccion = _detraccion("17700.00")

    assert detraccion.aplica
    assert detraccion.monto_soles == D("2124")
    assert neto_pendiente(D("17700.00"), detraccion) == D("15576.00")


def test_detraccion_solo_si_supera_el_monto_minimo() -> None:
    assert not _detraccion("700.00").aplica
    assert _detraccion("700.01").aplica
    assert _detraccion("700.01").monto_soles == D("84")


def test_operacion_no_sujeta_no_tiene_detraccion() -> None:
    detraccion = _detraccion("50000.00", sujeta=False)

    assert not detraccion.aplica
    assert detraccion.monto_soles is None
    assert neto_pendiente(D("50000.00"), detraccion) == D("50000.00")


def test_detraccion_de_factura_en_dolares_se_calcula_en_soles() -> None:
    detraccion = _detraccion("1180.00", moneda="USD", tipo_cambio=D("3.7500"))

    # 1180 x 3.75 = 4425.00 soles; 12 % = 531 soles = 141.60 dólares.
    assert detraccion.monto_soles == D("531")
    assert detraccion.monto_en_moneda == D("141.60")
    assert neto_pendiente(D("1180.00"), detraccion) == D("1038.40")


def test_el_umbral_en_dolares_se_compara_en_soles() -> None:
    # 180 dólares x 3.75 = 675 soles: no supera S/ 700.
    assert not _detraccion("180.00", moneda="USD", tipo_cambio=D("3.75")).aplica


def test_moneda_extranjera_sin_tipo_de_cambio() -> None:
    with pytest.raises(ReglaNegocio) as error:
        _detraccion("1180.00", moneda="USD", tipo_cambio=None)

    assert error.value.codigo == "TIPO_CAMBIO_REQUERIDO"


def test_sin_tasa_vigente_no_se_puede_calcular() -> None:
    with pytest.raises(ReglaNegocio) as error:
        _detraccion("17700.00", porcentaje=None)

    assert error.value.codigo == "TASA_NO_VIGENTE"


# ----------------------------------------------------------------------------- cuotas

EMISION = date(2026, 11, 23)


def _cuotas(*datos: tuple[int, str, str]) -> list[Cuota]:
    return [Cuota(numero=n, vencimiento=date.fromisoformat(v), monto=D(m)) for n, v, m in datos]


def test_cuotas_validas() -> None:
    validar_cuotas(
        _cuotas((1, "2026-12-23", "7788.00"), (2, "2027-01-22", "7788.00")),
        condicion_pago="CREDITO",
        fecha_emision=EMISION,
        neto=D("15576.00"),
    )


@pytest.mark.parametrize(
    ("condicion", "cuotas", "codigo"),
    [
        ("CREDITO", [], "CUOTAS_REQUERIDAS"),
        ("CONTADO", [(1, "2026-12-23", "15576.00")], "CUOTAS_EN_CONTADO"),
        ("CREDITO", [(1, "2026-12-23", "15000.00")], "CUOTAS_NO_CUADRAN"),
        ("CREDITO", [(1, "2026-11-23", "15576.00")], "CUOTAS_INVALIDAS"),
        ("CREDITO", [(2, "2026-12-23", "15576.00")], "CUOTAS_INVALIDAS"),
        (
            "CREDITO",
            [(1, "2027-01-22", "7788.00"), (2, "2026-12-23", "7788.00")],
            "CUOTAS_INVALIDAS",
        ),
    ],
    ids=[
        "sin-cuotas",
        "contado-con-cuotas",
        "no-cuadran",
        "vence-el-dia",
        "no-empieza-en-1",
        "desordenadas",
    ],
)
def test_cuotas_rechazadas(condicion: str, cuotas: list[tuple[int, str, str]], codigo: str) -> None:
    with pytest.raises(ReglaNegocio) as error:
        validar_cuotas(
            _cuotas(*cuotas), condicion_pago=condicion, fecha_emision=EMISION, neto=D("15576.00")
        )

    assert error.value.codigo == codigo


def test_contado_sin_cuotas() -> None:
    validar_cuotas([], condicion_pago="CONTADO", fecha_emision=EMISION, neto=D("590.00"))


# ----------------------------------------------------------------------------- notas


def test_efecto_de_cada_tipo_de_nota() -> None:
    assert efecto_nota(TipoNotaCredito.ANULACION_OPERACION) == ("ANULACION", True)
    assert efecto_nota(TipoNotaCredito.CORRECCION_DESCRIPCION) == ("CORRECCION", False)
    assert efecto_nota(TipoNotaCredito.DESCUENTO_GLOBAL) == ("DESCUENTO", True)
    assert {t.value for t in ANULAN_TOTALMENTE} == {"01", "02", "06"}
    assert all(efecto_nota(t) for t in TipoNotaCredito)
