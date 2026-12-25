"""Detracciones: plazos, constancias, autodetracción, conciliación con el extracto y feriados."""

from datetime import date, timedelta
from decimal import Decimal
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.core.tiempo import hoy_peru
from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba, consultas_ejecutadas

URL = "/api/v1/detracciones"
HOY = hoy_peru()
RUC_GM = "20555841095"
ENLACE = "https://drive.google.com/file/d/constancia/view"


@pytest.fixture
def contabilidad(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("CONTABILIDAD")


def _factura_con_detraccion(
    db: Session, *, cliente: int | None = None, fecha: date = date(2026, 1, 15), **detraccion: Any
) -> tuple[int, int]:
    """Factura histórica (total 1 180) con detracción; por defecto PENDIENTE de 142."""
    id_cliente = cliente or f.crear_cliente(db)
    factura = f.crear_comprobante(db, id_cliente=id_cliente, fecha=fecha)
    f.crear_detraccion(db, factura, **{"estado": "PENDIENTE", **detraccion})
    return id_cliente, factura


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: Any = None
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _constancia(**cambios: Any) -> dict[str, Any]:
    return {
        "numero_constancia": "12345678",
        "fecha_deposito": "2026-01-20",
        "monto_depositado": "142.00",
        "depositado_por": "CLIENTE",
        "hipervinculo": ENLACE,
        **cambios,
    }


def _numero(db: Session, id_factura: int) -> tuple[str, int]:
    serie, correlativo = db.execute(
        text("SELECT Serie, Correlativo FROM comprobantespago WHERE IdComprobante = :c"),
        {"c": id_factura},
    ).one()
    return str(serie), int(correlativo)


# ----------------------------------------------------------------------------- consulta y plazos


def test_detraccion_pendiente_con_su_plazo(db: Session, cliente_lector: TestClient) -> None:
    id_cliente, factura = _factura_con_detraccion(db)

    datos = cliente_lector.get(f"{URL}/{factura}").json()

    assert datos["estado"] == "PENDIENTE"
    assert datos["numero_comprobante"].startswith("E001-")
    assert Decimal(datos["total_factura"]) == Decimal("1180.00")
    plazo = datos["plazo"]
    assert plazo["obligado"] == "CLIENTE"
    assert plazo["vencimiento"] == "2026-02-06"  # quinto día hábil de febrero
    assert plazo["dias_atraso"] == max(0, (HOY - date(2026, 2, 6)).days)
    assert plazo["vencida"] is (date(2026, 2, 6) < HOY)
    listado = cliente_lector.get(URL, params={"id_contratante": id_cliente}).json()
    assert [d["id_comprobante"] for d in listado["items"]] == [factura]


def test_inexistente_y_estado_invalido(cliente_lector: TestClient) -> None:
    assert cliente_lector.get(f"{URL}/999999").status_code == 404
    assert cliente_lector.get(URL, params={"estado": "INVENTADO"}).status_code == 422


def test_pago_parcial_adelanta_el_vencimiento(db: Session, cliente_lector: TestClient) -> None:
    _, factura = _factura_con_detraccion(db)
    f.registrar_pago(db, factura, monto=Decimal("500.00"), fecha=date(2026, 1, 20))

    plazo = cliente_lector.get(f"{URL}/{factura}").json()["plazo"]

    assert (plazo["obligado"], plazo["vencimiento"]) == ("CLIENTE", "2026-01-20")
    assert plazo["aviso"] is None


def test_pago_anterior_a_la_emision_avisa_sin_bloquear(
    db: Session, cliente_lector: TestClient
) -> None:
    _, factura = _factura_con_detraccion(db)  # emitida el 15/01/2026
    f.registrar_pago(db, factura, monto=Decimal("500.00"), fecha=date(2026, 1, 10))

    plazo = cliente_lector.get(f"{URL}/{factura}").json()["plazo"]

    assert (plazo["obligado"], plazo["vencimiento"]) == ("CLIENTE", "2026-01-10")
    assert plazo["aviso"] == (
        "Pago anterior a la emisión: el abono del 10/01/2026 es previo a la factura del "
        "15/01/2026. Si no es un adelanto, corrija la fecha del depósito."
    )


def test_pago_total_obliga_a_gm_a_autodetraer(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db)
    f.registrar_pago(db, factura, monto=Decimal("1180.00"), fecha=date(2026, 1, 25))

    datos = _enviar(cliente_http, "GET", f"{URL}/{factura}", contabilidad).json()
    proveedor = cliente_http.get(
        f"{URL}/vencimientos", params={"obligado": "PROVEEDOR"}, headers=contabilidad.cabeceras
    ).json()
    resumen = _enviar(cliente_http, "GET", f"{URL}/resumen", contabilidad).json()

    assert datos["plazo"]["obligado"] == "PROVEEDOR"
    assert datos["plazo"]["vencimiento"] == "2026-01-30"  # quinto día hábil siguiente
    assert Decimal(datos["pagado"]) == Decimal("1180.00")
    assert [d["id_comprobante"] for d in proveedor["items"]] == [factura]
    assert resumen["autodetracciones_requeridas"] == 1

    autodetraccion = _enviar(
        cliente_http,
        "POST",
        f"{URL}/{factura}/constancia",
        contabilidad,
        _constancia(depositado_por="PROVEEDOR", fecha_deposito="2026-01-28"),
    )
    assert autodetraccion.json()["depositado_por"] == "PROVEEDOR"
    assert autodetraccion.json()["plazo"] is None


def test_feriados_en_el_plazo(db: Session, cliente_lector: TestClient) -> None:
    # Abril 2026: Jueves y Viernes Santo son feriados (semilla de la migración 013).
    _, factura = _factura_con_detraccion(db, fecha=date(2026, 3, 10))

    plazo = cliente_lector.get(f"{URL}/{factura}").json()["plazo"]

    assert plazo["vencimiento"] == "2026-04-09"


def test_vencimientos_ordenados_y_filtrados(db: Session, cliente_lector: TestClient) -> None:
    _, tardia = _factura_con_detraccion(db, fecha=date(2026, 3, 10))  # vence 2026-04-09
    _, temprana = _factura_con_detraccion(db, fecha=date(2026, 3, 10))
    f.registrar_pago(db, temprana, monto=Decimal("100.00"), fecha=date(2026, 3, 12))
    _, factura_registrada = _factura_con_detraccion(
        db, fecha=date(2026, 3, 10), estado="REGISTRADA", fecha_deposito=date(2026, 3, 12)
    )

    todas = cliente_lector.get(f"{URL}/vencimientos").json()
    hasta_marzo = cliente_lector.get(
        f"{URL}/vencimientos", params={"vencen_hasta": "2026-03-31"}
    ).json()

    assert [d["id_comprobante"] for d in todas["items"]] == [temprana, tardia]
    assert factura_registrada not in [d["id_comprobante"] for d in todas["items"]]
    assert [d["id_comprobante"] for d in hasta_marzo["items"]] == [temprana]


def test_listado_y_vencimientos_por_lote(db: Session, cliente_lector: TestClient) -> None:
    """Cliente, pagos y conciliación de todas las filas en tres consultas: igual que el detalle."""
    cliente = f.crear_cliente(db, nombre="CLIENTE CON DOS FACTURAS S.A.C.")
    _, con_pago = _factura_con_detraccion(db, cliente=cliente, fecha=date(2026, 3, 10))
    f.registrar_pago(db, con_pago, monto=Decimal("100.00"), fecha=date(2026, 3, 12))
    f.registrar_pago(db, con_pago, monto=Decimal("200.00"), fecha=date(2026, 3, 20))
    _factura_con_detraccion(db, cliente=cliente, fecha=date(2026, 3, 11))
    _factura_con_detraccion(
        db, fecha=date(2026, 3, 12), estado="REGISTRADA", fecha_deposito=date(2026, 3, 13)
    )

    listado = cliente_lector.get(URL).json()
    assert listado["total"] == 3
    for item in listado["items"]:
        detalle = cliente_lector.get(f"{URL}/{item['id_comprobante']}").json()
        assert {k: v for k, v in detalle.items() if k in item} == item
    pagada = next(d for d in listado["items"] if d["id_comprobante"] == con_pago)
    assert Decimal(pagada["pagado"]) == Decimal("300.00")

    def consultas(url: str, **parametros: object) -> int:
        with consultas_ejecutadas(db) as sentencias:
            assert cliente_lector.get(url, params=parametros).status_code == 200
        return len(sentencias)

    listado_1, listado_3 = consultas(URL, limite=1), consultas(URL, limite=3)
    vencimientos_con_2 = consultas(f"{URL}/vencimientos")
    for dia in (13, 14, 15):
        _factura_con_detraccion(db, cliente=cliente, fecha=date(2026, 3, dia))
    db.flush()

    assert listado_1 == listado_3
    assert consultas(f"{URL}/vencimientos") == vencimientos_con_2  # 5 pendientes, mismas consultas


# ----------------------------------------------------------------------------- constancias


def test_registrar_constancia_del_cliente(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db)

    respuesta = _enviar(
        cliente_http, "POST", f"{URL}/{factura}/constancia", contabilidad, _constancia()
    )

    assert respuesta.status_code == 200, respuesta.text
    datos = respuesta.json()
    assert datos["estado"] == "REGISTRADA"
    assert (datos["numero_constancia"], datos["fecha_deposito"]) == ("12345678", "2026-01-20")
    assert Decimal(datos["monto_depositado"]) == Decimal("142.00")
    assert datos["hipervinculo"] == ENLACE
    assert datos["plazo"] is None
    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.entidad == "detraccion", EventoAuditoriaDB.accion == "ACTUALIZAR"
        )
    ).one()
    assert evento.antes is not None and evento.antes["estado"] == "PENDIENTE"
    assert evento.despues is not None and evento.despues["numero_constancia"] == "12345678"


