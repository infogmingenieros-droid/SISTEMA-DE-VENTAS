"""Detracciones (SPOT): constancias, plazos de depósito y conciliación con el extracto.

- Registrar la constancia de depósito (del cliente o de GM, autodetracción) deja la
  detracción REGISTRADA con su número, fecha, monto depositado y enlace. Si el monto
  difiere del calculado se exige una observación. Una constancia conciliada con el
  extracto ya no se corrige sin antes desconciliarla.
- NO_UBICADA: el cliente afirma haber depositado pero la constancia no aparece.
- Plazos (R.S. 183-2004/SUNAT, art. 16): ver `app.dominio.plazos`.
- Conciliación: se importa el extracto de la cuenta de detracciones (Banco de la Nación).
  Cada depósito se concilia automáticamente solo con evidencia inequívoca: el mismo
  número de constancia, el comprobante informado en el depósito o un único candidato del
  cliente por el mismo monto. Lo demás queda PENDIENTE u OBSERVADO para revisión manual.
"""

from collections.abc import Collection, Sequence
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc, hoy_peru
from app.dominio.facturacion import SOL, redondear, total_en_soles
from app.dominio.plazos import Vencimiento, fecha_de_pago_total, vencimiento_detraccion
from app.models.comprobante import Comprobante, TipoComprobante
from app.models.contratante import Contratante
from app.models.detraccion import Detraccion
from app.models.parametros import FeriadoDB
from app.models.referencia import EmpresaEmisoraDB
from app.models.tesoreria import CuentaEmpresaDB, MovimientoDetraccionDB
from app.services import parametros as tasas
from app.services import saldos
from app.services.auditoria import Accion, Actor, Entidad, registrar

PENDIENTES = ("PENDIENTE", "NO_UBICADA")
CODIGO_POR_DEFECTO = "022"


# ----------------------------------------------------------------------------- lectura


@dataclass(frozen=True)
class Contexto:
    hoy: date
    feriados: frozenset[date]
    tolerancias: dict[str, Decimal]


@dataclass(frozen=True)
class DetalleDetraccion:
    detraccion: Detraccion
    factura: Comprobante
    razon_social: str
    numero_documento: str
    pagado: Decimal
    plazo: Vencimiento | None
    dias_atraso: int
    conciliada: bool


def contexto(db: Session) -> Contexto:
    return Contexto(
        hoy=hoy_peru(),
        feriados=frozenset(db.scalars(select(FeriadoDB.fecha))),
        tolerancias=saldos.tolerancias(db),
    )


def _conciliada(db: Session, id_detraccion: int) -> bool:
    return id_detraccion in _conciliadas(db, [id_detraccion])


def _conciliadas(db: Session, ids_detraccion: Collection[int]) -> set[int]:
    """Detracciones conciliadas con un depósito del extracto."""
    if not ids_detraccion:
        return set()
    return {
        int(i)
        for i in db.scalars(
            select(MovimientoDetraccionDB.id_detraccion)
            .where(
                MovimientoDetraccionDB.id_detraccion.in_(ids_detraccion),
                MovimientoDetraccionDB.estado == "CONCILIADO",
            )
            .distinct()
        )
        if i is not None
    }


def armar(
    db: Session, detraccion: Detraccion, factura: Comprobante, ctx: Contexto
) -> DetalleDetraccion:
    return armar_varias(db, [(detraccion, factura)], ctx)[0]


def armar_varias(
    db: Session, filas: Sequence[tuple[Detraccion, Comprobante]], ctx: Contexto
) -> list[DetalleDetraccion]:
    """`armar` de varias detracciones con tres consultas en total, en el orden recibido."""
    if not filas:
        return []
    ids_cliente = {factura.id_contratante for _, factura in filas}
    clientes = {
        c.id_contratante: c
        for c in db.scalars(select(Contratante).where(Contratante.id_contratante.in_(ids_cliente)))
    }
    pagos_por_factura = saldos.pagos_de(db, [factura.id_comprobante for _, factura in filas])
    conciliadas = _conciliadas(db, [d.id_detraccion for d, _ in filas])
    return [
        _armar(
            detraccion,
            factura,
            ctx,
            cliente=clientes.get(factura.id_contratante),
            pagos=pagos_por_factura.get(factura.id_comprobante, []),
            conciliada=detraccion.id_detraccion in conciliadas,
        )
        for detraccion, factura in filas
    ]


