from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    data = response.json()
    assert data["sistema"] == "GM Ventas Backend"
    assert data["estado"] == "activo"


def test_comprobante_id_invalido():
    response = client.get("/api/v1/comprobante/no-es-un-numero")
    assert response.status_code == 422


def test_limite_comprobantes_invalido():
    response = client.get(
        "/api/v1/comprobante",
        params={"tipo": "01", "limite": 101, "desplazamiento": 0},
    )
    assert response.status_code == 422


def test_tipo_comprobante_invalido():
    response = client.get(
        "/api/v1/comprobante",
        params={"tipo": "99"},
    )
    assert response.status_code == 422
