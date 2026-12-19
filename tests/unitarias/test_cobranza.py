"""Reglas de cobranza: saldo, detracción a cargo, tope de pago, ajustes, monedas y avisos."""

from datetime import date
from decimal import Decimal

import pytest

from app.core.errores import ReglaNegocio
from app.dominio.cobranza import (
    SIN_DETRACCION,
    Ajuste,
    DetraccionFactura,
    EstadoCobranza,
    MovimientosFactura,
    Naturaleza,
    NivelAprobacion,
    ajuste_para,
    aviso_pago_anterior,
    calcular_saldo,
    monto_consumido,
    nivel_de_aprobacion,
    normalizar_operacion,
    validar_vigencia_ajuste,
)

D = Decimal
TOLERANCIA = D("5.00")
POR_DEPOSITAR = DetraccionFactura(monto=D("142.00"), depositado_por=None, monto_depositado=None)


def _factura(
    *,
    pagado: str = "0",
    detraccion: DetraccionFactura = POR_DEPOSITAR,
    creditos: str = "0",
    faltante: str = "0",
    excedente: str = "0",
    anulada: bool = False,
) -> MovimientosFactura:
    return MovimientosFactura(
        total=D("1180.00"),
        creditos=D(creditos),
        detraccion=detraccion,
        pagado=D(pagado),
        ajustes_faltante=D(faltante),
        ajustes_excedente=D(excedente),
        anulada=anulada,
    )


def _saldo(**datos: object) -> tuple[str | None, Decimal, Decimal, EstadoCobranza]:
    resultado = calcular_saldo(_factura(**datos), tolerancia=TOLERANCIA)  # type: ignore[arg-type]
    return (
        resultado.detraccion_a_cargo,
        resultado.importe_neto,
        resultado.saldo,
        resultado.estado,
    )


# ----------------------------------------------------------------------------- saldo


def test_sin_pago_el_cliente_debe_el_neto() -> None:
    assert _saldo() == ("CLIENTE", D("1038.00"), D("1038.00"), EstadoCobranza.SIN_PAGO)


def test_pago_del_neto_cancela_la_factura() -> None:
    assert _saldo(pagado="1038.00")[2:] == (D("0.00"), EstadoCobranza.PAGADA)


def test_pago_del_total_es_autodetraccion() -> None:
    assert _saldo(pagado="1180.00") == (
        "PROVEEDOR",
        D("1180.00"),
        D("0.00"),
        EstadoCobranza.PAGADA,
    )


def test_pago_total_menos_comision_queda_como_faltante() -> None:
    assert _saldo(pagado="1173.00") == (
        "PROVEEDOR",
        D("1180.00"),
        D("7.00"),
        EstadoCobranza.PARCIAL,
    )


def test_pago_del_neto_mas_poco_queda_como_excedente() -> None:
    assert _saldo(pagado="1044.00") == (
        "CLIENTE",
        D("1038.00"),
        D("-6.00"),
        EstadoCobranza.SOBREPAGADA,
    )


def test_detraccion_depositada_por_el_cliente_descuenta_lo_depositado() -> None:
    depositada = DetraccionFactura(
        monto=D("142.00"), depositado_por="CLIENTE", monto_depositado=D("140.00")
    )
    # Aunque pague el total, la detracción ya la depositó el cliente: pagó de más.
    assert _saldo(detraccion=depositada, pagado="1180.00") == (
        "CLIENTE",
        D("1040.00"),
        D("-140.00"),
        EstadoCobranza.SOBREPAGADA,
    )


def test_autodetraccion_registrada_exige_el_total() -> None:
    de_gm = DetraccionFactura(
        monto=D("142.00"), depositado_por="PROVEEDOR", monto_depositado=D("142.00")
    )
    assert _saldo(detraccion=de_gm, pagado="1038.00") == (
        "PROVEEDOR",
        D("1180.00"),
        D("142.00"),
        EstadoCobranza.PARCIAL,
    )


def test_sin_detraccion_y_con_nota_de_credito() -> None:
    assert _saldo(detraccion=SIN_DETRACCION, creditos="180.00", pagado="500.00") == (
        None,
        D("1000.00"),
        D("500.00"),
        EstadoCobranza.PARCIAL,
    )


def test_ajustes_cierran_la_diferencia() -> None:
    assert _saldo(pagado="1037.60", faltante="0.40")[2:] == (D("0.00"), EstadoCobranza.PAGADA)
    assert _saldo(pagado="1038.30", excedente="0.30")[2:] == (D("0.00"), EstadoCobranza.PAGADA)
    assert _saldo(faltante="1.00")[3] == EstadoCobranza.PARCIAL


def test_factura_anulada_con_pagos() -> None:
    resultado = calcular_saldo(_factura(pagado="300.00", anulada=True), tolerancia=TOLERANCIA)

    assert (resultado.estado, resultado.saldo, resultado.tope_pago) == (
        EstadoCobranza.ANULADA,
        D("-300.00"),
        D("0.00"),
    )


