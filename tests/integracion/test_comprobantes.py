from datetime import date
from decimal import Decimal

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f


def _factura_completa(db: Session) -> tuple[int, int]:
    cliente = f.crear_cliente(db, nombre="MINERA PRUEBA S.A.", ruc="20555841095")
    direccion = f.crear_direccion(db, cliente, direccion="AV. LOS PINOS 123 - LIMA")
    proyecto = f.crear_proyecto(db, cliente, nombre="PAC CARRETERA TRAMO I")
    factura = f.crear_comprobante(
        db,
        id_cliente=cliente,
        id_proyecto=proyecto,
        id_direccion=direccion,
        valor_venta=Decimal("1500.00"),
    )
    f.agregar_concepto(db, factura, orden=2, descripcion="PAGO 2", valor_unitario=Decimal("500"))
    f.agregar_concepto(db, factura, orden=1, descripcion="PAGO 1", valor_unitario=Decimal("1000"))
    return cliente, factura


def test_detalle_de_factura_con_cliente_direccion_proyecto_y_conceptos(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente, factura = _factura_completa(db)

    respuesta = cliente_lector.get(f"/api/v1/comprobantes/{factura}")

    assert respuesta.status_code == 200
    datos = respuesta.json()
    assert datos["tipo_comprobante"] == "FACTURA"
    assert datos["correlativo"] == 1  # primera factura de la serie en la base de pruebas
    assert datos["numero_comprobante"] == "E001-00000001"
    # IGV y total los calcula la base (columnas generadas).
    assert Decimal(datos["igv"]) == Decimal("270.00")
    assert Decimal(datos["total"]) == Decimal("1770.00")
    assert datos["cliente"]["id_contratante"] == cliente
    assert datos["cliente"]["nro_documento"] == "20555841095"
    assert datos["cliente"]["tipo_documento"] == "6"
    assert datos["direccion"]["direccion"] == "AV. LOS PINOS 123 - LIMA"
    assert datos["proyecto"]["nombre"] == "PAC CARRETERA TRAMO I"
    assert [c["descripcion"] for c in datos["conceptos"]] == ["PAGO 1", "PAGO 2"]
    assert datos["nota_credito"] is None
    assert datos["notas_credito"] == []


def test_factura_sin_direccion_ni_proyecto(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)

    datos = cliente_lector.get(f"/api/v1/comprobantes/{factura}").json()

    assert datos["direccion"] is None
    assert datos["proyecto"] is None
    assert datos["conceptos"] == []


def test_nota_de_credito_y_factura_se_referencian_mutuamente(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente = f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=cliente)
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=Decimal("100"))
    f.crear_nota_credito(
        db, id_nc=nc, id_factura=factura, tipo_afectacion="DESCUENTO", motivo="ERROR EN EL MONTO"
    )

    datos_nc = cliente_lector.get(f"/api/v1/comprobantes/{nc}").json()
    datos_factura = cliente_lector.get(f"/api/v1/comprobantes/{factura}").json()

    assert datos_nc["tipo_comprobante"] == "NC"
    assert datos_nc["numero_comprobante"] == "E001-00000001"
    nota = datos_nc["nota_credito"]
    assert nota["tipo_afectacion"] == "DESCUENTO"
    assert nota["motivo"] == "ERROR EN EL MONTO"
    assert nota["sustento_multiple"] is None
    assert [r["id_comprobante"] for r in nota["facturas"]] == [factura]
    assert nota["facturas"][0]["numero_comprobante"] == "E001-00000001"
    assert Decimal(nota["facturas"][0]["monto_afectado"]) == Decimal("118.00")
    assert datos_nc["notas_credito"] == []

    assert datos_factura["nota_credito"] is None
    assert [n["id_comprobante"] for n in datos_factura["notas_credito"]] == [nc]


def test_nota_de_credito_que_modifica_varias_facturas(
    db: Session, cliente_lector: TestClient
) -> None:
    cliente = f.crear_cliente(db)
    primera = f.crear_comprobante(db, id_cliente=cliente)
    segunda = f.crear_comprobante(db, id_cliente=cliente)
    nc = f.crear_comprobante(db, id_cliente=cliente, codigo_sunat="07", valor_venta=Decimal("100"))
    f.crear_nota_credito(
        db,
        id_nc=nc,
        id_factura=[primera, segunda],
        tipo_afectacion="DESCUENTO",
        montos=[Decimal("70.80"), Decimal("47.20")],
        sustento_multiple="DESCUENTO POR VOLUMEN SOBRE AMBOS ENTREGABLES",
    )

    nota = cliente_lector.get(f"/api/v1/comprobantes/{nc}").json()["nota_credito"]

    assert [r["numero_comprobante"] for r in nota["facturas"]] == [
        "E001-00000001",
        "E001-00000002",
    ]
    assert [Decimal(r["monto_afectado"]) for r in nota["facturas"]] == [
        Decimal("70.80"),
        Decimal("47.20"),
    ]
    assert nota["sustento_multiple"] == "DESCUENTO POR VOLUMEN SOBRE AMBOS ENTREGABLES"


def test_comprobante_inexistente_devuelve_problema_404(cliente_lector: TestClient) -> None:
    respuesta = cliente_lector.get("/api/v1/comprobantes/999999999")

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

    facturas = cliente_lector.get("/api/v1/comprobantes", params={"tipo": "01", "limite": 2}).json()
    notas = cliente_lector.get("/api/v1/comprobantes", params={"tipo": "07", "limite": 1}).json()

    assert [c["id_comprobante"] for c in facturas["items"]] == [reciente, antigua]
    assert facturas["total"] == 2
    assert [c["id_comprobante"] for c in notas["items"]] == [nc]


def test_listado_respeta_desplazamiento(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    f.crear_comprobante(db, id_cliente=cliente, fecha=date(2031, 6, 1))
    segunda = f.crear_comprobante(db, id_cliente=cliente, fecha=date(2031, 1, 1))

    datos = cliente_lector.get(
        "/api/v1/comprobantes", params={"limite": 1, "desplazamiento": 1}
    ).json()

    assert [c["id_comprobante"] for c in datos["items"]] == [segunda]


def test_tipos_de_comprobante(cliente_lector: TestClient) -> None:
    datos = cliente_lector.get("/api/v1/comprobantes/tipos").json()

    assert [t["codigo_sunat"] for t in datos] == ["01", "03", "07"]
