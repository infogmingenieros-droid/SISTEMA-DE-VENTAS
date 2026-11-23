"""Conciliación de los depósitos con los estados de cuenta de las cuentas de GM."""

from datetime import date
from decimal import Decimal
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app.models.auditoria import EventoAuditoriaDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba

URL = "/api/v1/cobranzas"


@pytest.fixture
def contabilidad(sesion_de: CrearSesion) -> SesionPrueba:
    return sesion_de("CONTABILIDAD")


@pytest.fixture
def cuenta(db: Session) -> int:
    return f.crear_cuenta_empresa(db)


def _enviar(
    cliente: TestClient, metodo: str, url: str, sesion: SesionPrueba, cuerpo: Any = None
) -> httpx.Response:
    respuesta: httpx.Response = cliente.request(metodo, url, json=cuerpo, headers=sesion.cabeceras)
    return respuesta


def _abono(**cambios: Any) -> dict[str, Any]:
    return {
        "fecha_operacion": "2026-02-02",
        "numero_operacion": "0123456",
        "descripcion": "TRAN.CTAS.TERC. CLIENTE SAC",
        "monto": "1038.00",
        **cambios,
    }


def _importar(
    cliente: TestClient, sesion: SesionPrueba, cuenta: int, *abonos: dict[str, Any]
) -> dict[str, Any]:
    respuesta = _enviar(
        cliente,
        "POST",
        f"{URL}/movimientos",
        sesion,
        {"id_cuenta_empresa": cuenta, "movimientos": list(abonos)},
    )
    assert respuesta.status_code == 200, respuesta.text
    datos: dict[str, Any] = respuesta.json()
    return datos


def _depositar(
    cliente: TestClient, sesion: SesionPrueba, cuenta: int, **cambios: Any
) -> dict[str, Any]:
    cuerpo = {
        "id_cuenta_empresa": cuenta,
        "fecha_abono": "2026-02-02",
        "monto": "1038.00",
        "numero_operacion": "123456",
        "canal": "TRANSFERENCIA",
        **cambios,
    }
    respuesta = _enviar(cliente, "POST", f"{URL}/depositos", sesion, cuerpo)
    assert respuesta.status_code == 201, respuesta.text
    datos: dict[str, Any] = respuesta.json()
    return datos


def _deposito(cliente: TestClient, sesion: SesionPrueba, id_deposito: int) -> dict[str, Any]:
    datos: dict[str, Any] = _enviar(cliente, "GET", f"{URL}/depositos/{id_deposito}", sesion).json()
    return datos


# ----------------------------------------------------------------------------- automática


