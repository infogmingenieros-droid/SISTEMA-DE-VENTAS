"""Validación de documentos de identidad de clientes (catálogo SUNAT 06)."""

import pytest

from app.core.errores import ReglaNegocio
from app.dominio.documentos import (
    TipoDocumento,
    digito_verificador_ruc,
    es_ruc_valido,
    normalizar_documento,
)

RUC_GM = "20555841095"  # GM Ingenieros y Consultores S.A.C.


def test_ruc_real_de_la_empresa_es_valido() -> None:
    assert es_ruc_valido(RUC_GM)
    assert digito_verificador_ruc(RUC_GM[:10]) == 5


@pytest.mark.parametrize(
    "ruc",
    [
        "20555841094",  # dígito verificador incorrecto
        "30555841095",  # prefijo inexistente
        "2055584109",  # 10 dígitos
        "205558410955",  # 12 dígitos
        "2055584109A",
    ],
)
def test_ruc_invalido(ruc: str) -> None:
    assert not es_ruc_valido(ruc)


@pytest.mark.parametrize(
    "resto",
    [0, 1, 2, 10],
    ids=["resto-0-da-1", "resto-1-da-0", "resto-2-da-9", "resto-10-da-1"],
)
def test_digito_verificador_en_los_casos_limite(resto: int) -> None:
    # Busca un RUC cuyo resto (suma ponderada módulo 11) sea el indicado.
    pesos = (5, 4, 3, 2, 7, 6, 5, 4, 3, 2)
    for n in range(10**4):
        base = f"20{n:08d}"
        if sum(int(d) * p for d, p in zip(base, pesos, strict=True)) % 11 == resto:
            break
    esperado = (11 - resto) % 10

    assert digito_verificador_ruc(base) == esperado
    assert es_ruc_valido(base + str(esperado))


def test_normaliza_espacios_y_mayusculas() -> None:
    assert normalizar_documento(TipoDocumento.RUC, f"  {RUC_GM} ") == RUC_GM
    assert normalizar_documento(TipoDocumento.PASAPORTE, " ab-12345 ") == "AB-12345"


@pytest.mark.parametrize(
    ("tipo", "numero"),
    [
        (TipoDocumento.RUC, "20555841094"),
        (TipoDocumento.DNI, "1234567"),
        (TipoDocumento.DNI, "1234567A"),
        (TipoDocumento.CARNE_EXTRANJERIA, "12"),
        (TipoDocumento.PASAPORTE, "PAS 123"),
    ],
)
def test_documentos_rechazados(tipo: TipoDocumento, numero: str) -> None:
    with pytest.raises(ReglaNegocio) as error:
        normalizar_documento(tipo, numero)

    assert error.value.codigo == "DOCUMENTO_INVALIDO"


def test_dni_valido() -> None:
    assert normalizar_documento(TipoDocumento.DNI, "45678912") == "45678912"
