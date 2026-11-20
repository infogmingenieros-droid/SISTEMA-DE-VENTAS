"""Casos de uso de autenticación: iniciar, refrescar y cerrar sesión; cambiar la clave.

Reglas:
- Mensaje genérico ante usuario inexistente o clave incorrecta (no revela qué existe),
  con el mismo costo de cómputo en ambos casos.
- Tras `LOGIN_INTENTOS_MAX` fallos consecutivos el usuario se bloquea
  `LOGIN_BLOQUEO_MINUTOS`. Un administrador puede desbloquearlo antes.
- El token de refresco rota en cada uso. Presentar uno ya rotado indica robo o copia:
  se revoca la sesión completa (familia) y se audita.
- La duración total de una sesión es fija (`SESION_HORAS`); refrescar no la extiende.
"""

from dataclasses import dataclass
from datetime import datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.errores import NoAutenticado, ReglaNegocio
from app.core.tiempo import ahora_utc
from app.crud import identidad as consultas
from app.models.identidad import SesionDB, UsuarioDB
from app.seguridad import claves, tokens
from app.services.auditoria import Accion, Actor, Entidad, OrigenSolicitud, registrar

MOTIVO_CIERRE = "CIERRE_SESION"
MOTIVO_REUTILIZACION = "REUTILIZACION"
MOTIVO_CAMBIO_CLAVE = "CAMBIO_CLAVE"

_CREDENCIALES_INVALIDAS = "Usuario o contraseña incorrectos."


@dataclass(frozen=True)
class SesionEmitida:
    usuario: UsuarioDB
    acceso: tokens.TokenAcceso
    refresco: str
    expira_en: datetime


def _actor(usuario: UsuarioDB, origen: OrigenSolicitud) -> Actor:
    return Actor(id_usuario=usuario.id_usuario, usuario=usuario.usuario, origen=origen)


def _abrir_sesion(
    db: Session,
    config: Settings,
    usuario: UsuarioDB,
    origen: OrigenSolicitud,
    *,
    familia: str,
    expira_en: datetime,
) -> SesionEmitida:
    refresco = tokens.nuevo_token_refresco()
    db.add(
        SesionDB(
            id_usuario=usuario.id_usuario,
            familia=familia,
            hash_token=tokens.hash_token(refresco),
            creada_en=ahora_utc(),
            expira_en=expira_en,
            ip=origen.ip,
            agente_usuario=(origen.agente_usuario or "")[:255] or None,
        )
    )
    acceso = tokens.emitir_acceso(config, id_usuario=usuario.id_usuario, familia=familia)
    return SesionEmitida(usuario=usuario, acceso=acceso, refresco=refresco, expira_en=expira_en)


def iniciar_sesion(
    db: Session, config: Settings, *, login: str, clave: str, origen: OrigenSolicitud
) -> SesionEmitida:
    nombre = login.strip().lower()
    ahora = ahora_utc()
    usuario = consultas.usuario_por_login(db, nombre, bloquear=True)

    if usuario is None:
        claves.simular_verificacion(clave)
        registrar(
            db,
            Actor(id_usuario=None, usuario=nombre[:60] or None, origen=origen),
            accion=Accion.INICIO_SESION_FALLIDO,
            entidad=Entidad.USUARIO,
            despues={"motivo": "USUARIO_INEXISTENTE"},
        )
        db.commit()
        raise NoAutenticado(_CREDENCIALES_INVALIDAS, codigo="CREDENCIALES_INVALIDAS")

    actor = _actor(usuario, origen)
    if usuario.bloqueado_hasta is not None and usuario.bloqueado_hasta > ahora:
        registrar(
            db,
            actor,
            accion=Accion.INICIO_SESION_FALLIDO,
            entidad=Entidad.USUARIO,
            id_entidad=usuario.id_usuario,
            despues={"motivo": "USUARIO_BLOQUEADO"},
        )
        db.commit()
        raise NoAutenticado(
            "Usuario bloqueado temporalmente por intentos fallidos. Intente más tarde o "
            "solicite el desbloqueo a un administrador.",
            codigo="USUARIO_BLOQUEADO",
        )

    if not claves.verificar(usuario.hash_clave, clave):
        usuario.intentos_fallidos += 1
        registrar(
            db,
            actor,
            accion=Accion.INICIO_SESION_FALLIDO,
            entidad=Entidad.USUARIO,
            id_entidad=usuario.id_usuario,
            despues={"motivo": "CLAVE_INCORRECTA", "intentos": usuario.intentos_fallidos},
        )
        if usuario.intentos_fallidos >= config.LOGIN_INTENTOS_MAX:
            usuario.bloqueado_hasta = ahora + timedelta(minutes=config.LOGIN_BLOQUEO_MINUTOS)
            usuario.intentos_fallidos = 0
            registrar(
                db,
                actor,
                accion=Accion.USUARIO_BLOQUEADO,
                entidad=Entidad.USUARIO,
                id_entidad=usuario.id_usuario,
                despues={"bloqueado_hasta": usuario.bloqueado_hasta},
            )
        db.commit()
        raise NoAutenticado(_CREDENCIALES_INVALIDAS, codigo="CREDENCIALES_INVALIDAS")

    if not usuario.activo:
        registrar(
            db,
            actor,
            accion=Accion.INICIO_SESION_FALLIDO,
            entidad=Entidad.USUARIO,
            id_entidad=usuario.id_usuario,
            despues={"motivo": "USUARIO_INACTIVO"},
        )
        db.commit()
        raise NoAutenticado("El usuario está desactivado.", codigo="USUARIO_INACTIVO")

    usuario.intentos_fallidos = 0
    usuario.bloqueado_hasta = None
    usuario.ultimo_acceso_en = ahora
    if claves.requiere_rehash(usuario.hash_clave):
        usuario.hash_clave = claves.hashear(clave)

    familia = tokens.nueva_familia()
    emitida = _abrir_sesion(
        db,
        config,
        usuario,
        origen,
        familia=familia,
        expira_en=ahora + timedelta(hours=config.SESION_HORAS),
    )
    registrar(
        db,
        actor,
        accion=Accion.INICIO_SESION,
        entidad=Entidad.USUARIO,
        id_entidad=usuario.id_usuario,
        despues={"sesion": familia},
    )
    db.commit()
    return emitida


