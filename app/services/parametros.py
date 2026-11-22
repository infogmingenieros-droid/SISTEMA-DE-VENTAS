"""Parámetros del negocio, tasas tributarias por vigencia y series de comprobantes.

- Los parámetros (umbral de detracción, tolerancias) se modifican con auditoría.
- Las tasas forman un historial que no se edita: una tasa nueva empieza después de la
  vigente y la cierra el día anterior a su inicio. La base impide la superposición.
- Las series se crean y se activan o desactivan; su último correlativo lo mantiene la base
  al registrar comprobantes y nunca se edita a mano.
"""

from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc
from app.models.comprobante import TipoComprobante
from app.models.facturacion import SerieDB
from app.models.parametros import FeriadoDB, ParametroDB, TasaDB
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import obtener

# ----------------------------------------------------------------------------- parámetros


def listar_parametros(db: Session) -> list[ParametroDB]:
    return list(db.scalars(select(ParametroDB).order_by(ParametroDB.codigo)).all())


def actualizar_parametro(db: Session, actor: Actor, codigo: str, valor: Decimal) -> ParametroDB:
    parametro = obtener(db, ParametroDB, codigo, "Parámetro no encontrado.", bloquear=True)
    if parametro.valor != valor:
        anterior = parametro.valor
        parametro.valor = valor
        parametro.actualizado_en = ahora_utc()
        parametro.actualizado_por = actor.id_usuario
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.PARAMETRO,
            id_entidad=codigo,
            antes={"valor": anterior},
            despues={"valor": valor},
        )
    db.commit()
    return parametro


# ----------------------------------------------------------------------------- tasas


def listar_tasas(db: Session, *, tributo: str | None, codigo: str | None) -> list[TasaDB]:
    consulta = select(TasaDB)
    if tributo:
        consulta = consulta.where(TasaDB.tributo == tributo)
    if codigo:
        consulta = consulta.where(TasaDB.codigo == codigo)
    return list(
        db.scalars(consulta.order_by(TasaDB.tributo, TasaDB.codigo, TasaDB.vigente_desde)).all()
    )


def tasa_vigente(db: Session, *, tributo: str, codigo: str, fecha: date) -> TasaDB:
    """Tasa aplicable en una fecha (la de emisión del comprobante)."""
    tasa = db.scalars(
        select(TasaDB).where(
            TasaDB.tributo == tributo,
            TasaDB.codigo == codigo,
            TasaDB.vigente_desde <= fecha,
            (TasaDB.vigente_hasta.is_(None)) | (TasaDB.vigente_hasta >= fecha),
        )
    ).first()
    if tasa is None:
        raise NoEncontrado("No hay una tasa vigente para ese tributo, código y fecha.")
    return tasa


def programar_tasa(
    db: Session,
    actor: Actor,
    *,
    tributo: str,
    codigo: str,
    descripcion: str,
    porcentaje: Decimal,
    vigente_desde: date,
    base_legal: str | None,
) -> TasaDB:
    abierta = db.scalars(
        select(TasaDB)
        .where(TasaDB.tributo == tributo, TasaDB.codigo == codigo, TasaDB.vigente_hasta.is_(None))
        .with_for_update()
    ).first()
    if abierta is not None:
        if vigente_desde <= abierta.vigente_desde:
            raise ReglaNegocio(
                "La nueva tasa debe empezar después del inicio de la tasa vigente "
                f"({abierta.vigente_desde.isoformat()}).",
                codigo="VIGENCIA_INVALIDA",
            )
        abierta.vigente_hasta = vigente_desde - timedelta(days=1)
        db.flush()
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.TASA,
            id_entidad=abierta.id_tasa,
            antes={"vigente_hasta": None},
            despues={"vigente_hasta": abierta.vigente_hasta},
        )

    tasa = TasaDB(
        tributo=tributo,
        codigo=codigo,
        descripcion=descripcion,
        porcentaje=porcentaje,
        vigente_desde=vigente_desde,
        vigente_hasta=None,
        base_legal=base_legal,
    )
    db.add(tasa)
    db.flush()  # el trigger impide cualquier superposición restante
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.TASA,
        id_entidad=tasa.id_tasa,
        despues={
            "tributo": tributo,
            "codigo": codigo,
            "porcentaje": porcentaje,
            "vigente_desde": vigente_desde,
            "base_legal": base_legal,
        },
    )
    db.commit()
    return tasa


