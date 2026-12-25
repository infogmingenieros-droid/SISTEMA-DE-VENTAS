"""Proyectos, sus clientes y ámbito, contratos (con adendas) y documentos de contrato.

Reglas:
- Un proyecto tiene al menos un cliente. Un cliente solo se desvincula si no tiene
  comprobantes ni contratos en el proyecto.
- La línea de servicio asignada debe estar activa; el ámbito usa ubigeo INEI
  (departamento, provincia o distrito).
- Un contrato lo suscribe un cliente del proyecto. Las adendas y modificatorias dependen
  de un contrato PRINCIPAL del mismo cliente y proyecto, en su misma moneda, y heredan su
  consorcio (los datos del consorcio solo se registran en el principal).
- Ningún registro se borra: contratos y documentos se desactivan.
"""

from collections import defaultdict
from collections.abc import Sequence
from dataclasses import dataclass, field
from decimal import Decimal
from typing import Any

from sqlalchemy import and_, delete, func, or_, select
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, NoEncontrado, ReglaNegocio
from app.models.catalogo import LineaServicioDB
from app.models.comprobante import Comprobante
from app.models.contratante import Contratante
from app.models.notacredito import NotaCreditoReferencia
from app.models.proyecto import (
    Contrato,
    ContratoDocumento,
    Proyecto,
    ProyectoContratante,
    ProyectoUbicacion,
)
from app.models.referencia import UbigeoDB
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener

_PROYECTO_NO_ENCONTRADO = "Proyecto no encontrado."
_CONTRATO_NO_ENCONTRADO = "Contrato no encontrado."
_NIVELES = {2: "DEPARTAMENTO", 4: "PROVINCIA", 6: "DISTRITO"}


# ----------------------------------------------------------------------------- lectura


@dataclass(frozen=True)
class Ubicacion:
    codigo_ubigeo: str
    nivel: str
    departamento: str
    provincia: str | None
    distrito: str | None


@dataclass
class NodoContrato:
    contrato: Contrato
    documentos: list[ContratoDocumento]
    modificaciones: list["NodoContrato"] = field(default_factory=list)
    facturas: int = 0
    facturado_neto: Decimal = Decimal("0.00")

    @property
    def importe_vigente(self) -> Decimal | None:
        """Principal: monto original más las variaciones de sus adendas activas."""
        if self.contrato.tipo_contrato != "PRINCIPAL" or self.contrato.importe_total is None:
            return None
        return self.contrato.importe_total + sum(
            (
                m.contrato.variacion_importe
                for m in self.modificaciones
                if m.contrato.estado == "A" and m.contrato.variacion_importe is not None
            ),
            Decimal("0"),
        )

    @property
    def facturado_acumulado(self) -> Decimal | None:
        """Principal: lo facturado neto en el contrato y en sus adendas y modificatorias."""
        if self.contrato.tipo_contrato != "PRINCIPAL":
            return None
        return self.facturado_neto + sum(
            (m.facturado_neto for m in self.modificaciones), Decimal("0.00")
        )

    @property
    def saldo_por_facturar(self) -> Decimal | None:
        """Principal: monto vigente menos lo facturado; negativo si se facturó de más."""
        vigente, facturado = self.importe_vigente, self.facturado_acumulado
        if vigente is None or facturado is None:
            return None
        return vigente - facturado


@dataclass(frozen=True)
class ResumenProyecto:
    proyecto: Proyecto
    linea: LineaServicioDB | None
    clientes: list[Contratante]


@dataclass(frozen=True)
class DetalleProyecto(ResumenProyecto):
    ubicaciones: list[Ubicacion]
    contratos: list[NodoContrato]


def obtener_proyecto(db: Session, id_proyecto: int, *, bloquear: bool = False) -> Proyecto:
    return obtener(db, Proyecto, id_proyecto, _PROYECTO_NO_ENCONTRADO, bloquear=bloquear)


def _clientes(db: Session, id_proyecto: int) -> list[Contratante]:
    consulta = (
        select(Contratante)
        .join(ProyectoContratante, ProyectoContratante.id_contratante == Contratante.id_contratante)
        .where(ProyectoContratante.id_proyecto == id_proyecto)
        .order_by(Contratante.nombre_empresa)
    )
    return list(db.scalars(consulta).all())


