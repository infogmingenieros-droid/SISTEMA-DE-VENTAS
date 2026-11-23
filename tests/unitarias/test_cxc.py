"""Antigüedad de la deuda: tramos, saldo pendiente por vencimiento y totales."""

from datetime import date
from decimal import Decimal

import pytest

from app.dominio.cxc import TRAMOS, Obligacion, antiguedad, pendientes, sumar, tramo_de

D = Decimal
EMISION = date(2026, 1, 15)


@pytest.mark.parametrize(
    ("dias", "codigo"),
    [
        (-10, "POR_VENCER"),
        (0, "POR_VENCER"),
        (1, "DE_1_A_30"),
        (30, "DE_1_A_30"),
        (31, "DE_31_A_60"),
        (90, "DE_61_A_90"),
        (91, "DE_91_A_180"),
        (360, "DE_181_A_360"),
        (361, "MAS_DE_360"),
        (4000, "MAS_DE_360"),
    ],
)
def test_tramo_segun_dias_de_atraso(dias: int, codigo: str) -> None:
    assert tramo_de(dias).codigo == codigo


def test_al_contado_vence_en_la_emision() -> None:
    assert pendientes(D("500.00"), [], EMISION) == [Obligacion(EMISION, D("500.00"))]
    assert pendientes(D("0.00"), [], EMISION) == []
    assert pendientes(D("-3.00"), [Obligacion(date(2026, 3, 1), D("10"))], EMISION) == []


def test_los_pagos_cubren_primero_las_cuotas_antiguas() -> None:
    cuotas = [
        Obligacion(date(2026, 2, 15), D("400.00")),
        Obligacion(date(2026, 3, 15), D("400.00")),
        Obligacion(date(2026, 4, 15), D("238.00")),
    ]

    # Se pagaron 500: quedan 300 de la segunda cuota y toda la tercera.
    assert pendientes(D("538.00"), cuotas, EMISION) == [
        Obligacion(date(2026, 3, 15), D("300.00")),
        Obligacion(date(2026, 4, 15), D("238.00")),
    ]


def test_el_exceso_sobre_el_cronograma_vence_con_la_ultima_cuota() -> None:
    cuotas = [
        Obligacion(date(2026, 2, 15), D("519.00")),
        Obligacion(date(2026, 3, 15), D("519.00")),
    ]

    # El cliente debe el total (GM asume la detracción): 142 más que el cronograma.
    assert pendientes(D("1180.00"), cuotas, EMISION) == [
        Obligacion(date(2026, 2, 15), D("519.00")),
        Obligacion(date(2026, 3, 15), D("661.00")),
    ]


def test_antiguedad_por_tramos() -> None:
    obligaciones = [
        Obligacion(date(2026, 1, 10), D("100.00")),  # 81 días al corte
        Obligacion(date(2026, 3, 20), D("200.00")),  # 11 días
        Obligacion(date(2026, 4, 30), D("300.00")),  # por vencer
    ]

    resultado = antiguedad(obligaciones, date(2026, 3, 31))

    assert resultado.por_tramo["DE_61_A_90"] == D("100.00")
    assert resultado.por_tramo["DE_1_A_30"] == D("200.00")
    assert resultado.por_tramo["POR_VENCER"] == D("300.00")
    assert resultado.vencido == D("300.00")
    assert (resultado.dias_de_atraso, resultado.proximo_vencimiento) == (80, date(2026, 1, 10))
    sin_deuda = antiguedad([], date(2026, 3, 31))
    assert (sin_deuda.vencido, sin_deuda.dias_de_atraso, sin_deuda.proximo_vencimiento) == (
        D("0.00"),
        0,
        None,
    )


def test_sumar_tramos() -> None:
    uno = {t.codigo: D("1.00") for t in TRAMOS}
    total = sumar([uno, uno])

    assert set(total) == {t.codigo for t in TRAMOS}
    assert all(monto == D("2.00") for monto in total.values())
