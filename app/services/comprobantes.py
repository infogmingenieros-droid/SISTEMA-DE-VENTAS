"""Mantenimiento de comprobantes registrados.

GM emite sus comprobantes en el portal de SUNAT y este sistema los registra. Sobre un
registro se puede:

- Editar sus datos internos (proyecto, contrato, observación y enlaces a sus archivos),
  que no cambian lo declarado a SUNAT. Sirve, por ejemplo, para reasignar las facturas
  cuando un proyecto se divide en dos.
- Corregirlo, si no coincide con el comprobante emitido (error de digitación en cliente,
  fecha, importes, líneas o cuotas): un borrador de corrección lo reemplaza al emitirse,
  conservando su serie y número (`services.borradores.corregir` y `services.emision`).
- Eliminarlo, si se registró por error (por ejemplo, duplicado). Su número queda libre
  para registrarlo de nuevo.

Corregir o eliminar solo es posible mientras nada depende del registro: pagos aplicados,
notas de crédito, ajustes de saldo o una detracción ya registrada. Lo que fue a SUNAT se
corrige con una nota de crédito, como siempre. Todo queda en la auditoría.
"""

from collections.abc import Sequence
from decimal import Decimal
from typing import Any

from sqlalchemy import delete, func, select, text, update
from sqlalchemy.orm import Session

from app.core.errores import ReglaNegocio
from app.core.tiempo import ahora_utc
from app.models.borrador import (
    BorradorConceptoDB,
    BorradorCuotaDB,
    BorradorDB,
    BorradorReferenciaDB,
)
from app.models.cobranza import AjusteSaldoDB, PagoFacturaDB
from app.models.comprobante import Comprobante, ComprobanteConcepto, ComprobanteCuota
from app.models.contratante import ContratanteDireccion
from app.models.detraccion import Detraccion
from app.models.facturacion import SerieDB
from app.models.notacredito import NotaCredito, NotaCreditoReferencia
from app.models.proyecto import Contrato, ProyectoContratante
from app.models.tesoreria import MovimientoDetraccionDB
from app.schemas.comprobante import numero_comprobante
from app.services import borradores as validacion
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener
from app.services.saldos import cobranzas

_ENLACES = {"pdf": "hipervinculo_pdf", "xml": "hipervinculo_xml", "cdr": "hipervinculo_cdr"}
_DATOS_INTERNOS = {
    "id_proyecto": "id_proyecto",
    "id_contrato": "id_contrato_proyecto",
    "observacion": "observacion",
}
_DETRACCION_SIN_REGISTRAR = ("PENDIENTE", "NO_APLICA")


# ----------------------------------------------------------------------------- lectura


def es_factura(db: Session, comprobante: Comprobante) -> bool:
    return validacion.codigo_de_tipo(db, comprobante.id_tipo_comprobante) == validacion.FACTURA


def _numeros(db: Session, ids: Sequence[int]) -> str:
    filas = db.execute(
        select(Comprobante.serie, Comprobante.correlativo)
        .where(Comprobante.id_comprobante.in_(ids))
        .order_by(Comprobante.correlativo)
    ).all()
    return ", ".join(numero_comprobante(s, c) for s, c in filas)