def _resumen(db: Session, proyecto: Proyecto) -> ResumenProyecto:
    return _resumenes(db, [proyecto])[0]


def _resumenes(db: Session, proyectos: Sequence[Proyecto]) -> list[ResumenProyecto]:
    """Línea y clientes de varios proyectos con dos consultas, en el orden recibido."""
    if not proyectos:
        return []
    ids_linea = {p.id_linea_servicio for p in proyectos if p.id_linea_servicio is not None}
    lineas = (
        {
            linea.id_linea_servicio: linea
            for linea in db.scalars(
                select(LineaServicioDB).where(LineaServicioDB.id_linea_servicio.in_(ids_linea))
            )
        }
        if ids_linea
        else {}
    )
    clientes: dict[int, list[Contratante]] = defaultdict(list)
    filas = db.execute(
        select(ProyectoContratante.id_proyecto, Contratante)
        .join(Contratante, Contratante.id_contratante == ProyectoContratante.id_contratante)
        .where(ProyectoContratante.id_proyecto.in_({p.id_proyecto for p in proyectos}))
        .order_by(Contratante.nombre_empresa, Contratante.id_contratante)
    ).tuples()
    for id_proyecto, cliente in filas:
        clientes[id_proyecto].append(cliente)
    return [
        ResumenProyecto(
            proyecto=p,
            linea=lineas.get(p.id_linea_servicio) if p.id_linea_servicio is not None else None,
            clientes=clientes.get(p.id_proyecto, []),
        )
        for p in proyectos
    ]


def ubicaciones(db: Session, id_proyecto: int) -> list[Ubicacion]:
    codigos = db.scalars(
        select(ProyectoUbicacion.codigo_ubigeo)
        .where(ProyectoUbicacion.id_proyecto == id_proyecto)
        .order_by(ProyectoUbicacion.codigo_ubigeo)
    ).all()
    if not codigos:
        return []
    # Un solo recorrido del catálogo: para cada código, su primer ubigeo (el de menor código).
    filas = db.execute(
        select(UbigeoDB.codigo, UbigeoDB.departamento, UbigeoDB.provincia, UbigeoDB.distrito)
        .where(or_(*(UbigeoDB.codigo.like(f"{codigo}%") for codigo in codigos)))
        .order_by(UbigeoDB.codigo)
    ).all()
    resultado = []
    for codigo in codigos:
        fila = next((f for f in filas if f.codigo.startswith(codigo)), None)
        if fila is None:  # pragma: no cover - el trigger del ámbito lo impide
            raise NoEncontrado("Ubigeo no encontrado.")
        resultado.append(
            Ubicacion(
                codigo_ubigeo=codigo,
                nivel=_NIVELES[len(codigo)],
                departamento=fila.departamento or "",
                provincia=fila.provincia if len(codigo) >= 4 else None,
                distrito=fila.distrito if len(codigo) == 6 else None,
            )
        )
    return resultado


def _facturado_por_contrato(db: Session, ids: list[int]) -> dict[int, tuple[int, Decimal]]:
    """(facturas, total neto de notas de crédito) de cada contrato, en su moneda.

    Solo las facturas se vinculan a un contrato (lo exige la base); una nota de crédito
    llega al contrato por la factura que modifica.
    """
    en_su_moneda = (
        Comprobante.id_contrato_proyecto == Contrato.id_contrato,
        Comprobante.moneda == Contrato.moneda,
        Contrato.id_contrato.in_(ids),
    )
    totales = db.execute(
        select(
            Contrato.id_contrato,
            func.count(Comprobante.id_comprobante),
            func.coalesce(func.sum(Comprobante.total), 0),
        )
        .join(Comprobante, and_(*en_su_moneda))
        .group_by(Contrato.id_contrato)
    ).tuples()
    acreditado = dict(
        db.execute(
            select(Contrato.id_contrato, func.sum(NotaCreditoReferencia.monto_afectado))
            .join(Comprobante, and_(*en_su_moneda))
            .join(
                NotaCreditoReferencia,
                NotaCreditoReferencia.id_comprobante_factura == Comprobante.id_comprobante,
            )
            .group_by(Contrato.id_contrato)
        )
        .tuples()
        .all()
    )
    return {
        id_contrato: (
            int(cantidad),
            Decimal(total or 0) - Decimal(acreditado.get(id_contrato) or 0),
        )
        for id_contrato, cantidad, total in totales
    }


