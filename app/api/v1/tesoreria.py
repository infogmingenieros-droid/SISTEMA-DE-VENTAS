"""Cuentas bancarias de la empresa.

Lectura: `cobranzas:leer`. Alta y edición: `conciliacion:gestionar` (son la base de la
conciliación con los estados de cuenta).
"""

from typing import Annotated

from fastapi import APIRouter, Depends, Path, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.models.referencia import BancoDB
from app.models.tesoreria import CuentaEmpresaDB
from app.schemas.tesoreria import (
    CuentaEmpresaActualizar,
    CuentaEmpresaCrear,
    CuentaEmpresaSalida,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import tesoreria as servicio

router = APIRouter(
    prefix="/cuentas-empresa",
    tags=["Cuentas de la empresa"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere(Permiso.COBRANZAS_LEER))],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Tesorero = Annotated[UsuarioActual, Depends(requiere(Permiso.CONCILIACION_GESTIONAR))]


def _salida(cuenta: CuentaEmpresaDB, banco: BancoDB) -> CuentaEmpresaSalida:
    return CuentaEmpresaSalida(
        id_cuenta_empresa=cuenta.id_cuenta_empresa,
        id_banco=cuenta.id_banco,
        banco=banco.descripcion,
        moneda=cuenta.moneda,
        tipo_cuenta=cuenta.tipo_cuenta,
        numero_cuenta=cuenta.numero_cuenta,
        cci=cuenta.cci,
        descripcion=cuenta.descripcion,
        activa=cuenta.activa,
    )


@router.get("", response_model=list[CuentaEmpresaSalida], summary="Cuentas de la empresa")
def listar(db: BaseDatos, incluir_inactivas: bool = False) -> list[CuentaEmpresaSalida]:
    return [_salida(c, b) for c, b in servicio.listar(db, incluir_inactivas=incluir_inactivas)]


@router.post(
    "",
    response_model=CuentaEmpresaSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar una cuenta",
    responses=respuestas_error(409),
)
def crear(datos: CuentaEmpresaCrear, actual: Tesorero, db: BaseDatos) -> CuentaEmpresaSalida:
    cuenta = servicio.crear(db, actual.actor, datos.model_dump())
    return _salida(*servicio.con_banco(db, cuenta))


@router.patch(
    "/{id_cuenta_empresa}",
    response_model=CuentaEmpresaSalida,
    summary="Actualizar CCI o descripción, o desactivar una cuenta",
    responses=respuestas_error(404),
)
def actualizar(
    id_cuenta_empresa: Annotated[int, Path(ge=1)],
    datos: CuentaEmpresaActualizar,
    actual: Tesorero,
    db: BaseDatos,
) -> CuentaEmpresaSalida:
    cuenta = servicio.actualizar(db, actual.actor, id_cuenta_empresa, datos.cambios())
    return _salida(*servicio.con_banco(db, cuenta))
