"""Administración de usuarios: alta, edición, roles, permisos individuales y salvaguardas."""

from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app.core.errores import ReglaNegocio
from app.models.auditoria import EventoAuditoriaDB
from app.services import usuarios as servicio
from app.services.auditoria import Actor
from tests.integracion import fabricas as f
from tests.integracion.conftest import (
    CrearSesion,
    SesionPrueba,
    consultas_ejecutadas,
    iniciar_sesion,
)

URL = "/api/v1/usuarios"
CLAVE_TEMPORAL = "Temporal-Segura-2026"


def _nuevo(**cambios: Any) -> dict[str, Any]:
    return {
        "usuario": "mquispe",
        "correo": "mquispe@gm.com.pe",
        "nombre_completo": "María Quispe",
        "clave_temporal": CLAVE_TEMPORAL,
        "roles": ["VENTAS"],
        **cambios,
    }


def _crear(cliente: TestClient, admin: SesionPrueba, **cambios: Any) -> httpx.Response:
    respuesta: httpx.Response = cliente.post(URL, json=_nuevo(**cambios), headers=admin.cabeceras)
    return respuesta


def test_alta_de_usuario(db: Session, cliente_http: TestClient, admin: SesionPrueba) -> None:
    respuesta = _crear(cliente_http, admin, usuario="MQuispe", correo="MQuispe@GM.com.pe")

    assert respuesta.status_code == 201
    datos = respuesta.json()
    assert respuesta.headers["Location"] == f"{URL}/{datos['id_usuario']}"
    assert datos["usuario"] == "mquispe"
    assert datos["correo"] == "mquispe@gm.com.pe"
    assert datos["roles"] == ["VENTAS"]
    assert datos["debe_cambiar_clave"] is True
    assert datos["activo"] is True
    assert "hash_clave" not in datos

    evento = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "CREAR",
            EventoAuditoriaDB.id_entidad == str(datos["id_usuario"]),
        )
    ).one()
    assert evento.id_usuario == admin.id_usuario
    assert evento.despues is not None
    assert evento.despues["roles"] == ["VENTAS"]
    assert CLAVE_TEMPORAL not in str(evento.despues)
    assert "argon2" not in str(evento.despues)


