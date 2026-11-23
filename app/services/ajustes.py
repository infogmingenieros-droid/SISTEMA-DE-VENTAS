"""Ajustes de saldo de las facturas: solicitud, aprobación según la tolerancia y anulación.

- Un ajuste lleva el saldo hacia cero sin cambiarle el signo: FALTANTE si el cliente pagó de
  menos y EXCEDENTE si pagó de más (ver `app.dominio.cobranza`). Si no se indica el importe,
  se ajusta toda la diferencia. Siempre lleva su sustento.
- Aprobación (regla aprobada): Contabilidad (`ajustes:aprobar_menor`) aprueba mientras la
  suma de los ajustes aprobados de la factura no supere su tolerancia: S/ 5.00 o US$ 2.00
  (`par_parametro`). Por encima aprueba Gerencia (`ajustes:aprobar_mayor`). La suma impide
  fraccionar un ajuste mayor en varios menores.
- Si quien registra el ajuste puede aprobarlo, queda APROBADO. Si no, queda PENDIENTE hasta
  que lo apruebe o lo rechace alguien con el nivel requerido (quien lo solicitó también puede
  retirarlo rechazándolo). Al aprobar se verifica que siga cabiendo en el saldo actual.
- Una factura tiene a lo sumo un ajuste pendiente. Un ajuste aprobado se anula con su motivo,
  con el mismo nivel de aprobación.
- Se bloquea la factura y luego el ajuste hasta el commit (mismo orden que los pagos).
"""

from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, Prohibido, ReglaNegocio
from app.core.tiempo import ahora_utc, hoy_peru
from app.dominio.cobranza import (
    CERO,
    Ajuste,
    EstadoCobranza,
    Naturaleza,
    NivelAprobacion,
    ajuste_para,
    nivel_de_aprobacion,
    validar_vigencia_ajuste,
)
from app.models.cobranza import AjusteSaldoDB
from app.models.comprobante import Comprobante
from app.models.contratante import Contratante
from app.seguridad.permisos import Permiso
from app.services import saldos
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.cobranzas import usuarios

# ----------------------------------------------------------------------------- lectura


@dataclass(frozen=True)
class DetalleAjuste:
    ajuste: AjusteSaldoDB
    factura: Comprobante
    razon_social: str
    nivel: NivelAprobacion
    nombres: dict[int, str]

    def nombre(self, id_usuario: int | None) -> str | None:
        return self.nombres.get(id_usuario) if id_usuario is not None else None


def _aprobados_por_factura(db: Session, ids: Iterable[int]) -> dict[int, Decimal]:
    buscados = set(ids)
    if not buscados:
        return {}
    filas = db.execute(
        select(AjusteSaldoDB.id_comprobante, func.sum(AjusteSaldoDB.monto))
        .where(AjusteSaldoDB.id_comprobante.in_(buscados), AjusteSaldoDB.estado == "APROBADA")
        .group_by(AjusteSaldoDB.id_comprobante)
    ).tuples()
    return {id_factura: Decimal(total or 0) for id_factura, total in filas}


def _nivel(
    ajuste: AjusteSaldoDB, aprobados: Decimal, tolerancias: dict[str, Decimal], moneda: str
) -> NivelAprobacion:
    """Nivel que exige hoy el ajuste: los demás ajustes aprobados de la factura, más él."""
    otros = aprobados - (ajuste.monto if ajuste.estado == "APROBADA" else CERO)
    return nivel_de_aprobacion(
        aprobados=otros, monto=ajuste.monto, tolerancia=tolerancias.get(moneda, CERO)
    )


def _armar(db: Session, filas: list[Any]) -> list[DetalleAjuste]:
    aprobados = _aprobados_por_factura(db, (fila.AjusteSaldoDB.id_comprobante for fila in filas))
    tolerancias = saldos.tolerancias(db)
    nombres = usuarios(
        db,
        (
            id_usuario
            for fila in filas
            for id_usuario in (
                fila.AjusteSaldoDB.solicitado_por,
                fila.AjusteSaldoDB.resuelto_por,
                fila.AjusteSaldoDB.anulado_por,
            )
        ),
    )
    return [
        DetalleAjuste(
            ajuste=fila.AjusteSaldoDB,
            factura=fila.Comprobante,
            razon_social=fila.Comprobante.cliente_razon_social or fila.nombre_empresa,
            nivel=_nivel(
                fila.AjusteSaldoDB,
                aprobados.get(fila.AjusteSaldoDB.id_comprobante, CERO),
                tolerancias,
                fila.Comprobante.moneda,
            ),
            nombres=nombres,
        )
        for fila in filas
    ]


def _consulta() -> Any:
    return (
        select(AjusteSaldoDB, Comprobante, Contratante.nombre_empresa)
        .join(Comprobante, Comprobante.id_comprobante == AjusteSaldoDB.id_comprobante)
        .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
    )