def contratos(db: Session, id_proyecto: int) -> list[NodoContrato]:
    """Contratos principales con sus adendas y modificatorias anidadas."""
    filas = db.scalars(
        select(Contrato).where(Contrato.id_proyecto == id_proyecto).order_by(Contrato.id_contrato)
    ).all()
    if not filas:
        return []
    documentos: dict[int, list[ContratoDocumento]] = {c.id_contrato: [] for c in filas}
    for documento in db.scalars(
        select(ContratoDocumento)
        .where(ContratoDocumento.id_contrato.in_(documentos))
        .order_by(ContratoDocumento.id_documento)
    ):
        documentos[documento.id_contrato].append(documento)

    facturado = _facturado_por_contrato(db, list(documentos))
    nodos = {
        c.id_contrato: NodoContrato(
            contrato=c,
            documentos=documentos[c.id_contrato],
            facturas=facturado.get(c.id_contrato, (0, Decimal("0.00")))[0],
            facturado_neto=facturado.get(c.id_contrato, (0, Decimal("0.00")))[1],
        )
        for c in filas
    }
    principales: list[NodoContrato] = []
    for nodo in nodos.values():
        padre = nodo.contrato.id_contrato_padre
        if padre is not None and padre in nodos:
            nodos[padre].modificaciones.append(nodo)
        else:
            principales.append(nodo)
    return principales


def detalle(db: Session, id_proyecto: int) -> DetalleProyecto:
    proyecto = obtener_proyecto(db, id_proyecto)
    base = _resumen(db, proyecto)
    return DetalleProyecto(
        proyecto=base.proyecto,
        linea=base.linea,
        clientes=base.clientes,
        ubicaciones=ubicaciones(db, id_proyecto),
        contratos=contratos(db, id_proyecto),
    )


def listar(
    db: Session,
    *,
    texto: str | None,
    id_contratante: int | None,
    id_linea_servicio: int | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[ResumenProyecto], int]:
    consulta = select(Proyecto)
    if texto:
        consulta = consulta.where(Proyecto.nombre.like(f"%{texto.strip()}%"))
    if id_contratante is not None:
        consulta = consulta.where(
            Proyecto.id_proyecto.in_(
                select(ProyectoContratante.id_proyecto).where(
                    ProyectoContratante.id_contratante == id_contratante
                )
            )
        )
    if id_linea_servicio is not None:
        consulta = consulta.where(Proyecto.id_linea_servicio == id_linea_servicio)
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    proyectos = db.scalars(
        consulta.order_by(Proyecto.nombre, Proyecto.id_proyecto)
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return _resumenes(db, proyectos), int(total or 0)


# ----------------------------------------------------------------------------- validaciones


def _validar_linea(db: Session, id_linea: int | None) -> None:
    if id_linea is None:
        return
    linea = db.get(LineaServicioDB, id_linea)
    if linea is None or not linea.activo:
        raise ReglaNegocio(
            "La línea de servicio no existe o está inactiva.", codigo="LINEA_SERVICIO_INVALIDA"
        )


def _validar_cliente_activo(db: Session, id_cliente: int) -> Contratante:
    cliente = db.get(Contratante, id_cliente)
    if cliente is None:
        raise ReglaNegocio(f"El cliente {id_cliente} no existe.", codigo="CLIENTE_INEXISTENTE")
    if not cliente.activo:
        raise ReglaNegocio(f"El cliente {id_cliente} está inactivo.", codigo="CLIENTE_INACTIVO")
    return cliente


def _normalizar_ubicaciones(codigos: list[str]) -> list[str]:
    return sorted(set(codigos))


def _escribir_ubicaciones(db: Session, id_proyecto: int, codigos: list[str]) -> None:
    db.execute(delete(ProyectoUbicacion).where(ProyectoUbicacion.id_proyecto == id_proyecto))
    for codigo in codigos:
        db.add(ProyectoUbicacion(id_proyecto=id_proyecto, codigo_ubigeo=codigo))
    db.flush()  # el trigger valida cada código contra el ubigeo del INEI


def _codigos_ubicacion(db: Session, id_proyecto: int) -> list[str]:
    return list(
        db.scalars(
            select(ProyectoUbicacion.codigo_ubigeo)
            .where(ProyectoUbicacion.id_proyecto == id_proyecto)
            .order_by(ProyectoUbicacion.codigo_ubigeo)
        ).all()
    )


def _foto(proyecto: Proyecto) -> dict[str, Any]:
    return {"nombre": proyecto.nombre, "id_linea_servicio": proyecto.id_linea_servicio}


# ----------------------------------------------------------------------------- proyectos


def crear(
    db: Session,
    actor: Actor,
    *,
    nombre: str,
    id_linea_servicio: int | None,
    clientes: list[int],
    codigos_ubicacion: list[str],
) -> Proyecto:
    _validar_linea(db, id_linea_servicio)
    ids_clientes = sorted(set(clientes))
    for id_cliente in ids_clientes:
        _validar_cliente_activo(db, id_cliente)

    proyecto = Proyecto(nombre=" ".join(nombre.split()), id_linea_servicio=id_linea_servicio)
    db.add(proyecto)
    db.flush()
    for id_cliente in ids_clientes:
        db.add(ProyectoContratante(id_proyecto=proyecto.id_proyecto, id_contratante=id_cliente))
    codigos = _normalizar_ubicaciones(codigos_ubicacion)
    _escribir_ubicaciones(db, proyecto.id_proyecto, codigos)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.PROYECTO,
        id_entidad=proyecto.id_proyecto,
        despues={**_foto(proyecto), "clientes": ids_clientes, "ubicaciones": codigos},
    )
    db.commit()
    return proyecto


