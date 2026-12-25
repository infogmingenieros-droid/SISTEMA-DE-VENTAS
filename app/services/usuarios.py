"""Administración de usuarios, roles y permisos (requiere `usuarios:gestionar`).

Salvaguardas:
- Siempre queda al menos un Administrador activo.
- Un administrador no puede desactivarse ni quitarse el rol Administrador a sí mismo.
- A un usuario solo se le asignan individualmente permisos de lectura operativa
  (módulos de un practicante); la base lo vuelve a validar con un trigger.
- El rol Administrador conserva todos los permisos; el rol Practicante solo admite
  permisos de lectura operativa.
- Desactivar a un usuario o restablecer su clave cierra todas sus sesiones.
"""

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

from sqlalchemy import delete, func, or_, select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc
from app.crud import identidad as consultas
from app.models.identidad import (
    PermisoDB,
    RolDB,
    RolPermisoDB,
    UsuarioDB,
    UsuarioPermisoDB,
    UsuarioRolDB,
)
from app.seguridad import claves
from app.seguridad.permisos import Rol
from app.services.auditoria import Accion, Actor, Entidad, diferencias, registrar

MOTIVO_DESACTIVADO = "USUARIO_DESACTIVADO"
MOTIVO_CLAVE_RESTABLECIDA = "CLAVE_RESTABLECIDA"
MOTIVO_ADMINISTRADOR = "ADMINISTRADOR"


# ----------------------------------------------------------------------------- consultas


@dataclass(frozen=True)
class DetalleUsuario:
    usuario: UsuarioDB
    roles: list[str]
    permisos_directos: list[str]
    permisos_efectivos: list[str]
    sesiones_activas: int
    bloqueado: bool


def _obtener(db: Session, id_usuario: int, *, bloquear: bool = False) -> UsuarioDB:
    usuario = db.get(UsuarioDB, id_usuario, with_for_update=bloquear)
    if usuario is None:
        raise NoEncontrado("Usuario no encontrado.")
    return usuario


def detalle(db: Session, id_usuario: int) -> DetalleUsuario:
    return detalles(db, [_obtener(db, id_usuario)])[0]


def detalles(db: Session, usuarios: Sequence[UsuarioDB]) -> list[DetalleUsuario]:
    """Roles, permisos y sesiones de varios usuarios con cuatro consultas, en su orden."""
    ids = [u.id_usuario for u in usuarios]
    ahora = ahora_utc()
    roles = consultas.roles_por_usuario(db, ids)
    directos = consultas.permisos_directos_por_usuario(db, ids)
    de_roles = consultas.permisos_de_sus_roles_por_usuario(db, ids)
    sesiones = consultas.sesiones_activas_por_usuario(db, ids, ahora)
    return [
        DetalleUsuario(
            usuario=u,
            roles=roles.get(u.id_usuario, []),
            permisos_directos=directos.get(u.id_usuario, []),
            permisos_efectivos=sorted(
                de_roles.get(u.id_usuario, set()) | set(directos.get(u.id_usuario, []))
            ),
            sesiones_activas=sesiones.get(u.id_usuario, 0),
            bloqueado=u.bloqueado_hasta is not None and u.bloqueado_hasta > ahora,
        )
        for u in usuarios
    ]


def listar(
    db: Session,
    *,
    texto: str | None,
    activo: bool | None,
    rol: str | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[DetalleUsuario], int]:
    consulta = select(UsuarioDB)
    if texto:
        patron = f"%{texto.strip()}%"
        consulta = consulta.where(
            or_(
                UsuarioDB.usuario.like(patron),
                UsuarioDB.correo.like(patron),
                UsuarioDB.nombre_completo.like(patron),
            )
        )
    if activo is not None:
        consulta = consulta.where(UsuarioDB.activo.is_(activo))
    if rol:
        consulta = consulta.where(
            UsuarioDB.id_usuario.in_(
                select(UsuarioRolDB.id_usuario)
                .join(RolDB, RolDB.id_rol == UsuarioRolDB.id_rol)
                .where(RolDB.codigo == rol)
            )
        )
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    usuarios = db.scalars(
        consulta.order_by(UsuarioDB.usuario).limit(limite).offset(desplazamiento)
    ).all()
    return detalles(db, usuarios), int(total or 0)


# ----------------------------------------------------------------------------- validaciones


def _validar_roles(db: Session, codigos: list[str]) -> list[RolDB]:
    unicos = sorted(set(codigos))
    if not unicos:
        raise ReglaNegocio("El usuario debe tener al menos un rol.", codigo="SIN_ROLES")
    roles = consultas.roles_por_codigo(db, unicos)
    faltantes = set(unicos) - {r.codigo for r in roles}
    if faltantes:
        raise ReglaNegocio(
            f"Roles inexistentes: {', '.join(sorted(faltantes))}.", codigo="ROL_INEXISTENTE"
        )
    return roles


