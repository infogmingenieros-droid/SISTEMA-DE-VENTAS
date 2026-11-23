"""Conciliación de los depósitos con los estados de cuenta de las cuentas de GM (BCP, BBVA).

- Se importan los abonos del estado de cuenta de una cuenta corriente o de ahorros. Un abono
  ya importado (misma cuenta, fecha, número de operación y monto) se informa como DUPLICADO
  y no se repite.
- Conciliación automática, solo con evidencia inequívoca:
  1. El mismo número de operación (comparado sin signos ni ceros a la izquierda) y el mismo
     monto que un depósito sin conciliar.
  2. Si no coincide ningún número: un único depósito sin conciliar con la misma fecha y el
     mismo monto, y un único abono con esos datos. Cubre las transferencias de otros bancos,
     cuyo voucher trae el número de operación del banco de origen.
  Los depósitos históricos sin cuenta (H-09) participan si son del mismo banco y moneda; al
  conciliarlos se completan su cuenta y, si falta, su número de operación.
- Lo demás queda PENDIENTE (abono por identificar) u OBSERVADO (coincide el número pero no
  el monto) para revisarlo a mano. Se puede conciliar con un depósito, registrar el depósito
  desde el abono o marcarlo NO_COBRANZA si no es un cobro. Toda decisión se puede deshacer.
- Tras registrar depósitos atrasados, `reprocesar` vuelve a intentar la conciliación
  automática de los abonos pendientes de la cuenta.
"""

from collections import Counter
from dataclasses import dataclass, field
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.core.errores import NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc
from app.dominio.cobranza import CERO, normalizar_operacion
from app.models.cobranza import DepositoBancoDB
from app.models.referencia import BancoDB
from app.models.tesoreria import CuentaEmpresaDB, MovimientoBancarioDB
from app.services import cobranzas
from app.services.auditoria import Accion, Actor, Entidad, registrar

POR_IDENTIFICAR = ("PENDIENTE", "OBSERVADO")


@dataclass(frozen=True)
class ResultadoMovimiento:
    fecha_operacion: date
    numero_operacion: str
    monto: Decimal
    resultado: str
    id_movimiento: int | None
    id_deposito: int | None
    observacion: str | None


# ----------------------------------------------------------------------------- candidatos


def _compatible(deposito: DepositoBancoDB, cuenta: CuentaEmpresaDB) -> bool:
    """El depósito es de la cuenta, o es histórico sin cuenta del mismo banco y moneda."""
    if deposito.id_cuenta_empresa is not None:
        return deposito.id_cuenta_empresa == cuenta.id_cuenta_empresa
    return deposito.id_banco == cuenta.id_banco and deposito.moneda == cuenta.moneda


@dataclass
class _Candidatos:
    """Depósitos vigentes sin conciliar que pueden corresponder a los abonos de la cuenta."""

    por_operacion: dict[str, list[DepositoBancoDB]] = field(default_factory=dict)
    por_fecha_y_monto: dict[tuple[date, Decimal], list[DepositoBancoDB]] = field(
        default_factory=dict
    )

    @classmethod
    def de(cls, db: Session, cuenta: CuentaEmpresaDB) -> "_Candidatos":
        conciliados = select(MovimientoBancarioDB.id_deposito).where(
            MovimientoBancarioDB.id_deposito.is_not(None)
        )
        depositos = db.scalars(
            select(DepositoBancoDB).where(
                DepositoBancoDB.estado == "VIGENTE",
                DepositoBancoDB.id_deposito.not_in(conciliados),
                or_(
                    DepositoBancoDB.id_cuenta_empresa == cuenta.id_cuenta_empresa,
                    (DepositoBancoDB.id_cuenta_empresa.is_(None))
                    & (DepositoBancoDB.id_banco == cuenta.id_banco)
                    & (DepositoBancoDB.moneda == cuenta.moneda),
                ),
            )
        ).all()
        candidatos = cls()
        for deposito in depositos:
            numero = normalizar_operacion(deposito.numero_operacion)
            if numero is not None:
                candidatos.por_operacion.setdefault(numero, []).append(deposito)
            clave = (deposito.fecha_abono, deposito.monto_total)
            candidatos.por_fecha_y_monto.setdefault(clave, []).append(deposito)
        return candidatos

    def quitar(self, deposito: DepositoBancoDB) -> None:
        for grupo in (*self.por_operacion.values(), *self.por_fecha_y_monto.values()):
            if deposito in grupo:
                grupo.remove(deposito)


# ----------------------------------------------------------------------------- enlace