def actualizar(db: Session, actor: Actor, id_proyecto: int, cambios: dict[str, Any]) -> Proyecto:
    proyecto = obtener_proyecto(db, id_proyecto, bloquear=True)
    cambios = dict(cambios)
    nuevas_ubicaciones = cambios.pop("ubicaciones", None)

    if "nombre" in cambios:
        cambios["nombre"] = " ".join(cambios["nombre"].split())
    if cambios.get("id_linea_servicio") is not None:
        _validar_linea(db, cambios["id_linea_servicio"])
    antes, despues = aplicar_cambios(proyecto, cambios)

    if nuevas_ubicaciones is not None:
        actuales = _codigos_ubicacion(db, id_proyecto)
        codigos = _normalizar_ubicaciones(nuevas_ubicaciones)
        if codigos != actuales:
            _escribir_ubicaciones(db, id_proyecto, codigos)
            antes["ubicaciones"], despues["ubicaciones"] = actuales, codigos

    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.PROYECTO,
            id_entidad=id_proyecto,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return proyecto


def _relacion(db: Session, id_proyecto: int, id_cliente: int) -> ProyectoContratante | None:
    return db.scalars(
        select(ProyectoContratante).where(
            ProyectoContratante.id_proyecto == id_proyecto,
            ProyectoContratante.id_contratante == id_cliente,
        )
    ).first()


def asociar_cliente(db: Session, actor: Actor, id_proyecto: int, id_cliente: int) -> None:
    obtener_proyecto(db, id_proyecto, bloquear=True)
    _validar_cliente_activo(db, id_cliente)
    if _relacion(db, id_proyecto, id_cliente) is not None:
        raise Conflicto("El cliente ya está asociado al proyecto.", codigo="CLIENTE_YA_ASOCIADO")
    db.add(ProyectoContratante(id_proyecto=id_proyecto, id_contratante=id_cliente))
    registrar(
        db,
        actor,
        accion=Accion.ASOCIAR,
        entidad=Entidad.PROYECTO,
        id_entidad=id_proyecto,
        despues={"id_cliente": id_cliente},
    )
    db.commit()


