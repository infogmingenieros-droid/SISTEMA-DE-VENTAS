"""Catálogo de servicios: líneas de servicio y tipos de entregable.

Los códigos son identificadores estables: no se modifican. Los elementos no se borran:
se desactivan (un elemento inactivo ya no se usa en comprobantes ni proyectos nuevos, pero
sigue identificando a los históricos).
"""

from dataclasses import dataclass
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto
from app.models.catalogo import LineaServicioDB, TipoEntregableDB
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener


@dataclass(frozen=True)
class LineaConEntregables:
    linea: LineaServicioDB
    entregables: list[TipoEntregableDB]


def listar(db: Session, *, incluir_inactivos: bool) -> list[LineaConEntregables]:
    consulta_lineas = select(LineaServicioDB).order_by(LineaServicioDB.id_linea_servicio)
    consulta_entregables = select(TipoEntregableDB).order_by(
        TipoEntregableDB.id_linea_servicio, TipoEntregableDB.nombre
    )
    if not incluir_inactivos:
        consulta_lineas = consulta_lineas.where(LineaServicioDB.activo.is_(True))
        consulta_entregables = consulta_entregables.where(TipoEntregableDB.activo.is_(True))
    por_linea: dict[int, list[TipoEntregableDB]] = {}
    for entregable in db.scalars(consulta_entregables):
        por_linea.setdefault(entregable.id_linea_servicio, []).append(entregable)
    return [
        LineaConEntregables(linea=linea, entregables=por_linea.get(linea.id_linea_servicio, []))
        for linea in db.scalars(consulta_lineas)
    ]


def obtener_linea(db: Session, id_linea: int, *, bloquear: bool = False) -> LineaServicioDB:
    return obtener(
        db, LineaServicioDB, id_linea, "Línea de servicio no encontrada.", bloquear=bloquear
    )


def con_entregables(db: Session, linea: LineaServicioDB) -> LineaConEntregables:
    entregables = db.scalars(
        select(TipoEntregableDB)
        .where(TipoEntregableDB.id_linea_servicio == linea.id_linea_servicio)
        .order_by(TipoEntregableDB.nombre)
    ).all()
    return LineaConEntregables(linea=linea, entregables=list(entregables))


def crear_linea(
    db: Session, actor: Actor, *, codigo: str, nombre: str, descripcion: str | None
) -> LineaServicioDB:
    if db.scalar(select(LineaServicioDB.id_linea_servicio).where(LineaServicioDB.codigo == codigo)):
        raise Conflicto(
            "Ya existe una línea de servicio con ese código.", codigo="CODIGO_DUPLICADO"
        )
    linea = LineaServicioDB(codigo=codigo, nombre=nombre, descripcion=descripcion, activo=True)
    db.add(linea)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.LINEA_SERVICIO,
        id_entidad=linea.id_linea_servicio,
        despues={"codigo": codigo, "nombre": nombre, "descripcion": descripcion},
    )
    db.commit()
    return linea


def actualizar_linea(
    db: Session, actor: Actor, id_linea: int, cambios: dict[str, Any]
) -> LineaServicioDB:
    linea = obtener_linea(db, id_linea, bloquear=True)
    antes, despues = aplicar_cambios(linea, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.LINEA_SERVICIO,
            id_entidad=id_linea,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return linea


def crear_entregable(
    db: Session, actor: Actor, id_linea: int, *, codigo: str, nombre: str
) -> TipoEntregableDB:
    obtener_linea(db, id_linea, bloquear=True)
    existente = db.scalar(
        select(TipoEntregableDB.id_tipo_entregable).where(
            TipoEntregableDB.id_linea_servicio == id_linea, TipoEntregableDB.codigo == codigo
        )
    )
    if existente:
        raise Conflicto(
            "La línea ya tiene un tipo de entregable con ese código.", codigo="CODIGO_DUPLICADO"
        )
    entregable = TipoEntregableDB(
        id_linea_servicio=id_linea, codigo=codigo, nombre=nombre, activo=True
    )
    db.add(entregable)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.TIPO_ENTREGABLE,
        id_entidad=entregable.id_tipo_entregable,
        despues={"id_linea_servicio": id_linea, "codigo": codigo, "nombre": nombre},
    )
    db.commit()
    return entregable


def actualizar_entregable(
    db: Session, actor: Actor, id_entregable: int, cambios: dict[str, Any]
) -> TipoEntregableDB:
    entregable = obtener(
        db, TipoEntregableDB, id_entregable, "Tipo de entregable no encontrado.", bloquear=True
    )
    antes, despues = aplicar_cambios(entregable, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.TIPO_ENTREGABLE,
            id_entidad=id_entregable,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return entregable
