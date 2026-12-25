"""Cobranzas: registro de depósitos y aplicación de pagos a las facturas.

- Un depósito es una operación bancaria recibida en una cuenta corriente o de ahorros de GM.
  Su banco y su moneda son los de la cuenta. El número de operación es obligatorio y no se
  repite por banco y fecha. En efectivo (pagos consolidados en un depósito) se registra quién
  lo depositó.
- Un depósito se aplica a una o varias facturas de un mismo cliente, y una factura recibe
  pagos de varios depósitos. Cada pago está limitado por dos topes: el de la factura (saldo
  más la tolerancia, o el total si la detracción aún no se depositó, ver
  `app.dominio.cobranza`) y lo disponible en el depósito.
- Si el depósito y la factura tienen monedas distintas, el pago indica el tipo de cambio y se
  calcula lo que consume del depósito.
- Un pago aplicado por error se revierte con su motivo (la auditoría conserva el registro).
  Un depósito se anula con su motivo, y solo si no tiene pagos ni está conciliado.
- Concurrencia: se bloquea el depósito y luego las facturas, en orden de id, hasta el commit.
  Así dos registros simultáneos no exceden ni el saldo ni el depósito.
"""

from collections import defaultdict
from collections.abc import Collection, Iterable
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Any

from sqlalchemy import Select, func, select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio
from app.core.tiempo import ahora_utc, hoy_peru
from app.dominio.cobranza import EstadoCobranza, aviso_pago_anterior, monto_consumido
from app.dominio.facturacion import redondear
from app.models.cobranza import AjusteSaldoDB, DepositoBancoDB, PagoFacturaDB
from app.models.comprobante import Comprobante
from app.models.contratante import Contratante
from app.models.identidad import UsuarioDB
from app.models.referencia import BancoDB
from app.models.tesoreria import CuentaEmpresaDB, MovimientoBancarioDB
from app.schemas.comprobante import numero_comprobante
from app.services import saldos
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener

TIPOS_DE_CUENTA_DE_COBRO = ("CORRIENTE", "AHORROS")


# ----------------------------------------------------------------------------- lectura


@dataclass(frozen=True)
class DetalleAplicacion:
    pago: PagoFacturaDB
    deposito: DepositoBancoDB
    factura: Comprobante
    razon_social: str
    banco: str
    aplicado_por: str | None

    @property
    def aviso(self) -> str | None:
        """Abono anterior a la emisión de la factura: se advierte, no se rechaza."""
        return aviso_pago_anterior(self.deposito.fecha_abono, self.factura.fecha_emision)


@dataclass(frozen=True)
class DetalleDeposito:
    deposito: DepositoBancoDB
    banco: str
    numero_cuenta: str | None
    aplicado: Decimal
    id_movimiento: int | None
    registrado_por: str | None
    aplicaciones: list[DetalleAplicacion]

    @property
    def disponible(self) -> Decimal:
        return self.deposito.monto_total - self.aplicado

    @property
    def estado_aplicacion(self) -> str:
        if self.aplicado <= 0:
            return "SIN_APLICAR"
        return "APLICADO" if self.aplicado >= self.deposito.monto_total else "PARCIAL"


def usuarios(db: Session, ids: Iterable[int | None]) -> dict[int, str]:
    """Nombres de usuario de los ids indicados."""
    buscados = {i for i in ids if i is not None}
    if not buscados:
        return {}
    filas = db.execute(
        select(UsuarioDB.id_usuario, UsuarioDB.usuario).where(UsuarioDB.id_usuario.in_(buscados))
    ).tuples()
    return dict(filas.all())


def _aplicado() -> Any:
    return (
        select(
            PagoFacturaDB.id_deposito.label("id_deposito"),
            func.sum(PagoFacturaDB.monto_consumido).label("aplicado"),
        )
        .group_by(PagoFacturaDB.id_deposito)
        .subquery()
    )


def _consulta_depositos() -> tuple[Select[Any], Any]:
    aplicado = _aplicado()
    monto_aplicado = func.coalesce(aplicado.c.aplicado, 0)
    consulta = (
        select(
            DepositoBancoDB,
            BancoDB.descripcion,
            CuentaEmpresaDB.numero_cuenta,
            monto_aplicado.label("aplicado"),
            MovimientoBancarioDB.id_movimiento,
        )
        .join(BancoDB, BancoDB.id_banco == DepositoBancoDB.id_banco)
        .outerjoin(
            CuentaEmpresaDB,
            CuentaEmpresaDB.id_cuenta_empresa == DepositoBancoDB.id_cuenta_empresa,
        )
        .outerjoin(aplicado, aplicado.c.id_deposito == DepositoBancoDB.id_deposito)
        .outerjoin(
            MovimientoBancarioDB, MovimientoBancarioDB.id_deposito == DepositoBancoDB.id_deposito
        )
    )
    return consulta, monto_aplicado


