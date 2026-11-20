"""Gestión de roles y consulta de la auditoría."""

from datetime import UTC, datetime, timedelta

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from tests.integracion import fabricas as f
from tests.integracion.conftest import CrearSesion, SesionPrueba

# ----------------------------------------------------------------------------- roles


def test_catalogo_de_permisos_y_roles(cliente_http: TestClient, admin: SesionPrueba) -> None:
    permisos = cliente_http.get("/api/v1/permisos", headers=admin.cabeceras).json()
    roles = cliente_http.get("/api/v1/roles", headers=admin.cabeceras).json()

    assert len(permisos) == 20
    assert {"codigo", "modulo", "descripcion", "es_lectura_operativa"} <= set(permisos[0])
    assert [r["codigo"] for r in roles] == [
        "ADMINISTRADOR",
        "GERENCIA",
        "VENTAS",
        "CONTABILIDAD",
        "PRACTICANTE",
    ]
    assert all(r["es_sistema"] for r in roles)


def test_crear_rol_y_asignarle_permisos(cliente_http: TestClient, admin: SesionPrueba) -> None:
    creado = cliente_http.post(
        "/api/v1/roles",
        json={
            "codigo": "ASISTENTE_COBRANZAS",
            "nombre": "Asistente de cobranzas",
            "descripcion": "Registra depósitos.",
            "permisos": ["cobranzas:leer", "cobranzas:registrar"],
        },
        headers=admin.cabeceras,
    )
    duplicado = cliente_http.post(
        "/api/v1/roles",
        json={"codigo": "ASISTENTE_COBRANZAS", "nombre": "Otro", "descripcion": "Otro."},
        headers=admin.cabeceras,
    )
    actualizado = cliente_http.put(
        "/api/v1/roles/ASISTENTE_COBRANZAS/permisos",
        json={"permisos": ["cobranzas:leer"]},
        headers=admin.cabeceras,
    )

    assert creado.status_code == 201
    assert creado.json()["es_sistema"] is False
    assert creado.json()["permisos"] == ["cobranzas:leer", "cobranzas:registrar"]
    assert duplicado.json()["codigo"] == "ROL_DUPLICADO"
    assert actualizado.json()["permisos"] == ["cobranzas:leer"]
    obtenido = cliente_http.get("/api/v1/roles/ASISTENTE_COBRANZAS", headers=admin.cabeceras)
    assert obtenido.json()["permisos"] == ["cobranzas:leer"]


def test_un_rol_nuevo_se_puede_asignar_a_usuarios(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    cliente_http.post(
        "/api/v1/roles",
        json={"codigo": "AUDITOR", "nombre": "Auditor", "descripcion": "Revisión externa."},
        headers=admin.cabeceras,
    )
    id_usuario, _ = f.crear_usuario(db)

    respuesta = cliente_http.put(
        f"/api/v1/usuarios/{id_usuario}/roles", json={"roles": ["AUDITOR"]}, headers=admin.cabeceras
    )

    assert respuesta.json()["roles"] == ["AUDITOR"]


def test_roles_protegidos(cliente_http: TestClient, admin: SesionPrueba) -> None:
    administrador = cliente_http.put(
        "/api/v1/roles/ADMINISTRADOR/permisos", json={"permisos": []}, headers=admin.cabeceras
    )
    practicante = cliente_http.put(
        "/api/v1/roles/PRACTICANTE/permisos",
        json={"permisos": ["comprobantes:emitir"]},
        headers=admin.cabeceras,
    )
    inexistente = cliente_http.get("/api/v1/roles/NO_EXISTE", headers=admin.cabeceras)

    assert administrador.json()["codigo"] == "ROL_PROTEGIDO"
    assert practicante.json()["codigo"] == "PERMISO_NO_ASIGNABLE"
    assert inexistente.status_code == 404


def test_cambiar_permisos_de_un_rol_tiene_efecto_inmediato(
    cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    practicante = sesion_de("PRACTICANTE")
    assert cliente_http.get("/api/v1/clientes", headers=practicante.cabeceras).status_code == 403

    cliente_http.put(
        "/api/v1/roles/PRACTICANTE/permisos",
        json={"permisos": ["clientes:leer"]},
        headers=admin.cabeceras,
    )

    assert cliente_http.get("/api/v1/clientes", headers=practicante.cabeceras).status_code == 200


# ----------------------------------------------------------------------------- auditoría


def test_auditoria_requiere_permiso(cliente_http: TestClient, sesion_de: CrearSesion) -> None:
    contabilidad = sesion_de("CONTABILIDAD")
    gerencia = sesion_de("GERENCIA")

    assert cliente_http.get("/api/v1/auditoria", headers=contabilidad.cabeceras).status_code == 403
    assert cliente_http.get("/api/v1/auditoria", headers=gerencia.cabeceras).status_code == 200


def test_consulta_con_filtros_y_correlacion_con_logs(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    creado = cliente_http.post(
        "/api/v1/usuarios",
        json={
            "usuario": "auditado",
            "correo": "auditado@gm.com.pe",
            "nombre_completo": "Usuario Auditado",
            "clave_temporal": "Temporal-Segura-2026",
            "roles": ["VENTAS"],
        },
        headers={**admin.cabeceras, "X-Request-ID": "alta-auditado-001"},
    )
    id_usuario = str(creado.json()["id_usuario"])

    datos = cliente_http.get(
        "/api/v1/auditoria",
        params={"entidad": "usuario", "id_entidad": id_usuario, "accion": "CREAR"},
        headers=admin.cabeceras,
    ).json()

    assert datos["total"] == 1
    evento = datos["items"][0]
    assert evento["usuario"] == admin.usuario
    assert evento["id_usuario"] == admin.id_usuario
    assert evento["request_id"] == "alta-auditado-001"
    assert evento["despues"]["usuario"] == "auditado"
    assert evento["ocurrido_en"].endswith("Z")
    assert evento["ip"] == "testclient"


def test_consulta_por_usuario_y_rango_de_fechas(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    ahora = datetime.now(UTC)
    params_base = {"id_usuario": admin.id_usuario, "accion": "INICIO_SESION"}

    dentro = cliente_http.get(
        "/api/v1/auditoria",
        params={
            **params_base,
            "desde": (ahora - timedelta(minutes=5)).isoformat(),
            "hasta": (ahora + timedelta(minutes=5)).isoformat(),
        },
        headers=admin.cabeceras,
    ).json()
    futuro = cliente_http.get(
        "/api/v1/auditoria",
        params={**params_base, "desde": (ahora + timedelta(hours=1)).isoformat()},
        headers=admin.cabeceras,
    ).json()

    assert dentro["total"] == 1
    assert futuro["total"] == 0


def test_eventos_mas_recientes_primero(cliente_http: TestClient, admin: SesionPrueba) -> None:
    cliente_http.post("/api/v1/auth/login", json={"usuario": "nadie", "clave": "x"})

    datos = cliente_http.get(
        "/api/v1/auditoria", params={"limite": 2}, headers=admin.cabeceras
    ).json()

    assert datos["items"][0]["accion"] == "INICIO_SESION_FALLIDO"
    assert datos["items"][0]["id_usuario"] is None
    assert datos["limite"] == 2
