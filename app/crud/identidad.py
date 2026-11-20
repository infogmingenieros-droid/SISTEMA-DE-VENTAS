"""Consultas de identidad y acceso (tablas iam_*)."""

from datetime import datetime

from sqlalchemy import func, or_, select, union, update
from sqlalchemy.orm import Session

from app.models.identidad import (
    PermisoDB,
    RolDB,
    RolPermisoDB,
    SesionDB,
    UsuarioDB,
    UsuarioPermisoDB,
    UsuarioRolDB,
)
from app.seguridad.permisos import Rol


def usuario_por_login(db: Session, login: str, *, bloquear: bool = False) -> UsuarioDB | None:
    """Busca por nombre de usuario o por correo. `bloquear` serializa los intentos."""
    consulta = select(UsuarioDB).where(or_(UsuarioDB.usuario == login, UsuarioDB.correo == login))
    if bloquear:
        consulta = consulta.with_for_update()
    return db.scalars(consulta).first()


def roles_de(db: Session, id_usuario: int) -> list[str]:
    consulta = (
        select(RolDB.codigo)
        .join(UsuarioRolDB, UsuarioRolDB.id_rol == RolDB.id_rol)
        .where(UsuarioRolDB.id_usuario == id_usuario)
        .order_by(RolDB.codigo)
    )
    return list(db.scalars(consulta).all())


def permisos_directos_de(db: Session, id_usuario: int) -> list[str]:
    consulta = (
        select(PermisoDB.codigo)
        .join(UsuarioPermisoDB, UsuarioPermisoDB.id_permiso == PermisoDB.id_permiso)
        .where(UsuarioPermisoDB.id_usuario == id_usuario)
        .order_by(PermisoDB.codigo)
    )
    return list(db.scalars(consulta).all())


def permisos_efectivos_de(db: Session, id_usuario: int) -> set[str]:
    """Unión de los permisos de sus roles y los asignados individualmente."""
    por_rol = (
        select(PermisoDB.codigo)
        .join(RolPermisoDB, RolPermisoDB.id_permiso == PermisoDB.id_permiso)
        .join(UsuarioRolDB, UsuarioRolDB.id_rol == RolPermisoDB.id_rol)
        .where(UsuarioRolDB.id_usuario == id_usuario)
    )
    directos = (
        select(PermisoDB.codigo)
        .join(UsuarioPermisoDB, UsuarioPermisoDB.id_permiso == PermisoDB.id_permiso)
        .where(UsuarioPermisoDB.id_usuario == id_usuario)
    )
    return {str(codigo) for codigo in db.scalars(select(union(por_rol, directos).subquery().c[0]))}


def permisos_por_codigo(db: Session, codigos: list[str]) -> list[PermisoDB]:
    if not codigos:
        return []
    return list(db.scalars(select(PermisoDB).where(PermisoDB.codigo.in_(codigos))).all())


def roles_por_codigo(db: Session, codigos: list[str]) -> list[RolDB]:
    if not codigos:
        return []
    return list(db.scalars(select(RolDB).where(RolDB.codigo.in_(codigos))).all())


def rol_por_codigo(db: Session, codigo: str) -> RolDB | None:
    return db.scalars(select(RolDB).where(RolDB.codigo == codigo)).first()


def permisos_de_rol(db: Session, id_rol: int) -> list[str]:
    consulta = (
        select(PermisoDB.codigo)
        .join(RolPermisoDB, RolPermisoDB.id_permiso == PermisoDB.id_permiso)
        .where(RolPermisoDB.id_rol == id_rol)
        .order_by(PermisoDB.codigo)
    )
    return list(db.scalars(consulta).all())


def administradores_activos(db: Session) -> list[int]:
    consulta = (
        select(UsuarioDB.id_usuario)
        .join(UsuarioRolDB, UsuarioRolDB.id_usuario == UsuarioDB.id_usuario)
        .join(RolDB, RolDB.id_rol == UsuarioRolDB.id_rol)
        .where(RolDB.codigo == Rol.ADMINISTRADOR.value, UsuarioDB.activo.is_(True))
        .with_for_update()
    )
    return list(db.scalars(consulta).all())


def sesion_vigente(db: Session, *, id_usuario: int, familia: str, ahora: datetime) -> bool:
    consulta = select(func.count()).where(
        SesionDB.id_usuario == id_usuario,
        SesionDB.familia == familia,
        SesionDB.revocada_en.is_(None),
        SesionDB.rotada_en.is_(None),
        SesionDB.expira_en > ahora,
    )
    return bool(db.scalar(consulta))


def sesiones_activas(db: Session, id_usuario: int, ahora: datetime) -> int:
    consulta = select(func.count(func.distinct(SesionDB.familia))).where(
        SesionDB.id_usuario == id_usuario,
        SesionDB.revocada_en.is_(None),
        SesionDB.rotada_en.is_(None),
        SesionDB.expira_en > ahora,
    )
    return int(db.scalar(consulta) or 0)


def revocar_sesiones(
    db: Session,
    *,
    id_usuario: int,
    motivo: str,
    ahora: datetime,
    familia: str | None = None,
    excepto_familia: str | None = None,
) -> int:
    """Revoca las sesiones del usuario (o solo una familia), incluidos sus tokens ya rotados.

    Devuelve cuántas sesiones vigentes se cerraron.
    """
    condiciones = [SesionDB.id_usuario == id_usuario, SesionDB.revocada_en.is_(None)]
    if familia is not None:
        condiciones.append(SesionDB.familia == familia)
    if excepto_familia is not None:
        condiciones.append(SesionDB.familia != excepto_familia)

    vigentes = db.scalar(
        select(func.count(func.distinct(SesionDB.familia))).where(
            *condiciones, SesionDB.rotada_en.is_(None), SesionDB.expira_en > ahora
        )
    )
    db.execute(
        update(SesionDB).where(*condiciones).values(revocada_en=ahora, motivo_revocacion=motivo),
        execution_options={"synchronize_session": False},
    )
    return int(vigentes or 0)