def desasociar_cliente(db: Session, actor: Actor, id_proyecto: int, id_cliente: int) -> None:
    obtener_proyecto(db, id_proyecto, bloquear=True)
    relacion = _relacion(db, id_proyecto, id_cliente)
    if relacion is None:
        raise NoEncontrado("El cliente no está asociado al proyecto.")
    comprobantes = db.scalar(
        select(func.count()).where(
            Comprobante.id_proyecto == id_proyecto, Comprobante.id_contratante == id_cliente
        )
    )
    contratos_del_cliente = db.scalar(
        select(func.count()).where(
            Contrato.id_proyecto == id_proyecto, Contrato.id_contratante == id_cliente
        )
    )
    con_documentos = bool(comprobantes) or bool(contratos_del_cliente)
    if con_documentos:
        raise ReglaNegocio(
            "El cliente tiene comprobantes o contratos en el proyecto y no puede desvincularse.",
            codigo="RELACION_EN_USO",
        )
    if len(_clientes(db, id_proyecto)) <= 1:
        raise ReglaNegocio(
            "El proyecto debe tener al menos un cliente.", codigo="PROYECTO_SIN_CLIENTES"
        )
    db.delete(relacion)
    registrar(
        db,
        actor,
        accion=Accion.DESASOCIAR,
        entidad=Entidad.PROYECTO,
        id_entidad=id_proyecto,
        antes={"id_cliente": id_cliente},
    )
    db.commit()


# ----------------------------------------------------------------------------- contratos


def obtener_contrato(db: Session, id_contrato: int, *, bloquear: bool = False) -> Contrato:
    return obtener(db, Contrato, id_contrato, _CONTRATO_NO_ENCONTRADO, bloquear=bloquear)


def nodo_contrato(db: Session, id_contrato: int) -> NodoContrato:
    contrato = obtener_contrato(db, id_contrato)
    for nodo in contratos(db, contrato.id_proyecto):
        if nodo.contrato.id_contrato == id_contrato:
            return nodo
        for hijo in nodo.modificaciones:
            if hijo.contrato.id_contrato == id_contrato:
                return hijo
    raise NoEncontrado(_CONTRATO_NO_ENCONTRADO)  # pragma: no cover - inconsistencia imposible


def _foto_contrato(contrato: Contrato) -> dict[str, Any]:
    campos = (
        "numero_documento",
        "objeto",
        "fecha_suscripcion",
        "fecha_inicio",
        "fecha_fin",
        "importe_total",
        "variacion_importe",
        "moneda",
        "nombre_consorcio",
        "porcentaje_participacion",
        "observacion",
        "estado",
    )
    return {campo: getattr(contrato, campo) for campo in campos}


def _asegurar_numero_libre(
    db: Session, contrato_base: dict[str, Any], *, excepto: int | None = None
) -> None:
    if contrato_base["numero_documento"] is None:
        return  # sin número (p. ej., contratos históricos): nada que duplicar
    consulta = select(Contrato.id_contrato).where(
        Contrato.id_proyecto == contrato_base["id_proyecto"],
        Contrato.id_contratante == contrato_base["id_contratante"],
        Contrato.numero_documento == contrato_base["numero_documento"],
    )
    if excepto is not None:
        consulta = consulta.where(Contrato.id_contrato != excepto)
    if db.scalar(consulta) is not None:
        raise Conflicto(
            "Ya existe un contrato con ese número para el cliente en el proyecto.",
            codigo="CONTRATO_DUPLICADO",
        )


def _validar_fechas(inicio: Any, fin: Any, suscripcion: Any) -> None:
    if inicio is not None and fin is not None and fin < inicio:
        raise ReglaNegocio(
            "La fecha de fin no puede ser anterior a la de inicio.", codigo="FECHAS_INVALIDAS"
        )
    if suscripcion is not None and fin is not None and suscripcion > fin:
        raise ReglaNegocio(
            "La fecha de suscripción no puede ser posterior a la de fin.",
            codigo="FECHAS_INVALIDAS",
        )


def _validar_importes(tipo: str, importe_total: object, variacion: object) -> None:
    if tipo == "PRINCIPAL" and variacion is not None:
        raise ReglaNegocio(
            "Un contrato principal registra su importe total, no una variación.",
            codigo="VARIACION_EN_PRINCIPAL",
        )
    if tipo != "PRINCIPAL" and importe_total is not None:
        raise ReglaNegocio(
            "Una adenda o modificatoria registra la variación del monto (positiva o negativa), "
            "no un importe total.",
            codigo="IMPORTE_EN_ADENDA",
        )


