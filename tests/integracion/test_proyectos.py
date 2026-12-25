"""API de proyectos, contratos (con adendas) y documentos de contrato."""

from decimal import Decimal
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba, consultas_ejecutadas

URL = "/api/v1/proyectos"
D = Decimal


@pytest.fixture
def ventas(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("VENTAS")


def _post(
    cliente: TestClient, sesion: SesionPrueba, url: str, cuerpo: dict[str, Any]
) -> httpx.Response:
    respuesta: httpx.Response = cliente.post(url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _patch(
    cliente: TestClient, sesion: SesionPrueba, url: str, cuerpo: dict[str, Any]
) -> httpx.Response:
    respuesta: httpx.Response = cliente.patch(url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _proyecto(
    cliente: TestClient, sesion: SesionPrueba, clientes: list[int], **datos: Any
) -> dict[str, Any]:
    respuesta = _post(
        cliente,
        sesion,
        URL,
        {"nombre": "PAC CARRETERA CUSCO - TRAMO II", "clientes": clientes, **datos},
    )
    assert respuesta.status_code == 201, respuesta.text
    datos_proyecto: dict[str, Any] = respuesta.json()
    return datos_proyecto


def _contrato(
    cliente: TestClient, sesion: SesionPrueba, id_proyecto: int, id_cliente: int, **datos: Any
) -> httpx.Response:
    cuerpo = {
        "id_contratante": id_cliente,
        "numero_documento": "CONTRATO N.° 015-2026-MTC",
        "objeto": "Elaboración del Plan de Afectaciones y Compensaciones",
        "fecha_suscripcion": "2026-01-10",
        "fecha_inicio": "2026-01-15",
        "fecha_fin": "2026-12-31",
        **datos,
    }
    if cuerpo.get("tipo_contrato", "PRINCIPAL") == "PRINCIPAL":
        cuerpo.setdefault("importe_total", "350000.00")
    return _post(cliente, sesion, f"{URL}/{id_proyecto}/contratos", cuerpo)


# ----------------------------------------------------------------------------- proyectos


def test_alta_con_clientes_linea_y_ambito(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    f.cargar_ubigeos(db)
    primero, segundo = f.crear_cliente(db), f.crear_cliente(db)

    datos = _proyecto(
        cliente_http,
        ventas,
        [primero, segundo, primero],
        id_linea_servicio=1,
        ubicaciones=["08", "0813", "150101"],
    )

    assert {c["id_contratante"] for c in datos["clientes"]} == {primero, segundo}
    assert datos["linea_servicio"]["codigo"] == "PAC"
    assert datos["ubicaciones"] == [
        {
            "codigo_ubigeo": "08",
            "nivel": "DEPARTAMENTO",
            "departamento": "CUSCO",
            "provincia": None,
            "distrito": None,
        },
        {
            "codigo_ubigeo": "0813",
            "nivel": "PROVINCIA",
            "departamento": "CUSCO",
            "provincia": "URUBAMBA",
            "distrito": None,
        },
        {
            "codigo_ubigeo": "150101",
            "nivel": "DISTRITO",
            "departamento": "LIMA",
            "provincia": "LIMA",
            "distrito": "LIMA",
        },
    ]
    assert datos["contratos"] == []


def test_alta_rechazada(db: Session, cliente_http: TestClient, ventas: SesionPrueba) -> None:
    f.cargar_ubigeos(db)
    activo = f.crear_cliente(db)
    inactivo = f.crear_cliente(db, activo=False)
    base = {"nombre": "PROYECTO X", "clientes": [activo]}

    casos: list[tuple[dict[str, Any], str]] = [
        ({**base, "clientes": [inactivo]}, "CLIENTE_INACTIVO"),
        ({**base, "clientes": [999999]}, "CLIENTE_INEXISTENTE"),
        ({**base, "id_linea_servicio": 999}, "LINEA_SERVICIO_INVALIDA"),
        ({**base, "ubicaciones": ["99"]}, "REGLA_NEGOCIO"),
        ({**base, "ubicaciones": ["123"]}, "VALIDACION"),
        ({**base, "clientes": []}, "VALIDACION"),
    ]
    for cuerpo, codigo in casos:
        respuesta = _post(cliente_http, ventas, URL, cuerpo)
        assert respuesta.status_code == 422, cuerpo
        assert respuesta.json()["codigo"] == codigo, cuerpo


def test_listado_por_cliente_y_linea(db: Session, cliente_lector: TestClient) -> None:
    cliente = f.crear_cliente(db)
    del_cliente = f.crear_proyecto(db, cliente, nombre="A PROYECTO DEL CLIENTE")
    f.crear_proyecto(db, f.crear_cliente(db), nombre="B OTRO PROYECTO")

    por_cliente = cliente_lector.get(URL, params={"id_contratante": cliente}).json()
    por_texto = cliente_lector.get(URL, params={"texto": "OTRO"}).json()
    por_linea = cliente_lector.get(URL, params={"id_linea_servicio": 1}).json()

    assert [p["id_proyecto"] for p in por_cliente["items"]] == [del_cliente]
    assert por_texto["total"] == 1
    assert por_linea["total"] == 0


def test_listado_por_lote_igual_al_detalle(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    """Línea y clientes de la página en dos consultas: mismos datos que el detalle, sin N+1."""
    f.cargar_ubigeos(db)
    a, b, c = (f.crear_cliente(db, nombre=n) for n in ("ZETA S.A.C.", "ALFA S.A.", "BETA E.I.R.L."))
    _proyecto(cliente_http, ventas, [a, b], nombre="P1 CON DOS CLIENTES", id_linea_servicio=1)
    _proyecto(cliente_http, ventas, [c], nombre="P2 SIN LINEA", ubicaciones=["08"])
    _proyecto(cliente_http, ventas, [b, c, a], nombre="P3 CON TRES", id_linea_servicio=3)

    listado = cliente_http.get(URL, params={"texto": "P"}, headers=ventas.cabeceras).json()
    assert [p["nombre"] for p in listado["items"]] == [
        "P1 CON DOS CLIENTES",
        "P2 SIN LINEA",
        "P3 CON TRES",
    ]
    assert [c["nombre_empresa"] for c in listado["items"][2]["clientes"]] == [
        "ALFA S.A.",
        "BETA E.I.R.L.",
        "ZETA S.A.C.",
    ]
    for item in listado["items"]:
        detalle = cliente_http.get(f"{URL}/{item['id_proyecto']}", headers=ventas.cabeceras)
        datos = detalle.json()
        assert {k: datos[k] for k in item if k in datos} == item

    def consultas_del_listado(limite: int) -> int:
        with consultas_ejecutadas(db) as sentencias:
            respuesta = cliente_http.get(
                URL, params={"texto": "P", "limite": limite}, headers=ventas.cabeceras
            )
        assert len(respuesta.json()["items"]) == limite
        return len(sentencias)

    assert consultas_del_listado(3) == consultas_del_listado(1)


def test_editar_nombre_linea_y_ambito(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    f.cargar_ubigeos(db)
    datos = _proyecto(cliente_http, ventas, [f.crear_cliente(db)], ubicaciones=["08"])
    url = f"{URL}/{datos['id_proyecto']}"

    editado = _patch(
        cliente_http,
        ventas,
        url,
        {"nombre": "  NUEVO   NOMBRE ", "id_linea_servicio": 3, "ubicaciones": ["150101"]},
    )
    sin_linea = _patch(cliente_http, ventas, url, {"id_linea_servicio": None})

    assert editado.json()["nombre"] == "NUEVO NOMBRE"
    assert editado.json()["linea_servicio"]["codigo"] == "AMBIENTAL"
    assert [u["codigo_ubigeo"] for u in editado.json()["ubicaciones"]] == ["150101"]
    assert sin_linea.json()["linea_servicio"] is None


def test_asociar_y_desvincular_clientes(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    primero, segundo = f.crear_cliente(db), f.crear_cliente(db)
    datos = _proyecto(cliente_http, ventas, [primero])
    url = f"{URL}/{datos['id_proyecto']}/clientes"

    asociado = _post(cliente_http, ventas, url, {"id_contratante": segundo})
    repetido = _post(cliente_http, ventas, url, {"id_contratante": segundo})
    desvinculado = cliente_http.delete(f"{url}/{segundo}", headers=ventas.cabeceras)
    ultimo = cliente_http.delete(f"{url}/{primero}", headers=ventas.cabeceras)
    inexistente = cliente_http.delete(f"{url}/{segundo}", headers=ventas.cabeceras)

    assert len(asociado.json()["clientes"]) == 2
    assert repetido.json()["codigo"] == "CLIENTE_YA_ASOCIADO"
    assert [c["id_contratante"] for c in desvinculado.json()["clientes"]] == [primero]
    assert ultimo.json()["codigo"] == "PROYECTO_SIN_CLIENTES"
    assert inexistente.status_code == 404


def test_no_se_desvincula_un_cliente_con_comprobantes(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    primero, segundo = f.crear_cliente(db), f.crear_cliente(db)
    datos = _proyecto(cliente_http, ventas, [primero, segundo])
    f.crear_comprobante(db, id_cliente=segundo, id_proyecto=datos["id_proyecto"])

    respuesta = cliente_http.delete(
        f"{URL}/{datos['id_proyecto']}/clientes/{segundo}", headers=ventas.cabeceras
    )

    assert respuesta.json()["codigo"] == "RELACION_EN_USO"


def test_contabilidad_lee_pero_no_edita(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    contabilidad = sesion_de("CONTABILIDAD")
    proyecto = f.crear_proyecto(db, f.crear_cliente(db))

    assert cliente_http.get(f"{URL}/{proyecto}", headers=contabilidad.cabeceras).status_code == 200
    assert (
        _patch(cliente_http, contabilidad, f"{URL}/{proyecto}", {"nombre": "X Y Z"}).status_code
        == 403
    )


# ----------------------------------------------------------------------------- contratos


def test_contrato_principal_con_consorcio_y_adendas(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]

    principal = _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        nombre_consorcio="CONSORCIO GM - VIAL",
        porcentaje_participacion="60.00",
    )
    assert principal.status_code == 201, principal.text
    id_principal = principal.json()["id_contrato"]
    assert principal.headers["Location"] == f"/api/v1/contratos/{id_principal}"

    adenda = _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        tipo_contrato="ADENDA",
        id_contrato_padre=id_principal,
        numero_documento="ADENDA N.° 1",
        variacion_importe="35000.00",
    )
    assert adenda.status_code == 201, adenda.text

    detalle = cliente_http.get(f"{URL}/{proyecto}", headers=ventas.cabeceras).json()
    assert len(detalle["contratos"]) == 1
    contrato = detalle["contratos"][0]
    assert contrato["tipo_contrato"] == "PRINCIPAL"
    assert Decimal(contrato["porcentaje_participacion"]) == Decimal("60.00")
    assert [m["numero_documento"] for m in contrato["modificaciones"]] == ["ADENDA N.° 1"]
    assert contrato["modificaciones"][0]["id_contrato_padre"] == id_principal


def test_reglas_de_adendas(db: Session, cliente_http: TestClient, ventas: SesionPrueba) -> None:
    id_cliente, otro_cliente = f.crear_cliente(db), f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente, otro_cliente])["id_proyecto"]
    principal = _contrato(cliente_http, ventas, proyecto, id_cliente).json()["id_contrato"]
    adenda = {
        "tipo_contrato": "ADENDA",
        "id_contrato_padre": principal,
        "numero_documento": "ADENDA 1",
    }

    casos = [
        ({"tipo_contrato": "ADENDA", "numero_documento": "A-0"}, "PADRE_REQUERIDO"),
        ({"id_contrato_padre": principal, "numero_documento": "P-2"}, "PADRE_NO_PERMITIDO"),
        ({**adenda, "moneda": "USD"}, "MONEDA_DISTINTA"),
        (
            {**adenda, "nombre_consorcio": "X", "porcentaje_participacion": "50"},
            "CONSORCIO_EN_ADENDA",
        ),
        ({"nombre_consorcio": "CONSORCIO", "numero_documento": "P-3"}, "CONSORCIO_INCOMPLETO"),
    ]
    for datos, codigo in casos:
        respuesta = _contrato(cliente_http, ventas, proyecto, id_cliente, **datos)
        assert respuesta.status_code == 422, datos
        assert respuesta.json()["codigo"] == codigo, datos

    de_otro_cliente = _contrato(cliente_http, ventas, proyecto, otro_cliente, **adenda)
    assert de_otro_cliente.json()["codigo"] == "PADRE_INVALIDO"
    adenda_creada = _contrato(cliente_http, ventas, proyecto, id_cliente, **adenda).json()[
        "id_contrato"
    ]
    sobre_adenda = _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        tipo_contrato="ADENDA",
        id_contrato_padre=adenda_creada,
        numero_documento="ADENDA 2",
    )
    assert sobre_adenda.json()["codigo"] == "PADRE_INVALIDO"


def test_contrato_requiere_cliente_del_proyecto_y_numero_unico(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    _contrato(cliente_http, ventas, proyecto, id_cliente)

    ajeno = _contrato(cliente_http, ventas, proyecto, f.crear_cliente(db))
    duplicado = _contrato(cliente_http, ventas, proyecto, id_cliente)
    fechas = _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        numero_documento="C-2",
        fecha_inicio="2026-05-01",
        fecha_fin="2026-01-01",
    )

    assert ajeno.json()["codigo"] == "CLIENTE_NO_ASOCIADO"
    assert duplicado.status_code == 409
    assert duplicado.json()["codigo"] == "CONTRATO_DUPLICADO"
    assert fechas.json()["codigo"] == "FECHAS_INVALIDAS"


def test_editar_y_desactivar_contrato(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    principal = _contrato(cliente_http, ventas, proyecto, id_cliente).json()["id_contrato"]
    url = f"/api/v1/contratos/{principal}"

    editado = _patch(
        cliente_http, ventas, url, {"importe_total": "360000.00", "moneda": "USD", "activo": False}
    )
    _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        tipo_contrato="ADENDA",
        id_contrato_padre=principal,
        numero_documento="A-1",
        moneda="USD",
    )
    moneda_fija = _patch(cliente_http, ventas, url, {"moneda": "PEN"})
    obtenido = cliente_http.get(url, headers=ventas.cabeceras)

    assert Decimal(editado.json()["importe_total"]) == Decimal("360000.00")
    assert editado.json()["activo"] is False
    assert moneda_fija.json()["codigo"] == "MONEDA_INMUTABLE"
    assert len(obtenido.json()["modificaciones"]) == 1
    assert cliente_http.get("/api/v1/contratos/999999", headers=ventas.cabeceras).status_code == 404


# ----------------------------------------------------------------------------- documentos


def test_documentos_del_contrato(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    contrato = _contrato(cliente_http, ventas, proyecto, id_cliente).json()["id_contrato"]
    url = f"/api/v1/contratos/{contrato}/documentos"
    enlace = "https://drive.google.com/file/d/1AbC/view"

    constancia = _post(
        cliente_http,
        ventas,
        url,
        {
            "tipo_documento": "CONSTANCIA",
            "numero_documento": "CONFORMIDAD 045-2026",
            "fecha_documento": "2026-12-20",
            "hipervinculo": enlace,
        },
    )
    vacio = _post(cliente_http, ventas, url, {"tipo_documento": "OTRO"})
    inseguro = _post(
        cliente_http, ventas, url, {"tipo_documento": "OTRO", "hipervinculo": "http://x.pe/a"}
    )
    id_documento = constancia.json()["id_documento"]
    desactivado = _patch(cliente_http, ventas, f"{url}/{id_documento}", {"activo": False})
    sin_contenido = _patch(
        cliente_http,
        ventas,
        f"{url}/{id_documento}",
        {"numero_documento": None, "fecha_documento": None, "hipervinculo": None},
    )
    ajeno = _patch(
        cliente_http, ventas, f"/api/v1/contratos/{contrato}/documentos/999999", {"activo": True}
    )

    assert constancia.status_code == 201
    assert constancia.json()["hipervinculo"] == enlace
    assert vacio.json()["codigo"] == "DOCUMENTO_VACIO"
    assert inseguro.json()["codigo"] == "VALIDACION"
    assert desactivado.json()["activo"] is False
    assert sin_contenido.json()["codigo"] == "DOCUMENTO_VACIO"
    assert ajeno.status_code == 404
    documentos = cliente_http.get(f"/api/v1/contratos/{contrato}", headers=ventas.cabeceras).json()[
        "documentos"
    ]
    assert [d["tipo_documento"] for d in documentos] == ["CONSTANCIA"]


def test_edicion_de_contrato_valida_numero_y_fechas(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    _contrato(cliente_http, ventas, proyecto, id_cliente, numero_documento="C-1")
    segundo = _contrato(cliente_http, ventas, proyecto, id_cliente, numero_documento="C-2")
    url = f"/api/v1/contratos/{segundo.json()['id_contrato']}"

    duplicado = _patch(cliente_http, ventas, url, {"numero_documento": "C-1"})
    suscripcion = _patch(cliente_http, ventas, url, {"fecha_suscripcion": "2027-02-01"})
    sin_cambios_de_fecha = _patch(cliente_http, ventas, url, {"observacion": "Revisado"})

    assert duplicado.json()["codigo"] == "CONTRATO_DUPLICADO"
    assert suscripcion.json()["codigo"] == "FECHAS_INVALIDAS"
    assert sin_cambios_de_fecha.json()["observacion"] == "Revisado"


def test_contrato_historico_sin_numero(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]

    primero = _contrato(cliente_http, ventas, proyecto, id_cliente, numero_documento=None)
    segundo = _contrato(cliente_http, ventas, proyecto, id_cliente, numero_documento=None)

    assert primero.status_code == 201, primero.text
    assert segundo.status_code == 201, segundo.text  # varios sin número no se duplican
    assert primero.json()["numero_documento"] is None
    url = f"/api/v1/contratos/{primero.json()['id_contrato']}"
    assert _patch(cliente_http, ventas, url, {"numero_documento": "C-9"}).status_code == 200
    vaciado = _patch(cliente_http, ventas, url, {"numero_documento": None})
    assert vaciado.status_code == 200, vaciado.text
    assert vaciado.json()["numero_documento"] is None


def test_facturado_y_saldo_por_facturar_del_contrato(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    principal = _contrato(
        cliente_http, ventas, proyecto, id_cliente, importe_total="3540.00"
    ).json()["id_contrato"]
    adenda = _contrato(
        cliente_http,
        ventas,
        proyecto,
        id_cliente,
        tipo_contrato="ADENDA",
        id_contrato_padre=principal,
        numero_documento="ADENDA 1",
        variacion_importe="1180.00",
    ).json()["id_contrato"]
    # Total 1 180 cada factura; la NC le acredita 118 a la primera.
    primera = f.crear_comprobante(db, id_cliente=id_cliente, id_proyecto=proyecto)
    nota = f.crear_comprobante(
        db, id_cliente=id_cliente, id_proyecto=proyecto, codigo_sunat="07", valor_venta=D("100")
    )
    f.crear_nota_credito(db, id_nc=nota, id_factura=primera, tipo_afectacion="DESCUENTO")
    de_la_adenda = f.crear_comprobante(db, id_cliente=id_cliente, id_proyecto=proyecto)
    en_dolares = f.crear_comprobante(
        db, id_cliente=id_cliente, id_proyecto=proyecto, moneda="USD"
    )  # otra moneda: no suma al contrato en soles
    for factura, contrato in (
        (primera, principal),
        (de_la_adenda, adenda),
        (en_dolares, principal),
    ):
        db.execute(
            text("UPDATE comprobantespago SET IdContratoProyecto = :k WHERE IdComprobante = :c"),
            {"k": contrato, "c": factura},
        )

    detalle = cliente_http.get(f"{URL}/{proyecto}", headers=ventas.cabeceras).json()

    nodo = detalle["contratos"][0]
    assert nodo["facturas"] == 1
    assert Decimal(nodo["facturado_neto"]) == D("1062.00")  # 1 180 - 118
    assert Decimal(nodo["facturado_acumulado"]) == D("2242.00")  # + 1 180 de la adenda
    assert Decimal(nodo["importe_vigente"]) == D("4720.00")
    assert Decimal(nodo["saldo_por_facturar"]) == D("2478.00")
    hija = nodo["modificaciones"][0]
    assert (hija["facturas"], Decimal(hija["facturado_neto"])) == (1, D("1180.00"))
    assert hija["facturado_acumulado"] is None and hija["saldo_por_facturar"] is None

    listado = cliente_http.get(
        "/api/v1/comprobantes",
        params={"id_contrato": principal},
        headers=ventas.cabeceras,
    ).json()
    assert sorted(c["id_comprobante"] for c in listado["items"]) == [primera, en_dolares]
    assert {(c["id_proyecto"], c["id_contrato"]) for c in listado["items"]} == {
        (proyecto, principal)
    }


def test_adendas_registran_la_variacion_del_monto(
    db: Session, cliente_http: TestClient, ventas: SesionPrueba
) -> None:
    id_cliente = f.crear_cliente(db)
    proyecto = _proyecto(cliente_http, ventas, [id_cliente])["id_proyecto"]
    principal = _contrato(cliente_http, ventas, proyecto, id_cliente).json()["id_contrato"]
    adenda = {"tipo_contrato": "ADENDA", "id_contrato_padre": principal}

    def registrar(numero: str, **datos: Any) -> httpx.Response:
        return _contrato(
            cliente_http, ventas, proyecto, id_cliente, numero_documento=numero, **datos
        )

    adicional = registrar("A-1", **adenda, variacion_importe="50000.00")
    reduccion = registrar("A-2", **adenda, variacion_importe="-20000.00")
    sin_cambio = registrar("A-3", **adenda)
    con_importe = registrar("A-4", **adenda, importe_total="1.00")
    excesiva = registrar("A-5", **adenda, variacion_importe="-400000.00")
    principal_con_variacion = registrar("P-2", variacion_importe="10.00")

    assert sin_cambio.json()["variacion_importe"] is None
    assert reduccion.json()["variacion_importe"] == "-20000.00"
    assert con_importe.json()["codigo"] == "IMPORTE_EN_ADENDA"
    assert excesiva.json()["codigo"] == "MONTO_VIGENTE_NEGATIVO"
    assert principal_con_variacion.json()["codigo"] == "VARIACION_EN_PRINCIPAL"
    url = f"/api/v1/contratos/{principal}"
    contrato = cliente_http.get(url, headers=ventas.cabeceras).json()
    # 350 000 + 50 000 - 20 000
    assert Decimal(contrato["importe_vigente"]) == Decimal("380000.00")
    assert [m["importe_vigente"] for m in contrato["modificaciones"]] == [None, None, None]

    # Desactivar el adicional lo excluye del monto vigente.
    id_adicional = adicional.json()["id_contrato"]
    _patch(cliente_http, ventas, f"/api/v1/contratos/{id_adicional}", {"activo": False})
    contrato = cliente_http.get(url, headers=ventas.cabeceras).json()
    assert Decimal(contrato["importe_vigente"]) == Decimal("330000.00")
    # Bajar el importe original por debajo de las reducciones no se permite.
    bajar = _patch(cliente_http, ventas, url, {"importe_total": "10000.00"})
    assert bajar.json()["codigo"] == "MONTO_VIGENTE_NEGATIVO"