def _validar_permisos(
    db: Session, codigos: list[str], *, solo_lectura_operativa: bool
) -> list[PermisoDB]:
    unicos = sorted(set(codigos))
    permisos = consultas.permisos_por_codigo(db, unicos)
    faltantes = set(unicos) - {p.codigo for p in permisos}
    if faltantes:
        raise ReglaNegocio(
            f"Permisos inexistentes: {', '.join(sorted(faltantes))}.",
            codigo="PERMISO_INEXISTENTE",
        )
    if solo_lectura_operativa:
        no_lectura = sorted(p.codigo for p in permisos if not p.es_lectura_operativa)
        if no_lectura:
            raise ReglaNegocio(
                "Solo se pueden asignar permisos de lectura de módulos operativos: "
                f"{', '.join(no_lectura)} no lo son.",
                codigo="PERMISO_NO_ASIGNABLE",
            )
    return permisos


def _asegurar_disponible(db: Session, *, usuario: str, correo: str, excepto: int | None) -> None:
    for columna, valor, codigo, texto in (
        (UsuarioDB.usuario, usuario, "USUARIO_DUPLICADO", "nombre de usuario"),
        (UsuarioDB.correo, correo, "CORREO_DUPLICADO", "correo"),
    ):
        consulta = select(UsuarioDB.id_usuario).where(columna == valor)
        if excepto is not None:
            consulta = consulta.where(UsuarioDB.id_usuario != excepto)
        if db.scalar(consulta) is not None:
            raise Conflicto(f"Ya existe un usuario con ese {texto}.", codigo=codigo)


def _proteger_ultimo_admin(db: Session, id_usuario: int) -> None:
    """Falla si el usuario es el único Administrador activo."""
    administradores = consultas.administradores_activos(db)
    if administradores == [id_usuario]:
        raise ReglaNegocio(
            "Debe quedar al menos un Administrador activo.", codigo="ULTIMO_ADMINISTRADOR"
        )


def _foto(usuario: UsuarioDB) -> dict[str, Any]:
    """Campos auditables del usuario (nunca el hash de la clave)."""
    return {
        "usuario": usuario.usuario,
        "correo": usuario.correo,
        "nombre_completo": usuario.nombre_completo,
        "activo": usuario.activo,
    }


# ----------------------------------------------------------------------------- comandos


@dataclass(frozen=True)
class DatosNuevoUsuario:
    usuario: str
    correo: str
    nombre_completo: str
    clave_temporal: str
    roles: list[str]
    permisos: list[str]


def crear(
    db: Session, actor: Actor, datos: DatosNuevoUsuario, *, debe_cambiar_clave: bool = True
) -> UsuarioDB:
    usuario_nombre = datos.usuario.strip().lower()
    correo = datos.correo.strip().lower()
    _asegurar_disponible(db, usuario=usuario_nombre, correo=correo, excepto=None)
    roles = _validar_roles(db, datos.roles)
    permisos = _validar_permisos(db, datos.permisos, solo_lectura_operativa=True)
    claves.validar_politica(datos.clave_temporal, usuario=usuario_nombre, correo=correo)

    ahora = ahora_utc()
    usuario = UsuarioDB(
        usuario=usuario_nombre,
        correo=correo,
        nombre_completo=datos.nombre_completo.strip(),
        hash_clave=claves.hashear(datos.clave_temporal),
        activo=True,
        debe_cambiar_clave=debe_cambiar_clave,
        intentos_fallidos=0,
        clave_cambiada_en=ahora,
        creado_en=ahora,
        creado_por=actor.id_usuario,
    )
    db.add(usuario)
    db.flush()
    for rol in roles:
        db.add(
            UsuarioRolDB(
                id_usuario=usuario.id_usuario,
                id_rol=rol.id_rol,
                asignado_en=ahora,
                asignado_por=actor.id_usuario,
            )
        )
    for permiso in permisos:
        db.add(
            UsuarioPermisoDB(
                id_usuario=usuario.id_usuario,
                id_permiso=permiso.id_permiso,
                asignado_en=ahora,
                asignado_por=actor.id_usuario,
            )
        )
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.USUARIO,
        id_entidad=usuario.id_usuario,
        despues={
            **_foto(usuario),
            "roles": sorted(r.codigo for r in roles),
            "permisos": sorted(p.codigo for p in permisos),
        },
    )
    db.commit()
    return usuario


@dataclass(frozen=True)
class CambiosUsuario:
    correo: str | None = None
    nombre_completo: str | None = None
    activo: bool | None = None