def _completar_historico(
    db: Session, deposito: DepositoBancoDB, movimiento: MovimientoBancarioDB
) -> dict[str, Any]:
    """Completa la cuenta y el número de operación de un depósito histórico."""
    completado: dict[str, Any] = {}
    if deposito.id_cuenta_empresa is None:
        deposito.id_cuenta_empresa = movimiento.id_cuenta_empresa
        completado["id_cuenta_empresa"] = movimiento.id_cuenta_empresa
    if deposito.numero_operacion is None:
        ocupado = db.scalar(
            select(DepositoBancoDB.id_deposito).where(
                DepositoBancoDB.id_banco == deposito.id_banco,
                DepositoBancoDB.fecha_abono == deposito.fecha_abono,
                DepositoBancoDB.operacion_vigente == movimiento.numero_operacion,
            )
        )
        if ocupado is None:
            deposito.numero_operacion = movimiento.numero_operacion
            completado["numero_operacion"] = movimiento.numero_operacion
    return completado


def _notas(deposito: DepositoBancoDB, movimiento: MovimientoBancarioDB) -> list[str]:
    notas = []
    if deposito.fecha_abono != movimiento.fecha_operacion:
        notas.append(
            f"La fecha del depósito ({deposito.fecha_abono:%d/%m/%Y}) difiere de la del estado "
            "de cuenta."
        )
    if deposito.numero_operacion and normalizar_operacion(
        deposito.numero_operacion
    ) != normalizar_operacion(movimiento.numero_operacion):
        notas.append(
            f"El número de operación del depósito ({deposito.numero_operacion}) es otro: "
            "puede ser el del banco de origen."
        )
    return notas


def _enlazar(
    db: Session,
    actor: Actor,
    movimiento: MovimientoBancarioDB,
    deposito: DepositoBancoDB,
    *,
    regla: str,
) -> None:
    notas = [regla, *_notas(deposito, movimiento)]
    completado = _completar_historico(db, deposito, movimiento)
    movimiento.id_deposito = deposito.id_deposito
    movimiento.estado = "CONCILIADO"
    movimiento.observacion = " ".join(notas)[:500]
    movimiento.conciliado_por = actor.id_usuario
    movimiento.conciliado_en = ahora_utc()
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CONCILIAR,
        entidad=Entidad.DEPOSITO,
        id_entidad=deposito.id_deposito,
        despues={"id_movimiento": movimiento.id_movimiento, "regla": regla, **completado},
    )


def _resultado(movimiento: MovimientoBancarioDB) -> ResultadoMovimiento:
    return ResultadoMovimiento(
        fecha_operacion=movimiento.fecha_operacion,
        numero_operacion=movimiento.numero_operacion,
        monto=movimiento.monto,
        resultado=movimiento.estado,
        id_movimiento=movimiento.id_movimiento,
        id_deposito=movimiento.id_deposito,
        observacion=movimiento.observacion,
    )


def _otros_abonos_iguales(db: Session, movimiento: MovimientoBancarioDB) -> int:
    """Otros abonos por identificar de la cuenta con la misma fecha y monto."""
    return int(
        db.scalar(
            select(func.count()).where(
                MovimientoBancarioDB.id_cuenta_empresa == movimiento.id_cuenta_empresa,
                MovimientoBancarioDB.fecha_operacion == movimiento.fecha_operacion,
                MovimientoBancarioDB.monto == movimiento.monto,
                MovimientoBancarioDB.estado.in_(POR_IDENTIFICAR),
                MovimientoBancarioDB.id_movimiento != movimiento.id_movimiento,
            )
        )
        or 0
    )


def _conciliar_automatico(
    db: Session,
    actor: Actor,
    movimiento: MovimientoBancarioDB,
    candidatos: _Candidatos,
) -> ResultadoMovimiento:
    # 1. Mismo número de operación.
    numero = normalizar_operacion(movimiento.numero_operacion)
    por_numero = candidatos.por_operacion.get(numero, []) if numero else []
    if por_numero:
        mismos = [d for d in por_numero if d.monto_total == movimiento.monto]
        if len(mismos) == 1:
            deposito = mismos[0]
            candidatos.quitar(deposito)
            _enlazar(db, actor, movimiento, deposito, regla="Conciliado por número de operación.")
            return _resultado(movimiento)
        movimiento.estado = "OBSERVADO"
        movimiento.observacion = (
            f"El número de operación coincide con el depósito {por_numero[0].id_deposito}, "
            f"pero el monto difiere ({por_numero[0].monto_total})."
            if not mismos
            else f"El número de operación coincide con {len(mismos)} depósitos."
        )
        return _resultado(movimiento)

    # 2. Única coincidencia por fecha y monto.
    mismos = candidatos.por_fecha_y_monto.get((movimiento.fecha_operacion, movimiento.monto), [])
    abonos = 1 + _otros_abonos_iguales(db, movimiento)
    movimiento.estado = "PENDIENTE"
    if len(mismos) == 1 and abonos == 1:
        deposito = mismos[0]  # `quitar` lo saca de esta misma lista
        candidatos.quitar(deposito)
        _enlazar(db, actor, movimiento, deposito, regla="Conciliado por fecha y monto.")
    elif len(mismos) > 1:
        movimiento.observacion = (
            f"Hay {len(mismos)} depósitos con la misma fecha y monto: concilie manualmente."
        )
    elif mismos:
        movimiento.observacion = (
            f"Hay {abonos} abonos con la misma fecha y monto: concilie manualmente."
        )
    return _resultado(movimiento)