def refrescar(
    db: Session, config: Settings, *, token_refresco: str | None, origen: OrigenSolicitud
) -> SesionEmitida:
    if not token_refresco:
        raise NoAutenticado("No hay una sesión activa.", codigo="SESION_INVALIDA")
    ahora = ahora_utc()
    sesion = db.scalars(
        select(SesionDB)
        .where(SesionDB.hash_token == tokens.hash_token(token_refresco))
        .with_for_update()
    ).first()
    if sesion is None or sesion.revocada_en is not None:
        raise NoAutenticado("La sesión no es válida.", codigo="SESION_INVALIDA")

    usuario = db.get(UsuarioDB, sesion.id_usuario)
    if usuario is None:  # pragma: no cover - la FK lo impide
        raise NoAutenticado("La sesión no es válida.", codigo="SESION_INVALIDA")
    actor = _actor(usuario, origen)

    if sesion.rotada_en is not None:
        consultas.revocar_sesiones(
            db,
            id_usuario=usuario.id_usuario,
            familia=sesion.familia,
            motivo=MOTIVO_REUTILIZACION,
            ahora=ahora,
        )
        registrar(
            db,
            actor,
            accion=Accion.REUTILIZACION_TOKEN,
            entidad=Entidad.USUARIO,
            id_entidad=usuario.id_usuario,
            despues={"sesion": sesion.familia},
        )
        db.commit()
        raise NoAutenticado(
            "Se detectó el uso repetido de una credencial de sesión. Por seguridad se cerró "
            "la sesión; vuelva a iniciarla.",
            codigo="SESION_REVOCADA",
        )

    if sesion.expira_en <= ahora:
        raise NoAutenticado("La sesión expiró. Vuelva a iniciarla.", codigo="SESION_EXPIRADA")
    if not usuario.activo:
        raise NoAutenticado("El usuario está desactivado.", codigo="USUARIO_INACTIVO")

    sesion.rotada_en = ahora
    emitida = _abrir_sesion(
        db, config, usuario, origen, familia=sesion.familia, expira_en=sesion.expira_en
    )
    db.commit()
    return emitida


def cerrar_sesion(db: Session, *, token_refresco: str | None, origen: OrigenSolicitud) -> None:
    """Revoca la sesión del token de refresco. Es idempotente."""
    if not token_refresco:
        return
    sesion = db.scalars(
        select(SesionDB).where(SesionDB.hash_token == tokens.hash_token(token_refresco))
    ).first()
    if sesion is None or sesion.revocada_en is not None:
        return
    usuario = db.get(UsuarioDB, sesion.id_usuario)
    consultas.revocar_sesiones(
        db,
        id_usuario=sesion.id_usuario,
        familia=sesion.familia,
        motivo=MOTIVO_CIERRE,
        ahora=ahora_utc(),
    )
    registrar(
        db,
        Actor(
            id_usuario=sesion.id_usuario,
            usuario=usuario.usuario if usuario else None,
            origen=origen,
        ),
        accion=Accion.CIERRE_SESION,
        entidad=Entidad.USUARIO,
        id_entidad=sesion.id_usuario,
        despues={"sesion": sesion.familia},
    )
    db.commit()


def cambiar_clave(
    db: Session,
    actor: Actor,
    *,
    familia_actual: str,
    clave_actual: str,
    clave_nueva: str,
) -> None:
    """Cambia la clave propia y cierra las demás sesiones del usuario."""
    usuario = db.get(UsuarioDB, actor.id_usuario, with_for_update=True)
    if usuario is None:  # pragma: no cover - el usuario está autenticado
        raise NoAutenticado("La sesión no es válida.", codigo="SESION_INVALIDA")
    if not claves.verificar(usuario.hash_clave, clave_actual):
        raise ReglaNegocio("La contraseña actual no es correcta.", codigo="CLAVE_ACTUAL_INCORRECTA")
    if clave_nueva == clave_actual:
        raise ReglaNegocio(
            "La nueva contraseña debe ser distinta de la actual.", codigo="CLAVE_REPETIDA"
        )
    claves.validar_politica(clave_nueva, usuario=usuario.usuario, correo=usuario.correo)

    ahora = ahora_utc()
    usuario.hash_clave = claves.hashear(clave_nueva)
    usuario.debe_cambiar_clave = False
    usuario.clave_cambiada_en = ahora
    usuario.actualizado_en = ahora
    usuario.actualizado_por = usuario.id_usuario
    cerradas = consultas.revocar_sesiones(
        db,
        id_usuario=usuario.id_usuario,
        motivo=MOTIVO_CAMBIO_CLAVE,
        ahora=ahora,
        excepto_familia=familia_actual,
    )
    registrar(
        db,
        actor,
        accion=Accion.CAMBIO_CLAVE,
        entidad=Entidad.USUARIO,
        id_entidad=usuario.id_usuario,
        despues={"sesiones_cerradas": cerradas},
    )
    db.commit()