def _armar_depositos(
    db: Session, filas: list[Any], *, con_aplicaciones: bool
) -> list[DetalleDeposito]:
    nombres = usuarios(db, (fila.DepositoBancoDB.registrado_por for fila in filas))
    por_deposito: dict[int, list[DetalleAplicacion]] = defaultdict(list)
    if con_aplicaciones and filas:
        ids = [fila.DepositoBancoDB.id_deposito for fila in filas]
        for aplicacion in aplicaciones(db, ids_deposito=ids):
            por_deposito[aplicacion.pago.id_deposito].append(aplicacion)
    return [
        DetalleDeposito(
            deposito=fila.DepositoBancoDB,
            banco=fila.descripcion,
            numero_cuenta=fila.numero_cuenta,
            aplicado=redondear(Decimal(fila.aplicado or 0)),
            id_movimiento=fila.id_movimiento,
            registrado_por=nombres.get(fila.DepositoBancoDB.registrado_por or 0),
            aplicaciones=por_deposito.get(fila.DepositoBancoDB.id_deposito, []),
        )
        for fila in filas
    ]


def detalle_deposito(db: Session, id_deposito: int) -> DetalleDeposito:
    consulta, _ = _consulta_depositos()
    fila = db.execute(consulta.where(DepositoBancoDB.id_deposito == id_deposito)).first()
    if fila is None:
        raise NoEncontrado("Depósito no encontrado.")
    return _armar_depositos(db, [fila], con_aplicaciones=True)[0]


