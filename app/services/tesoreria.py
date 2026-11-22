"""Cuentas bancarias de la empresa que reciben cobros.

- Banco, moneda, tipo y número no se modifican (identifican la cuenta en los estados de
  cuenta): si cambian, se registra otra cuenta y se desactiva la anterior.
- La cuenta de detracciones (Banco de la Nación) es siempre en soles: la detracción se
  deposita en PEN.
"""

from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, ReglaNegocio
from app.models.referencia import BancoDB
from app.models.tesoreria import CuentaEmpresaDB
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener


def listar(db: Session, *, incluir_inactivas: bool) -> list[tuple[CuentaEmpresaDB, BancoDB]]:
    consulta = (
        select(CuentaEmpresaDB, BancoDB)
        .join(BancoDB, BancoDB.id_banco == CuentaEmpresaDB.id_banco)
        .order_by(BancoDB.descripcion, CuentaEmpresaDB.moneda, CuentaEmpresaDB.numero_cuenta)
    )
    if not incluir_inactivas:
        consulta = consulta.where(CuentaEmpresaDB.activa.is_(True))
    return [(cuenta, banco) for cuenta, banco in db.execute(consulta).tuples()]


def con_banco(db: Session, cuenta: CuentaEmpresaDB) -> tuple[CuentaEmpresaDB, BancoDB]:
    banco = obtener(db, BancoDB, cuenta.id_banco, "Banco no encontrado.")
    return cuenta, banco


def crear(db: Session, actor: Actor, datos: dict[str, Any]) -> CuentaEmpresaDB:
    if db.get(BancoDB, datos["id_banco"]) is None:
        raise ReglaNegocio("El banco no existe.", codigo="BANCO_INEXISTENTE")
    if datos["tipo_cuenta"] == "DETRACCIONES" and datos["moneda"] != "PEN":
        raise ReglaNegocio(
            "La cuenta de detracciones es siempre en soles.", codigo="DETRACCION_EN_SOLES"
        )
    duplicada = db.scalar(
        select(CuentaEmpresaDB.id_cuenta_empresa).where(
            CuentaEmpresaDB.id_banco == datos["id_banco"],
            CuentaEmpresaDB.numero_cuenta == datos["numero_cuenta"],
        )
    )
    if duplicada:
        raise Conflicto("La cuenta ya está registrada en ese banco.", codigo="CUENTA_DUPLICADA")
    cuenta = CuentaEmpresaDB(**datos, activa=True)
    db.add(cuenta)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.CUENTA_EMPRESA,
        id_entidad=cuenta.id_cuenta_empresa,
        despues=datos,
    )
    db.commit()
    return cuenta


def actualizar(
    db: Session, actor: Actor, id_cuenta: int, cambios: dict[str, Any]
) -> CuentaEmpresaDB:
    cuenta = obtener(db, CuentaEmpresaDB, id_cuenta, "Cuenta no encontrada.", bloquear=True)
    antes, despues = aplicar_cambios(cuenta, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.CUENTA_EMPRESA,
            id_entidad=id_cuenta,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return cuenta