def test_validaciones_de_la_constancia(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, sesion_de: CrearSesion
) -> None:
    id_cliente, factura = _factura_con_detraccion(db)
    otra = f.crear_comprobante(db, id_cliente=id_cliente, fecha=date(2026, 1, 15))
    f.crear_detraccion(db, otra, constancia="YA-USADA-1")
    no_sujeta = f.crear_comprobante(db, id_cliente=id_cliente, fecha=date(2026, 1, 15))
    f.crear_detraccion(db, no_sujeta, estado="NO_APLICA")
    url = f"{URL}/{factura}/constancia"
    manana = (HOY + timedelta(days=1)).isoformat()

    casos: list[tuple[str, dict[str, Any], int, str]] = [
        (url, _constancia(fecha_deposito="2026-01-10"), 422, "FECHA_ANTERIOR"),
        (url, _constancia(fecha_deposito=manana), 422, "FECHA_FUTURA"),
        (url, _constancia(monto_depositado="150.00"), 422, "OBSERVACION_REQUERIDA"),
        (url, _constancia(numero_constancia="YA-USADA-1"), 409, "CONSTANCIA_DUPLICADA"),
        (url, _constancia(hipervinculo="http://x.pe/c"), 422, "VALIDACION"),
        (f"{URL}/{no_sujeta}/constancia", _constancia(), 422, "DETRACCION_NO_APLICA"),
    ]
    for ruta, cuerpo, estado, codigo in casos:
        respuesta = _enviar(cliente_http, "POST", ruta, contabilidad, cuerpo)
        assert (respuesta.status_code, respuesta.json()["codigo"]) == (estado, codigo), cuerpo

    con_observacion = _enviar(
        cliente_http,
        "POST",
        url,
        contabilidad,
        _constancia(
            monto_depositado="150.00", observacion="El cliente aplicó la tasa sobre otro total."
        ),
    )
    assert con_observacion.json()["estado"] == "REGISTRADA"
    assert _enviar(cliente_http, "POST", url, sesion_de("VENTAS"), _constancia()).status_code == 403