def bloqueos(
    db: Session, comprobante: Comprobante, *, excepto_borrador: int | None = None
) -> list[str]:
    """Lo que impide corregir o eliminar el registro, en palabras del usuario."""
    id_comprobante = comprobante.id_comprobante
    motivos: list[str] = []

    def contar(modelo: Any, *condiciones: Any) -> int:
        return int(db.scalar(select(func.count()).select_from(modelo).where(*condiciones)) or 0)

    pagos = contar(PagoFacturaDB, PagoFacturaDB.id_comprobante == id_comprobante)
    if pagos:
        motivos.append(f"Tiene {pagos} pago(s) aplicado(s): reviértalos primero en Cobranzas.")
    notas = db.scalars(
        select(NotaCreditoReferencia.id_comprobante_nc).where(
            NotaCreditoReferencia.id_comprobante_factura == id_comprobante
        )
    ).all()
    if notas:
        motivos.append(f"La modifican las notas de crédito {_numeros(db, notas)}.")
    ajustes = contar(AjusteSaldoDB, AjusteSaldoDB.id_comprobante == id_comprobante)
    if ajustes:
        motivos.append(f"Tiene {ajustes} ajuste(s) de saldo registrado(s).")
    relacionados = db.scalar(
        text(
            "SELECT COUNT(*) FROM comprobantesrelacionados "
            "WHERE IdComprobanteOrigen = :id OR IdComprobanteRelacionado = :id"
        ),
        {"id": id_comprobante},
    )
    if relacionados:
        motivos.append("Figura en la tabla histórica de comprobantes relacionados.")
    detraccion = db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == id_comprobante)
    ).first()
    if detraccion is not None:
        registrada = (
            detraccion.estado not in _DETRACCION_SIN_REGISTRAR
            or detraccion.numero_constancia is not None
            or detraccion.monto_depositado is not None
            or contar(
                MovimientoDetraccionDB,
                MovimientoDetraccionDB.id_detraccion == detraccion.id_detraccion,
            )
            > 0
        )
        if registrada:
            motivos.append("Su detracción ya tiene constancia o depósito registrado.")
    if not es_factura(db, comprobante):
        liberada = db.scalar(
            select(func.count())
            .select_from(Detraccion)
            .join(
                NotaCreditoReferencia,
                NotaCreditoReferencia.id_comprobante_factura == Detraccion.id_comprobante,
            )
            .where(
                NotaCreditoReferencia.id_comprobante_nc == id_comprobante,
                Detraccion.observacion
                == "Factura anulada por la nota de crédito "
                + numero_comprobante(comprobante.serie, comprobante.correlativo)
                + ".",
            )
        )
        if liberada:
            motivos.append("Esta nota anuló la factura y dejó sin efecto su detracción pendiente.")
    borradores_abiertos = db.scalars(
        select(BorradorDB.id_borrador)
        .outerjoin(BorradorReferenciaDB, BorradorReferenciaDB.id_borrador == BorradorDB.id_borrador)
        .where(
            BorradorDB.estado == "BORRADOR",
            (BorradorDB.id_comprobante_corregido == id_comprobante)
            | (BorradorReferenciaDB.id_factura == id_comprobante),
        )
        .distinct()
    ).all()
    otros = [b for b in borradores_abiertos if b != excepto_borrador]
    if otros:
        motivos.append(
            "Hay borradores en curso que lo usan (n.° "
            + ", ".join(str(b) for b in sorted(otros))
            + "): emítalos o descártelos primero."
        )
    return motivos


def correccion_abierta(db: Session, id_comprobante: int) -> int | None:
    """Borrador de corrección en curso del comprobante, si lo hay."""
    return db.scalar(
        select(BorradorDB.id_borrador).where(
            BorradorDB.id_comprobante_corregido == id_comprobante,
            BorradorDB.estado == "BORRADOR",
        )
    )


def instantanea(db: Session, comprobante: Comprobante) -> dict[str, Any]:
    """Datos del registro para la auditoría (lo que se elimina o se reemplaza)."""
    conceptos = db.scalars(
        select(ComprobanteConcepto)
        .where(ComprobanteConcepto.id_comprobante == comprobante.id_comprobante)
        .order_by(ComprobanteConcepto.orden_detalle)
    ).all()
    cuotas = db.scalars(
        select(ComprobanteCuota)
        .where(ComprobanteCuota.id_comprobante == comprobante.id_comprobante)
        .order_by(ComprobanteCuota.numero)
    ).all()
    return {
        "id_comprobante": comprobante.id_comprobante,
        "numero": numero_comprobante(comprobante.serie, comprobante.correlativo),
        "id_cliente": comprobante.id_contratante,
        "cliente_numero_documento": comprobante.cliente_numero_documento,
        "fecha_emision": comprobante.fecha_emision,
        "moneda": comprobante.moneda,
        "tipo_cambio": comprobante.tipo_cambio,
        "valor_venta": comprobante.valor_venta,
        "igv": comprobante.igv,
        "total": comprobante.total,
        "condicion_pago": comprobante.condicion_pago,
        "id_proyecto": comprobante.id_proyecto,
        "id_contrato": comprobante.id_contrato_proyecto,
        "observacion": comprobante.observacion,
        "conceptos": [
            {
                "descripcion": c.descripcion,
                "cantidad": c.cantidad,
                "valor_unitario": c.valor_unitario,
            }
            for c in conceptos
        ],
        "cuotas": [
            {"numero": c.numero, "vencimiento": c.vencimiento, "monto": c.monto} for c in cuotas
        ],
    }


