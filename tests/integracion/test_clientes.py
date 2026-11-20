from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f


def test_buscar_cliente_por_numero_de_documento(db: Session, cliente_lector: TestClient) -> None:
    buscado = f.crear_cliente(db, ruc="20999999991")
    f.crear_cliente(db, ruc="20999999992")

    datos = cliente_lector.get(
        "/api/v1/clientes", params={"numero_documento": "20999999991"}
    ).json()

    assert [c["id_contratante"] for c in datos] == [buscado]


def test_obtener_cliente(db: Session, cliente_lector: TestClient) -> None:
    id_cliente = f.crear_cliente(db, nombre="CONSORCIO VIAL S.A.C.")

    respuesta = cliente_lector.get(f"/api/v1/clientes/{id_cliente}")

    assert respuesta.status_code == 200
    assert respuesta.json()["nombre_empresa"] == "CONSORCIO VIAL S.A.C."


def test_cliente_inexistente(cliente_lector: TestClient) -> None:
    respuesta = cliente_lector.get("/api/v1/clientes/999999999")

    assert respuesta.status_code == 404
    assert respuesta.json()["detail"] == "Cliente no encontrado."


def test_direcciones_con_la_principal_primero(db: Session, cliente_lector: TestClient) -> None:
    id_cliente = f.crear_cliente(db)
    secundaria = f.crear_direccion(db, id_cliente, principal=False)
    principal = f.crear_direccion(db, id_cliente, principal=True)

    datos = cliente_lector.get(f"/api/v1/clientes/{id_cliente}/direcciones").json()

    assert [d["id_direccion"] for d in datos] == [principal, secundaria]


def test_direcciones_de_cliente_inexistente(cliente_lector: TestClient) -> None:
    assert cliente_lector.get("/api/v1/clientes/999999999/direcciones").status_code == 404