def test_tope_de_pago() -> None:
    def tope(**datos: object) -> Decimal:
        return calcular_saldo(_factura(**datos), tolerancia=TOLERANCIA).tope_pago  # type: ignore[arg-type]

    depositada = DetraccionFactura(
        monto=D("142.00"), depositado_por="CLIENTE", monto_depositado=D("142.00")
    )
    assert tope() == D("1185.00")  # sin depositar: puede pagar el total
    assert tope(detraccion=depositada) == D("1043.00")  # el neto más la tolerancia
    assert tope(detraccion=depositada, pagado="1043.00") == D("0.00")
    assert tope(pagado="1185.00") == D("0.00")


# ----------------------------------------------------------------------------- ajustes


def test_ajuste_para_la_diferencia() -> None:
    assert ajuste_para(D("0.40")) == Ajuste(naturaleza=Naturaleza.FALTANTE, monto=D("0.40"))
    assert ajuste_para(D("-0.30")) == Ajuste(naturaleza=Naturaleza.EXCEDENTE, monto=D("0.30"))
    assert ajuste_para(D("10.00"), D("4.00")).monto == D("4.00")


@pytest.mark.parametrize(
    ("saldo", "monto", "codigo"),
    [
        ("0.00", None, "SIN_DIFERENCIA"),
        ("1.00", "1.01", "AJUSTE_EXCEDE_SALDO"),
        ("-1.00", "2.00", "AJUSTE_EXCEDE_SALDO"),
        ("1.00", "0", "AJUSTE_INVALIDO"),
    ],
)
def test_ajustes_invalidos(saldo: str, monto: str | None, codigo: str) -> None:
    with pytest.raises(ReglaNegocio) as error:
        ajuste_para(D(saldo), D(monto) if monto is not None else None)
    assert error.value.codigo == codigo


def test_vigencia_del_ajuste_al_aprobar() -> None:
    validar_vigencia_ajuste(D("3.00"), Ajuste(naturaleza=Naturaleza.FALTANTE, monto=D("3.00")))
    for saldo in ("2.00", "0.00", "-3.00"):
        with pytest.raises(ReglaNegocio) as error:
            validar_vigencia_ajuste(
                D(saldo), Ajuste(naturaleza=Naturaleza.FALTANTE, monto=D("3.00"))
            )
        assert error.value.codigo == "AJUSTE_DESACTUALIZADO"


def test_nivel_de_aprobacion_acumulado() -> None:
    def nivel(aprobados: str, monto: str) -> NivelAprobacion:
        return nivel_de_aprobacion(aprobados=D(aprobados), monto=D(monto), tolerancia=TOLERANCIA)

    assert nivel("0", "5.00") == NivelAprobacion.CONTABILIDAD
    assert nivel("0", "5.01") == NivelAprobacion.GERENCIA
    assert nivel("3.00", "2.00") == NivelAprobacion.CONTABILIDAD
    assert nivel("3.00", "2.01") == NivelAprobacion.GERENCIA  # no se fracciona un ajuste mayor


# ----------------------------------------------------------------------------- monedas


def test_monto_consumido_del_deposito() -> None:
    def consumo(monto: str, factura: str, deposito: str, tc: str | None = None) -> Decimal:
        return monto_consumido(
            D(monto),
            moneda_factura=factura,
            moneda_deposito=deposito,
            tipo_cambio=D(tc) if tc else None,
        )

    assert consumo("100.00", "PEN", "PEN") == D("100.00")
    assert consumo("100.00", "USD", "PEN", "3.755") == D("375.50")
    assert consumo("375.50", "PEN", "USD", "3.755") == D("100.00")


@pytest.mark.parametrize(
    ("factura", "deposito", "tc", "codigo"),
    [
        ("PEN", "PEN", "3.75", "TIPO_CAMBIO_INNECESARIO"),
        ("USD", "PEN", None, "TIPO_CAMBIO_REQUERIDO"),
    ],
)
def test_tipo_de_cambio(factura: str, deposito: str, tc: str | None, codigo: str) -> None:
    with pytest.raises(ReglaNegocio) as error:
        monto_consumido(
            D("1.00"),
            moneda_factura=factura,
            moneda_deposito=deposito,
            tipo_cambio=D(tc) if tc else None,
        )
    assert error.value.codigo == codigo


def test_normalizar_numero_de_operacion() -> None:
    assert normalizar_operacion("00123-456 ") == "123456"
    assert normalizar_operacion("op 0009") == "OP0009"
    assert normalizar_operacion("000") is None
    assert normalizar_operacion(None) is None


def test_aviso_de_pago_anterior_a_la_emision() -> None:
    aviso = aviso_pago_anterior(date(2026, 1, 10), date(2026, 1, 15))

    assert aviso == (
        "Pago anterior a la emisión: el abono del 10/01/2026 es previo a la factura del "
        "15/01/2026. Si no es un adelanto, corrija la fecha del depósito."
    )
    assert aviso_pago_anterior(date(2026, 1, 15), date(2026, 1, 15)) is None  # el mismo día
    assert aviso_pago_anterior(date(2026, 2, 1), date(2026, 1, 15)) is None
    assert aviso_pago_anterior(None, date(2026, 1, 15)) is None
