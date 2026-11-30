"""Registro y consulta de la auditoría.

Cada evento se agrega a la MISMA transacción que la operación auditada: si la operación
se revierte, su evento también; si se confirma, el evento queda guardado. Nunca hay un
cambio sin rastro ni un rastro de un cambio que no ocurrió.
"""

from dataclasses import dataclass
from datetime import date, datetime
from decimal import Decimal
from enum import Enum, StrEnum
from typing import Any

from sqlalchemy import Select, func, select
from sqlalchemy.orm import Session

from app.core.registro import obtener_request_id
from app.models.auditoria import EventoAuditoriaDB


class Accion(StrEnum):
    INICIO_SESION = "INICIO_SESION"
    INICIO_SESION_FALLIDO = "INICIO_SESION_FALLIDO"
    USUARIO_BLOQUEADO = "USUARIO_BLOQUEADO"
    CIERRE_SESION = "CIERRE_SESION"
    REUTILIZACION_TOKEN = "REUTILIZACION_TOKEN"  # noqa: S105 - nombre de acción
    CAMBIO_CLAVE = "CAMBIO_CLAVE"
    RESTABLECER_CLAVE = "RESTABLECER_CLAVE"
    DESBLOQUEAR = "DESBLOQUEAR"
    REVOCAR_SESIONES = "REVOCAR_SESIONES"
    CREAR = "CREAR"
    ACTUALIZAR = "ACTUALIZAR"
    ASIGNAR_ROLES = "ASIGNAR_ROLES"
    ASIGNAR_PERMISOS = "ASIGNAR_PERMISOS"
    ASOCIAR = "ASOCIAR"
    DESASOCIAR = "DESASOCIAR"
    EMITIR = "EMITIR"
    CORREGIR = "CORREGIR"
    DESCARTAR = "DESCARTAR"
    IMPORTAR = "IMPORTAR"
    CONCILIAR = "CONCILIAR"
    DESCONCILIAR = "DESCONCILIAR"
    ELIMINAR = "ELIMINAR"
    ANULAR = "ANULAR"
    APLICAR = "APLICAR"
    REVERTIR = "REVERTIR"
    APROBAR = "APROBAR"
    RECHAZAR = "RECHAZAR"
    EXCLUIR = "EXCLUIR"


class Entidad(StrEnum):
    USUARIO = "usuario"
    ROL = "rol"
    CLIENTE = "cliente"
    DIRECCION = "direccion"
    PROYECTO = "proyecto"
    CONTRATO = "contrato"
    DOCUMENTO_CONTRATO = "documento_contrato"
    LINEA_SERVICIO = "linea_servicio"
    TIPO_ENTREGABLE = "tipo_entregable"
    PARAMETRO = "parametro"
    TASA = "tasa"
    SERIE = "serie"
    CUENTA_EMPRESA = "cuenta_empresa"
    BORRADOR = "borrador"
    COMPROBANTE = "comprobante"
    DETRACCION = "detraccion"
    MOVIMIENTO_DETRACCION = "movimiento_detraccion"
    FERIADO = "feriado"
    DEPOSITO = "deposito"
    APLICACION_PAGO = "aplicacion_pago"
    AJUSTE_SALDO = "ajuste_saldo"
    MOVIMIENTO_BANCARIO = "movimiento_bancario"


@dataclass(frozen=True)
class OrigenSolicitud:
    """Desde dónde llega la operación."""

    ip: str | None = None
    agente_usuario: str | None = None


@dataclass(frozen=True)
class Actor:
    """Quién realiza la operación (None en un inicio de sesión aún no autenticado)."""

    id_usuario: int | None
    usuario: str | None
    origen: OrigenSolicitud = OrigenSolicitud()


def _json_seguro(valor: Any) -> Any:
    if isinstance(valor, datetime | date):
        return valor.isoformat()
    if isinstance(valor, Decimal):
        return str(valor)
    if isinstance(valor, Enum):
        return valor.value
    if isinstance(valor, dict):
        return {str(k): _json_seguro(v) for k, v in valor.items()}
    if isinstance(valor, list | tuple | set | frozenset):
        elementos = [_json_seguro(v) for v in valor]
        return sorted(elementos) if isinstance(valor, set | frozenset) else elementos
    return valor


def diferencias(
    antes: dict[str, Any], despues: dict[str, Any]
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Solo los campos que cambiaron, con su valor anterior y nuevo."""
    claves = [k for k in despues if antes.get(k) != despues[k]]
    return {k: antes.get(k) for k in claves}, {k: despues[k] for k in claves}


def registrar(
    db: Session,
    actor: Actor,
    *,
    accion: Accion,
    entidad: str,
    id_entidad: object | None = None,
    antes: dict[str, Any] | None = None,
    despues: dict[str, Any] | None = None,
) -> None:
    db.add(
        EventoAuditoriaDB(
            id_usuario=actor.id_usuario,
            usuario=actor.usuario[:60] if actor.usuario else None,
            accion=accion.value,
            entidad=entidad,
            id_entidad=None if id_entidad is None else str(id_entidad),
            antes=_json_seguro(antes) if antes else None,
            despues=_json_seguro(despues) if despues else None,
            request_id=obtener_request_id(),
            ip=actor.origen.ip,
            agente_usuario=(actor.origen.agente_usuario or "")[:255] or None,
        )
    )


@dataclass(frozen=True)
class FiltroAuditoria:
    entidad: str | None = None
    id_entidad: str | None = None
    id_usuario: int | None = None
    accion: str | None = None
    desde: datetime | None = None
    hasta: datetime | None = None


def _aplicar_filtro(consulta: Select[Any], filtro: FiltroAuditoria) -> Select[Any]:
    e = EventoAuditoriaDB
    if filtro.entidad is not None:
        consulta = consulta.where(e.entidad == filtro.entidad)
    if filtro.id_entidad is not None:
        consulta = consulta.where(e.id_entidad == filtro.id_entidad)
    if filtro.id_usuario is not None:
        consulta = consulta.where(e.id_usuario == filtro.id_usuario)
    if filtro.accion is not None:
        consulta = consulta.where(e.accion == filtro.accion)
    if filtro.desde is not None:
        consulta = consulta.where(e.ocurrido_en >= filtro.desde)
    if filtro.hasta is not None:
        consulta = consulta.where(e.ocurrido_en < filtro.hasta)
    return consulta


def consultar(
    db: Session, filtro: FiltroAuditoria, *, limite: int, desplazamiento: int
) -> tuple[list[EventoAuditoriaDB], int]:
    """Eventos más recientes primero, con el total que cumple el filtro."""
    total = db.scalar(_aplicar_filtro(select(func.count()).select_from(EventoAuditoriaDB), filtro))
    consulta = _aplicar_filtro(select(EventoAuditoriaDB), filtro).order_by(
        EventoAuditoriaDB.ocurrido_en.desc(), EventoAuditoriaDB.id_evento.desc()
    )
    eventos = db.scalars(consulta.limit(limite).offset(desplazamiento)).all()
    return list(eventos), int(total or 0)