def _armar(
    detraccion: Detraccion,
    factura: Comprobante,
    ctx: Contexto,
    *,
    cliente: Contratante | None,
    pagos: list[saldos.Pago],
    conciliada: bool,
) -> DetalleDetraccion:
    pagado = sum((p.monto for p in pagos), Decimal("0.00"))
    plazo: Vencimiento | None = None
    if detraccion.estado in PENDIENTES:
        con_fecha = [(p.fecha, p.monto) for p in pagos]
        plazo = vencimiento_detraccion(
            fecha_emision=factura.fecha_emision,
            primer_pago=min((f for f, _ in con_fecha), default=None),
            pago_total=fecha_de_pago_total(
                con_fecha,
                total=factura.total or Decimal("0"),
                tolerancia=ctx.tolerancias.get(factura.moneda, Decimal("0")),
            ),
            feriados=ctx.feriados,
        )
    return DetalleDetraccion(
        detraccion=detraccion,
        factura=factura,
        razon_social=factura.cliente_razon_social or (cliente.nombre_empresa if cliente else ""),
        numero_documento=factura.cliente_numero_documento
        or (cliente.nro_documento if cliente else ""),
        pagado=pagado,
        plazo=plazo,
        dias_atraso=max(0, (ctx.hoy - plazo.fecha).days) if plazo else 0,
        conciliada=conciliada,
    )


def _consulta_base() -> Any:
    return (
        select(Detraccion, Comprobante)
        .join(Comprobante, Comprobante.id_comprobante == Detraccion.id_comprobante)
        .join(
            TipoComprobante, TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante
        )
        .where(TipoComprobante.codigo_sunat == "01")
    )


def detalle(db: Session, id_comprobante: int) -> DetalleDetraccion:
    fila = db.execute(_consulta_base().where(Detraccion.id_comprobante == id_comprobante)).first()
    if fila is None:
        raise NoEncontrado("No existe una detracción para la factura indicada.")
    return armar(db, fila[0], fila[1], contexto(db))


