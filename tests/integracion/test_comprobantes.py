from datetime import date
from decimal import Decimal

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f


def _factura_completa(db: Session) -> tuple[int, int]:
    cliente = f.crear_cliente(db, nombre="MINERA PRUEBA S.A.", ruc="20100000001")
    direccion = f.crear_direccion(db, cliente, direccion="AV. LOS PINOS 123 - LIMA")
    proyecto = f.crear_proyecto(db, cliente, nombre="PAC CARRETERA TRAMO I")
    factura = f.crear_comprobante(
        db,
        id_cliente=cliente,
        id_proyecto=proyecto,
        id_direccion=direccion,
        correlativo="325",
        valor_venta=Decimal("1500.00"),
    )
    f.agregar_concepto(db, factura, orden=2, descripcion="PAGO 2", valor_unitario=Decimal("500"))
    f.agregar_concepto(db, factura, orden=1, descripcion="PAGO 1", valor_unitario=Decimal("1000"))
    return cliente, factura


def test_detalle_de_factura_con_cliente_direccion_proyecto_y_conceptos(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente, factura = _factura_completa(db)

    respuesta = cliente_lector.get(f"/api/v1/comprobante/{factura}")

    assert respuesta.status_code == 200
    datos = respuesta.json()
    assert datos["tipo_comprobante"] == "FACTURA"
    assert datos["numero_comprobante"] == "E001-00000325"
    # IGV y total los calcula la base (columnas generadas).
    assert Decimal(datos["igv"]) == Decimal("270.00")
    assert Decimal(datos["total"]) == Decimal("1770.00")
    assert datos["cliente"]["id_contratante"] == cliente
    assert datos["cliente"]["nro_documento"] == "20100000001"
    assert datos["direccion"]["direccion"] == "AV. LOS PINOS 123 - LIMA"
    assert datos["proyecto"]["nombre"] == "PAC CARRETERA TRAMO I"
    assert [c["descripcion"] for c in datos["conceptos"]] == ["PAGO 1", "PAGO 2"]
    assert datos["nota_credito"] is None
    assert datos["comprobante_referencia"] is None


def test_factura_sin_direccion_ni_proyecto(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)

    datos = cliente_lector.get(f"/api/v1/comprobante/{factura}").json()

    assert datos["direccion"] is None
    assert datos["proyecto"] is None
    assert datos["conceptos"] == []


def test_nota_de_credito_incluye_factura_referenciada(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente, correlativo="323")
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", correlativo="79")
    f.crear_nota_credito(db, id_nc=nc, id_factura=factura, motivo="ERROR EN EL MONTO")

    datos = cliente_lector.get(f"/api/v1/comprobante/{nc}").json()

    assert datos["codigo_sunat"] == "07"
    assert datos["tipo_comprobante"] == "NC"
    assert datos["nota_credito"] == {
        "id_comprobante_nc": nc,
        "id_comprobante_referencia": factura,
        "tipo_afectacion": "ANULACION",
        "afecta_saldo": True,
        "motivo": "ERROR EN EL MONTO",
    }
    referencia = datos["comprobante_referencia"]
    assert referencia["tipo_comprobante"] == "FACTURA"
    assert referencia["numero_comprobante"] == "E001-00000323"


def test_comprobante_inexistente_devuelve_problema_404(cliente_lector: TestClient) -> None:
    respuesta = cliente_lector.get("/api/v1/comprobante/999999999")

    assert respuesta.status_code == 404
    assert respuesta.headers["content-type"] == "application/problem+json"
    cuerpo = respuesta.json()
    assert cuerpo["detail"] == "Comprobante no encontrado."
    assert cuerpo["codigo"] == "NO_ENCONTRADO"
    assert cuerpo["request_id"] == respuesta.headers["x-request-id"]


def test_listado_filtra_por_tipo_y_ordena_por_fecha_descendente(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente = f.crear_cliente(db)
    antigua = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2030, 1, 1))
    reciente = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2030, 6, 1))
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", fecha=date(2030, 7, 1))

    facturas = cliente_lector.get("/api/v1/comprobante", params={"tipo": "01", "limite": 2}).json()
    notas = cliente_lector.get("/api/v1/comprobante", params={"tipo": "07", "limite": 1}).json()

    assert [c["id_comprobante"] for c in facturas] == [reciente, antigua]
    assert [c["id_comprobante"] for c in notas] == [nc]


def test_listado_respeta_desplazamiento(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    f.crear_comprobante(db, id_cliente=cliente, fecha=date(2031, 6, 1))
    segunda = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2031, 1, 1))

    datos = cliente_lector.get(
        "/api/v1/comprobante", params={"limite": 1, "desplazamiento": 1}
    ).json()

    assert [c["id_comprobante"] for c in datos] == [segunda]


def test_tipos_de_comprobante(cliente_lector: TestClient) -> None:
    datos = cliente_lector.get("/api/v1/comprobante/tipos").json()

    assert [t["codigo_sunat"] for t in datos] == ["01", "03", "07"]