def listar_depositos(
    db: Session,
    *,
    id_cuenta_empresa: int | None,
    id_banco: int | None,
    id_contratante: int | None,
    desde: date | None,
    hasta: date | None,
    estado: str | None,
    aplicacion: str | None,
    conciliado: bool | None,
    numero_operacion: str | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[DetalleDeposito], int]:
    consulta, monto_aplicado = _consulta_depositos()
    condiciones: list[Any] = []
    if id_cuenta_empresa is not None:
        condiciones.append(DepositoBancoDB.id_cuenta_empresa == id_cuenta_empresa)
    if id_banco is not None:
        condiciones.append(DepositoBancoDB.id_banco == id_banco)
    if desde is not None:
        condiciones.append(DepositoBancoDB.fecha_abono >= desde)
    if hasta is not None:
        condiciones.append(DepositoBancoDB.fecha_abono <= hasta)
    if estado is not None:
        condiciones.append(DepositoBancoDB.estado == estado)
    if numero_operacion:
        condiciones.append(DepositoBancoDB.numero_operacion.contains(numero_operacion))
    if conciliado is not None:
        condiciones.append(
            MovimientoBancarioDB.id_movimiento.is_not(None)
            if conciliado
            else MovimientoBancarioDB.id_movimiento.is_(None)
        )
    if aplicacion == "SIN_APLICAR":
        condiciones.append(monto_aplicado <= 0)
    elif aplicacion == "PARCIAL":
        condiciones.append(monto_aplicado > 0)
        condiciones.append(monto_aplicado < DepositoBancoDB.monto_total)
    elif aplicacion == "APLICADO":
        condiciones.append(monto_aplicado >= DepositoBancoDB.monto_total)
    if id_contratante is not None:
        condiciones.append(
            select(PagoFacturaDB.id_pago)
            .join(Comprobante, Comprobante.id_comprobante == PagoFacturaDB.id_comprobante)
            .where(
                PagoFacturaDB.id_deposito == DepositoBancoDB.id_deposito,
                Comprobante.id_contratante == id_contratante,
            )
            .exists()
        )
    consulta = consulta.where(*condiciones)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    filas = db.execute(
        consulta.order_by(DepositoBancoDB.fecha_abono.desc(), DepositoBancoDB.id_deposito.desc())
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return _armar_depositos(db, list(filas), con_aplicaciones=False), int(total or 0)


def aplicaciones(
    db: Session,
    *,
    id_deposito: int | None = None,
    id_factura: int | None = None,
    ids_deposito: Collection[int] | None = None,
) -> list[DetalleAplicacion]:
    """Pagos aplicados de uno o varios depósitos o a una factura, del más antiguo al último."""
    consulta = (
        select(
            PagoFacturaDB,
            DepositoBancoDB,
            Comprobante,
            BancoDB.descripcion,
            Contratante.nombre_empresa,
        )
        .join(DepositoBancoDB, DepositoBancoDB.id_deposito == PagoFacturaDB.id_deposito)
        .join(Comprobante, Comprobante.id_comprobante == PagoFacturaDB.id_comprobante)
        .join(BancoDB, BancoDB.id_banco == DepositoBancoDB.id_banco)
        .join(Contratante, Contratante.id_contratante == Comprobante.id_contratante)
        .order_by(DepositoBancoDB.fecha_abono, PagoFacturaDB.id_pago)
    )
    if id_deposito is not None:
        consulta = consulta.where(PagoFacturaDB.id_deposito == id_deposito)
    if id_factura is not None:
        consulta = consulta.where(PagoFacturaDB.id_comprobante == id_factura)
    if ids_deposito is not None:
        consulta = consulta.where(PagoFacturaDB.id_deposito.in_(ids_deposito))
    filas = db.execute(consulta).all()
    nombres = usuarios(db, (fila.PagoFacturaDB.aplicado_por for fila in filas))
    return [
        DetalleAplicacion(
            pago=fila.PagoFacturaDB,
            deposito=fila.DepositoBancoDB,
            factura=fila.Comprobante,
            razon_social=fila.Comprobante.cliente_razon_social or fila.nombre_empresa,
            banco=fila.descripcion,
            aplicado_por=nombres.get(fila.PagoFacturaDB.aplicado_por or 0),
        )
        for fila in filas
    ]


def ajustes_de_factura(db: Session, id_factura: int) -> list[AjusteSaldoDB]:
    return list(
        db.scalars(
            select(AjusteSaldoDB)
            .where(AjusteSaldoDB.id_comprobante == id_factura)
            .order_by(AjusteSaldoDB.id_ajuste)
        ).all()
    )


def listar_facturas(
    db: Session,
    *,
    id_contratante: int | None,
    moneda: str | None,
    desde: date | None,
    hasta: date | None,
    estado: str | None,
    con_saldo: bool | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[saldos.CobranzaFactura], int]:
    seleccion = [
        c
        for c in saldos.cobranzas(
            db, id_contratante=id_contratante, moneda=moneda, desde=desde, hasta=hasta
        )
        if (estado is None or c.saldo.estado == estado)
        and (con_saldo is None or (c.saldo.saldo != 0) == con_saldo)
    ]
    return seleccion[desplazamiento : desplazamiento + limite], len(seleccion)


# ----------------------------------------------------------------------------- validaciones


def cuenta_de_cobro(db: Session, id_cuenta: int, *, activa: bool = True) -> CuentaEmpresaDB:
    """Cuenta corriente o de ahorros de GM (activa, salvo que se indique lo contrario)."""
    cuenta = db.get(CuentaEmpresaDB, id_cuenta)
    if cuenta is None:
        raise ReglaNegocio("La cuenta de la empresa no existe.", codigo="CUENTA_INEXISTENTE")
    if cuenta.tipo_cuenta not in TIPOS_DE_CUENTA_DE_COBRO:
        raise ReglaNegocio(
            "Los depósitos se registran en una cuenta corriente o de ahorros; la cuenta de "
            "detracciones se gestiona en el módulo de detracciones.",
            codigo="CUENTA_INVALIDA",
        )
    if activa and not cuenta.activa:
        raise ReglaNegocio("La cuenta está desactivada.", codigo="CUENTA_INACTIVA")
    return cuenta


def _validar_fecha(fecha: date) -> None:
    if fecha > hoy_peru():
        raise ReglaNegocio("La fecha de abono no puede ser futura.", codigo="FECHA_FUTURA")


def _validar_operacion_libre(
    db: Session, *, id_banco: int, fecha: date, numero: str, excepto: int | None = None
) -> None:
    consulta = select(DepositoBancoDB.id_deposito).where(
        DepositoBancoDB.id_banco == id_banco,
        DepositoBancoDB.fecha_abono == fecha,
        DepositoBancoDB.numero_operacion == numero,
        DepositoBancoDB.estado == "VIGENTE",
    )
    if excepto is not None:
        consulta = consulta.where(DepositoBancoDB.id_deposito != excepto)
    existente = db.scalar(consulta)
    if existente is not None:
        raise Conflicto(
            f"Ya está registrado el depósito {existente} con ese número de operación, banco y "
            "fecha.",
            codigo="OPERACION_DUPLICADA",
        )


def consumido(db: Session, id_deposito: int) -> Decimal:
    valor = db.scalar(
        select(func.coalesce(func.sum(PagoFacturaDB.monto_consumido), 0)).where(
            PagoFacturaDB.id_deposito == id_deposito
        )
    )
    return redondear(Decimal(valor or 0))


def movimiento_de(db: Session, id_deposito: int) -> MovimientoBancarioDB | None:
    """Abono del estado de cuenta conciliado con el depósito."""
    return db.scalars(
        select(MovimientoBancarioDB).where(MovimientoBancarioDB.id_deposito == id_deposito)
    ).first()


def _foto(deposito: DepositoBancoDB) -> dict[str, Any]:
    campos = (
        "id_cuenta_empresa",
        "id_banco",
        "moneda",
        "fecha_abono",
        "monto_total",
        "numero_operacion",
        "canal",
        "depositado_por",
        "hipervinculo_voucher",
        "tipo_cambio",
        "observacion",
        "estado",
    )
    return {campo: getattr(deposito, campo) for campo in campos}


def _foto_pago(pago: PagoFacturaDB) -> dict[str, Any]:
    return {
        "id_deposito": pago.id_deposito,
        "id_comprobante": pago.id_comprobante,
        "monto_aplicado": pago.monto_aplicado,
        "monto_consumido": pago.monto_consumido,
        "tipo_cambio_aplicado": pago.tipo_cambio_aplicado,
    }


# ----------------------------------------------------------------------------- depósitos


def crear_deposito(
    db: Session, actor: Actor, datos: dict[str, Any], pagos: list[dict[str, Any]]
) -> DepositoBancoDB:
    """Registra el depósito y sus pagos en la transacción en curso (sin confirmarla)."""
    cuenta = cuenta_de_cobro(db, datos["id_cuenta_empresa"])
    _validar_fecha(datos["fecha_abono"])
    _validar_operacion_libre(
        db, id_banco=cuenta.id_banco, fecha=datos["fecha_abono"], numero=datos["numero_operacion"]
    )
    deposito = DepositoBancoDB(
        id_banco=cuenta.id_banco,
        id_cuenta_empresa=cuenta.id_cuenta_empresa,
        moneda=cuenta.moneda,
        fecha_abono=datos["fecha_abono"],
        monto_total=datos["monto"],
        numero_operacion=datos["numero_operacion"],
        canal=datos["canal"],
        depositado_por=datos.get("depositado_por"),
        hipervinculo_voucher=datos.get("hipervinculo_voucher"),
        tipo_cambio=datos.get("tipo_cambio"),
        observacion=datos.get("observacion"),
        estado="VIGENTE",
        registrado_por=actor.id_usuario,
        registrado_en=ahora_utc(),
    )
    db.add(deposito)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.DEPOSITO,
        id_entidad=deposito.id_deposito,
        despues=_foto(deposito),
    )
    if pagos:
        _aplicar(db, actor, deposito, pagos)
    return deposito


