"""Catálogos de referencia de solo lectura: bancos, monedas y ubigeo INEI.

Disponibles para cualquier usuario con sesión (llenan las listas del frontend).
"""

from typing import Annotated

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.models.referencia import BancoDB, MonedaDB, UbigeoDB
from app.seguridad.dependencias import requiere

router = APIRouter(
    tags=["Catálogos de referencia"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere())],
)

BaseDatos = Annotated[Session, Depends(get_db)]


class BancoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_banco: int
    descripcion: str


class MonedaSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    codigo: str
    nombre: str
    simbolo: str | None


class UbigeoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    codigo: str
    departamento: str | None
    provincia: str | None
    distrito: str | None


@router.get("/bancos", response_model=list[BancoSalida], summary="Bancos")
def listar_bancos(db: BaseDatos) -> list[BancoSalida]:
    bancos = db.scalars(select(BancoDB).order_by(BancoDB.descripcion))
    return [BancoSalida.model_validate(b) for b in bancos]


@router.get("/monedas", response_model=list[MonedaSalida], summary="Monedas activas")
def listar_monedas(db: BaseDatos) -> list[MonedaSalida]:
    monedas = db.scalars(
        select(MonedaDB).where(MonedaDB.activo.is_(True)).order_by(MonedaDB.codigo)
    )
    return [MonedaSalida.model_validate(m) for m in monedas]


@router.get("/ubigeos", response_model=list[UbigeoSalida], summary="Buscar distritos (INEI)")
def buscar_ubigeos(
    db: BaseDatos,
    texto: Annotated[
        str | None,
        Query(min_length=2, max_length=60, description="Departamento, provincia o distrito."),
    ] = None,
    codigo: Annotated[
        str | None, Query(pattern=r"^\d{2,6}$", description="Prefijo de código (2, 4 o 6 dígitos).")
    ] = None,
    limite: Annotated[int, Query(ge=1, le=100)] = 20,
) -> list[UbigeoSalida]:
    consulta = select(UbigeoDB)
    if codigo:
        consulta = consulta.where(UbigeoDB.codigo.like(f"{codigo}%"))
    if texto:
        patron = f"%{texto.strip()}%"
        consulta = consulta.where(
            or_(
                UbigeoDB.departamento.like(patron),
                UbigeoDB.provincia.like(patron),
                UbigeoDB.distrito.like(patron),
            )
        )
    filas = db.scalars(consulta.order_by(UbigeoDB.codigo).limit(limite))
    return [UbigeoSalida.model_validate(u) for u in filas]