def detalle(db: Session, id_ajuste: int) -> DetalleAjuste:
    fila = db.execute(_consulta().where(AjusteSaldoDB.id_ajuste == id_ajuste)).first()
    if fila is None:
        raise NoEncontrado("Ajuste no encontrado.")
    return _armar(db, [fila])[0]


def listar(
    db: Session,
    *,
    estado: str | None,
    tipo: str | None,
    id_comprobante: int | None,
    id_contratante: int | None,
    desde: date | None,
    hasta: date | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[DetalleAjuste], int]:
    consulta = _consulta()
    if estado is not None:
        consulta = consulta.where(AjusteSaldoDB.estado == estado)
    if tipo is not None:
        consulta = consulta.where(AjusteSaldoDB.tipo == tipo)
    if id_comprobante is not None:
        consulta = consulta.where(AjusteSaldoDB.id_comprobante == id_comprobante)
    if id_contratante is not None:
        consulta = consulta.where(Comprobante.id_contratante == id_contratante)
    if desde is not None:
        consulta = consulta.where(AjusteSaldoDB.fecha >= desde)
    if hasta is not None:
        consulta = consulta.where(AjusteSaldoDB.fecha <= hasta)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    filas = db.execute(
        consulta.order_by(AjusteSaldoDB.id_ajuste.desc()).limit(limite).offset(desplazamiento)
    ).all()
    return _armar(db, list(filas)), int(total or 0)


# ----------------------------------------------------------------------------- escritura


def _puede(permisos: frozenset[str], nivel: NivelAprobacion) -> bool:
    if Permiso.AJUSTES_APROBAR_MAYOR.value in permisos:
        return True
    return nivel == NivelAprobacion.CONTABILIDAD and Permiso.AJUSTES_APROBAR_MENOR.value in permisos


def _exigir_nivel(permisos: frozenset[str], nivel: NivelAprobacion) -> None:
    if not _puede(permisos, nivel):
        raise Prohibido(
            "El ajuste supera la tolerancia de Contabilidad para la factura: lo aprueba Gerencia.",
            codigo="APROBACION_GERENCIA",
        )


def _cobranza(db: Session, id_factura: int) -> saldos.CobranzaFactura:
    """Factura bloqueada hasta el commit, con su estado de cobranza."""
    if db.get(Comprobante, id_factura, with_for_update=True) is None:
        raise ReglaNegocio(f"La factura {id_factura} no existe.", codigo="FACTURA_INEXISTENTE")
    try:
        cobranza = saldos.cobranza_de(db, id_factura)
    except NoEncontrado:
        raise ReglaNegocio(
            "Solo una factura puede tener ajustes de saldo.", codigo="NO_ES_FACTURA"
        ) from None
    if cobranza.saldo.estado == EstadoCobranza.ANULADA:
        raise ReglaNegocio("La factura está anulada.", codigo="FACTURA_ANULADA")
    return cobranza


def _aprobados(db: Session, id_factura: int) -> Decimal:
    return _aprobados_por_factura(db, [id_factura]).get(id_factura, CERO)


def _bloquear(db: Session, id_ajuste: int) -> tuple[AjusteSaldoDB, saldos.CobranzaFactura]:
    ajuste = db.get(AjusteSaldoDB, id_ajuste)
    if ajuste is None:
        raise NoEncontrado("Ajuste no encontrado.")
    db.get(Comprobante, ajuste.id_comprobante, with_for_update=True)
    db.refresh(ajuste, with_for_update=True)
    return ajuste, saldos.cobranza_de(db, ajuste.id_comprobante)


def _foto(ajuste: AjusteSaldoDB) -> dict[str, Any]:
    campos = ("id_comprobante", "tipo", "naturaleza", "monto", "fecha", "estado", "observacion")
    return {campo: getattr(ajuste, campo) for campo in campos}