# ----------------------------------------------------------------------------- importación


def _cuenta(db: Session, id_cuenta: int) -> CuentaEmpresaDB:
    """Cuenta de cobro, aunque esté desactivada (sus estados de cuenta antiguos se concilian)."""
    return cobranzas.cuenta_de_cobro(db, id_cuenta, activa=False)


def importar(
    db: Session, actor: Actor, *, id_cuenta: int, movimientos: list[dict[str, Any]]
) -> list[ResultadoMovimiento]:
    cuenta = _cuenta(db, id_cuenta)
    candidatos = _Candidatos.de(db, cuenta)
    resultados: list[ResultadoMovimiento | None] = []
    nuevos: list[tuple[int, dict[str, Any]]] = []
    vistos: set[tuple[date, str, Decimal]] = set()
    for posicion, datos in enumerate(movimientos):
        clave = (datos["fecha_operacion"], datos["numero_operacion"], datos["monto"])
        existente = db.scalar(
            select(MovimientoBancarioDB.id_movimiento).where(
                MovimientoBancarioDB.id_cuenta_empresa == id_cuenta,
                MovimientoBancarioDB.fecha_operacion == clave[0],
                MovimientoBancarioDB.numero_operacion == clave[1],
                MovimientoBancarioDB.monto == clave[2],
            )
        )
        if existente is not None or clave in vistos:
            resultados.append(
                ResultadoMovimiento(
                    fecha_operacion=clave[0],
                    numero_operacion=clave[1],
                    monto=clave[2],
                    resultado="DUPLICADO",
                    id_movimiento=existente,
                    id_deposito=None,
                    observacion="El abono ya figura en un estado de cuenta importado.",
                )
            )
            continue
        vistos.add(clave)
        resultados.append(None)
        nuevos.append((posicion, datos))
    # Se insertan todos antes de conciliar: así dos abonos del lote con la misma fecha y monto
    # cuentan como ambiguos sin importar su orden.
    insertados: list[tuple[int, MovimientoBancarioDB]] = []
    for posicion, datos in nuevos:
        movimiento = MovimientoBancarioDB(
            id_cuenta_empresa=id_cuenta,
            estado="PENDIENTE",
            importado_por=actor.id_usuario,
            importado_en=ahora_utc(),
            **datos,
        )
        db.add(movimiento)
        insertados.append((posicion, movimiento))
    db.flush()
    for posicion, movimiento in insertados:
        resultados[posicion] = _conciliar_automatico(db, actor, movimiento, candidatos)
        db.flush()
    finales = [r for r in resultados if r is not None]
    registrar(
        db,
        actor,
        accion=Accion.IMPORTAR,
        entidad=Entidad.MOVIMIENTO_BANCARIO,
        despues={
            "id_cuenta_empresa": id_cuenta,
            "movimientos": len(movimientos),
            "resultado": dict(Counter(r.resultado for r in finales)),
        },
    )
    db.commit()
    return finales


def reprocesar(db: Session, actor: Actor, id_cuenta: int) -> list[ResultadoMovimiento]:
    """Reintenta la conciliación automática de los abonos pendientes de la cuenta."""
    cuenta = _cuenta(db, id_cuenta)
    candidatos = _Candidatos.de(db, cuenta)
    pendientes = db.scalars(
        select(MovimientoBancarioDB)
        .where(
            MovimientoBancarioDB.id_cuenta_empresa == id_cuenta,
            MovimientoBancarioDB.estado.in_(POR_IDENTIFICAR),
        )
        .order_by(MovimientoBancarioDB.fecha_operacion, MovimientoBancarioDB.id_movimiento)
        .with_for_update()
    ).all()
    resultados = []
    for movimiento in pendientes:
        movimiento.observacion = None
        resultados.append(_conciliar_automatico(db, actor, movimiento, candidatos))
        db.flush()
    db.commit()
    return resultados