def test_constancia_no_ubicada(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db)
    _, registrada = _factura_con_detraccion(db, estado="REGISTRADA")
    cuerpo = {"observacion": "El cliente informa depósito pero no figura en la cuenta."}

    respuesta = _enviar(cliente_http, "POST", f"{URL}/{factura}/no-ubicada", contabilidad, cuerpo)
    invalida = _enviar(cliente_http, "POST", f"{URL}/{registrada}/no-ubicada", contabilidad, cuerpo)

    assert respuesta.json()["estado"] == "NO_UBICADA"
    assert respuesta.json()["plazo"] is not None  # sigue por depositar
    assert invalida.json()["codigo"] == "ESTADO_INVALIDO"


def test_completa_el_calculo_de_registros_historicos(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db, estado="NO_UBICADA", monto=None, porcentaje=None)
    db.execute(
        text(
            "UPDATE detracciones SET MontoDetraccion = NULL, PorcentajeDetraccion = NULL "
            "WHERE IdComprobante = :c"
        ),
        {"c": factura},
    )
    db.commit()

    respuesta = _enviar(
        cliente_http, "POST", f"{URL}/{factura}/constancia", contabilidad, _constancia()
    )

    datos = respuesta.json()
    assert (Decimal(datos["porcentaje"]), Decimal(datos["monto_detraccion"])) == (
        Decimal("12.00"),
        Decimal("142.00"),  # 12 % de 1 180 = 141.6 → 142
    )


