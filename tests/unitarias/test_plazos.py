"""Días hábiles y vencimiento del depósito de la detracción (R.S. 183-2004/SUNAT, art. 16)."""

from datetime import date
from decimal import Decimal

from app.dominio.plazos import (
    dia_habil_del_mes_siguiente,
    dias_habiles_despues,
    es_habil,
    fecha_de_pago_total,
    vencimiento_detraccion,
)

SEMANA_SANTA_2026 = frozenset({date(2026, 4, 2), date(2026, 4, 3)})
SIN_FERIADOS: frozenset[date] = frozenset()


def test_dias_habiles() -> None:
    assert es_habil(date(2026, 11, 23), SIN_FERIADOS)  # lunes
    assert not es_habil(date(2026, 11, 22), SIN_FERIADOS)  # domingo
    assert not es_habil(date(2026, 4, 2), SEMANA_SANTA_2026)  # Jueves Santo


def test_quinto_dia_habil_del_mes_siguiente() -> None:
    # Febrero 2026 empieza en domingo: 2, 3, 4, 5 y 6 son los cinco primeros hábiles.
    assert dia_habil_del_mes_siguiente(date(2026, 1, 15), 5, SIN_FERIADOS) == date(2026, 2, 6)
    # Abril 2026: el 2 y el 3 son feriados (Semana Santa).
    assert dia_habil_del_mes_siguiente(date(2026, 3, 10), 5, SEMANA_SANTA_2026) == date(2026, 4, 9)
    # Diciembre pasa al año siguiente.
    assert dia_habil_del_mes_siguiente(date(2026, 12, 31), 5, SIN_FERIADOS) == date(2027, 1, 7)


def test_dias_habiles_siguientes_no_cuentan_el_dia_inicial() -> None:
    # Pago recibido el domingo 25: lunes 26 a viernes 30.
    assert dias_habiles_despues(date(2026, 1, 25), 5, SIN_FERIADOS) == date(2026, 1, 30)
    # Recibido el miércoles 1 de abril: 6, 7, 8, 9 y 10 (por Semana Santa).
    assert dias_habiles_despues(date(2026, 4, 1), 5, SEMANA_SANTA_2026) == date(2026, 4, 10)


def test_vence_el_quinto_dia_habil_si_no_hay_pagos() -> None:
    vencimiento = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15), primer_pago=None, pago_total=None, feriados=[]
    )

    assert vencimiento.obligado == "CLIENTE"
    assert vencimiento.fecha == date(2026, 2, 6)


def test_un_pago_previo_adelanta_el_vencimiento() -> None:
    vencimiento = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15), primer_pago=date(2026, 1, 20), pago_total=None, feriados=[]
    )

    assert (vencimiento.obligado, vencimiento.fecha) == ("CLIENTE", date(2026, 1, 20))


def test_un_pago_anterior_a_la_emision_avisa_sin_cambiar_el_plazo() -> None:
    adelanto = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15), primer_pago=date(2026, 1, 10), pago_total=None, feriados=[]
    )
    autodetraccion = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15),
        primer_pago=date(2026, 1, 9),
        pago_total=date(2026, 1, 9),
        feriados=[],
    )
    normal = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15), primer_pago=date(2026, 1, 20), pago_total=None, feriados=[]
    )

    assert (adelanto.obligado, adelanto.fecha) == ("CLIENTE", date(2026, 1, 10))
    assert adelanto.aviso is not None
    assert "10/01/2026 es previo a la factura del 15/01/2026" in adelanto.aviso
    assert (autodetraccion.obligado, autodetraccion.fecha) == ("PROVEEDOR", date(2026, 1, 16))
    assert autodetraccion.aviso is not None
    assert "09/01/2026" in autodetraccion.aviso
    assert normal.aviso is None


def test_un_pago_posterior_al_limite_no_lo_cambia() -> None:
    vencimiento = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15), primer_pago=date(2026, 3, 1), pago_total=None, feriados=[]
    )

    assert vencimiento.fecha == date(2026, 2, 6)


def test_pago_del_total_obliga_a_gm_a_autodetraer() -> None:
    vencimiento = vencimiento_detraccion(
        fecha_emision=date(2026, 1, 15),
        primer_pago=date(2026, 1, 25),
        pago_total=date(2026, 1, 25),
        feriados=[],
    )

    assert vencimiento.obligado == "PROVEEDOR"
    assert vencimiento.fecha == date(2026, 1, 30)


def test_fecha_en_que_se_completo_el_pago_total() -> None:
    pagos = [
        (date(2026, 2, 1), Decimal("500.00")),
        (date(2026, 1, 20), Decimal("600.00")),
        (None, Decimal("999.00")),  # sin fecha: no cuenta
    ]

    assert fecha_de_pago_total(pagos, total=Decimal("1180.00"), tolerancia=Decimal("5")) is None
    assert fecha_de_pago_total(pagos, total=Decimal("1100.00"), tolerancia=Decimal("0")) == date(
        2026, 2, 1
    )
    # Con la tolerancia aprobada, 1100 cubre un total de 1104.
    assert fecha_de_pago_total(pagos, total=Decimal("1104.00"), tolerancia=Decimal("5")) == date(
        2026, 2, 1
    )
