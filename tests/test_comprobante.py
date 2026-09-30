from fastapi.testclient import TestClient

from main import app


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