# ----------------------------------------------------------------------------- manual


def _movimiento(db: Session, id_movimiento: int) -> MovimientoBancarioDB:
    movimiento = db.get(MovimientoBancarioDB, id_movimiento, with_for_update=True)
    if movimiento is None:
        raise NoEncontrado("Abono del estado de cuenta no encontrado.")
    return movimiento


def _exigir_por_identificar(movimiento: MovimientoBancarioDB) -> None:
    if movimiento.estado == "CONCILIADO":
        raise ReglaNegocio("El abono ya está conciliado.", codigo="YA_CONCILIADO")
    if movimiento.estado == "NO_COBRANZA":
        raise ReglaNegocio(
            "El abono está marcado como NO_COBRANZA: reábralo primero.", codigo="NO_COBRANZA"
        )


def conciliar(
    db: Session, actor: Actor, id_movimiento: int, id_deposito: int
) -> MovimientoBancarioDB:
    movimiento = _movimiento(db, id_movimiento)
    _exigir_por_identificar(movimiento)
    deposito = db.get(DepositoBancoDB, id_deposito, with_for_update=True)
    if deposito is None:
        raise ReglaNegocio("El depósito no existe.", codigo="DEPOSITO_INEXISTENTE")
    if deposito.estado == "ANULADO":
        raise ReglaNegocio("El depósito está anulado.", codigo="DEPOSITO_ANULADO")
    if cobranzas.movimiento_de(db, id_deposito) is not None:
        raise ReglaNegocio(
            "El depósito ya está conciliado con otro abono.", codigo="DEPOSITO_CONCILIADO"
        )
    cuenta = _cuenta(db, movimiento.id_cuenta_empresa)
    if not _compatible(deposito, cuenta):
        raise ReglaNegocio(
            "El depósito corresponde a otra cuenta, banco o moneda.", codigo="CUENTA_DISTINTA"
        )
    if deposito.monto_total != movimiento.monto:
        raise ReglaNegocio(
            f"El monto del depósito ({deposito.monto_total}) no es el del abono "
            f"({movimiento.monto}): corrija el depósito antes de conciliarlo.",
            codigo="MONTO_DISTINTO",
        )
    _enlazar(db, actor, movimiento, deposito, regla="Conciliado manualmente.")
    db.commit()
    return movimiento


def registrar_deposito(
    db: Session,
    actor: Actor,
    id_movimiento: int,
    datos: dict[str, Any],
    pagos: list[dict[str, Any]],
) -> MovimientoBancarioDB:
    """Registra el depósito de un abono por identificar y lo deja conciliado."""
    movimiento = _movimiento(db, id_movimiento)
    _exigir_por_identificar(movimiento)
    deposito = cobranzas.crear_deposito(
        db,
        actor,
        {
            **datos,
            "id_cuenta_empresa": movimiento.id_cuenta_empresa,
            "fecha_abono": movimiento.fecha_operacion,
            "monto": movimiento.monto,
            "numero_operacion": movimiento.numero_operacion,
        },
        pagos,
    )
    _enlazar(
        db, actor, movimiento, deposito, regla="Depósito registrado desde el estado de cuenta."
    )
    db.commit()
    return movimiento


def excluir(db: Session, actor: Actor, id_movimiento: int, motivo: str) -> MovimientoBancarioDB:
    movimiento = _movimiento(db, id_movimiento)
    _exigir_por_identificar(movimiento)
    movimiento.estado = "NO_COBRANZA"
    movimiento.observacion = motivo
    movimiento.conciliado_por = actor.id_usuario
    movimiento.conciliado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.EXCLUIR,
        entidad=Entidad.MOVIMIENTO_BANCARIO,
        id_entidad=id_movimiento,
        despues={"estado": "NO_COBRANZA", "motivo": motivo},
    )
    db.commit()
    return movimiento


def reabrir(db: Session, actor: Actor, id_movimiento: int, motivo: str) -> MovimientoBancarioDB:
    """Deshace una conciliación o una exclusión: el abono vuelve a quedar por identificar."""
    movimiento = _movimiento(db, id_movimiento)
    if movimiento.estado not in ("CONCILIADO", "NO_COBRANZA"):
        raise ReglaNegocio("El abono no está conciliado ni excluido.", codigo="NO_CONCILIADO")
    antes = {"estado": movimiento.estado, "id_deposito": movimiento.id_deposito}
    movimiento.id_deposito = None
    movimiento.estado = "PENDIENTE"
    movimiento.observacion = motivo
    movimiento.conciliado_por = None
    movimiento.conciliado_en = None
    registrar(
        db,
        actor,
        accion=Accion.DESCONCILIAR,
        entidad=Entidad.MOVIMIENTO_BANCARIO,
        id_entidad=id_movimiento,
        antes=antes,
        despues={"estado": "PENDIENTE", "motivo": motivo},
    )
    db.commit()
    return movimiento