def registrar_deposito(
    db: Session, actor: Actor, datos: dict[str, Any], pagos: list[dict[str, Any]]
) -> int:
    deposito = crear_deposito(db, actor, datos, pagos)
    db.commit()
    return deposito.id_deposito


_CAMPOS_CONCILIADOS = {"id_cuenta_empresa", "fecha_abono", "monto_total", "numero_operacion"}


def actualizar_deposito(
    db: Session, actor: Actor, id_deposito: int, cambios: dict[str, Any]
) -> None:
    deposito = obtener(db, DepositoBancoDB, id_deposito, "Depósito no encontrado.", bloquear=True)
    if deposito.estado == "ANULADO":
        raise ReglaNegocio("El depósito está anulado.", codigo="DEPOSITO_ANULADO")
    nuevos = {("monto_total" if k == "monto" else k): v for k, v in cambios.items()}
    distintos = {k for k, v in nuevos.items() if getattr(deposito, k) != v}
    if distintos & _CAMPOS_CONCILIADOS and movimiento_de(db, id_deposito) is not None:
        raise ReglaNegocio(
            "El depósito está conciliado con el estado de cuenta: desconcílielo antes de cambiar "
            "su cuenta, fecha, monto u operación.",
            codigo="DEPOSITO_CONCILIADO",
        )
    aplicado = consumido(db, id_deposito)
    if "id_cuenta_empresa" in distintos:
        cuenta = cuenta_de_cobro(db, nuevos["id_cuenta_empresa"])
        if cuenta.moneda != deposito.moneda and aplicado > 0:
            raise ReglaNegocio(
                "El depósito tiene pagos aplicados: no puede pasar a una cuenta en otra moneda.",
                codigo="MONEDA_CON_APLICACIONES",
            )
        nuevos.update(id_banco=cuenta.id_banco, moneda=cuenta.moneda)
    if "monto_total" in distintos and nuevos["monto_total"] < aplicado:
        raise ReglaNegocio(
            f"El monto no puede ser menor que lo ya aplicado ({aplicado}).",
            codigo="MONTO_MENOR_A_APLICADO",
        )
    if "fecha_abono" in distintos:
        _validar_fecha(nuevos["fecha_abono"])
    canal = nuevos.get("canal", deposito.canal)
    depositado_por = nuevos.get("depositado_por", deposito.depositado_por)
    if canal == "EFECTIVO" and not depositado_por:
        raise ReglaNegocio(
            "En un depósito en efectivo se indica quién lo realizó.",
            codigo="DEPOSITANTE_REQUERIDO",
        )
    numero = nuevos.get("numero_operacion", deposito.numero_operacion)
    if numero and distintos & {"id_cuenta_empresa", "fecha_abono", "numero_operacion"}:
        _validar_operacion_libre(
            db,
            id_banco=nuevos.get("id_banco", deposito.id_banco),
            fecha=nuevos.get("fecha_abono", deposito.fecha_abono),
            numero=numero,
            excepto=id_deposito,
        )
    antes, despues = aplicar_cambios(deposito, nuevos)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.DEPOSITO,
            id_entidad=id_deposito,
            antes=antes,
            despues=despues,
        )
    db.commit()


