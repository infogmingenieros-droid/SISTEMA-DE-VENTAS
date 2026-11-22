"""API de clientes y direcciones: consulta, alta, edición, reglas y auditoría."""

from typing import Any

import httpx
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba

URL = "/api/v1/clientes"
RUC_GM = "20555841095"


def _crear(cliente: TestClient, sesion: SesionPrueba, **datos: Any) -> httpx.Response:
    cuerpo = {"nombre_empresa": "minera   andina  s.a.", "nro_documento": RUC_GM, **datos}
    respuesta: httpx.Response = cliente.post(URL, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _eventos(db: Session, entidad: str, id_entidad: int) -> list[EventoAuditoriaDB]:
    return list(
        db.scalars(
            select(EventoAuditoriaDB)
            .where(
                EventoAuditoriaDB.entidad == entidad,
                EventoAuditoriaDB.id_entidad == str(id_entidad),
            )
            .order_by(EventoAuditoriaDB.id_evento)
        )
    )


# ----------------------------------------------------------------------------- consulta


def test_listado_paginado_con_filtros(db: Session, cliente_lector: TestClient) -> None:
    buscado = f.crear_cliente(db, nombre="CONSORCIO VIAL SUR S.A.C.")
    f.crear_cliente(db, nombre="OTRA EMPRESA S.A.")
    f.crear_cliente(db, nombre="CONSORCIO INACTIVO S.A.C.", activo=False)

    por_texto = cliente_lector.get(URL, params={"texto": "VIAL SUR"}).json()
    activos = cliente_lector.get(URL, params={"texto": "CONSORCIO", "activo": True}).json()
    pagina = cliente_lector.get(URL, params={"limite": 2}).json()

    assert [c["id_contratante"] for c in por_texto["items"]] == [buscado]
    assert por_texto["items"][0]["tipo_documento"] == "6"
    assert activos["total"] == 1
    assert pagina["total"] == 3
    assert len(pagina["items"]) == 2


def test_buscar_por_numero_de_documento(db: Session, cliente_lector: TestClient) -> None:
    buscado = f.crear_cliente(db, ruc=RUC_GM)
    f.crear_cliente(db)

    datos = cliente_lector.get(URL, params={"numero_documento": RUC_GM}).json()

    assert [c["id_contratante"] for c in datos["items"]] == [buscado]


def test_detalle_con_direcciones_y_totales(db: Session, cliente_lector: TestClient) -> None:
    id_cliente = f.crear_cliente(db)
    secundaria = f.crear_direccion(db, id_cliente, principal=False)
    principal = f.crear_direccion(db, id_cliente, principal=True)
    f.crear_proyecto(db, id_cliente)

    datos = cliente_lector.get(f"{URL}/{id_cliente}").json()

    assert [d["id_direccion"] for d in datos["direcciones"]] == [principal, secundaria]
    assert datos["total_proyectos"] == 1
    assert datos["total_comprobantes"] == 0


def test_cliente_inexistente(cliente_lector: TestClient) -> None:
    respuesta = cliente_lector.get(f"{URL}/999999999")

    assert respuesta.status_code == 404
    assert respuesta.json()["detail"] == "Cliente no encontrado."
    assert cliente_lector.get(f"{URL}/999999999/direcciones").status_code == 404


# ----------------------------------------------------------------------------- alta


def test_alta_normaliza_y_registra_la_direccion_principal(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")

    respuesta = _crear(cliente_http, ventas, direccion="  AV. LOS PINOS  123 - LIMA ")

    assert respuesta.status_code == 201
    datos = respuesta.json()
    assert respuesta.headers["Location"] == f"{URL}/{datos['id_contratante']}"
    assert datos["nombre_empresa"] == "MINERA ANDINA S.A."
    assert datos["tipo_documento"] == "6"
    assert datos["direcciones"] == [
        {
            "id_direccion": datos["direcciones"][0]["id_direccion"],
            "direccion": "AV. LOS PINOS 123 - LIMA",
            "es_principal": True,
            "activa": True,
        }
    ]
    evento = _eventos(db, "cliente", datos["id_contratante"])[0]
    assert evento.accion == "CREAR"
    assert evento.id_usuario == ventas.id_usuario
    assert evento.despues is not None
    assert evento.despues["direccion_principal"] == "AV. LOS PINOS 123 - LIMA"


def test_alta_rechaza_documentos_invalidos_y_duplicados(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    f.crear_cliente(db, ruc=RUC_GM)

    duplicado = _crear(cliente_http, ventas)
    ruc_invalido = _crear(cliente_http, ventas, nro_documento="20555841094")
    dni_invalido = _crear(cliente_http, ventas, tipo_documento="1", nro_documento="1234567")
    tipo_invalido = _crear(cliente_http, ventas, tipo_documento="9")

    assert duplicado.status_code == 409
    assert duplicado.json()["codigo"] == "CLIENTE_DUPLICADO"
    assert ruc_invalido.json()["codigo"] == "DOCUMENTO_INVALIDO"
    assert dni_invalido.json()["codigo"] == "DOCUMENTO_INVALIDO"
    assert tipo_invalido.json()["codigo"] == "VALIDACION"


def test_alta_de_persona_con_dni(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    respuesta = _crear(
        cliente_http,
        sesion_de("VENTAS"),
        nombre_empresa="Juan Pérez",
        tipo_documento="1",
        nro_documento="45678912",
    )

    assert respuesta.status_code == 201
    assert respuesta.json()["direcciones"] == []


def test_solo_quien_tiene_permiso_de_escritura_registra(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    contabilidad = sesion_de("CONTABILIDAD")

    assert _crear(cliente_http, contabilidad).status_code == 403
    assert cliente_http.get(URL, headers=contabilidad.cabeceras).status_code == 200


# ----------------------------------------------------------------------------- edición


def test_editar_nombre_y_desactivar(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db, nombre="NOMBRE ANTERIOR S.A.")

    respuesta = cliente_http.patch(
        f"{URL}/{id_cliente}",
        json={"nombre_empresa": "nombre  nuevo s.a.", "activo": False},
        headers=ventas.cabeceras,
    )

    assert respuesta.status_code == 200
    assert respuesta.json()["nombre_empresa"] == "NOMBRE NUEVO S.A."
    assert respuesta.json()["activo"] is False
    evento = _eventos(db, "cliente", id_cliente)[-1]
    assert evento.antes == {"nombre_empresa": "NOMBRE ANTERIOR S.A.", "activo": True}
    assert evento.despues == {"nombre_empresa": "NOMBRE NUEVO S.A.", "activo": False}


def test_el_documento_no_cambia_si_hay_comprobantes(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    sin_comprobantes = f.crear_cliente(db)
    con_comprobantes = f.crear_cliente(db)
    f.crear_comprobante(db, id_cliente=con_comprobantes)

    corregido = cliente_http.patch(
        f"{URL}/{sin_comprobantes}", json={"nro_documento": RUC_GM}, headers=ventas.cabeceras
    )
    bloqueado = cliente_http.patch(
        f"{URL}/{con_comprobantes}",
        json={"nro_documento": f.ruc_valido()},
        headers=ventas.cabeceras,
    )

    assert corregido.json()["nro_documento"] == RUC_GM
    assert bloqueado.status_code == 422
    assert bloqueado.json()["codigo"] == "DOCUMENTO_CON_COMPROBANTES"


def test_patch_valida_el_cuerpo(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db)

    for cuerpo in ({}, {"nombre_empresa": None}, {"desconocido": 1}):
        respuesta = cliente_http.patch(f"{URL}/{id_cliente}", json=cuerpo, headers=ventas.cabeceras)
        assert respuesta.status_code == 422, cuerpo


# ----------------------------------------------------------------------------- direcciones


def test_nueva_principal_reemplaza_a_la_anterior(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db)
    anterior = f.crear_direccion(db, id_cliente, principal=True)

    nueva = cliente_http.post(
        f"{URL}/{id_cliente}/direcciones",
        json={"direccion": "JR. NUEVO 456 - CUSCO", "es_principal": True},
        headers=ventas.cabeceras,
    )
    direcciones = cliente_http.get(f"{URL}/{id_cliente}/direcciones", headers=ventas.cabeceras)

    assert nueva.status_code == 201
    principales = [d["id_direccion"] for d in direcciones.json() if d["es_principal"]]
    assert principales == [nueva.json()["id_direccion"]]
    assert anterior in [d["id_direccion"] for d in direcciones.json()]


def test_marcar_como_principal_y_desactivar(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db)
    principal = f.crear_direccion(db, id_cliente, principal=True)
    otra = f.crear_direccion(db, id_cliente, principal=False)
    base = f"{URL}/{id_cliente}/direcciones"

    bloqueada = cliente_http.patch(
        f"{base}/{principal}", json={"activa": False}, headers=ventas.cabeceras
    )
    cambio = cliente_http.patch(
        f"{base}/{otra}", json={"es_principal": True}, headers=ventas.cabeceras
    )
    desactivada = cliente_http.patch(
        f"{base}/{principal}", json={"activa": False}, headers=ventas.cabeceras
    )

    assert bloqueada.json()["codigo"] == "PRINCIPAL_INACTIVA"
    assert cambio.json()["es_principal"] is True
    assert desactivada.json() == {
        "id_direccion": principal,
        "direccion": desactivada.json()["direccion"],
        "es_principal": False,
        "activa": False,
    }


def test_direccion_usada_en_comprobantes_no_cambia_de_texto(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db)
    usada = f.crear_direccion(db, id_cliente, principal=True)
    libre = f.crear_direccion(db, id_cliente)
    f.crear_comprobante(db, id_cliente=id_cliente, id_direccion=usada)
    base = f"{URL}/{id_cliente}/direcciones"

    bloqueada = cliente_http.patch(
        f"{base}/{usada}", json={"direccion": "OTRO TEXTO 1"}, headers=ventas.cabeceras
    )
    corregida = cliente_http.patch(
        f"{base}/{libre}", json={"direccion": "AV.  CORREGIDA 1"}, headers=ventas.cabeceras
    )

    assert bloqueada.json()["codigo"] == "DIRECCION_EN_USO"
    assert corregida.json()["direccion"] == "AV. CORREGIDA 1"


def test_direccion_duplicada_o_ajena(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    ventas = sesion_de("VENTAS")
    id_cliente = f.crear_cliente(db)
    f.crear_direccion(db, id_cliente, direccion="AV. UNICA 1 - LIMA")
    ajena = f.crear_direccion(db, f.crear_cliente(db))

    duplicada = cliente_http.post(
        f"{URL}/{id_cliente}/direcciones",
        json={"direccion": "AV. UNICA 1 - LIMA"},
        headers=ventas.cabeceras,
    )
    de_otro = cliente_http.patch(
        f"{URL}/{id_cliente}/direcciones/{ajena}",
        json={"activa": False},
        headers=ventas.cabeceras,
    )

    assert duplicada.json()["codigo"] == "DIRECCION_DUPLICADA"
    assert de_otro.json()["codigo"] == "DIRECCION_AJENA"