# ----------------------------------------------------------------------------- consulta


def listar(
    db: Session,
    *,
    id_cuenta: int | None,
    estado: str | None,
    desde: date | None,
    hasta: date | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[MovimientoBancarioDB], int]:
    consulta = select(MovimientoBancarioDB)
    if id_cuenta is not None:
        consulta = consulta.where(MovimientoBancarioDB.id_cuenta_empresa == id_cuenta)
    if estado is not None:
        consulta = consulta.where(MovimientoBancarioDB.estado == estado)
    if desde is not None:
        consulta = consulta.where(MovimientoBancarioDB.fecha_operacion >= desde)
    if hasta is not None:
        consulta = consulta.where(MovimientoBancarioDB.fecha_operacion <= hasta)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    movimientos = db.scalars(
        consulta.order_by(
            MovimientoBancarioDB.fecha_operacion.desc(), MovimientoBancarioDB.id_movimiento.desc()
        )
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return list(movimientos), int(total or 0)


@dataclass(frozen=True)
class Totales:
    cantidad: int
    monto: Decimal


@dataclass(frozen=True)
class Resumen:
    cuenta: CuentaEmpresaDB
    banco: str
    desde: date
    hasta: date
    abonos_por_estado: dict[str, Totales]
    depositos_registrados: Totales
    depositos_conciliados: Totales
    depositos_sin_estado_de_cuenta: Totales
    abonos_por_identificar: Totales
    depositos_historicos_sin_cuenta: Totales

    @property
    def conciliado(self) -> bool:
        return (
            self.abonos_por_identificar.cantidad == 0
            and self.depositos_sin_estado_de_cuenta.cantidad == 0
        )


def _totales(db: Session, consulta: Any) -> Totales:
    cantidad, monto = db.execute(consulta).one()
    return Totales(cantidad=int(cantidad or 0), monto=Decimal(monto or CERO))


def resumen(db: Session, id_cuenta: int, *, desde: date, hasta: date) -> Resumen:
    cuenta = _cuenta(db, id_cuenta)
    banco = db.get(BancoDB, cuenta.id_banco)
    abonos = {
        estado: Totales(cantidad=int(cantidad), monto=Decimal(monto or CERO))
        for estado, cantidad, monto in db.execute(
            select(
                MovimientoBancarioDB.estado,
                func.count(),
                func.sum(MovimientoBancarioDB.monto),
            )
            .where(
                MovimientoBancarioDB.id_cuenta_empresa == id_cuenta,
                MovimientoBancarioDB.fecha_operacion.between(desde, hasta),
            )
            .group_by(MovimientoBancarioDB.estado)
        ).tuples()
    }
    del_periodo = (
        DepositoBancoDB.estado == "VIGENTE",
        DepositoBancoDB.fecha_abono.between(desde, hasta),
    )
    conciliados = select(MovimientoBancarioDB.id_deposito).where(
        MovimientoBancarioDB.id_deposito.is_not(None)
    )

    def depositos(*condiciones: Any) -> Totales:
        return _totales(
            db,
            select(func.count(), func.sum(DepositoBancoDB.monto_total)).where(
                *del_periodo, *condiciones
            ),
        )

    de_la_cuenta = DepositoBancoDB.id_cuenta_empresa == id_cuenta
    por_identificar = [abonos[e] for e in POR_IDENTIFICAR if e in abonos]
    return Resumen(
        cuenta=cuenta,
        banco=banco.descripcion if banco else "",
        desde=desde,
        hasta=hasta,
        abonos_por_estado=abonos,
        depositos_registrados=depositos(de_la_cuenta),
        depositos_conciliados=depositos(de_la_cuenta, DepositoBancoDB.id_deposito.in_(conciliados)),
        depositos_sin_estado_de_cuenta=depositos(
            de_la_cuenta, DepositoBancoDB.id_deposito.not_in(conciliados)
        ),
        abonos_por_identificar=Totales(
            cantidad=sum(t.cantidad for t in por_identificar),
            monto=sum((t.monto for t in por_identificar), CERO),
        ),
        depositos_historicos_sin_cuenta=depositos(
            DepositoBancoDB.id_cuenta_empresa.is_(None),
            DepositoBancoDB.id_banco == cuenta.id_banco,
            DepositoBancoDB.moneda == cuenta.moneda,
        ),
    )