def listar(
    db: Session,
    *,
    estado: str | None,
    id_contratante: int | None,
    desde: date | None,
    hasta: date | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[DetalleDetraccion], int]:
    consulta = _consulta_base()
    if estado is not None:
        consulta = consulta.where(Detraccion.estado == estado)
    if id_contratante is not None:
        consulta = consulta.where(Comprobante.id_contratante == id_contratante)
    if desde is not None:
        consulta = consulta.where(Comprobante.fecha_emision >= desde)
    if hasta is not None:
        consulta = consulta.where(Comprobante.fecha_emision <= hasta)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    filas = db.execute(
        consulta.order_by(Comprobante.fecha_emision.desc(), Comprobante.id_comprobante.desc())
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    ctx = contexto(db)
    return armar_varias(db, [(d, c) for d, c in filas], ctx), int(total or 0)


def pendientes(db: Session) -> list[DetalleDetraccion]:
    """Detracciones por depositar, ordenadas por vencimiento."""
    ctx = contexto(db)
    filas = db.execute(_consulta_base().where(Detraccion.estado.in_(PENDIENTES))).all()
    detalles = armar_varias(db, [(d, c) for d, c in filas], ctx)
    return sorted(detalles, key=lambda d: d.plazo.fecha if d.plazo else date.max)


@dataclass(frozen=True)
class Resumen:
    por_estado: list[tuple[str, int, Decimal]]
    vencidas: int
    monto_vencido: Decimal
    autodetracciones_requeridas: int
    movimientos_por_estado: dict[str, int]
    registradas_sin_extracto: int


def resumen(db: Session) -> Resumen:
    por_estado = db.execute(
        select(
            Detraccion.estado,
            func.count(),
            func.coalesce(func.sum(Detraccion.monto_detraccion), 0),
        )
        .join(Comprobante, Comprobante.id_comprobante == Detraccion.id_comprobante)
        .group_by(Detraccion.estado)
        .order_by(Detraccion.estado)
    ).tuples()
    por_depositar = pendientes(db)
    vencidas = [d for d in por_depositar if d.plazo is not None and d.dias_atraso > 0]
    movimientos = dict(
        db.execute(
            select(MovimientoDetraccionDB.estado, func.count()).group_by(
                MovimientoDetraccionDB.estado
            )
        )
        .tuples()
        .all()
    )
    conciliadas = select(MovimientoDetraccionDB.id_detraccion).where(
        MovimientoDetraccionDB.estado == "CONCILIADO",
        MovimientoDetraccionDB.id_detraccion.is_not(None),
    )
    sin_extracto = db.scalar(
        select(func.count()).where(
            Detraccion.estado == "REGISTRADA", Detraccion.id_detraccion.not_in(conciliadas)
        )
    )
    return Resumen(
        por_estado=[(e, int(n), Decimal(m or 0)) for e, n, m in por_estado],
        vencidas=len(vencidas),
        monto_vencido=sum(
            (d.detraccion.monto_detraccion or Decimal("0") for d in vencidas), Decimal("0")
        ),
        autodetracciones_requeridas=sum(
            1 for d in por_depositar if d.plazo is not None and d.plazo.obligado == "PROVEEDOR"
        ),
        movimientos_por_estado={str(k): int(v) for k, v in movimientos.items()},
        registradas_sin_extracto=int(sin_extracto or 0),
    )


# ----------------------------------------------------------------------------- constancias


def _detraccion_de(db: Session, id_comprobante: int) -> tuple[Detraccion, Comprobante]:
    """Detracción de la factura, bloqueada hasta el commit."""
    fila = db.execute(
        _consulta_base()
        .where(Detraccion.id_comprobante == id_comprobante)
        .with_for_update(of=Detraccion)
    ).first()
    if fila is None:
        raise NoEncontrado("No existe una detracción para la factura indicada.")
    return fila[0], fila[1]


def _completar_calculo(db: Session, detraccion: Detraccion, factura: Comprobante) -> None:
    """Algunos registros históricos no tienen porcentaje o monto: se calculan por fecha."""
    if detraccion.porcentaje_detraccion is not None and detraccion.monto_detraccion is not None:
        return
    codigo = detraccion.codigo_bien_servicio or CODIGO_POR_DEFECTO
    porcentaje = tasas.tasa_vigente(
        db, tributo="DETRACCION", codigo=codigo, fecha=factura.fecha_emision
    ).porcentaje
    total = total_en_soles(factura.total or Decimal("0"), factura.moneda, factura.tipo_cambio)
    detraccion.codigo_bien_servicio = codigo
    detraccion.porcentaje_detraccion = porcentaje
    detraccion.monto_detraccion = redondear(total * porcentaje / 100, SOL)


def _foto(detraccion: Detraccion) -> dict[str, Any]:
    campos = (
        "estado",
        "numero_constancia",
        "fecha_detraccion",
        "monto_depositado",
        "depositado_por",
        "hipervinculo_detraccion",
        "observacion",
    )
    return {campo: getattr(detraccion, campo) for campo in campos}


def _asegurar_constancia_libre(db: Session, numero: str, id_detraccion: int) -> None:
    otra = db.scalar(
        select(Detraccion.id_detraccion).where(
            Detraccion.numero_constancia == numero, Detraccion.id_detraccion != id_detraccion
        )
    )
    if otra is not None:
        raise Conflicto(
            "Esa constancia ya está registrada en otra detracción.",
            codigo="CONSTANCIA_DUPLICADA",
        )


def _aplicar_constancia(
    db: Session,
    actor: Actor,
    detraccion: Detraccion,
    factura: Comprobante,
    *,
    numero: str,
    fecha: date,
    monto: Decimal,
    depositado_por: str,
    hipervinculo: str | None,
    observacion: str | None,
) -> None:
    if detraccion.estado == "NO_APLICA":
        raise ReglaNegocio("La factura no está sujeta a detracción.", codigo="DETRACCION_NO_APLICA")
    if fecha < factura.fecha_emision:
        raise ReglaNegocio(
            "El depósito no puede ser anterior a la emisión de la factura.",
            codigo="FECHA_ANTERIOR",
        )
    if fecha > hoy_peru():
        raise ReglaNegocio("La fecha del depósito no puede ser futura.", codigo="FECHA_FUTURA")
    _asegurar_constancia_libre(db, numero, detraccion.id_detraccion)
    _completar_calculo(db, detraccion, factura)
    if monto != detraccion.monto_detraccion and not observacion:
        raise ReglaNegocio(
            f"El monto depositado ({monto}) difiere del calculado "
            f"({detraccion.monto_detraccion}): explique la diferencia en la observación.",
            codigo="OBSERVACION_REQUERIDA",
        )
    detraccion.estado = "REGISTRADA"
    detraccion.numero_constancia = numero
    detraccion.fecha_detraccion = fecha
    detraccion.monto_depositado = monto
    detraccion.depositado_por = depositado_por
    detraccion.hipervinculo_detraccion = hipervinculo
    detraccion.observacion = observacion
    detraccion.registrado_por = actor.id_usuario
    detraccion.registrado_en = ahora_utc()


def registrar_constancia(
    db: Session, actor: Actor, id_comprobante: int, datos: dict[str, Any]
) -> Detraccion:
    detraccion, factura = _detraccion_de(db, id_comprobante)
    if detraccion.estado == "REGISTRADA" and _conciliada(db, detraccion.id_detraccion):
        raise ReglaNegocio(
            "La constancia ya está conciliada con el extracto: desconcíliela antes de corregirla.",
            codigo="DETRACCION_CONCILIADA",
        )
    antes = _foto(detraccion)
    _aplicar_constancia(
        db,
        actor,
        detraccion,
        factura,
        numero=datos["numero_constancia"],
        fecha=datos["fecha_deposito"],
        monto=datos["monto_depositado"],
        depositado_por=datos["depositado_por"],
        hipervinculo=datos.get("hipervinculo"),
        observacion=datos.get("observacion"),
    )
    registrar(
        db,
        actor,
        accion=Accion.ACTUALIZAR,
        entidad=Entidad.DETRACCION,
        id_entidad=detraccion.id_detraccion,
        antes=antes,
        despues=_foto(detraccion),
    )
    db.commit()
    return detraccion


def marcar_no_ubicada(
    db: Session, actor: Actor, id_comprobante: int, observacion: str
) -> Detraccion:
    detraccion, _ = _detraccion_de(db, id_comprobante)
    if detraccion.estado not in PENDIENTES:
        raise ReglaNegocio(
            "Solo una detracción pendiente puede marcarse como no ubicada.",
            codigo="ESTADO_INVALIDO",
        )
    antes = _foto(detraccion)
    detraccion.estado = "NO_UBICADA"
    detraccion.numero_constancia = None
    detraccion.fecha_detraccion = None
    detraccion.hipervinculo_detraccion = None
    detraccion.observacion = observacion
    registrar(
        db,
        actor,
        accion=Accion.ACTUALIZAR,
        entidad=Entidad.DETRACCION,
        id_entidad=detraccion.id_detraccion,
        antes=antes,
        despues=_foto(detraccion),
    )
    db.commit()
    return detraccion


# ----------------------------------------------------------------------------- conciliación


@dataclass(frozen=True)
class ResultadoMovimiento:
    numero_constancia: str
    resultado: str
    id_movimiento: int | None
    id_comprobante: int | None
    observacion: str | None


def _ruc_gm(db: Session) -> str | None:
    return db.scalar(select(EmpresaEmisoraDB.ruc).where(EmpresaEmisoraDB.es_actual.is_(True)))


def _depositante(
    db: Session, movimiento: MovimientoDetraccionDB, factura: Comprobante
) -> str | None:
    if movimiento.ruc_depositante is None:
        return None
    if movimiento.ruc_depositante == _ruc_gm(db):
        return "PROVEEDOR"
    cliente = db.get(Contratante, factura.id_contratante)
    ruc_cliente = factura.cliente_numero_documento or (cliente.nro_documento if cliente else None)
    return "CLIENTE" if movimiento.ruc_depositante == ruc_cliente else None


def _enlazar(
    actor: Actor,
    movimiento: MovimientoDetraccionDB,
    detraccion: Detraccion,
    *,
    estado: str,
    observacion: str | None,
) -> None:
    movimiento.id_detraccion = detraccion.id_detraccion
    movimiento.estado = estado
    movimiento.observacion = observacion
    movimiento.conciliado_por = actor.id_usuario
    movimiento.conciliado_en = ahora_utc()


def _registrar_desde_movimiento(
    db: Session,
    actor: Actor,
    movimiento: MovimientoDetraccionDB,
    detraccion: Detraccion,
    factura: Comprobante,
    depositado_por: str,
    *,
    manual: bool,
) -> str:
    """Registra la constancia con los datos del extracto y devuelve el estado del movimiento."""
    _completar_calculo(db, detraccion, factura)
    diferente = movimiento.monto != detraccion.monto_detraccion
    nota = (
        f"Monto del extracto ({movimiento.monto}) distinto del calculado "
        f"({detraccion.monto_detraccion})."
        if diferente
        else None
    )
    antes = _foto(detraccion)
    _aplicar_constancia(
        db,
        actor,
        detraccion,
        factura,
        numero=movimiento.numero_constancia,
        fecha=movimiento.fecha_deposito,
        monto=movimiento.monto,
        depositado_por=depositado_por,
        hipervinculo=detraccion.hipervinculo_detraccion,
        observacion=nota or detraccion.observacion,
    )
    registrar(
        db,
        actor,
        accion=Accion.CONCILIAR,
        entidad=Entidad.DETRACCION,
        id_entidad=detraccion.id_detraccion,
        antes=antes,
        despues={**_foto(detraccion), "id_movimiento": movimiento.id_movimiento},
    )
    estado = "CONCILIADO" if manual or not diferente else "OBSERVADO"
    _enlazar(actor, movimiento, detraccion, estado=estado, observacion=nota)
    return estado


def _factura_por_numero(db: Session, serie: str, correlativo: int) -> Comprobante | None:
    return db.scalars(
        select(Comprobante)
        .join(
            TipoComprobante, TipoComprobante.id_tipo_comprobante == Comprobante.id_tipo_comprobante
        )
        .where(
            TipoComprobante.codigo_sunat == "01",
            Comprobante.serie == serie,
            Comprobante.correlativo == correlativo,
        )
    ).first()


def _detraccion_de_factura(db: Session, factura: Comprobante) -> Detraccion | None:
    return db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == factura.id_comprobante)
    ).first()


