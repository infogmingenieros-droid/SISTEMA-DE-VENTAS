from fastapi.testclient import TestClient


def test_listo_cuando_la_base_responde(cliente_http: TestClient) -> None:
    respuesta = cliente_http.get("/salud/listo")

    assert respuesta.status_code == 200
    assert respuesta.json()["base_datos"] == "ok"
