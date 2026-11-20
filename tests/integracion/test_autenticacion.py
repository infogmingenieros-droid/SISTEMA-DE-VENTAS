"""Inicio de sesión, bloqueo, refresco con rotación, cierre de sesión y cambio de clave."""

from datetime import timedelta

import httpx
from argon2 import PasswordHasher
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.tiempo import ahora_utc
from app.models.auditoria import EventoAuditoriaDB
from app.models.identidad import SesionDB, UsuarioDB
from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba, iniciar_sesion

LOGIN = "/api/v1/auth/login"
REFRESCAR = "/api/v1/auth/refrescar"
LOGOUT = "/api/v1/auth/logout"
YO = "/api/v1/auth/yo"
CAMBIAR = "/api/v1/auth/cambiar-clave"


def _login(cliente: TestClient, usuario: str, clave: str = f.CLAVE_PRUEBAS) -> httpx.Response:
    respuesta: httpx.Response = cliente.post(LOGIN, json={"usuario": usuario, "clave": clave})
    return respuesta


def _con_cookie(cliente: TestClient, ruta: str, refresco: str | None) -> httpx.Response:
    """Envía exactamente la cookie indicada (o ninguna), sin la del cliente."""
    cliente.cookies.clear()
    cabeceras = {"Cookie": f"gm_refresco={refresco}"} if refresco else {}
    respuesta: httpx.Response = cliente.post(ruta, headers=cabeceras)
    return respuesta


def _acciones(db: Session, id_usuario: int | None = None) -> list[str]:
    consulta = select(EventoAuditoriaDB.accion).order_by(EventoAuditoriaDB.id_evento)
    if id_usuario is not None:
        consulta = consulta.where(EventoAuditoriaDB.id_entidad == str(id_usuario))
    return list(db.scalars(consulta))


# ----------------------------------------------------------------------------- login


def test_login_entrega_token_cookie_segura_y_perfil(db: Session, cliente_http: TestClient) -> None:
    id_usuario, usuario = f.crear_usuario(db, roles=["CONTABILIDAD"])

    respuesta = _login(cliente_http, usuario)

    assert respuesta.status_code == 200
    assert respuesta.headers["Cache-Control"] == "no-store"
    cuerpo = respuesta.json()
    assert cuerpo["token_type"] == "bearer"  # noqa: S105 - tipo OAuth2
    assert cuerpo["expires_in"] == settings.ACCESO_MINUTOS * 60
    assert cuerpo["usuario"]["roles"] == ["CONTABILIDAD"]
    assert "comprobantes:emitir" in cuerpo["usuario"]["permisos"]
    assert "usuarios:gestionar" not in cuerpo["usuario"]["permisos"]

    cookie = respuesta.headers["set-cookie"].lower()
    assert "gm_refresco=" in cookie
    for atributo in ("httponly", "secure", "path=/api/v1/auth", "samesite=lax"):
        assert atributo in cookie
    assert "refresco" not in cuerpo  # el token de refresco nunca va en el cuerpo
    assert "INICIO_SESION" in _acciones(db, id_usuario)


def test_login_por_correo_sin_distinguir_mayusculas(db: Session, cliente_http: TestClient) -> None:
    _, usuario = f.crear_usuario(db)

    respuesta = _login(cliente_http, f"  {usuario.upper()}@PRUEBAS.LOCAL ")

    assert respuesta.status_code == 200


def test_mismo_mensaje_para_usuario_inexistente_y_clave_incorrecta(
    db: Session, cliente_http: TestClient
) -> None:
    _, usuario = f.crear_usuario(db)

    inexistente = _login(cliente_http, "no-existe")
    incorrecta = _login(cliente_http, usuario, "clave-equivocada")

    for respuesta in (inexistente, incorrecta):
        assert respuesta.status_code == 401
        assert respuesta.json()["codigo"] == "CREDENCIALES_INVALIDAS"
        assert respuesta.json()["detail"] == "Usuario o contraseña incorrectos."
    fallido = db.scalars(
        select(EventoAuditoriaDB).where(EventoAuditoriaDB.usuario == "no-existe")
    ).one()
    assert fallido.accion == "INICIO_SESION_FALLIDO"
    assert fallido.despues == {"motivo": "USUARIO_INEXISTENTE"}