def descripcion(db: Session, id_comprobante: int) -> str | None:
    """Primera línea del comprobante (y cuántas más tiene), para los listados."""
    lineas = db.scalars(
        select(ComprobanteConcepto.descripcion)
        .where(ComprobanteConcepto.id_comprobante == id_comprobante)
        .order_by(ComprobanteConcepto.orden_detalle, ComprobanteConcepto.id_comprobante_concepto)
    ).all()
    if not lineas:
        return None
    return lineas[0] if len(lineas) == 1 else f"{lineas[0]} (+{len(lineas) - 1})"


# ----------------------------------------------------------------------------- datos internos


def registrar_enlaces(
    db: Session, actor: Actor, id_comprobante: int, cambios: dict[str, Any]
) -> Comprobante:
    comprobante = obtener(
        db, Comprobante, id_comprobante, "Comprobante no encontrado.", bloquear=True
    )
    antes, despues = aplicar_cambios(
        comprobante, {_ENLACES[campo]: valor for campo, valor in cambios.items()}
    )
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.COMPROBANTE,
            id_entidad=id_comprobante,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return comprobante


def actualizar(
    db: Session, actor: Actor, id_comprobante: int, cambios: dict[str, Any]
) -> Comprobante:
    """Proyecto, contrato u observación: no alteran lo declarado a SUNAT."""
    comprobante = obtener(
        db, Comprobante, id_comprobante, "Comprobante no encontrado.", bloquear=True
    )
    proyecto = cambios.get("id_proyecto", comprobante.id_proyecto)
    contrato = cambios.get("id_contrato", comprobante.id_contrato_proyecto)
    if "id_proyecto" in cambios:
        if "id_contrato" not in cambios and contrato is not None:
            # El contrato pertenece a un proyecto: al cambiar de proyecto deja de aplicar.
            actual = db.get(Contrato, contrato)
            if actual is None or actual.id_proyecto != proyecto:
                contrato = None
                cambios = {**cambios, "id_contrato": None}
        if proyecto is None and es_factura(db, comprobante):
            raise ReglaNegocio("Una factura debe indicar el proyecto.", codigo="PROYECTO_REQUERIDO")
        validacion.validar_proyecto(db, comprobante.id_contratante, proyecto)
    if "id_contrato" in cambios:
        validacion.validar_contrato(db, comprobante.id_contratante, proyecto, contrato)
    if "observacion" in cambios and cambios["observacion"] is not None:
        cambios = {**cambios, "observacion": " ".join(str(cambios["observacion"]).split())}
    antes, despues = aplicar_cambios(
        comprobante, {_DATOS_INTERNOS[campo]: valor for campo, valor in cambios.items()}
    )
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.COMPROBANTE,
            id_entidad=id_comprobante,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return comprobante


# ----------------------------------------------------------------------------- retiro del registro


def exigir_sin_bloqueos(
    db: Session, comprobante: Comprobante, *, excepto_borrador: int | None = None
) -> None:
    motivos = bloqueos(db, comprobante, excepto_borrador=excepto_borrador)
    if motivos:
        numero = numero_comprobante(comprobante.serie, comprobante.correlativo)
        raise ReglaNegocio(
            f"El registro de {numero} no se puede modificar: " + " ".join(motivos),
            codigo="COMPROBANTE_CON_DEPENDENCIAS",
        )