def solicitar(db: Session, actor: Actor, permisos: frozenset[str], datos: dict[str, Any]) -> int:
    cobranza = _cobranza(db, datos["id_comprobante"])
    factura = cobranza.factura
    pendiente = db.scalar(
        select(AjusteSaldoDB.id_ajuste).where(
            AjusteSaldoDB.id_comprobante == factura.id_comprobante,
            AjusteSaldoDB.estado == "PENDIENTE",
        )
    )
    if pendiente is not None:
        raise Conflicto(
            f"La factura ya tiene el ajuste {pendiente} pendiente de aprobación.",
            codigo="AJUSTE_PENDIENTE",
        )
    ajuste = ajuste_para(cobranza.saldo.saldo, datos.get("monto"))
    fecha = datos.get("fecha") or hoy_peru()
    if fecha > hoy_peru():
        raise ReglaNegocio("La fecha del ajuste no puede ser futura.", codigo="FECHA_FUTURA")
    if fecha < factura.fecha_emision:
        raise ReglaNegocio(
            "La fecha del ajuste no puede ser anterior a la emisión de la factura.",
            codigo="FECHA_ANTERIOR",
        )
    nivel = nivel_de_aprobacion(
        aprobados=_aprobados(db, factura.id_comprobante),
        monto=ajuste.monto,
        tolerancia=cobranza.tolerancia,
    )
    aprobado = _puede(permisos, nivel)
    ahora = ahora_utc()
    fila = AjusteSaldoDB(
        id_comprobante=factura.id_comprobante,
        tipo=datos["tipo"],
        naturaleza=ajuste.naturaleza.value,
        monto=ajuste.monto,
        fecha=fecha,
        hipervinculo_documento=datos.get("hipervinculo_documento"),
        observacion=datos["observacion"],
        estado="APROBADA" if aprobado else "PENDIENTE",
        solicitado_por=actor.id_usuario,
        solicitado_en=ahora,
        resuelto_por=actor.id_usuario if aprobado else None,
        resuelto_en=ahora if aprobado else None,
    )
    db.add(fila)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.AJUSTE_SALDO,
        id_entidad=fila.id_ajuste,
        despues={**_foto(fila), "nivel_aprobacion": nivel.value},
    )
    db.commit()
    return fila.id_ajuste


def aprobar(db: Session, actor: Actor, permisos: frozenset[str], id_ajuste: int) -> None:
    ajuste, cobranza = _bloquear(db, id_ajuste)
    if ajuste.estado != "PENDIENTE":
        raise ReglaNegocio("Solo se aprueba un ajuste pendiente.", codigo="AJUSTE_NO_PENDIENTE")
    _exigir_nivel(
        permisos,
        nivel_de_aprobacion(
            aprobados=_aprobados(db, ajuste.id_comprobante),
            monto=ajuste.monto,
            tolerancia=cobranza.tolerancia,
        ),
    )
    validar_vigencia_ajuste(
        cobranza.saldo.saldo, Ajuste(naturaleza=Naturaleza(ajuste.naturaleza), monto=ajuste.monto)
    )
    ajuste.estado = "APROBADA"
    ajuste.resuelto_por = actor.id_usuario
    ajuste.resuelto_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.APROBAR,
        entidad=Entidad.AJUSTE_SALDO,
        id_entidad=id_ajuste,
        antes={"estado": "PENDIENTE"},
        despues={"estado": "APROBADA"},
    )
    db.commit()


def rechazar(
    db: Session, actor: Actor, permisos: frozenset[str], id_ajuste: int, motivo: str
) -> None:
    ajuste, cobranza = _bloquear(db, id_ajuste)
    if ajuste.estado != "PENDIENTE":
        raise ReglaNegocio("Solo se rechaza un ajuste pendiente.", codigo="AJUSTE_NO_PENDIENTE")
    if ajuste.solicitado_por != actor.id_usuario:
        _exigir_nivel(
            permisos,
            nivel_de_aprobacion(
                aprobados=_aprobados(db, ajuste.id_comprobante),
                monto=ajuste.monto,
                tolerancia=cobranza.tolerancia,
            ),
        )
    ajuste.estado = "RECHAZADA"
    ajuste.motivo_rechazo = motivo
    ajuste.resuelto_por = actor.id_usuario
    ajuste.resuelto_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.RECHAZAR,
        entidad=Entidad.AJUSTE_SALDO,
        id_entidad=id_ajuste,
        antes={"estado": "PENDIENTE"},
        despues={"estado": "RECHAZADA", "motivo": motivo},
    )
    db.commit()


def anular(
    db: Session, actor: Actor, permisos: frozenset[str], id_ajuste: int, motivo: str
) -> None:
    ajuste, cobranza = _bloquear(db, id_ajuste)
    if ajuste.estado != "APROBADA":
        raise ReglaNegocio("Solo se anula un ajuste aprobado.", codigo="AJUSTE_NO_APROBADO")
    _exigir_nivel(
        permisos,
        _nivel(
            ajuste,
            _aprobados(db, ajuste.id_comprobante),
            {cobranza.factura.moneda: cobranza.tolerancia},
            cobranza.factura.moneda,
        ),
    )
    ajuste.estado = "ANULADA"
    ajuste.motivo_anulacion = motivo
    ajuste.anulado_por = actor.id_usuario
    ajuste.anulado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.ANULAR,
        entidad=Entidad.AJUSTE_SALDO,
        id_entidad=id_ajuste,
        antes={"estado": "APROBADA"},
        despues={"estado": "ANULADA", "motivo": motivo},
    )
    db.commit()