def actualizar(db: Session, actor: Actor, id_usuario: int, cambios: CambiosUsuario) -> UsuarioDB:
    usuario = _obtener(db, id_usuario, bloquear=True)
    antes = _foto(usuario)

    if cambios.correo is not None:
        correo = cambios.correo.strip().lower()
        _asegurar_disponible(db, usuario=usuario.usuario, correo=correo, excepto=id_usuario)
        usuario.correo = correo
    if cambios.nombre_completo is not None:
        usuario.nombre_completo = cambios.nombre_completo.strip()

    ahora = ahora_utc()
    if cambios.activo is not None and cambios.activo != usuario.activo:
        if not cambios.activo:
            if id_usuario == actor.id_usuario:
                raise ReglaNegocio(
                    "No puede desactivar su propio usuario.", codigo="AUTODESACTIVACION"
                )
            _proteger_ultimo_admin(db, id_usuario)
            consultas.revocar_sesiones(
                db, id_usuario=id_usuario, motivo=MOTIVO_DESACTIVADO, ahora=ahora
            )
        usuario.activo = cambios.activo

    previo, nuevo = diferencias(antes, _foto(usuario))
    if nuevo:
        usuario.actualizado_en = ahora
        usuario.actualizado_por = actor.id_usuario
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.USUARIO,
            id_entidad=id_usuario,
            antes=previo,
            despues=nuevo,
        )
    db.commit()
    return usuario


def asignar_roles(db: Session, actor: Actor, id_usuario: int, codigos: list[str]) -> list[str]:
    usuario = _obtener(db, id_usuario, bloquear=True)
    roles = _validar_roles(db, codigos)
    nuevos = sorted(r.codigo for r in roles)
    actuales = consultas.roles_de(db, id_usuario)
    if nuevos == actuales:
        return actuales

    pierde_admin = Rol.ADMINISTRADOR in actuales and Rol.ADMINISTRADOR not in nuevos
    if pierde_admin:
        if id_usuario == actor.id_usuario:
            raise ReglaNegocio(
                "No puede quitarse a sí mismo el rol Administrador.", codigo="AUTODEGRADACION"
            )
        if usuario.activo:
            _proteger_ultimo_admin(db, id_usuario)

    ahora = ahora_utc()
    db.execute(delete(UsuarioRolDB).where(UsuarioRolDB.id_usuario == id_usuario))
    for rol in roles:
        db.add(
            UsuarioRolDB(
                id_usuario=id_usuario,
                id_rol=rol.id_rol,
                asignado_en=ahora,
                asignado_por=actor.id_usuario,
            )
        )
    registrar(
        db,
        actor,
        accion=Accion.ASIGNAR_ROLES,
        entidad=Entidad.USUARIO,
        id_entidad=id_usuario,
        antes={"roles": actuales},
        despues={"roles": nuevos},
    )
    db.commit()
    return nuevos


def asignar_permisos(db: Session, actor: Actor, id_usuario: int, codigos: list[str]) -> list[str]:
    _obtener(db, id_usuario, bloquear=True)
    permisos = _validar_permisos(db, codigos, solo_lectura_operativa=True)
    nuevos = sorted(p.codigo for p in permisos)
    actuales = consultas.permisos_directos_de(db, id_usuario)
    if nuevos == actuales:
        return actuales

    ahora = ahora_utc()
    db.execute(delete(UsuarioPermisoDB).where(UsuarioPermisoDB.id_usuario == id_usuario))
    for permiso in permisos:
        db.add(
            UsuarioPermisoDB(
                id_usuario=id_usuario,
                id_permiso=permiso.id_permiso,
                asignado_en=ahora,
                asignado_por=actor.id_usuario,
            )
        )
    registrar(
        db,
        actor,
        accion=Accion.ASIGNAR_PERMISOS,
        entidad=Entidad.USUARIO,
        id_entidad=id_usuario,
        antes={"permisos": actuales},
        despues={"permisos": nuevos},
    )
    db.commit()
    return nuevos


def restablecer_clave(db: Session, actor: Actor, id_usuario: int, clave_temporal: str) -> None:
    """Asigna una clave temporal: el usuario deberá cambiarla al ingresar."""
    usuario = _obtener(db, id_usuario, bloquear=True)
    claves.validar_politica(clave_temporal, usuario=usuario.usuario, correo=usuario.correo)
    ahora = ahora_utc()
    usuario.hash_clave = claves.hashear(clave_temporal)
    usuario.debe_cambiar_clave = True
    usuario.clave_cambiada_en = ahora
    usuario.intentos_fallidos = 0
    usuario.bloqueado_hasta = None
    usuario.actualizado_en = ahora
    usuario.actualizado_por = actor.id_usuario
    cerradas = consultas.revocar_sesiones(
        db, id_usuario=id_usuario, motivo=MOTIVO_CLAVE_RESTABLECIDA, ahora=ahora
    )
    registrar(
        db,
        actor,
        accion=Accion.RESTABLECER_CLAVE,
        entidad=Entidad.USUARIO,
        id_entidad=id_usuario,
        despues={"sesiones_cerradas": cerradas},
    )
    db.commit()