def anular_deposito(db: Session, actor: Actor, id_deposito: int, motivo: str) -> None:
    deposito = obtener(db, DepositoBancoDB, id_deposito, "Depósito no encontrado.", bloquear=True)
    if deposito.estado == "ANULADO":
        raise ReglaNegocio("El depósito ya está anulado.", codigo="DEPOSITO_ANULADO")
    if aplicaciones(db, id_deposito=id_deposito):
        raise ReglaNegocio(
            "El depósito tiene pagos aplicados: reviértalos antes de anularlo.",
            codigo="DEPOSITO_CON_APLICACIONES",
        )
    if movimiento_de(db, id_deposito) is not None:
        raise ReglaNegocio(
            "El depósito está conciliado con el estado de cuenta: desconcílielo primero.",
            codigo="DEPOSITO_CONCILIADO",
        )
    deposito.estado = "ANULADO"
    deposito.motivo_anulacion = motivo
    deposito.anulado_por = actor.id_usuario
    deposito.anulado_en = ahora_utc()
    registrar(
        db,
        actor,
        accion=Accion.ANULAR,
        entidad=Entidad.DEPOSITO,
        id_entidad=id_deposito,
        antes={"estado": "VIGENTE"},
        despues={"estado": "ANULADO", "motivo": motivo},
    )
    db.commit()


# ----------------------------------------------------------------------------- aplicaciones


def _factura_para_pago(db: Session, id_factura: int) -> saldos.CobranzaFactura:
    if db.get(Comprobante, id_factura, with_for_update=True) is None:
        raise ReglaNegocio(f"La factura {id_factura} no existe.", codigo="FACTURA_INEXISTENTE")
    try:
        return saldos.cobranza_de(db, id_factura)
    except NoEncontrado:
        raise ReglaNegocio(
            f"El comprobante {id_factura} no es una factura: solo las facturas reciben pagos.",
            codigo="NO_ES_FACTURA",
        ) from None