def _validar_monto_vigente(db: Session, id_principal: int) -> None:
    """Las reducciones no pueden dejar el contrato con un monto vigente negativo."""
    principal = db.get(Contrato, id_principal)
    if principal is None or principal.importe_total is None:
        return
    variaciones = db.scalar(
        select(func.coalesce(func.sum(Contrato.variacion_importe), 0)).where(
            Contrato.id_contrato_padre == id_principal, Contrato.estado == "A"
        )
    )
    if principal.importe_total + Decimal(variaciones or 0) < 0:
        raise ReglaNegocio(
            "Las reducciones dejarían el contrato con un monto vigente negativo.",
            codigo="MONTO_VIGENTE_NEGATIVO",
        )


def _validar_consorcio(tipo: str, nombre: str | None, porcentaje: object) -> None:
    if (nombre is None) != (porcentaje is None):
        raise ReglaNegocio(
            "Indique el nombre del consorcio y el porcentaje de participación, o ninguno.",
            codigo="CONSORCIO_INCOMPLETO",
        )
    if tipo != "PRINCIPAL" and nombre is not None:
        raise ReglaNegocio(
            "Los datos del consorcio se registran solo en el contrato principal; las adendas "
            "los heredan.",
            codigo="CONSORCIO_EN_ADENDA",
        )


def crear_contrato(db: Session, actor: Actor, id_proyecto: int, datos: dict[str, Any]) -> Contrato:
    obtener_proyecto(db, id_proyecto, bloquear=True)
    id_cliente = datos["id_contratante"]
    if _relacion(db, id_proyecto, id_cliente) is None:
        raise ReglaNegocio("El cliente no está asociado al proyecto.", codigo="CLIENTE_NO_ASOCIADO")
    tipo = datos["tipo_contrato"]
    padre_id = datos.get("id_contrato_padre")
    if tipo == "PRINCIPAL":
        if padre_id is not None:
            raise ReglaNegocio(
                "Un contrato principal no tiene contrato padre.", codigo="PADRE_NO_PERMITIDO"
            )
    else:
        if padre_id is None:
            raise ReglaNegocio(
                "Una adenda o modificatoria debe indicar su contrato principal.",
                codigo="PADRE_REQUERIDO",
            )
        padre = db.get(Contrato, padre_id)
        if (
            padre is None
            or padre.id_proyecto != id_proyecto
            or padre.id_contratante != id_cliente
            or padre.tipo_contrato != "PRINCIPAL"
        ):
            raise ReglaNegocio(
                "El contrato padre debe ser un contrato PRINCIPAL del mismo cliente y proyecto.",
                codigo="PADRE_INVALIDO",
            )
        if datos["moneda"] != padre.moneda:
            raise ReglaNegocio(
                "La adenda debe estar en la misma moneda que el contrato principal.",
                codigo="MONEDA_DISTINTA",
            )
    _validar_consorcio(tipo, datos.get("nombre_consorcio"), datos.get("porcentaje_participacion"))
    _validar_importes(tipo, datos.get("importe_total"), datos.get("variacion_importe"))
    _validar_fechas(
        datos.get("fecha_inicio"), datos.get("fecha_fin"), datos.get("fecha_suscripcion")
    )
    base = {**datos, "id_proyecto": id_proyecto}
    _asegurar_numero_libre(db, base)

    contrato = Contrato(
        id_proyecto=id_proyecto,
        id_contratante=id_cliente,
        tipo_contrato=tipo,
        id_contrato_padre=padre_id,
        numero_documento=datos.get("numero_documento"),
        objeto=datos.get("objeto"),
        fecha_suscripcion=datos.get("fecha_suscripcion"),
        fecha_inicio=datos.get("fecha_inicio"),
        fecha_fin=datos.get("fecha_fin"),
        importe_total=datos.get("importe_total"),
        variacion_importe=datos.get("variacion_importe"),
        moneda=datos["moneda"],
        nombre_consorcio=datos.get("nombre_consorcio"),
        porcentaje_participacion=datos.get("porcentaje_participacion"),
        observacion=datos.get("observacion"),
        estado="A",
    )
    db.add(contrato)
    db.flush()
    if padre_id is not None:
        _validar_monto_vigente(db, padre_id)
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.CONTRATO,
        id_entidad=contrato.id_contrato,
        despues={
            "id_proyecto": id_proyecto,
            "id_cliente": id_cliente,
            "tipo_contrato": tipo,
            "id_contrato_padre": padre_id,
            **_foto_contrato(contrato),
        },
    )
    db.commit()
    return contrato