def _sin_enlace(movimiento: MovimientoDetraccionDB, estado: str, observacion: str | None) -> None:
    movimiento.estado = estado
    movimiento.observacion = observacion


def _resultado(
    movimiento: MovimientoDetraccionDB, factura: Comprobante | None
) -> ResultadoMovimiento:
    return ResultadoMovimiento(
        numero_constancia=movimiento.numero_constancia,
        resultado=movimiento.estado,
        id_movimiento=movimiento.id_movimiento,
        id_comprobante=factura.id_comprobante if factura else None,
        observacion=movimiento.observacion,
    )


def _conciliar_automatico(
    db: Session, actor: Actor, movimiento: MovimientoDetraccionDB
) -> ResultadoMovimiento:
    # 1. La constancia ya está registrada en una detracción.
    registrada = db.scalars(
        select(Detraccion).where(Detraccion.numero_constancia == movimiento.numero_constancia)
    ).first()
    if registrada is not None:
        igual = movimiento.monto == (registrada.monto_depositado or registrada.monto_detraccion)
        _enlazar(
            actor,
            movimiento,
            registrada,
            estado="CONCILIADO" if igual else "OBSERVADO",
            observacion=None if igual else "El monto del extracto difiere del de la constancia.",
        )
        return _resultado(movimiento, db.get(Comprobante, registrada.id_comprobante))

    # 2. El depósito informa el comprobante.
    if movimiento.serie_comprobante and movimiento.numero_comprobante:
        factura = _factura_por_numero(
            db, movimiento.serie_comprobante, movimiento.numero_comprobante
        )
        detraccion = _detraccion_de_factura(db, factura) if factura else None
        if factura is None or detraccion is None:
            _sin_enlace(
                movimiento, "PENDIENTE", "No se encontró la factura informada en el depósito."
            )
            return _resultado(movimiento, None)
        problema = None
        if detraccion.estado == "NO_APLICA":
            problema = "La factura informada no está sujeta a detracción."
        elif detraccion.estado == "REGISTRADA":
            problema = "La factura ya tiene otra constancia registrada."
        elif movimiento.fecha_deposito < factura.fecha_emision:
            problema = "El depósito es anterior a la factura informada."
        depositante = _depositante(db, movimiento, factura)
        if problema is None and depositante is None:
            problema = "El RUC depositante no es del cliente ni de GM."
        if problema is not None or depositante is None:
            _sin_enlace(movimiento, "OBSERVADO", problema)
            return _resultado(movimiento, factura)
        _registrar_desde_movimiento(
            db, actor, movimiento, detraccion, factura, depositante, manual=False
        )
        return _resultado(movimiento, factura)

    # 3. Un único candidato del cliente por el mismo monto.
    if movimiento.ruc_depositante:
        candidatas = db.execute(
            _consulta_base()
            .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
            .where(
                Contratante.nro_documento == movimiento.ruc_depositante,
                Detraccion.estado.in_(PENDIENTES),
                Detraccion.monto_detraccion == movimiento.monto,
                Comprobante.fecha_emision <= movimiento.fecha_deposito,
            )
        ).all()
        if len(candidatas) == 1:
            detraccion, factura = candidatas[0]
            _registrar_desde_movimiento(
                db, actor, movimiento, detraccion, factura, "CLIENTE", manual=False
            )
            return _resultado(movimiento, factura)
        if len(candidatas) > 1:
            _sin_enlace(
                movimiento,
                "PENDIENTE",
                f"Hay {len(candidatas)} facturas candidatas: concilie manualmente.",
            )
            return _resultado(movimiento, None)
    _sin_enlace(movimiento, "PENDIENTE", None)
    return _resultado(movimiento, None)