def test_concilia_por_numero_de_operacion(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    deposito = _depositar(cliente_http, contabilidad, cuenta, fecha_abono="2026-02-01")

    resultado = _importar(cliente_http, contabilidad, cuenta, _abono())

    assert (resultado["importados"], resultado["conciliados"]) == (1, 1)
    detalle = resultado["detalle"][0]
    assert (detalle["resultado"], detalle["id_deposito"]) == ("CONCILIADO", deposito["id_deposito"])
    assert "número de operación" in detalle["observacion"]
    assert "difiere" in detalle["observacion"]  # el depósito se registró con otra fecha
    conciliado = _deposito(cliente_http, contabilidad, deposito["id_deposito"])
    assert (conciliado["conciliado"], conciliado["id_movimiento"]) == (
        True,
        detalle["id_movimiento"],
    )
    evento = db.scalars(
        select(EventoAuditoriaDB).where(EventoAuditoriaDB.accion == "IMPORTAR")
    ).one()
    assert evento.despues is not None and evento.despues["resultado"] == {"CONCILIADO": 1}


def test_mismo_numero_con_otro_monto_queda_observado(
    cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _depositar(cliente_http, contabilidad, cuenta, monto="1000.00")

    detalle = _importar(cliente_http, contabilidad, cuenta, _abono())["detalle"][0]

    assert (detalle["resultado"], detalle["id_deposito"]) == ("OBSERVADO", None)
    assert "monto difiere" in detalle["observacion"]


def test_concilia_un_historico_por_fecha_y_monto_y_lo_completa(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    historico = f.crear_deposito_historico(db, monto=Decimal("1038.00"), fecha=date(2026, 2, 2))

    detalle = _importar(cliente_http, contabilidad, cuenta, _abono())["detalle"][0]

    assert (detalle["resultado"], detalle["id_deposito"]) == ("CONCILIADO", historico)
    assert "fecha y monto" in detalle["observacion"]
    cuenta_y_operacion = db.execute(
        text(
            "SELECT IdCuentaEmpresa, NumeroOperacion FROM depositosbanco "
            "WHERE IdDepositoBancario = :d"
        ),
        {"d": historico},
    ).one()
    assert tuple(cuenta_y_operacion) == (cuenta, "0123456")


def test_coincidencias_ambiguas_quedan_pendientes(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    for _ in range(2):
        f.crear_deposito_historico(db, monto=Decimal("500.00"), fecha=date(2026, 2, 5))
    f.crear_deposito_historico(db, monto=Decimal("700.00"), fecha=date(2026, 2, 6))

    resultado = _importar(
        cliente_http,
        contabilidad,
        cuenta,
        _abono(fecha_operacion="2026-02-05", monto="500.00", numero_operacion="1"),
        _abono(fecha_operacion="2026-02-06", monto="700.00", numero_operacion="2"),
        _abono(fecha_operacion="2026-02-06", monto="700.00", numero_operacion="3"),
        _abono(fecha_operacion="2026-02-07", monto="99.00", numero_operacion="4"),
    )

    observaciones = [d["observacion"] for d in resultado["detalle"]]
    assert [d["resultado"] for d in resultado["detalle"]] == ["PENDIENTE"] * 4
    assert "2 depósitos" in observaciones[0]
    assert "2 abonos" in observaciones[1] and "2 abonos" in observaciones[2]
    assert observaciones[3] is None

    # A mano se elige el depósito histórico, y se le completan la cuenta y el número.
    historico = db.execute(
        text(
            "SELECT MIN(IdDepositoBancario) FROM depositosbanco "
            "WHERE MontoTotalDepositado = 500 AND FechaAbono = '2026-02-05'"
        )
    ).scalar_one()
    id_movimiento = resultado["detalle"][0]["id_movimiento"]
    conciliado = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/{id_movimiento}/conciliar",
        contabilidad,
        {"id_deposito": historico},
    )
    assert conciliado.json()["estado"] == "CONCILIADO"
    assert _deposito(cliente_http, contabilidad, historico)["id_cuenta_empresa"] == cuenta
    inexistente = _enviar(
        cliente_http, "POST", f"{URL}/movimientos/999999/excluir", contabilidad, {"motivo": "x"}
    )
    assert inexistente.status_code == 404


def test_un_abono_ya_importado_no_se_repite(
    cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _importar(cliente_http, contabilidad, cuenta, _abono())

    resultado = _importar(cliente_http, contabilidad, cuenta, _abono(), _abono(monto="5.00"))
    en_el_mismo_lote = _importar(
        cliente_http, contabilidad, cuenta, _abono(monto="7.00"), _abono(monto="7.00")
    )

    assert (resultado["duplicados"], resultado["importados"]) == (1, 1)
    assert resultado["detalle"][0]["id_movimiento"] is not None
    assert [d["resultado"] for d in en_el_mismo_lote["detalle"]] == ["PENDIENTE", "DUPLICADO"]


def test_solo_cuentas_de_cobro(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba
) -> None:
    detracciones = f.crear_cuenta_empresa(db, banco=4, tipo="DETRACCIONES")
    cuerpo = {"id_cuenta_empresa": detracciones, "movimientos": [_abono()]}

    respuesta = _enviar(cliente_http, "POST", f"{URL}/movimientos", contabilidad, cuerpo)
    inexistente = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos",
        contabilidad,
        {**cuerpo, "id_cuenta_empresa": 999999},
    )

    assert respuesta.json()["codigo"] == "CUENTA_INVALIDA"
    assert inexistente.json()["codigo"] == "CUENTA_INEXISTENTE"


# ----------------------------------------------------------------------------- manual


def test_conciliacion_manual_y_reapertura(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    abono = _importar(cliente_http, contabilidad, cuenta, _abono(numero_operacion="999"))
    id_movimiento = abono["detalle"][0]["id_movimiento"]
    url = f"{URL}/movimientos/{id_movimiento}"
    correcto = _depositar(cliente_http, contabilidad, cuenta, fecha_abono="2026-02-03")
    otro_monto = _depositar(cliente_http, contabilidad, cuenta, monto="1.00", numero_operacion="7")
    otra_cuenta = _depositar(
        cliente_http, contabilidad, f.crear_cuenta_empresa(db, banco=2), numero_operacion="8"
    )

    def conciliar(id_deposito: int) -> httpx.Response:
        return _enviar(
            cliente_http, "POST", f"{url}/conciliar", contabilidad, {"id_deposito": id_deposito}
        )

    assert conciliar(otro_monto["id_deposito"]).json()["codigo"] == "MONTO_DISTINTO"
    assert conciliar(otra_cuenta["id_deposito"]).json()["codigo"] == "CUENTA_DISTINTA"
    assert conciliar(999999).json()["codigo"] == "DEPOSITO_INEXISTENTE"
    conciliado = conciliar(correcto["id_deposito"])
    assert conciliado.status_code == 200, conciliado.text
    assert (conciliado.json()["estado"], conciliado.json()["id_deposito"]) == (
        "CONCILIADO",
        correcto["id_deposito"],
    )
    assert conciliar(correcto["id_deposito"]).json()["codigo"] == "YA_CONCILIADO"

    # Un depósito conciliado no se anula ni cambia su monto sin reabrir el abono.
    deposito_url = f"{URL}/depositos/{correcto['id_deposito']}"
    motivo = {"motivo": "Revisión"}
    anular = _enviar(cliente_http, "POST", f"{deposito_url}/anular", contabilidad, motivo)
    cambiar = _enviar(cliente_http, "PATCH", deposito_url, contabilidad, {"monto": "1.00"})
    assert anular.json()["codigo"] == cambiar.json()["codigo"] == "DEPOSITO_CONCILIADO"

    segundo = _importar(cliente_http, contabilidad, cuenta, _abono(numero_operacion="1000"))
    id_segundo = segundo["detalle"][0]["id_movimiento"]
    ya_usado = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/{id_segundo}/conciliar",
        contabilidad,
        {"id_deposito": correcto["id_deposito"]},
    )
    assert ya_usado.json()["codigo"] == "DEPOSITO_CONCILIADO"

    reabierto = _enviar(cliente_http, "POST", f"{url}/reabrir", contabilidad, motivo)
    otra_vez = _enviar(cliente_http, "POST", f"{url}/reabrir", contabilidad, motivo)
    assert (reabierto.json()["estado"], reabierto.json()["id_deposito"]) == ("PENDIENTE", None)
    assert otra_vez.json()["codigo"] == "NO_CONCILIADO"
    anulado = _enviar(cliente_http, "POST", f"{deposito_url}/anular", contabilidad, motivo)
    assert anulado.status_code == 200
    assert conciliar(correcto["id_deposito"]).json()["codigo"] == "DEPOSITO_ANULADO"


def test_registrar_el_deposito_desde_el_abono(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    factura = f.crear_comprobante(db, id_cliente=f.crear_cliente(db))
    f.crear_detraccion(db, factura, estado="PENDIENTE")
    id_movimiento = _importar(cliente_http, contabilidad, cuenta, _abono())["detalle"][0][
        "id_movimiento"
    ]
    url = f"{URL}/movimientos/{id_movimiento}/registrar-deposito"
    cuerpo = {
        "canal": "TRANSFERENCIA",
        "observacion": "Abono identificado con el cliente",
        "aplicaciones": [{"id_comprobante": factura, "monto_aplicado": "1038.00"}],
    }

    movimiento = _enviar(cliente_http, "POST", url, contabilidad, cuerpo)
    otra_vez = _enviar(cliente_http, "POST", url, contabilidad, cuerpo)

    assert movimiento.status_code == 200, movimiento.text
    datos = movimiento.json()
    assert datos["estado"] == "CONCILIADO"
    deposito = _deposito(cliente_http, contabilidad, datos["id_deposito"])
    assert (deposito["fecha_abono"], deposito["monto"], deposito["numero_operacion"]) == (
        "2026-02-02",
        "1038.00",
        "0123456",
    )
    assert deposito["estado_aplicacion"] == "APLICADO"
    assert otra_vez.json()["codigo"] == "YA_CONCILIADO"


def test_abono_que_no_es_cobranza(
    cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    id_movimiento = _importar(cliente_http, contabilidad, cuenta, _abono())["detalle"][0][
        "id_movimiento"
    ]
    url = f"{URL}/movimientos/{id_movimiento}"
    deposito = _depositar(cliente_http, contabilidad, cuenta, numero_operacion="X-1")

    excluido = _enviar(
        cliente_http,
        "POST",
        f"{url}/excluir",
        contabilidad,
        {"motivo": "Transferencia desde la cuenta BBVA de GM"},
    )
    conciliar = _enviar(
        cliente_http,
        "POST",
        f"{url}/conciliar",
        contabilidad,
        {"id_deposito": deposito["id_deposito"]},
    )
    reabierto = _enviar(cliente_http, "POST", f"{url}/reabrir", contabilidad, {"motivo": "Error"})

    assert excluido.json()["estado"] == "NO_COBRANZA"
    assert conciliar.json()["codigo"] == "NO_COBRANZA"
    assert reabierto.json()["estado"] == "PENDIENTE"
    listado = _enviar(
        cliente_http,
        "GET",
        f"{URL}/movimientos?id_cuenta_empresa={cuenta}&estado=PENDIENTE"
        "&desde=2026-02-01&hasta=2026-02-28",
        contabilidad,
    ).json()
    assert [m["id_movimiento"] for m in listado["items"]] == [id_movimiento]


def test_reprocesar_tras_registrar_los_depositos(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _importar(cliente_http, contabilidad, cuenta, _abono())
    f.crear_deposito_historico(db, monto=Decimal("1038.00"), fecha=date(2026, 2, 2))

    respuesta = _enviar(
        cliente_http,
        "POST",
        f"{URL}/movimientos/reprocesar",
        contabilidad,
        {"id_cuenta_empresa": cuenta},
    )

    assert respuesta.status_code == 200, respuesta.text
    assert (respuesta.json()["revisados"], respuesta.json()["conciliados"]) == (1, 1)


def test_resumen_de_la_conciliacion(
    db: Session, cliente_http: TestClient, contabilidad: SesionPrueba, cuenta: int
) -> None:
    _depositar(cliente_http, contabilidad, cuenta)
    _depositar(cliente_http, contabilidad, cuenta, monto="10.00", numero_operacion="SIN-EC")
    f.crear_deposito_historico(db, monto=Decimal("3.00"), fecha=date(2026, 2, 9))
    _importar(
        cliente_http,
        contabilidad,
        cuenta,
        _abono(),
        _abono(numero_operacion="NUEVO", monto="250.00"),
    )

    resumen = cliente_http.get(
        f"{URL}/conciliacion",
        params={"id_cuenta_empresa": cuenta, "desde": "2026-02-01", "hasta": "2026-02-28"},
        headers=contabilidad.cabeceras,
    ).json()

    assert resumen["abonos_por_estado"] == {
        "CONCILIADO": {"cantidad": 1, "monto": "1038.00"},
        "PENDIENTE": {"cantidad": 1, "monto": "250.00"},
    }
    assert resumen["depositos_registrados"] == {"cantidad": 2, "monto": "1048.00"}
    assert resumen["depositos_conciliados"]["cantidad"] == 1
    assert resumen["depositos_sin_estado_de_cuenta"] == {"cantidad": 1, "monto": "10.00"}
    assert resumen["abonos_por_identificar"] == {"cantidad": 1, "monto": "250.00"}
    assert resumen["depositos_historicos_sin_cuenta"] == {"cantidad": 1, "monto": "3.00"}
    assert (resumen["banco"], resumen["conciliado"]) == ("BCP", False)


def test_permisos_de_conciliacion(
    cliente_http: TestClient, sesion_de: CrearSesion, cuenta: int
) -> None:
    ventas = sesion_de("VENTAS")
    cuerpo = {"id_cuenta_empresa": cuenta, "movimientos": [_abono()]}

    assert _enviar(cliente_http, "GET", f"{URL}/movimientos", ventas).status_code == 200
    assert _enviar(cliente_http, "POST", f"{URL}/movimientos", ventas, cuerpo).status_code == 403
