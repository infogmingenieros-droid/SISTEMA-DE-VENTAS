"""Identidad y acceso (tablas `iam_*` de la migración 001).

Espejo exacto de la migración: el esquema lo crean las migraciones SQL, nunca el ORM.
"""

from datetime import datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    DateTime,
    ForeignKey,
    Integer,
    SmallInteger,
    String,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base
from app.core.tiempo import ahora_utc

_FECHA = DateTime()


class RolDB(Base):
    __tablename__ = "iam_rol"

    id_rol: Mapped[int] = mapped_column("IdRol", SmallInteger, primary_key=True)
    codigo: Mapped[str] = mapped_column("Codigo", String(30))
    nombre: Mapped[str] = mapped_column("Nombre", String(60))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(255))
    es_sistema: Mapped[bool] = mapped_column("EsSistema", Boolean, default=False)
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", _FECHA, default=ahora_utc)


class PermisoDB(Base):
    __tablename__ = "iam_permiso"

    id_permiso: Mapped[int] = mapped_column("IdPermiso", SmallInteger, primary_key=True)
    codigo: Mapped[str] = mapped_column("Codigo", String(60))
    modulo: Mapped[str] = mapped_column("Modulo", String(40))
    descripcion: Mapped[str] = mapped_column("Descripcion", String(255))
    es_lectura_operativa: Mapped[bool] = mapped_column("EsLecturaOperativa", Boolean)


class RolPermisoDB(Base):
    __tablename__ = "iam_rol_permiso"

    id_rol: Mapped[int] = mapped_column("IdRol", ForeignKey("iam_rol.IdRol"), primary_key=True)
    id_permiso: Mapped[int] = mapped_column(
        "IdPermiso", ForeignKey("iam_permiso.IdPermiso"), primary_key=True
    )


class UsuarioDB(Base):
    __tablename__ = "iam_usuario"

    id_usuario: Mapped[int] = mapped_column("IdUsuario", Integer, primary_key=True)
    usuario: Mapped[str] = mapped_column("Usuario", String(60))
    correo: Mapped[str] = mapped_column("Correo", String(254))
    nombre_completo: Mapped[str] = mapped_column("NombreCompleto", String(150))
    hash_clave: Mapped[str] = mapped_column("HashClave", String(255))
    activo: Mapped[bool] = mapped_column("Activo", Boolean, default=True)
    debe_cambiar_clave: Mapped[bool] = mapped_column("DebeCambiarClave", Boolean, default=True)
    intentos_fallidos: Mapped[int] = mapped_column("IntentosFallidos", SmallInteger, default=0)
    bloqueado_hasta: Mapped[datetime | None] = mapped_column("BloqueadoHasta", _FECHA)
    ultimo_acceso_en: Mapped[datetime | None] = mapped_column("UltimoAccesoEn", _FECHA)
    clave_cambiada_en: Mapped[datetime] = mapped_column(
        "ClaveCambiadaEn", _FECHA, default=ahora_utc
    )
    creado_en: Mapped[datetime] = mapped_column("CreadoEn", _FECHA, default=ahora_utc)
    creado_por: Mapped[int | None] = mapped_column("CreadoPor", ForeignKey("iam_usuario.IdUsuario"))
    actualizado_en: Mapped[datetime | None] = mapped_column("ActualizadoEn", _FECHA)
    actualizado_por: Mapped[int | None] = mapped_column(
        "ActualizadoPor", ForeignKey("iam_usuario.IdUsuario")
    )


class UsuarioRolDB(Base):
    __tablename__ = "iam_usuario_rol"

    id_usuario: Mapped[int] = mapped_column(
        "IdUsuario", ForeignKey("iam_usuario.IdUsuario"), primary_key=True
    )
    id_rol: Mapped[int] = mapped_column("IdRol", ForeignKey("iam_rol.IdRol"), primary_key=True)
    asignado_en: Mapped[datetime] = mapped_column("AsignadoEn", _FECHA, default=ahora_utc)
    asignado_por: Mapped[int | None] = mapped_column(
        "AsignadoPor", ForeignKey("iam_usuario.IdUsuario")
    )


class UsuarioPermisoDB(Base):
    __tablename__ = "iam_usuario_permiso"

    id_usuario: Mapped[int] = mapped_column(
        "IdUsuario", ForeignKey("iam_usuario.IdUsuario"), primary_key=True
    )
    id_permiso: Mapped[int] = mapped_column(
        "IdPermiso", ForeignKey("iam_permiso.IdPermiso"), primary_key=True
    )
    asignado_en: Mapped[datetime] = mapped_column("AsignadoEn", _FECHA, default=ahora_utc)
    asignado_por: Mapped[int | None] = mapped_column(
        "AsignadoPor", ForeignKey("iam_usuario.IdUsuario")
    )


class SesionDB(Base):
    __tablename__ = "iam_sesion"

    id_sesion: Mapped[int] = mapped_column("IdSesion", BigInteger, primary_key=True)
    id_usuario: Mapped[int] = mapped_column("IdUsuario", ForeignKey("iam_usuario.IdUsuario"))
    familia: Mapped[str] = mapped_column("Familia", String(32))
    hash_token: Mapped[str] = mapped_column("HashToken", String(64))
    creada_en: Mapped[datetime] = mapped_column("CreadaEn", _FECHA, default=ahora_utc)
    expira_en: Mapped[datetime] = mapped_column("ExpiraEn", _FECHA)
    rotada_en: Mapped[datetime | None] = mapped_column("RotadaEn", _FECHA)
    revocada_en: Mapped[datetime | None] = mapped_column("RevocadaEn", _FECHA)
    motivo_revocacion: Mapped[str | None] = mapped_column("MotivoRevocacion", String(30))
    ip: Mapped[str | None] = mapped_column("Ip", String(45))
    agente_usuario: Mapped[str | None] = mapped_column("AgenteUsuario", String(255))