def importar_movimientos(
    db: Session, actor: Actor, *, id_cuenta: int | None, movimientos: list[dict[str, Any]]
) -> list[ResultadoMovimiento]:
    if id_cuenta is not None:
        cuenta = db.get(CuentaEmpresaDB, id_cuenta)
        if cuenta is None or cuenta.tipo_cuenta != "DETRACCIONES":
            raise ReglaNegocio(
                "La cuenta indicada no es una cuenta de detracciones de la empresa.",
                codigo="CUENTA_INVALIDA",
            )
    resultados: list[ResultadoMovimiento] = []
    vistos: set[str] = set()
    for datos in movimientos:
        numero = datos["numero_constancia"]
        existente = db.scalar(
            select(MovimientoDetraccionDB.id_movimiento).where(
                MovimientoDetraccionDB.numero_constancia == numero
            )
        )
        if existente is not None or numero in vistos:
            resultados.append(
                ResultadoMovimiento(
                    numero_constancia=numero,
                    resultado="DUPLICADO",
                    id_movimiento=existente,
                    id_comprobante=None,
                    observacion="La constancia ya figura en un extracto importado.",
                )
            )
            continue
        vistos.add(numero)
        movimiento = MovimientoDetraccionDB(
            id_cuenta_empresa=id_cuenta,
            estado="PENDIENTE",
            importado_por=actor.id_usuario,
            importado_en=ahora_utc(),
            **datos,
        )
        db.add(movimiento)
        db.flush()
        resultados.append(_conciliar_automatico(db, actor, movimiento))
        db.flush()
    registrar(
        db,
        actor,
        accion=Accion.IMPORTAR,
        entidad=Entidad.MOVIMIENTO_DETRACCION,
        despues={
            "movimientos": len(movimientos),
            "resultado": {
                estado: sum(1 for r in resultados if r.resultado == estado)
                for estado in ("DUPLICADO", "PENDIENTE", "CONCILIADO", "OBSERVADO")
            },
        },
    )
    db.commit()
    return resultados