# ----------------------------------------------------------------------------- conciliación


def _movimiento(**cambios: Any) -> dict[str, Any]:
    return {
        "numero_constancia": "BN-0001",
        "fecha_deposito": "2026-01-22",
        "monto": "142.00",
        **cambios,
    }


def _importar(
    cliente: TestClient, sesion: SesionPrueba, *movimientos: dict[str, Any], **extra: Any
) -> dict[str, Any]:
    respuesta = _enviar(
        cliente, "POST", f"{URL}/movimientos", sesion, {"movimientos": list(movimientos), **extra}
    )
    assert respuesta.status_code == 200, respuesta.text
    datos: dict[str, Any] = respuesta.json()
    return datos


def test_concilia_por_numero_de_constancia(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db, estado="REGISTRADA", constancia="BN-0001")

    primera = _importar(cliente_http, contabilidad, _movimiento())
    repetida = _importar(cliente_http, contabilidad, _movimiento())

    assert (primera["importados"], primera["conciliados"]) == (1, 1)
    assert primera["detalle"][0]["id_comprobante"] == factura
    assert (repetida["duplicados"], repetida["importados"]) == (1, 0)
    detalle = _enviar(cliente_http, "GET", f"{URL}/{factura}", contabilidad).json()
    assert detalle["conciliada"] is True

    # Una constancia conciliada no se corrige sin desconciliar.
    bloqueada = _enviar(
        cliente_http, "POST", f"{URL}/{factura}/constancia", contabilidad, _constancia()
    )
    assert bloqueada.json()["codigo"] == "DETRACCION_CONCILIADA"
    id_movimiento = primera["detalle"][0]["id_movimiento"]
    desconciliado = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/{id_movimiento}/desconciliar",
        contabilidad,
        {"motivo": "Revisión"},
    )
    assert desconciliado.json()["estado"] == "PENDIENTE"
    corregida = _enviar(
        cliente_http, "POST", f"{URL}/{factura}/constancia", contabilidad, _constancia()
    )
    assert corregida.json()["numero_constancia"] == "12345678"