def desbloquear(db: Session, actor: Actor, id_usuario: int) -> None:
    usuario = _obtener(db, id_usuario, bloquear=True)
    antes: dict[str, Any] = {
        "bloqueado_hasta": usuario.bloqueado_hasta,
        "intentos_fallidos": usuario.intentos_fallidos,
    }
    usuario.bloqueado_hasta = None
    usuario.intentos_fallidos = 0
    registrar(
        db,
        actor,
        accion=Accion.DESBLOQUEAR,
        entidad=Entidad.USUARIO,
        id_entidad=id_usuario,
        antes=antes,
    )
    db.commit()


def cerrar_sesiones(db: Session, actor: Actor, id_usuario: int) -> int:
    _obtener(db, id_usuario)
    cerradas = consultas.revocar_sesiones(
        db, id_usuario=id_usuario, motivo=MOTIVO_ADMINISTRADOR, ahora=ahora_utc()
    )
    registrar(
        db,
        actor,
        accion=Accion.REVOCAR_SESIONES,
        entidad=Entidad.USUARIO,
        id_entidad=id_usuario,
        despues={"sesiones_cerradas": cerradas},
    )
    db.commit()
    return cerradas


# ----------------------------------------------------------------------------- roles


@dataclass(frozen=True)
class DetalleRol:
    rol: RolDB
    permisos: list[str]


def listar_roles(db: Session) -> list[DetalleRol]:
    roles = db.scalars(select(RolDB).order_by(RolDB.id_rol)).all()
    return [DetalleRol(rol=r, permisos=consultas.permisos_de_rol(db, r.id_rol)) for r in roles]


def listar_permisos(db: Session) -> list[PermisoDB]:
    return list(db.scalars(select(PermisoDB).order_by(PermisoDB.id_permiso)).all())


def _rol_existente(db: Session, codigo: str) -> RolDB:
    rol = consultas.rol_por_codigo(db, codigo)
    if rol is None:
        raise NoEncontrado("Rol no encontrado.")
    return rol


def obtener_rol(db: Session, codigo: str) -> DetalleRol:
    rol = _rol_existente(db, codigo)
    return DetalleRol(rol=rol, permisos=consultas.permisos_de_rol(db, rol.id_rol))


def _escribir_permisos_rol(db: Session, rol: RolDB, permisos: list[PermisoDB]) -> None:
    db.execute(delete(RolPermisoDB).where(RolPermisoDB.id_rol == rol.id_rol))
    for permiso in permisos:
        db.add(RolPermisoDB(id_rol=rol.id_rol, id_permiso=permiso.id_permiso))


def crear_rol(
    db: Session,
    actor: Actor,
    *,
    codigo: str,
    nombre: str,
    descripcion: str,
    permisos: list[str],
) -> DetalleRol:
    codigo = codigo.strip().upper()
    if consultas.rol_por_codigo(db, codigo) is not None:
        raise Conflicto("Ya existe un rol con ese código.", codigo="ROL_DUPLICADO")
    validados = _validar_permisos(db, permisos, solo_lectura_operativa=False)
    rol = RolDB(
        codigo=codigo,
        nombre=nombre.strip(),
        descripcion=descripcion.strip(),
        es_sistema=False,
        creado_en=ahora_utc(),
    )
    db.add(rol)
    db.flush()
    _escribir_permisos_rol(db, rol, validados)
    codigos = sorted(p.codigo for p in validados)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.ROL,
        id_entidad=codigo,
        despues={"nombre": rol.nombre, "descripcion": rol.descripcion, "permisos": codigos},
    )
    db.commit()
    return DetalleRol(rol=rol, permisos=codigos)


def asignar_permisos_rol(db: Session, actor: Actor, codigo: str, permisos: list[str]) -> DetalleRol:
    rol = _rol_existente(db, codigo)
    if rol.codigo == Rol.ADMINISTRADOR:
        raise ReglaNegocio(
            "Los permisos del rol Administrador no se modifican: siempre tiene todos.",
            codigo="ROL_PROTEGIDO",
        )
    validados = _validar_permisos(
        db, permisos, solo_lectura_operativa=rol.codigo == Rol.PRACTICANTE
    )
    nuevos = sorted(p.codigo for p in validados)
    actuales = consultas.permisos_de_rol(db, rol.id_rol)
    if nuevos != actuales:
        _escribir_permisos_rol(db, rol, validados)
        registrar(
            db,
            actor,
            accion=Accion.ASIGNAR_PERMISOS,
            entidad=Entidad.ROL,
            id_entidad=rol.codigo,
            antes={"permisos": actuales},
            despues={"permisos": nuevos},
        )
        db.commit()
    return DetalleRol(rol=rol, permisos=nuevos)