def listar_movimientos(
    db: Session, *, estado: str | None, limite: int, desplazamiento: int
) -> tuple[list[MovimientoDetraccionDB], int]:
    consulta = select(MovimientoDetraccionDB)
    if estado is not None:
        consulta = consulta.where(MovimientoDetraccionDB.estado == estado)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    movimientos = db.scalars(
        consulta.order_by(
            MovimientoDetraccionDB.fecha_deposito.desc(),
            MovimientoDetraccionDB.id_movimiento.desc(),
        )
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return list(movimientos), int(total or 0)


def _movimiento(db: Session, id_movimiento: int) -> MovimientoDetraccionDB:
    movimiento = db.get(MovimientoDetraccionDB, id_movimiento, with_for_update=True)
    if movimiento is None:
        raise NoEncontrado("Movimiento no encontrado.")
    return movimiento


def conciliar(
    db: Session,
    actor: Actor,
    id_movimiento: int,
    *,
    id_comprobante: int,
    depositado_por: str | None,
) -> MovimientoDetraccionDB:
    movimiento = _movimiento(db, id_movimiento)
    if movimiento.estado == "CONCILIADO":
        raise ReglaNegocio("El movimiento ya está conciliado.", codigo="YA_CONCILIADO")
    if movimiento.id_detraccion is not None:
        raise ReglaNegocio(
            "El movimiento está enlazado a otra detracción: desconcílielo primero.",
            codigo="YA_ENLAZADO",
        )
    detraccion, factura = _detraccion_de(db, id_comprobante)
    if _conciliada(db, detraccion.id_detraccion):
        raise ReglaNegocio(
            "La detracción ya está conciliada con otro movimiento.", codigo="DETRACCION_CONCILIADA"
        )
    if detraccion.estado == "REGISTRADA":
        if detraccion.numero_constancia != movimiento.numero_constancia:
            raise ReglaNegocio(
                "La factura tiene registrada otra constancia: corríjala o elija otra factura.",
                codigo="CONSTANCIA_DISTINTA",
            )
        _enlazar(
            actor,
            movimiento,
            detraccion,
            estado="CONCILIADO",
            observacion="Conciliado manualmente.",
        )
        registrar(
            db,
            actor,
            accion=Accion.CONCILIAR,
            entidad=Entidad.DETRACCION,
            id_entidad=detraccion.id_detraccion,
            despues={"id_movimiento": movimiento.id_movimiento},
        )
    else:
        depositante = depositado_por or _depositante(db, movimiento, factura)
        if depositante is None:
            raise ReglaNegocio(
                "No se puede deducir quién depositó: indique CLIENTE o PROVEEDOR.",
                codigo="DEPOSITANTE_REQUERIDO",
            )
        _registrar_desde_movimiento(
            db, actor, movimiento, detraccion, factura, depositante, manual=True
        )
    db.commit()
    return movimiento


def desconciliar(
    db: Session, actor: Actor, id_movimiento: int, motivo: str
) -> MovimientoDetraccionDB:
    movimiento = _movimiento(db, id_movimiento)
    if movimiento.id_detraccion is None:
        raise ReglaNegocio("El movimiento no está conciliado.", codigo="NO_CONCILIADO")
    id_detraccion = movimiento.id_detraccion
    movimiento.id_detraccion = None
    movimiento.estado = "PENDIENTE"
    movimiento.observacion = motivo
    movimiento.conciliado_por = None
    movimiento.conciliado_en = None
    registrar(
        db,
        actor,
        accion=Accion.DESCONCILIAR,
        entidad=Entidad.DETRACCION,
        id_entidad=id_detraccion,
        antes={"id_movimiento": id_movimiento},
        despues={"motivo": motivo},
    )
    db.commit()
    return movimiento
