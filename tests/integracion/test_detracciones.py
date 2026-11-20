from decimal import Decimal

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f


def test_obtener_detraccion_de_una_factura(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, factura, monto=Decimal("142.00"))

    datos = cliente_lector.get(f"/api/v1/detracciones/{factura}").json()

    assert datos["id_comprobante"] == factura
    assert Decimal(datos["monto_detraccion"]) == Decimal("142.00")
    assert Decimal(datos["porcentaje_detraccion"]) == Decimal("12.00")
    assert datos["estado"] == "REGISTRADA"


def test_factura_sin_detraccion(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)

    respuesta = cliente_lector.get(f"/api/v1/detracciones/{factura}")

    assert respuesta.status_code == 404
    assert respuesta.json()["detail"] == "No existe una detracción para la factura indicada."


def test_listar_filtrando_por_estado(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    registrada = f.crear_comprobante(db, id_cliente=cliente)
    no_aplica = f.crear_comprobante(db, id_cliente=cliente)
    f.crear_detraccion(db, registrada)
    f.crear_detraccion(db, no_aplica, estado="NO_APLICA")

    datos = cliente_lector.get(
        "/api/v1/detracciones", params={"estado": "NO_APLICA", "id_comprobante": no_aplica}
    ).json()

    assert [d["id_comprobante"] for d in datos] == [no_aplica]


def test_estado_invalido_es_rechazado(cliente_lector: TestClient) -> None:
    respuesta = cliente_lector.get("/api/v1/detracciones", params={"estado": "INVENTADO"})

    assert respuesta.status_code == 422


def test_trigger_impide_detraccion_en_nota_de_credito(db: Session) -> None:
    """La base es la última línea de defensa: el trigger rechaza la operación."""
    cliente = f.crear_cliente(db)
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07")

    with pytest.raises(OperationalError) as error:
        f.crear_detraccion(db, nc)

    codigo, mensaje = error.value.orig.args  # type: ignore[union-attr]
    assert codigo == 1644
    assert "solo puede asociarse a un comprobante tipo 01" in mensaje