def retirar_registro(db: Session, comprobante: Comprobante, *, motivo: str) -> None:
    """Borra el registro y lo que es solo suyo (líneas, cuotas, detracción sin registrar).

    Quien llama ya verificó que no hay bloqueos y audita la operación. El borrador que lo
    emitió queda descartado con el motivo; las correcciones que lo citaban, sin la cita.
    """
    id_comprobante = comprobante.id_comprobante
    ahora = ahora_utc()
    db.execute(
        update(BorradorDB)
        .where(BorradorDB.id_comprobante_corregido == id_comprobante)
        .values(id_comprobante_corregido=None)
    )
    db.execute(
        update(BorradorDB)
        .where(BorradorDB.id_comprobante == id_comprobante)
        .values(
            estado="DESCARTADO",
            id_comprobante=None,
            motivo_descarte=motivo[:500],
            cerrado_en=func.coalesce(BorradorDB.cerrado_en, ahora),
        )
    )
    descartados = select(BorradorDB.id_borrador).where(BorradorDB.estado == "DESCARTADO")
    db.execute(
        delete(BorradorReferenciaDB).where(
            BorradorReferenciaDB.id_factura == id_comprobante,
            BorradorReferenciaDB.id_borrador.in_(descartados),
        )
    )
    db.execute(delete(ComprobanteCuota).where(ComprobanteCuota.id_comprobante == id_comprobante))
    db.execute(
        delete(ComprobanteConcepto).where(ComprobanteConcepto.id_comprobante == id_comprobante)
    )
    db.execute(delete(Detraccion).where(Detraccion.id_comprobante == id_comprobante))
    db.execute(
        delete(NotaCreditoReferencia).where(
            NotaCreditoReferencia.id_comprobante_nc == id_comprobante
        )
    )
    db.execute(delete(NotaCredito).where(NotaCredito.id_comprobante_nc == id_comprobante))
    db.execute(delete(Comprobante).where(Comprobante.id_comprobante == id_comprobante))
    db.flush()


def _recalcular_ultimo_correlativo(db: Session, id_tipo: int, serie: str) -> None:
    """Si se eliminó el último número de la serie, el siguiente vuelve a proponerse."""
    ultimo = db.scalar(
        select(func.coalesce(func.max(Comprobante.correlativo), 0)).where(
            Comprobante.id_tipo_comprobante == id_tipo, Comprobante.serie == serie
        )
    )
    db.execute(
        update(SerieDB)
        .where(SerieDB.id_tipo_comprobante == id_tipo, SerieDB.serie == serie)
        .values(ultimo_correlativo=int(ultimo or 0))
    )


def eliminar(db: Session, actor: Actor, id_comprobante: int, motivo: str) -> None:
    comprobante = obtener(
        db, Comprobante, id_comprobante, "Comprobante no encontrado.", bloquear=True
    )
    db.scalars(
        select(SerieDB)
        .where(
            SerieDB.id_tipo_comprobante == comprobante.id_tipo_comprobante,
            SerieDB.serie == comprobante.serie,
        )
        .with_for_update()
    ).first()
    exigir_sin_bloqueos(db, comprobante)
    antes = instantanea(db, comprobante)
    id_tipo, serie = comprobante.id_tipo_comprobante, comprobante.serie
    retirar_registro(db, comprobante, motivo=f"Registro eliminado: {motivo}")
    _recalcular_ultimo_correlativo(db, id_tipo, serie)
    registrar(
        db,
        actor,
        accion=Accion.ELIMINAR,
        entidad=Entidad.COMPROBANTE,
        id_entidad=id_comprobante,
        antes=antes,
        despues={"motivo": motivo},
    )
    db.commit()


def _proyecto_del_cliente(db: Session, id_cliente: int, id_proyecto: int | None) -> int | None:
    """El proyecto solo pasa al borrador si sigue asociado al cliente (FK del borrador)."""
    if id_proyecto is None:
        return None
    asociado = db.scalar(
        select(func.count())
        .select_from(ProyectoContratante)
        .where(
            ProyectoContratante.id_contratante == id_cliente,
            ProyectoContratante.id_proyecto == id_proyecto,
        )
    )
    return id_proyecto if asociado else None


def _direccion_del_cliente(db: Session, id_cliente: int, id_direccion: int | None) -> int | None:
    if id_direccion is None:
        return None
    direccion = db.get(ContratanteDireccion, id_direccion)
    return (
        id_direccion if direccion is not None and direccion.id_contratante == id_cliente else None
    )