# ----------------------------------------------------------------------------- series


def listar_series(db: Session) -> list[tuple[SerieDB, TipoComprobante]]:
    consulta = (
        select(SerieDB, TipoComprobante)
        .join(TipoComprobante, TipoComprobante.id_tipo_comprobante == SerieDB.id_tipo_comprobante)
        .order_by(TipoComprobante.codigo_sunat, SerieDB.serie)
    )
    return [(serie, tipo) for serie, tipo in db.execute(consulta).tuples()]


def serie_con_tipo(db: Session, id_serie: int) -> tuple[SerieDB, TipoComprobante]:
    serie = obtener(db, SerieDB, id_serie, "Serie no encontrada.")
    tipo = obtener(
        db, TipoComprobante, serie.id_tipo_comprobante, "Tipo de comprobante no encontrado."
    )
    return serie, tipo


def crear_serie(db: Session, actor: Actor, *, codigo_sunat: str, serie: str) -> SerieDB:
    tipo = db.scalars(
        select(TipoComprobante).where(TipoComprobante.codigo_sunat == codigo_sunat)
    ).one()
    existente = db.scalar(
        select(SerieDB.id_serie).where(
            SerieDB.id_tipo_comprobante == tipo.id_tipo_comprobante, SerieDB.serie == serie
        )
    )
    if existente:
        raise Conflicto(
            "La serie ya existe para ese tipo de comprobante.", codigo="SERIE_DUPLICADA"
        )
    fila = SerieDB(
        id_tipo_comprobante=tipo.id_tipo_comprobante, serie=serie, ultimo_correlativo=0, activa=True
    )
    db.add(fila)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.SERIE,
        id_entidad=fila.id_serie,
        despues={"codigo_sunat": codigo_sunat, "serie": serie},
    )
    db.commit()
    return fila


def cambiar_estado_serie(db: Session, actor: Actor, id_serie: int, *, activa: bool) -> SerieDB:
    serie = obtener(db, SerieDB, id_serie, "Serie no encontrada.", bloquear=True)
    if serie.activa != activa:
        serie.activa = activa
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.SERIE,
            id_entidad=id_serie,
            antes={"activa": not activa},
            despues={"activa": activa},
        )
    db.commit()
    return serie


# ----------------------------------------------------------------------------- feriados


def listar_feriados(db: Session, *, anio: int | None) -> list[FeriadoDB]:
    consulta = select(FeriadoDB).order_by(FeriadoDB.fecha)
    if anio is not None:
        consulta = consulta.where(
            FeriadoDB.fecha >= date(anio, 1, 1), FeriadoDB.fecha <= date(anio, 12, 31)
        )
    return list(db.scalars(consulta).all())


def crear_feriado(
    db: Session, actor: Actor, *, fecha: date, descripcion: str, tipo: str
) -> FeriadoDB:
    if db.get(FeriadoDB, fecha) is not None:
        raise Conflicto("La fecha ya está registrada como día inhábil.", codigo="FERIADO_DUPLICADO")
    feriado = FeriadoDB(fecha=fecha, descripcion=descripcion, tipo=tipo, creado_en=ahora_utc())
    db.add(feriado)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.FERIADO,
        id_entidad=fecha.isoformat(),
        despues={"descripcion": descripcion, "tipo": tipo},
    )
    db.commit()
    return feriado


def eliminar_feriado(db: Session, actor: Actor, fecha: date) -> None:
    feriado = obtener(db, FeriadoDB, fecha, "La fecha no está registrada como día inhábil.")
    registrar(
        db,
        actor,
        accion=Accion.ELIMINAR,
        entidad=Entidad.FERIADO,
        id_entidad=fecha.isoformat(),
        antes={"descripcion": feriado.descripcion, "tipo": feriado.tipo},
    )
    db.delete(feriado)
    db.commit()
