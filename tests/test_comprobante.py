import pytest
from fastapi.testclient import TestClient

from main import app

# Dependen de registros históricos concretos de la base local (Docker 127.0.0.1:3308).
pytestmark = pytest.mark.integracion

client = TestClient(app)


def test_obtener_comprobante_completo():
    response = client.get("/api/v1/comprobante/472")

    assert response.status_code == 200

    data = response.json()

    assert data["id_comprobante"] == 472
    assert data["codigo_sunat"] == "01"
    assert data["tipo_comprobante"] == "FACTURA"

    assert "serie" in data
    assert "correlativo" in data
    assert "fecha_emision" in data

    assert "valor_venta" in data
    assert "igv" in data
    assert "total" in data
    assert "moneda" in data

    assert "cliente" in data
    assert "direccion" in data
    assert "proyecto" in data
    assert "conceptos" in data

    assert isinstance(data["conceptos"], list)


def test_comprobante_no_existe():
    response = client.get("/api/v1/comprobante/999999999")

    assert response.status_code == 404
    assert response.json()["detail"] == "Comprobante no encontrado."


def test_nota_credito_con_factura_referenciada():
    response = client.get("/api/v1/comprobante/457")

    assert response.status_code == 200

    data = response.json()

    # La cabecera corresponde a una Nota de Crédito
    assert data["id_comprobante"] == 457
    assert data["codigo_sunat"] == "07"
    assert data["tipo_comprobante"] == "NC"

    # La NC debe tener información propia
    assert data["nota_credito"] is not None

    nota = data["nota_credito"]

    assert nota["id_comprobante_nc"] == 457
    assert nota["id_comprobante_referencia"] == 471
    assert nota["tipo_afectacion"] == "ANULACION"
    assert nota["afecta_saldo"] is True

    # Debe existir el comprobante referenciado
    assert data["comprobante_referencia"] is not None

    referencia = data["comprobante_referencia"]

    assert referencia["id_comprobante"] == 471
    assert referencia["codigo_sunat"] == "01"
    assert referencia["tipo_comprobante"] == "FACTURA"
    assert referencia["serie"] == "E001"
    assert referencia["correlativo"] == "323"
    assert referencia["numero_comprobante"] == "E001-00000323"