def actualizar_contrato(
    db: Session, actor: Actor, id_contrato: int, cambios: dict[str, Any]
) -> Contrato:
    contrato = obtener_contrato(db, id_contrato, bloquear=True)
    cambios = dict(cambios)
    if "activo" in cambios:
        cambios["estado"] = "A" if cambios.pop("activo") else "I"

    if "moneda" in cambios and cambios["moneda"] != contrato.moneda:
        tiene_modificaciones = db.scalar(
            select(func.count()).where(Contrato.id_contrato_padre == id_contrato)
        )
        tiene_comprobantes = db.scalar(
            select(func.count()).where(Comprobante.id_contrato_proyecto == id_contrato)
        )
        if contrato.tipo_contrato != "PRINCIPAL" or tiene_modificaciones or tiene_comprobantes:
            raise ReglaNegocio(
                "La moneda solo puede cambiarse en un contrato principal sin adendas ni "
                "comprobantes.",
                codigo="MONEDA_INMUTABLE",
            )
    _validar_consorcio(
        contrato.tipo_contrato,
        cambios.get("nombre_consorcio", contrato.nombre_consorcio),
        cambios.get("porcentaje_participacion", contrato.porcentaje_participacion),
    )
    _validar_fechas(
        cambios.get("fecha_inicio", contrato.fecha_inicio),
        cambios.get("fecha_fin", contrato.fecha_fin),
        cambios.get("fecha_suscripcion", contrato.fecha_suscripcion),
    )
    if "numero_documento" in cambios:
        _asegurar_numero_libre(
            db,
            {
                "id_proyecto": contrato.id_proyecto,
                "id_contratante": contrato.id_contratante,
                "numero_documento": cambios["numero_documento"],
            },
            excepto=id_contrato,
        )

    _validar_importes(
        contrato.tipo_contrato,
        cambios.get("importe_total", contrato.importe_total),
        cambios.get("variacion_importe", contrato.variacion_importe),
    )
    antes, despues = aplicar_cambios(contrato, cambios)
    db.flush()
    _validar_monto_vigente(db, contrato.id_contrato_padre or contrato.id_contrato)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.CONTRATO,
            id_entidad=id_contrato,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return contrato


# ----------------------------------------------------------------------------- documentos


def _validar_contenido_documento(valores: dict[str, Any]) -> None:
    if all(
        valores.get(campo) is None
        for campo in ("numero_documento", "fecha_documento", "hipervinculo", "observacion")
    ):
        raise ReglaNegocio(
            "Indique al menos el número, la fecha, el enlace o una observación del documento.",
            codigo="DOCUMENTO_VACIO",
        )


def agregar_documento(
    db: Session, actor: Actor, id_contrato: int, datos: dict[str, Any]
) -> ContratoDocumento:
    obtener_contrato(db, id_contrato, bloquear=True)
    _validar_contenido_documento(datos)
    documento = ContratoDocumento(id_contrato=id_contrato, estado="A", **datos)
    db.add(documento)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.DOCUMENTO_CONTRATO,
        id_entidad=documento.id_documento,
        despues={"id_contrato": id_contrato, **datos},
    )
    db.commit()
    return documento


def actualizar_documento(
    db: Session, actor: Actor, id_contrato: int, id_documento: int, cambios: dict[str, Any]
) -> ContratoDocumento:
    documento = db.get(ContratoDocumento, id_documento, with_for_update=True)
    if documento is None or documento.id_contrato != id_contrato:
        raise NoEncontrado("Documento no encontrado en el contrato.")
    cambios = dict(cambios)
    if "activo" in cambios:
        cambios["estado"] = "A" if cambios.pop("activo") else "I"
    campos = ("numero_documento", "fecha_documento", "hipervinculo", "observacion")
    _validar_contenido_documento({c: cambios.get(c, getattr(documento, c)) for c in campos})

    antes, despues = aplicar_cambios(documento, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.DOCUMENTO_CONTRATO,
            id_entidad=id_documento,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return documento