def corregir(db: Session, actor: Actor, id_comprobante: int, motivo: str) -> BorradorDB:
    """Abre un borrador con los datos del registro para corregirlo.

    Al emitirse, el borrador reemplaza al registro con la misma serie y número. Los datos
    históricos incompletos pasan como están (una línea sin cantidad pasa con cantidad 1) y
    la emisión vuelve a validarlo todo.
    """
    comprobante = obtener(
        db, Comprobante, id_comprobante, "Comprobante no encontrado.", bloquear=True
    )
    exigir_sin_bloqueos(db, comprobante)
    factura = es_factura(db, comprobante)
    detraccion = db.scalars(
        select(Detraccion).where(Detraccion.id_comprobante == id_comprobante)
    ).first()
    nota = None if factura else db.get(NotaCredito, id_comprobante)
    borrador = BorradorDB(
        estado="BORRADOR",
        id_tipo_comprobante=comprobante.id_tipo_comprobante,
        id_contratante=comprobante.id_contratante,
        id_direccion=_direccion_del_cliente(
            db, comprobante.id_contratante, comprobante.id_direccion
        ),
        id_proyecto=_proyecto_del_cliente(db, comprobante.id_contratante, comprobante.id_proyecto),
        id_contrato=comprobante.id_contrato_proyecto,
        moneda=comprobante.moneda,
        tipo_cambio=comprobante.tipo_cambio,
        condicion_pago=comprobante.condicion_pago if factura else None,
        codigo_detraccion=(
            detraccion.codigo_bien_servicio if factura and detraccion is not None else None
        ),
        observacion=comprobante.observacion,
        codigo_tipo_nota=nota.codigo_tipo_nota if nota is not None else None,
        motivo_nota=nota.motivo if nota is not None else None,
        sustento_multiple=nota.sustento_multiple if nota is not None else None,
        id_comprobante_corregido=id_comprobante,
        motivo_correccion=motivo,
        creado_por=actor.id_usuario,
        creado_en=ahora_utc(),
    )
    if borrador.id_proyecto is None:
        borrador.id_contrato = None
    db.add(borrador)
    db.flush()
    lineas = db.scalars(
        select(ComprobanteConcepto)
        .where(ComprobanteConcepto.id_comprobante == id_comprobante)
        .order_by(ComprobanteConcepto.orden_detalle, ComprobanteConcepto.id_comprobante_concepto)
    ).all()
    for orden, linea in enumerate(lineas, start=1):
        cantidad = linea.cantidad if linea.cantidad and linea.cantidad > 0 else Decimal("1")
        valor = linea.valor_unitario
        if valor is None:
            valor = (linea.importe or Decimal("0")) / cantidad
        db.add(
            BorradorConceptoDB(
                id_borrador=borrador.id_borrador,
                orden=orden,
                id_tipo_entregable=linea.id_tipo_entregable,
                descripcion=" ".join(linea.descripcion.split())[:2000] or "Sin descripción",
                cantidad=cantidad,
                unidad_medida=linea.unidad_medida if linea.unidad_medida in ("ZZ", "NIU") else "ZZ",
                valor_unitario=max(valor, Decimal("0")),
            )
        )
    for cuota in db.scalars(
        select(ComprobanteCuota)
        .where(ComprobanteCuota.id_comprobante == id_comprobante)
        .order_by(ComprobanteCuota.numero)
    ).all():
        db.add(
            BorradorCuotaDB(
                id_borrador=borrador.id_borrador,
                numero=cuota.numero,
                vencimiento=cuota.vencimiento,
                monto=cuota.monto,
            )
        )
    referencias = db.scalars(
        select(NotaCreditoReferencia).where(
            NotaCreditoReferencia.id_comprobante_nc == id_comprobante
        )
    ).all()
    for referencia in referencias:
        db.add(
            BorradorReferenciaDB(
                id_borrador=borrador.id_borrador,
                id_factura=referencia.id_comprobante_factura,
                monto_afectado=referencia.monto_afectado if len(referencias) > 1 else None,
            )
        )
    numero = numero_comprobante(comprobante.serie, comprobante.correlativo)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.BORRADOR,
        id_entidad=borrador.id_borrador,
        despues={
            "tipo": "FACTURA" if factura else "NOTA_CREDITO",
            "corrige": numero,
            "id_comprobante_corregido": id_comprobante,
            "motivo": motivo,
        },
    )
    db.commit()
    return borrador


# ----------------------------------------------------------------------------- listado


def estados_de_cobranza(db: Session, ids: Sequence[int]) -> dict[int, str]:
    """Estado de cobranza de las facturas indicadas (una sola consulta)."""
    if not ids:
        return {}
    return {c.factura.id_comprobante: c.saldo.estado.value for c in cobranzas(db, ids=ids)}