def test_el_usuario_nuevo_ingresa_y_debe_cambiar_su_clave(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    _crear(cliente_http, admin)

    sesion = iniciar_sesion(cliente_http, "mquispe", CLAVE_TEMPORAL)

    assert sesion["usuario"]["debe_cambiar_clave"] is True


@pytest.mark.parametrize(
    ("cambios", "estado", "codigo"),
    [
        ({"usuario": "existente"}, 409, "USUARIO_DUPLICADO"),
        ({"correo": "existente@pruebas.local"}, 409, "CORREO_DUPLICADO"),
        ({"roles": ["INEXISTENTE"]}, 422, "ROL_INEXISTENTE"),
        ({"permisos": ["comprobantes:emitir"]}, 422, "PERMISO_NO_ASIGNABLE"),
        ({"clave_temporal": "corta"}, 422, "CLAVE_DEBIL"),
        ({"roles": []}, 422, "VALIDACION"),
        ({"usuario": "con espacio"}, 422, "VALIDACION"),
        ({"correo": "sin-arroba"}, 422, "VALIDACION"),
        ({"permisos": ["no:existe"]}, 422, "VALIDACION"),
    ],
)
def test_alta_rechazada(
    db: Session,
    cliente_http: TestClient,
    admin: SesionPrueba,
    cambios: dict[str, Any],
    estado: int,
    codigo: str,
) -> None:
    db.execute(
        text(
            "INSERT INTO iam_usuario (Usuario, Correo, NombreCompleto, HashClave) "
            "VALUES ('existente', 'existente@pruebas.local', 'Ya Existe', 'x')"
        )
    )
    db.commit()

    respuesta = _crear(cliente_http, admin, **cambios)

    assert respuesta.status_code == estado
    assert respuesta.json()["codigo"] == codigo


@pytest.mark.parametrize("rol", ["GERENCIA", "VENTAS", "CONTABILIDAD", "PRACTICANTE"])
def test_solo_el_administrador_gestiona_usuarios(
    cliente_http: TestClient, sesion_de: CrearSesion, rol: str
) -> None:
    sesion = sesion_de(rol)

    respuesta = cliente_http.get(URL, headers=sesion.cabeceras)

    assert respuesta.status_code == 403
    assert respuesta.json()["codigo"] == "PERMISO_DENEGADO"


def test_listado_con_filtros_y_paginacion(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    f.crear_usuario(db, roles=["CONTABILIDAD"])
    f.crear_usuario(db, roles=["CONTABILIDAD"], activo=False)
    f.crear_usuario(db, roles=["VENTAS"])

    contables = cliente_http.get(
        URL, params={"rol": "CONTABILIDAD"}, headers=admin.cabeceras
    ).json()
    activos = cliente_http.get(
        URL, params={"rol": "CONTABILIDAD", "activo": True}, headers=admin.cabeceras
    ).json()
    pagina = cliente_http.get(URL, params={"limite": 1}, headers=admin.cabeceras).json()
    por_texto = cliente_http.get(
        URL, params={"texto": admin.usuario}, headers=admin.cabeceras
    ).json()

    assert contables["total"] == 2
    assert activos["total"] == 1
    assert len(pagina["items"]) == 1
    assert pagina["total"] == 4
    assert [u["usuario"] for u in por_texto["items"]] == [admin.usuario]


def test_listado_por_lote_igual_al_detalle(
    db: Session, cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    """Roles, permisos y sesiones de la página en cuatro consultas: igual que el detalle."""
    sesion_de("CONTABILIDAD", "VENTAS")
    sesion_de("PRACTICANTE", permisos=("comprobantes:leer", "clientes:leer"))
    f.crear_usuario(db, roles=["GERENCIA"], activo=False)

    listado = cliente_http.get(URL, headers=admin.cabeceras).json()
    assert listado["total"] == 4
    for item in listado["items"]:
        detalle = cliente_http.get(f"{URL}/{item['id_usuario']}", headers=admin.cabeceras)
        datos = detalle.json()
        assert {k: datos[k] for k in item if k in datos} == item
    practicante = next(u for u in listado["items"] if u["roles"] == ["PRACTICANTE"])
    assert practicante["permisos_directos"] == ["clientes:leer", "comprobantes:leer"]
    assert {"clientes:leer", "comprobantes:leer"} <= set(practicante["permisos_efectivos"])
    assert practicante["sesiones_activas"] == 1

    def consultas_del_listado(limite: int) -> int:
        with consultas_ejecutadas(db) as sentencias:
            respuesta = cliente_http.get(URL, params={"limite": limite}, headers=admin.cabeceras)
        assert len(respuesta.json()["items"]) == limite
        return len(sentencias)

    assert consultas_del_listado(4) == consultas_del_listado(1)


def test_usuario_inexistente(cliente_http: TestClient, admin: SesionPrueba) -> None:
    respuesta = cliente_http.get(f"{URL}/999999", headers=admin.cabeceras)

    assert respuesta.status_code == 404


# ----------------------------------------------------------------------------- edición


def test_editar_datos_audita_solo_lo_que_cambio(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    id_usuario, _ = f.crear_usuario(db)

    respuesta = cliente_http.patch(
        f"{URL}/{id_usuario}",
        json={"nombre_completo": "Nombre Corregido", "correo": f"usuario{id_usuario}@x.pe"},
        headers=admin.cabeceras,
    )
    sin_cambios = cliente_http.patch(
        f"{URL}/{id_usuario}", json={"nombre_completo": "Nombre Corregido"}, headers=admin.cabeceras
    )

    assert respuesta.status_code == 200
    assert respuesta.json()["nombre_completo"] == "Nombre Corregido"
    assert sin_cambios.status_code == 200
    eventos = db.scalars(
        select(EventoAuditoriaDB).where(
            EventoAuditoriaDB.accion == "ACTUALIZAR",
            EventoAuditoriaDB.id_entidad == str(id_usuario),
        )
    ).all()
    assert len(eventos) == 1
    assert set(eventos[0].despues or {}) == {"nombre_completo", "correo"}
    assert eventos[0].antes is not None
    assert eventos[0].antes["nombre_completo"].startswith("Usuario de Prueba")


def test_correo_duplicado_al_editar(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    id_usuario, _ = f.crear_usuario(db)
    _, otro = f.crear_usuario(db)

    respuesta = cliente_http.patch(
        f"{URL}/{id_usuario}", json={"correo": f"{otro}@pruebas.local"}, headers=admin.cabeceras
    )

    assert respuesta.status_code == 409
    assert respuesta.json()["codigo"] == "CORREO_DUPLICADO"


def test_desactivar_cierra_sus_sesiones_y_reactivar(
    cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()

    desactivado = cliente_http.patch(
        f"{URL}/{sesion.id_usuario}", json={"activo": False}, headers=admin.cabeceras
    )

    assert desactivado.json()["activo"] is False
    assert desactivado.json()["sesiones_activas"] == 0
    assert cliente_http.get("/api/v1/auth/yo", headers=sesion.cabeceras).status_code == 401

    reactivado = cliente_http.patch(
        f"{URL}/{sesion.id_usuario}", json={"activo": True}, headers=admin.cabeceras
    )
    assert reactivado.json()["activo"] is True


def test_un_administrador_no_puede_desactivarse_ni_degradarse(
    cliente_http: TestClient, admin: SesionPrueba
) -> None:
    desactivar = cliente_http.patch(
        f"{URL}/{admin.id_usuario}", json={"activo": False}, headers=admin.cabeceras
    )
    degradar = cliente_http.put(
        f"{URL}/{admin.id_usuario}/roles", json={"roles": ["VENTAS"]}, headers=admin.cabeceras
    )

    assert desactivar.json()["codigo"] == "AUTODESACTIVACION"
    assert degradar.json()["codigo"] == "AUTODEGRADACION"


def test_siempre_queda_un_administrador_activo(
    db: Session, cliente_http: TestClient, admin: SesionPrueba
) -> None:
    otro_admin, _ = f.crear_usuario(db, roles=["ADMINISTRADOR"])

    # Con dos administradores, uno puede quitarle el rol al otro.
    quitar = cliente_http.put(
        f"{URL}/{otro_admin}/roles", json={"roles": ["GERENCIA"]}, headers=admin.cabeceras
    )
    assert quitar.status_code == 200
    assert quitar.json()["roles"] == ["GERENCIA"]

    # El único administrador restante queda protegido aunque otro actor intente desactivarlo.
    with pytest.raises(ReglaNegocio) as error:
        servicio.actualizar(
            db,
            Actor(id_usuario=None, usuario="otro"),
            admin.id_usuario,
            servicio.CambiosUsuario(activo=False),
        )
    assert error.value.codigo == "ULTIMO_ADMINISTRADOR"


def test_reemplazar_roles_y_permisos_individuales(
    db: Session, cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    practicante = sesion_de("PRACTICANTE")
    url = f"{URL}/{practicante.id_usuario}"

    sin_permiso = cliente_http.get("/api/v1/clientes", headers=practicante.cabeceras)
    asignado = cliente_http.put(
        f"{url}/permisos",
        json={"permisos": ["clientes:leer", "comprobantes:leer"]},
        headers=admin.cabeceras,
    )
    repetido = cliente_http.put(
        f"{url}/permisos",
        json={"permisos": ["comprobantes:leer", "clientes:leer"]},
        headers=admin.cabeceras,
    )

    assert sin_permiso.status_code == 403
    assert asignado.json()["permisos_directos"] == ["clientes:leer", "comprobantes:leer"]
    assert repetido.status_code == 200
    # Efecto inmediato, sin volver a iniciar sesión.
    assert cliente_http.get("/api/v1/clientes", headers=practicante.cabeceras).status_code == 200
    assert cliente_http.get("/api/v1/detracciones", headers=practicante.cabeceras).status_code == (
        403
    )

    no_asignable = cliente_http.put(
        f"{url}/permisos", json={"permisos": ["auditoria:leer"]}, headers=admin.cabeceras
    )
    assert no_asignable.json()["codigo"] == "PERMISO_NO_ASIGNABLE"

    roles = cliente_http.put(
        f"{url}/roles", json={"roles": ["VENTAS", "PRACTICANTE"]}, headers=admin.cabeceras
    )
    assert roles.json()["roles"] == ["PRACTICANTE", "VENTAS"]
    assert "clientes:escribir" in roles.json()["permisos_efectivos"]
    acciones = set(
        db.scalars(
            select(EventoAuditoriaDB.accion).where(
                EventoAuditoriaDB.id_entidad == str(practicante.id_usuario)
            )
        )
    )
    assert {"ASIGNAR_PERMISOS", "ASIGNAR_ROLES"} <= acciones


def test_restablecer_clave(
    cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()

    respuesta = cliente_http.post(
        f"{URL}/{sesion.id_usuario}/restablecer-clave",
        json={"clave_temporal": CLAVE_TEMPORAL},
        headers=admin.cabeceras,
    )

    assert respuesta.status_code == 204
    assert cliente_http.get("/api/v1/auth/yo", headers=sesion.cabeceras).status_code == 401
    nueva = iniciar_sesion(cliente_http, sesion.usuario, CLAVE_TEMPORAL)
    assert nueva["usuario"]["debe_cambiar_clave"] is True


def test_cerrar_sesiones_de_un_usuario(
    cliente_http: TestClient, admin: SesionPrueba, sesion_de: CrearSesion
) -> None:
    sesion = sesion_de()
    iniciar_sesion(cliente_http, sesion.usuario)

    respuesta = cliente_http.post(
        f"{URL}/{sesion.id_usuario}/cerrar-sesiones", headers=admin.cabeceras
    )

    assert respuesta.json() == {"sesiones_cerradas": 2}
    assert cliente_http.get("/api/v1/auth/yo", headers=sesion.cabeceras).status_code == 401
