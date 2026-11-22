"""Parámetros del negocio, tasas tributarias por vigencia y series de comprobantes.

Lectura: cualquier usuario con sesión. Modificación: `parametros:gestionar`.
"""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Path, Query, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import respuestas_error
from app.models.comprobante import TipoComprobante
from app.models.facturacion import SerieDB
from app.schemas.parametros import (
    CodigoTasa,
    FeriadoCrear,
    FeriadoSalida,
    ParametroActualizar,
    ParametroSalida,
    SerieActualizar,
    SerieCrear,
    SerieSalida,
    TasaCrear,
    TasaSalida,
    Tributo,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import parametros as servicio

router = APIRouter(
    tags=["Parámetros, tasas y series"],
    responses=respuestas_error(401, 403, 422, 503),
    dependencies=[Depends(requiere())],
)

BaseDatos = Annotated[Session, Depends(get_db)]
Administrador = Annotated[UsuarioActual, Depends(requiere(Permiso.PARAMETROS_GESTIONAR))]


def _serie(serie: SerieDB, tipo: TipoComprobante) -> SerieSalida:
    return SerieSalida(
        id_serie=serie.id_serie,
        codigo_sunat=tipo.codigo_sunat,
        tipo_comprobante=tipo.descripcion,
        serie=serie.serie,
        ultimo_correlativo=serie.ultimo_correlativo,
        activa=serie.activa,
    )


# ----------------------------------------------------------------------------- parámetros


@router.get("/parametros", response_model=list[ParametroSalida], summary="Parámetros del negocio")
def listar_parametros(db: BaseDatos) -> list[ParametroSalida]:
    return [ParametroSalida.model_validate(p) for p in servicio.listar_parametros(db)]


@router.put(
    "/parametros/{codigo}",
    response_model=ParametroSalida,
    summary="Cambiar el valor de un parámetro",
    responses=respuestas_error(404),
)
def actualizar_parametro(
    codigo: Annotated[str, Path(pattern=r"^[A-Z][A-Z0-9_]{2,49}$")],
    datos: ParametroActualizar,
    actual: Administrador,
    db: BaseDatos,
) -> ParametroSalida:
    return ParametroSalida.model_validate(
        servicio.actualizar_parametro(db, actual.actor, codigo, datos.valor)
    )


# ----------------------------------------------------------------------------- tasas


@router.get("/tasas", response_model=list[TasaSalida], summary="Historial de tasas")
def listar_tasas(
    db: BaseDatos, tributo: Tributo | None = None, codigo: CodigoTasa | None = None
) -> list[TasaSalida]:
    return [
        TasaSalida.model_validate(t)
        for t in servicio.listar_tasas(db, tributo=tributo, codigo=codigo)
    ]


@router.get(
    "/tasas/vigente",
    response_model=TasaSalida,
    summary="Tasa aplicable en una fecha",
    responses=respuestas_error(404),
)
def tasa_vigente(
    db: BaseDatos,
    tributo: Tributo,
    codigo: CodigoTasa,
    fecha: Annotated[date, Query(description="Fecha de emisión del comprobante.")],
) -> TasaSalida:
    """Por ejemplo, detracción 022 al 15/12/2017 → 10 %; al 01/04/2018 → 12 %."""
    return TasaSalida.model_validate(
        servicio.tasa_vigente(db, tributo=tributo, codigo=codigo, fecha=fecha)
    )


@router.post(
    "/tasas",
    response_model=TasaSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Programar una tasa nueva",
)
def programar_tasa(datos: TasaCrear, actual: Administrador, db: BaseDatos) -> TasaSalida:
    """Cierra la tasa vigente el día anterior al inicio de la nueva."""
    return TasaSalida.model_validate(
        servicio.programar_tasa(
            db,
            actual.actor,
            tributo=datos.tributo,
            codigo=datos.codigo,
            descripcion=datos.descripcion,
            porcentaje=datos.porcentaje,
            vigente_desde=datos.vigente_desde,
            base_legal=datos.base_legal,
        )
    )


# ----------------------------------------------------------------------------- series


@router.get("/series", response_model=list[SerieSalida], summary="Series de comprobantes")
def listar_series(db: BaseDatos) -> list[SerieSalida]:
    return [_serie(s, t) for s, t in servicio.listar_series(db)]


@router.post(
    "/series",
    response_model=SerieSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar una serie",
    responses=respuestas_error(409),
)
def crear_serie(datos: SerieCrear, actual: Administrador, db: BaseDatos) -> SerieSalida:
    serie = servicio.crear_serie(
        db, actual.actor, codigo_sunat=datos.codigo_sunat, serie=datos.serie
    )
    return _serie(*servicio.serie_con_tipo(db, serie.id_serie))


@router.patch(
    "/series/{id_serie}",
    response_model=SerieSalida,
    summary="Activar o desactivar una serie",
    responses=respuestas_error(404),
)
def actualizar_serie(
    id_serie: Annotated[int, Path(ge=1)],
    datos: SerieActualizar,
    actual: Administrador,
    db: BaseDatos,
) -> SerieSalida:
    servicio.cambiar_estado_serie(db, actual.actor, id_serie, activa=datos.activa)
    return _serie(*servicio.serie_con_tipo(db, id_serie))


# ----------------------------------------------------------------------------- feriados


@router.get(
    "/feriados", response_model=list[FeriadoSalida], summary="Feriados y días no laborables"
)
def listar_feriados(
    db: BaseDatos, anio: Annotated[int | None, Query(ge=2000, le=2100)] = None
) -> list[FeriadoSalida]:
    """Días inhábiles que se descuentan al calcular plazos (p. ej. de la detracción)."""
    return [FeriadoSalida.model_validate(f) for f in servicio.listar_feriados(db, anio=anio)]


@router.post(
    "/feriados",
    response_model=FeriadoSalida,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un feriado o día no laborable",
    responses=respuestas_error(409),
)
def crear_feriado(datos: FeriadoCrear, actual: Administrador, db: BaseDatos) -> FeriadoSalida:
    return FeriadoSalida.model_validate(
        servicio.crear_feriado(
            db, actual.actor, fecha=datos.fecha, descripcion=datos.descripcion, tipo=datos.tipo
        )
    )


@router.delete(
    "/feriados/{fecha}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Eliminar un feriado",
    responses=respuestas_error(404),
)
def eliminar_feriado(fecha: date, actual: Administrador, db: BaseDatos) -> None:
    servicio.eliminar_feriado(db, actual.actor, fecha)