def test_monto_distinto_queda_observado(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _factura_con_detraccion(db, estado="REGISTRADA", constancia="BN-0001")

    resultado = _importar(cliente_http, contabilidad, _movimiento(monto="150.00"))

    assert resultado["observados"] == 1
    assert "difiere" in resultado["detalle"][0]["observacion"]


def test_registra_la_constancia_por_el_comprobante_informado(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    del_cliente_id, del_cliente = _factura_con_detraccion(db)
    _, autodetraida = _factura_con_detraccion(db)
    _, desconocido = _factura_con_detraccion(db)
    ruc_cliente = db.execute(
        text("SELECT NroDocumento FROM contratantes WHERE IdContratante = :c"),
        {"c": del_cliente_id},
    ).scalar_one()

    def informado(numero: str, factura: int, ruc: str) -> dict[str, Any]:
        serie, correlativo = _numero(db, factura)
        return _movimiento(
            numero_constancia=numero,
            serie_comprobante=serie,
            numero_comprobante=correlativo,
            ruc_depositante=ruc,
        )

    resultado = _importar(
        cliente_http,
        contabilidad,
        informado("BN-0001", del_cliente, ruc_cliente),
        informado("BN-0002", autodetraida, RUC_GM),
        informado("BN-0003", desconocido, "20999999999"),
    )

    assert [r["resultado"] for r in resultado["detalle"]] == [
        "CONCILIADO",
        "CONCILIADO",
        "OBSERVADO",
    ]
    assert (
        _enviar(cliente_http, "GET", f"{URL}/{del_cliente}", contabilidad).json()["depositado_por"]
        == "CLIENTE"
    )
    gm = _enviar(cliente_http, "GET", f"{URL}/{autodetraida}", contabilidad).json()
    assert (gm["estado"], gm["depositado_por"], gm["numero_constancia"]) == (
        "REGISTRADA",
        "PROVEEDOR",
        "BN-0002",
    )
    assert "RUC depositante" in resultado["detalle"][2]["observacion"]


def test_candidato_unico_por_cliente_y_monto(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    id_cliente, factura = _factura_con_detraccion(db)
    ruc = db.execute(
        text("SELECT NroDocumento FROM contratantes WHERE IdContratante = :c"), {"c": id_cliente}
    ).scalar_one()
    otro_cliente, _ = _factura_con_detraccion(db)
    _factura_con_detraccion(db, cliente=otro_cliente)
    ruc_otro = db.execute(
        text("SELECT NroDocumento FROM contratantes WHERE IdContratante = :c"), {"c": otro_cliente}
    ).scalar_one()

    resultado = _importar(
        cliente_http,
        contabilidad,
        _movimiento(numero_constancia="BN-0001", ruc_depositante=ruc),
        _movimiento(numero_constancia="BN-0002", ruc_depositante=ruc_otro),
    )

    assert resultado["detalle"][0]["resultado"] == "CONCILIADO"
    assert resultado["detalle"][0]["id_comprobante"] == factura
    assert resultado["detalle"][1]["resultado"] == "PENDIENTE"
    assert "2 facturas candidatas" in resultado["detalle"][1]["observacion"]


def test_conciliacion_manual(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db)
    resultado = _importar(cliente_http, contabilidad, _movimiento())
    id_movimiento = resultado["detalle"][0]["id_movimiento"]
    url = f"{URL}/movimientos/{id_movimiento}/conciliar"

    sin_depositante = _enviar(cliente_http, "POST", url, contabilidad, {"id_comprobante": factura})
    conciliado = _enviar(
        cliente_http,
        "POST",
        url,
        contabilidad,
        {"id_comprobante": factura, "depositado_por": "CLIENTE"},
    )
    repetido = _enviar(cliente_http, "POST", url, contabilidad, {"id_comprobante": factura})

    assert sin_depositante.json()["codigo"] == "DEPOSITANTE_REQUERIDO"
    assert conciliado.json()["estado"] == "CONCILIADO"
    assert repetido.json()["codigo"] == "YA_CONCILIADO"
    detalle = _enviar(cliente_http, "GET", f"{URL}/{factura}", contabilidad).json()
    assert (detalle["estado"], detalle["numero_constancia"], detalle["conciliada"]) == (
        "REGISTRADA",
        "BN-0001",
        True,
    )
    pendientes = cliente_http.get(
        f"{URL}/movimientos", params={"estado": "CONCILIADO"}, headers=contabilidad.cabeceras
    ).json()
    assert pendientes["total"] == 1


def test_cuenta_de_importacion_debe_ser_de_detracciones(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    cuenta = _enviar(
        cliente_http,
        "POST",
        "/api/v1/cuentas-empresa",
        contabilidad,
        {"id_banco": 1, "moneda": "PEN", "tipo_cuenta": "CORRIENTE", "numero_cuenta": "193-555-0"},
    ).json()["id_cuenta_empresa"]

    respuesta = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos",
        contabilidad,
        {"id_cuenta_empresa": cuenta, "movimientos": [_movimiento()]},
    )

    assert respuesta.json()["codigo"] == "CUENTA_INVALIDA"


def test_resumen_de_detracciones(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _factura_con_detraccion(db)
    _factura_con_detraccion(db, estado="REGISTRADA")
    _factura_con_detraccion(db, estado="NO_APLICA")

    datos = _enviar(cliente_http, "GET", f"{URL}/resumen", contabilidad).json()

    estados = {e["estado"]: e["cantidad"] for e in datos["por_estado"]}
    assert estados == {"NO_APLICA": 1, "PENDIENTE": 1, "REGISTRADA": 1}
    assert datos["vencidas"] == (1 if date(2026, 2, 6) < HOY else 0)
    assert datos["registradas_sin_extracto"] == 1


# ----------------------------------------------------------------------------- feriados


def test_feriados(
    cliente_http: TestClient, admin: SesionPrueba, contabilidad: SesionPrueba
) -> None:
    listado = cliente_http.get(
        "/api/v1/feriados", params={"anio": 2026}, headers=contabilidad.cabeceras
    ).json()
    nuevo = {
        "fecha": "2026-12-24",
        "descripcion": "Día no laborable (sector público)",
        "tipo": "NO_LABORABLE",
    }

    creado = _enviar(cliente_http, "POST", "/api/v1/feriados", admin, nuevo)
    duplicado = _enviar(cliente_http, "POST", "/api/v1/feriados", admin, nuevo)
    sin_permiso = _enviar(cliente_http, "POST", "/api/v1/feriados", contabilidad, nuevo)
    eliminado = cliente_http.delete("/api/v1/feriados/2026-12-24", headers=admin.cabeceras)
    inexistente = cliente_http.delete("/api/v1/feriados/2026-12-24", headers=admin.cabeceras)

    assert len(listado) == 16
    assert creado.status_code == 201
    assert duplicado.json()["codigo"] == "FERIADO_DUPLICADO"
    assert sin_permiso.status_code == 403
    assert eliminado.status_code == 204
    assert inexistente.status_code == 404


# ----------------------------------------------------------------------------- base de datos


def test_trigger_impide_detraccion_en_nota_de_credito(db: Session) -> None:
    """La base es la última línea de defensa: el trigger rechaza la operación."""
    nc = f.crear_comprobante(db, id_cliente=f.crear_cliente(db), codigo_sunat="07")

    with pytest.raises(OperationalError) as error:
        f.crear_detraccion(db, nc)

    codigo, mensaje = error.value.orig.args  # type: ignore[union-attr]
    assert codigo == 1644
    assert "solo puede asociarse a un comprobante tipo 01" in mensaje


def test_observaciones_del_comprobante_informado(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, no_sujeta = _factura_con_detraccion(db, estado="NO_APLICA")
    _, con_otra = _factura_con_detraccion(db, estado="REGISTRADA", constancia="OTRA-1")
    _, posterior = _factura_con_detraccion(db, fecha=date(2026, 3, 1))

    def informado(numero: str, factura: int) -> dict[str, Any]:
        serie, correlativo = _numero(db, factura)
        return _movimiento(
            numero_constancia=numero,
            serie_comprobante=serie,
            numero_comprobante=correlativo,
            ruc_depositante=RUC_GM,
        )

    resultado = _importar(
        cliente_http,
        contabilidad,
        informado("BN-0001", no_sujeta),
        informado("BN-0002", con_otra),
        informado("BN-0003", posterior),  # depósito del 22/01 para una factura de marzo
        _movimiento(
            numero_constancia="BN-0004", serie_comprobante="E001", numero_comprobante=99999
        ),
    )

    observaciones = [r["observacion"] for r in resultado["detalle"]]
    assert [r["resultado"] for r in resultado["detalle"]] == [
        "OBSERVADO",
        "OBSERVADO",
        "OBSERVADO",
        "PENDIENTE",
    ]
    assert "no está sujeta" in observaciones[0]
    assert "otra constancia" in observaciones[1]
    assert "anterior a la factura" in observaciones[2]
    assert "No se encontró" in observaciones[3]


def test_conciliacion_manual_de_una_constancia_ya_registrada(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    _, factura = _factura_con_detraccion(db)
    _, otra = _factura_con_detraccion(db, estado="REGISTRADA", constancia="DISTINTA-9")
    resultado = _importar(cliente_http, contabilidad, _movimiento(numero_constancia="BN-0010"))
    id_movimiento = resultado["detalle"][0]["id_movimiento"]
    url = f"{URL}/movimientos/{id_movimiento}/conciliar"
    # La constancia se registra primero a mano y luego se concilia con el extracto.
    _enviar(
        cliente_http,
        "POST",
        f"{URL}/{factura}/constancia",
        contabilidad,
        _constancia(numero_constancia="BN-0010"),
    )

    distinta = _enviar(cliente_http, "POST", url, contabilidad, {"id_comprobante": otra})
    conciliado = _enviar(cliente_http, "POST", url, contabilidad, {"id_comprobante": factura})
    no_conciliado = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/999999/desconciliar",
        contabilidad,
        {"motivo": "Prueba"},
    )

    assert distinta.json()["codigo"] == "CONSTANCIA_DISTINTA"
    assert conciliado.json()["estado"] == "CONCILIADO"
    assert no_conciliado.status_code == 404
    otro_movimiento = _importar(
        cliente_http, contabilidad, _movimiento(numero_constancia="BN-0011")
    )
    id_otro = otro_movimiento["detalle"][0]["id_movimiento"]
    sin_enlace = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/{id_otro}/desconciliar",
        contabilidad,
        {"motivo": "Prueba"},
    )
    ya_conciliada = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/{id_otro}/conciliar",
        contabilidad,
        {"id_comprobante": factura},
    )
    assert sin_enlace.json()["codigo"] == "NO_CONCILIADO"
    assert ya_conciliada.json()["codigo"] == "DETRACCION_CONCILIADA"


def test_listado_con_filtros(db: Session, cliente_lector: TestClient) -> None:
    _factura_con_detraccion(db, fecha=date(2026, 1, 15))
    _, marzo = _factura_con_detraccion(db, fecha=date(2026, 3, 10))
    _factura_con_detraccion(db, fecha=date(2026, 3, 11), estado="NO_APLICA")

    datos = cliente_lector.get(
        URL, params={"estado": "PENDIENTE", "desde": "2026-03-01", "hasta": "2026-03-31"}
    ).json()

    assert [d["id_comprobante"] for d in datos["items"]] == [marzo]