def test_bloqueo_tras_intentos_fallidos_y_desbloqueo(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    id_usuario, usuario = f.crear_usuario(db)

    for _ in range(settings.LOGIN_INTENTOS_MAX):
        assert _login(cliente_http, usuario, "clave-equivocada").status_code == 401

    bloqueado = _login(cliente_http, usuario)  # incluso con la clave correcta
    assert bloqueado.status_code == 401
    assert bloqueado.json()["codigo"] == "USUARIO_BLOQUEADO"
    assert "USUARIO_BLOQUEADO" in _acciones(db, id_usuario)

    detalle = cliente_http.get(f"/api/v1/usuarios/{id_usuario}", headers=admin.cabeceras).json()
    assert detalle["bloqueado"] is True
    assert detalle["bloqueado_hasta"].endswith("Z") or "+00:00" in detalle["bloqueado_hasta"]

    desbloqueo = cliente_http.post(
        f"/api/v1/usuarios/{id_usuario}/desbloquear", headers=admin.cabeceras
    )
    assert desbloqueo.status_code == 204
    assert _login(cliente_http, usuario).status_code == 200


def test_el_bloqueo_vence_solo(db: Session, cliente_http: TestClient) -> None:
    id_usuario, usuario = f.crear_usuario(db)
    usuario_db = db.get(UsuarioDB, id_usuario)
    assert usuario_db is not None
    usuario_db.bloqueado_hasta = ahora_utc() - timedelta(seconds=1)
    usuario_db.intentos_fallidos = 3
    db.commit()

    assert _login(cliente_http, usuario).status_code == 200
    intentos, bloqueado_hasta, ultimo_acceso = db.execute(
        select(
            UsuarioDB.intentos_fallidos, UsuarioDB.bloqueado_hasta, UsuarioDB.ultimo_acceso_en
        ).where(UsuarioDB.id_usuario == id_usuario)
    ).one()
    assert intentos == 0
    assert bloqueado_hasta is None
    assert ultimo_acceso is not None


def test_usuario_desactivado_no_inicia_sesion(db: Session, cliente_http: TestClient) -> None:
    _, usuario = f.crear_usuario(db, activo=False)

    respuesta = _login(cliente_http, usuario)

    assert respuesta.status_code == 401
    assert respuesta.json()["codigo"] == "USUARIO_INACTIVO"


def test_hash_antiguo_se_actualiza_al_ingresar(db: Session, cliente_http: TestClient) -> None:
    id_usuario, usuario = f.crear_usuario(db)
    debil = PasswordHasher(time_cost=1, memory_cost=8, parallelism=1).hash(f.CLAVE_PRUEBAS)
    db.execute(
        text("UPDATE iam_usuario SET HashClave = :h WHERE IdUsuario = :u"),
        {"h": debil, "u": id_usuario},
    )
    db.commit()

    assert _login(cliente_http, usuario).status_code == 200

    nuevo = db.scalar(select(UsuarioDB.hash_clave).where(UsuarioDB.id_usuario == id_usuario))
    assert nuevo != debil
    assert nuevo is not None and nuevo.startswith("$argon2id$")


def test_login_valida_el_cuerpo(cliente_http: TestClient) -> None:
    respuesta = cliente_http.post(LOGIN, json={"usuario": "x", "clave": "y", "extra": 1})

    assert respuesta.status_code == 422


# ----------------------------------------------------------------------------- perfil


def test_perfil_del_usuario_actual(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    sesion = sesion_de("PRACTICANTE", permisos=("clientes:leer",))

    datos = cliente_http.get(YO, headers=sesion.cabeceras).json()

    assert datos["usuario"] == sesion.usuario
    assert datos["roles"] == ["PRACTICANTE"]
    assert datos["permisos"] == ["clientes:leer"]


# ----------------------------------------------------------------------------- refresco


def test_refresco_rota_el_token_y_mantiene_la_sesion(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()

    respuesta = _con_cookie(cliente_http, REFRESCAR, sesion.refresco)

    assert respuesta.status_code == 200
    nuevo_refresco = respuesta.cookies.get("gm_refresco")
    assert nuevo_refresco and nuevo_refresco != sesion.refresco
    nuevo_acceso = {"Authorization": f"Bearer {respuesta.json()['access_token']}"}
    assert cliente_http.get(YO, headers=nuevo_acceso).status_code == 200
    # El token de acceso anterior pertenece a la misma sesión: sigue siendo válido.
    assert cliente_http.get(YO, headers=sesion.cabeceras).status_code == 200


def test_reutilizar_un_refresco_revoca_toda_la_sesion(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    rotado = _con_cookie(cliente_http, REFRESCAR, sesion.refresco)
    vigente = rotado.cookies.get("gm_refresco")

    robo = _con_cookie(cliente_http, REFRESCAR, sesion.refresco)

    assert robo.status_code == 401
    assert robo.json()["codigo"] == "SESION_REVOCADA"
    assert _con_cookie(cliente_http, REFRESCAR, vigente).status_code == 401
    assert cliente_http.get(YO, headers=sesion.cabeceras).json()["codigo"] == "SESION_INVALIDA"
    assert "REUTILIZACION_TOKEN" in _acciones(db, sesion.id_usuario)


def test_refresco_sin_cookie_o_desconocido(cliente_http: TestClient) -> None:
    for valor in (None, "token-inventado"):
        respuesta = _con_cookie(cliente_http, REFRESCAR, valor)
        assert respuesta.status_code == 401
        assert respuesta.json()["codigo"] == "SESION_INVALIDA"


def test_la_sesion_tiene_duracion_maxima(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    db.execute(
        text("UPDATE iam_sesion SET ExpiraEn = :t WHERE IdUsuario = :u"),
        {"t": ahora_utc() - timedelta(seconds=1), "u": sesion.id_usuario},
    )
    db.commit()

    respuesta = _con_cookie(cliente_http, REFRESCAR, sesion.refresco)

    assert respuesta.json()["codigo"] == "SESION_EXPIRADA"
    assert cliente_http.get(YO, headers=sesion.cabeceras).status_code == 401


def test_refresco_rechazado_si_el_usuario_fue_desactivado(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    db.execute(
        text("UPDATE iam_usuario SET Activo = 0 WHERE IdUsuario = :u"), {"u": sesion.id_usuario}
    )
    db.commit()

    assert _con_cookie(cliente_http, REFRESCAR, sesion.refresco).json()["codigo"] == (
        "USUARIO_INACTIVO"
    )
    assert cliente_http.get(YO, headers=sesion.cabeceras).status_code == 401


def test_refresco_desde_origen_no_autorizado(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    cliente_http.cookies.clear()

    respuesta = cliente_http.post(
        REFRESCAR,
        headers={"Cookie": f"gm_refresco={sesion.refresco}", "Origin": "https://malicioso.example"},
    )

    assert respuesta.status_code == 403
    assert respuesta.json()["codigo"] == "ORIGEN_NO_AUTORIZADO"


def test_refresco_desde_el_frontend_autorizado(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    cliente_http.cookies.clear()

    respuesta = cliente_http.post(
        REFRESCAR,
        headers={"Cookie": f"gm_refresco={sesion.refresco}", "Origin": settings.CORS_ORIGENES[0]},
    )

    assert respuesta.status_code == 200
    assert respuesta.headers["access-control-allow-credentials"] == "true"


# ----------------------------------------------------------------------------- logout


def test_logout_revoca_la_sesion_y_borra_la_cookie(
    db: Session, cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()

    respuesta = _con_cookie(cliente_http, LOGOUT, sesion.refresco)

    assert respuesta.status_code == 204
    assert 'gm_refresco=""' in respuesta.headers["set-cookie"]
    assert cliente_http.get(YO, headers=sesion.cabeceras).json()["codigo"] == "SESION_INVALIDA"
    assert _con_cookie(cliente_http, REFRESCAR, sesion.refresco).status_code == 401
    # Idempotente: repetir o no enviar cookie no falla.
    assert _con_cookie(cliente_http, LOGOUT, sesion.refresco).status_code == 204
    assert _con_cookie(cliente_http, LOGOUT, None).status_code == 204
    motivos = set(
        db.scalars(
            select(SesionDB.motivo_revocacion).where(SesionDB.id_usuario == sesion.id_usuario)
        )
    )
    assert motivos == {"CIERRE_SESION"}
    assert "CIERRE_SESION" in _acciones(db, sesion.id_usuario)


def test_logout_solo_cierra_la_sesion_propia(cliente_http: TestClient, db: Session) -> None:
    _, usuario = f.crear_usuario(db)
    navegador = iniciar_sesion(cliente_http, usuario)
    celular = iniciar_sesion(cliente_http, usuario)

    _con_cookie(cliente_http, LOGOUT, navegador["refresco"])

    cabecera = {"Authorization": f"Bearer {celular['access_token']}"}
    assert cliente_http.get(YO, headers=cabecera).status_code == 200


# ----------------------------------------------------------------------------- cambio de clave

NUEVA = "Otra-Clave-Mas-Segura-2027"


def test_clave_temporal_obliga_a_cambiarla(
    cliente_http: TestClient, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de("GERENCIA", debe_cambiar_clave=True)

    bloqueado = cliente_http.get("/api/v1/clientes", headers=sesion.cabeceras)
    assert bloqueado.status_code == 403
    assert bloqueado.json()["codigo"] == "CAMBIO_CLAVE_REQUERIDO"
    assert cliente_http.get(YO, headers=sesion.cabeceras).json()["debe_cambiar_clave"] is True

    cambio = cliente_http.post(
        CAMBIAR,
        json={"clave_actual": f.CLAVE_PRUEBAS, "clave_nueva": NUEVA},
        headers=sesion.cabeceras,
    )

    assert cambio.status_code == 204
    assert cliente_http.get("/api/v1/clientes", headers=sesion.cabeceras).status_code == 200


def test_cambio_de_clave_cierra_las_demas_sesiones(db: Session, cliente_http: TestClient) -> None:
    id_usuario, usuario = f.crear_usuario(db)
    actual = iniciar_sesion(cliente_http, usuario)
    otra = iniciar_sesion(cliente_http, usuario)
    cabecera_actual = {"Authorization": f"Bearer {actual['access_token']}"}

    cliente_http.post(
        CAMBIAR,
        json={"clave_actual": f.CLAVE_PRUEBAS, "clave_nueva": NUEVA},
        headers=cabecera_actual,
    )

    assert cliente_http.get(YO, headers=cabecera_actual).status_code == 200
    otra_cabecera = {"Authorization": f"Bearer {otra['access_token']}"}
    assert cliente_http.get(YO, headers=otra_cabecera).status_code == 401
    assert _login(cliente_http, usuario).status_code == 401
    assert _login(cliente_http, usuario, NUEVA).status_code == 200
    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "CAMBIO_CLAVE",
            EventoAuditoriaDB.id_entidad == str(id_usuario),
        )
    ).one()
    assert evento.despues == {"sesiones_cerradas": 1}


def test_cambio_de_clave_validaciones(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    sesion = sesion_de()
    casos = [
        ({"clave_actual": "equivocada", "clave_nueva": NUEVA}, "CLAVE_ACTUAL_INCORRECTA"),
        ({"clave_actual": f.CLAVE_PRUEBAS, "clave_nueva": f.CLAVE_PRUEBAS}, "CLAVE_REPETIDA"),
        ({"clave_actual": f.CLAVE_PRUEBAS, "clave_nueva": "corta"}, "CLAVE_DEBIL"),
        (
            {"clave_actual": f.CLAVE_PRUEBAS, "clave_nueva": f"{sesion.usuario}-mi-clave-2027"},
            "CLAVE_DEBIL",
        ),
    ]
    for cuerpo, codigo in casos:
        respuesta = cliente_http.post(CAMBIAR, json=cuerpo, headers=sesion.cabeceras)
        assert respuesta.status_code == 422, cuerpo
        assert respuesta.json()["codigo"] == codigo