def _aplicar(
    db: Session, actor: Actor, deposito: DepositoBancoDB, pagos: list[dict[str, Any]]
) -> list[int]:
    if deposito.estado == "ANULADO":
        raise ReglaNegocio("El depósito está anulado.", codigo="DEPOSITO_ANULADO")
    cobranzas = {
        id_factura: _factura_para_pago(db, id_factura)
        for id_factura in sorted(p["id_comprobante"] for p in pagos)
    }
    existentes = db.execute(
        select(PagoFacturaDB.id_comprobante, Comprobante.id_contratante)
        .join(Comprobante, Comprobante.id_comprobante == PagoFacturaDB.id_comprobante)
        .where(PagoFacturaDB.id_deposito == deposito.id_deposito)
    ).tuples()
    ya_pagadas: set[int] = set()
    clientes: set[int] = set()
    for id_factura, id_cliente in existentes:
        ya_pagadas.add(id_factura)
        clientes.add(id_cliente)
    clientes |= {c.factura.id_contratante for c in cobranzas.values()}
    if len(clientes) > 1:
        raise ReglaNegocio(
            "Un depósito se aplica a facturas de un mismo cliente.", codigo="CLIENTES_DISTINTOS"
        )
    disponible = deposito.monto_total - consumido(db, deposito.id_deposito)
    ids: list[int] = []
    for datos in pagos:
        cobranza = cobranzas[datos["id_comprobante"]]
        factura = cobranza.factura
        numero = numero_comprobante(factura.serie, factura.correlativo)
        if factura.id_comprobante in ya_pagadas:
            raise Conflicto(
                f"El depósito ya tiene un pago aplicado a la factura {numero}: reviértalo y "
                "aplíquelo de nuevo con el monto correcto.",
                codigo="APLICACION_DUPLICADA",
            )
        if cobranza.saldo.estado == EstadoCobranza.ANULADA:
            raise ReglaNegocio(f"La factura {numero} está anulada.", codigo="FACTURA_ANULADA")
        monto = datos["monto_aplicado"]
        if monto > cobranza.saldo.tope_pago:
            raise ReglaNegocio(
                f"El pago ({monto}) supera lo que admite la factura {numero} "
                f"({cobranza.saldo.tope_pago} {factura.moneda}).",
                codigo="PAGO_EXCEDE_SALDO",
            )
        tipo_cambio = datos.get("tipo_cambio")
        consume = monto_consumido(
            monto,
            moneda_factura=factura.moneda,
            moneda_deposito=deposito.moneda,
            tipo_cambio=tipo_cambio,
        )
        if consume > disponible:
            raise ReglaNegocio(
                f"El depósito solo tiene {disponible} {deposito.moneda} por aplicar.",
                codigo="DEPOSITO_INSUFICIENTE",
            )
        pago = PagoFacturaDB(
            id_deposito=deposito.id_deposito,
            id_comprobante=factura.id_comprobante,
            monto_aplicado=monto,
            monto_consumido=consume,
            tipo_cambio_aplicado=tipo_cambio,
            aplicado_por=actor.id_usuario,
            aplicado_en=ahora_utc(),
        )
        db.add(pago)
        db.flush()
        disponible -= consume
        ids.append(pago.id_pago)
        registrar(
            db,
            actor,
            accion=Accion.APLICAR,
            entidad=Entidad.APLICACION_PAGO,
            id_entidad=pago.id_pago,
            despues=_foto_pago(pago),
        )
    return ids


def aplicar(db: Session, actor: Actor, id_deposito: int, pagos: list[dict[str, Any]]) -> None:
    deposito = obtener(db, DepositoBancoDB, id_deposito, "Depósito no encontrado.", bloquear=True)
    _aplicar(db, actor, deposito, pagos)
    db.commit()


def revertir_aplicacion(db: Session, actor: Actor, id_aplicacion: int, motivo: str) -> int:
    """Revierte un pago aplicado por error y devuelve la factura afectada."""
    pago = obtener(db, PagoFacturaDB, id_aplicacion, "Aplicación de pago no encontrada.")
    db.get(DepositoBancoDB, pago.id_deposito, with_for_update=True)
    db.get(Comprobante, pago.id_comprobante, with_for_update=True)
    db.refresh(pago, with_for_update=True)
    aprobados = [a for a in ajustes_de_factura(db, pago.id_comprobante) if a.estado == "APROBADA"]
    if aprobados:
        raise ReglaNegocio(
            "La factura tiene ajustes de saldo aprobados que dependen de sus pagos: anúlelos "
            "antes de revertir el pago.",
            codigo="AJUSTES_VIGENTES",
        )
    antes = _foto_pago(pago)
    db.delete(pago)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.REVERTIR,
        entidad=Entidad.APLICACION_PAGO,
        id_entidad=id_aplicacion,
        antes=antes,
        despues={"motivo": motivo},
    )
    db.commit()
    return int(antes["id_comprobante"])
