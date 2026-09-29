from typing import Any
from sqlalchemy import select
from sqlalchemy.orm import Session
from app.models.contratante import Contratante, ContratanteDireccion

def _base_select():
    return select(
        Contratante.id_contratante,
        Contratante.nombre_empresa,
        Contratante.tipo,
        Contratante.nro_documento,
    )

def listar_clientes(
    db: Session,
    numero_documento: str | None,
    limite: int,
    desplazamiento: int,
) -> list[dict[str, Any]]:
    consulta = _base_select().order_by(
        Contratante.nombre_empresa,
        Contratante.id_contratante,  
    )
    if numero_documento:
        consulta = consulta.where(
            Contratante.nro_documento == numero_documento
        )
    consulta = consulta.limit(limite).offset(desplazamiento)
    return [dict(fila) for fila in db.execute(consulta).mappings().all()]


def obtener_cliente_por_id(
    db: Session,
    id_contratante: int,
) -> dict[str, Any] | None:
    consulta = _base_select().where(
        Contratante.id_contratante == id_contratante
    )
    fila = db.execute(consulta).mappings().first()
    return dict(fila) if fila else None


def listar_direcciones(
    db: Session,
    id_contratante: int,
) -> list[dict[str, Any]]:
    consulta = (
        select(
            ContratanteDireccion.id_direccion,
            ContratanteDireccion.direccion,
            ContratanteDireccion.es_principal,
        )
        .where(ContratanteDireccion.id_contratante == id_contratante)
        .order_by(
            ContratanteDireccion.es_principal.desc(),
            ContratanteDireccion.id_direccion,
        )
    )
    return [dict(fila) for fila in db.execute(consulta).mappings().all()]