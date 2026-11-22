"""Clientes (contratantes) y direcciones: consulta, alta y edición auditadas.

Reglas:
- El documento (tipo y número) se valida según el catálogo SUNAT 06; el RUC, con su
  dígito verificador. No puede repetirse.
- Una vez que el cliente tiene comprobantes, su documento no se modifica.
- Un cliente o una dirección no se borran: se desactivan.
- Cada cliente tiene a lo sumo una dirección principal, que debe estar activa.
- El texto de una dirección que figura en comprobantes no se modifica (el comprobante
  debe seguir mostrando la dirección con que se emitió): se registra una nueva.
"""

from dataclasses import dataclass
from typing import Any

from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.core.errores import Conflicto, ReglaNegocio
from app.dominio.documentos import TipoDocumento, normalizar_documento
from app.models.comprobante import Comprobante
from app.models.contratante import Contratante, ContratanteDireccion
from app.models.proyecto import ProyectoContratante
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener

_NO_ENCONTRADO = "Cliente no encontrado."


def _normalizar_nombre(nombre: str) -> str:
    return " ".join(nombre.split()).upper()


def _foto(cliente: Contratante) -> dict[str, Any]:
    return {
        "nombre_empresa": cliente.nombre_empresa,
        "tipo_documento": cliente.tipo_documento,
        "nro_documento": cliente.nro_documento,
        "activo": cliente.activo,
    }


# ----------------------------------------------------------------------------- consultas


def obtener_cliente(db: Session, id_cliente: int, *, bloquear: bool = False) -> Contratante:
    return obtener(db, Contratante, id_cliente, _NO_ENCONTRADO, bloquear=bloquear)


def listar(
    db: Session,
    *,
    texto: str | None,
    numero_documento: str | None,
    activo: bool | None,
    limite: int,
    desplazamiento: int,
) -> tuple[list[Contratante], int]:
    consulta = select(Contratante)
    if texto:
        patron = f"%{texto.strip()}%"
        consulta = consulta.where(
            or_(Contratante.nombre_empresa.like(patron), Contratante.nro_documento.like(patron))
        )
    if numero_documento:
        consulta = consulta.where(Contratante.nro_documento == numero_documento.strip())
    if activo is not None:
        consulta = consulta.where(Contratante.activo.is_(activo))
    total = db.scalar(select(func.count()).select_from(consulta.subquery()))
    clientes = db.scalars(
        consulta.order_by(Contratante.nombre_empresa, Contratante.id_contratante)
        .limit(limite)
        .offset(desplazamiento)
    ).all()
    return list(clientes), int(total or 0)


def direcciones(db: Session, id_cliente: int) -> list[ContratanteDireccion]:
    consulta = (
        select(ContratanteDireccion)
        .where(ContratanteDireccion.id_contratante == id_cliente)
        .order_by(
            ContratanteDireccion.es_principal.desc(),
            ContratanteDireccion.activa.desc(),
            ContratanteDireccion.id_direccion,
        )
    )
    return list(db.scalars(consulta).all())


def total_comprobantes(db: Session, id_cliente: int) -> int:
    consulta = select(func.count()).where(Comprobante.id_contratante == id_cliente)
    return int(db.scalar(consulta) or 0)


def total_proyectos(db: Session, id_cliente: int) -> int:
    consulta = select(func.count()).where(ProyectoContratante.id_contratante == id_cliente)
    return int(db.scalar(consulta) or 0)


@dataclass(frozen=True)
class DetalleCliente:
    cliente: Contratante
    direcciones: list[ContratanteDireccion]
    total_proyectos: int
    total_comprobantes: int


def detalle(db: Session, id_cliente: int) -> DetalleCliente:
    cliente = obtener_cliente(db, id_cliente)
    return DetalleCliente(
        cliente=cliente,
        direcciones=direcciones(db, id_cliente),
        total_proyectos=total_proyectos(db, id_cliente),
        total_comprobantes=total_comprobantes(db, id_cliente),
    )


# ----------------------------------------------------------------------------- clientes


def _asegurar_documento_libre(
    db: Session, tipo: str, numero: str, *, excepto: int | None = None
) -> None:
    consulta = select(Contratante.id_contratante).where(
        Contratante.tipo_documento == tipo, Contratante.nro_documento == numero
    )
    if excepto is not None:
        consulta = consulta.where(Contratante.id_contratante != excepto)
    if db.scalar(consulta) is not None:
        raise Conflicto(
            "Ya existe un cliente con ese tipo y número de documento.", codigo="CLIENTE_DUPLICADO"
        )


def crear(
    db: Session,
    actor: Actor,
    *,
    nombre_empresa: str,
    tipo_documento: TipoDocumento,
    nro_documento: str,
    direccion: str | None,
) -> Contratante:
    numero = normalizar_documento(tipo_documento, nro_documento)
    _asegurar_documento_libre(db, tipo_documento.value, numero)
    cliente = Contratante(
        nombre_empresa=_normalizar_nombre(nombre_empresa),
        tipo_documento=tipo_documento.value,
        nro_documento=numero,
        activo=True,
    )
    db.add(cliente)
    db.flush()
    despues = _foto(cliente)
    if direccion:
        fila = ContratanteDireccion(
            id_contratante=cliente.id_contratante,
            direccion=" ".join(direccion.split()),
            es_principal=True,
            activa=True,
        )
        db.add(fila)
        db.flush()
        despues["direccion_principal"] = fila.direccion
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.CLIENTE,
        id_entidad=cliente.id_contratante,
        despues=despues,
    )
    db.commit()
    return cliente


def actualizar(db: Session, actor: Actor, id_cliente: int, cambios: dict[str, Any]) -> Contratante:
    cliente = obtener_cliente(db, id_cliente, bloquear=True)
    cambios = dict(cambios)

    if "nombre_empresa" in cambios:
        cambios["nombre_empresa"] = _normalizar_nombre(cambios["nombre_empresa"])
    if "tipo_documento" in cambios or "nro_documento" in cambios:
        tipo = TipoDocumento(cambios.get("tipo_documento", cliente.tipo_documento))
        numero = normalizar_documento(tipo, cambios.get("nro_documento", cliente.nro_documento))
        if (tipo.value, numero) != (cliente.tipo_documento, cliente.nro_documento):
            if total_comprobantes(db, id_cliente) > 0:
                raise ReglaNegocio(
                    "El documento no puede cambiarse: el cliente ya tiene comprobantes.",
                    codigo="DOCUMENTO_CON_COMPROBANTES",
                )
            _asegurar_documento_libre(db, tipo.value, numero, excepto=id_cliente)
        cambios["tipo_documento"] = tipo.value
        cambios["nro_documento"] = numero

    antes, despues = aplicar_cambios(cliente, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.CLIENTE,
            id_entidad=id_cliente,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return cliente


# ----------------------------------------------------------------------------- direcciones


def _obtener_direccion(
    db: Session, id_cliente: int, id_direccion: int, *, bloquear: bool = False
) -> ContratanteDireccion:
    fila = db.get(ContratanteDireccion, id_direccion, with_for_update=bloquear)
    if fila is None or fila.id_contratante != id_cliente:
        raise ReglaNegocio("La dirección no pertenece al cliente.", codigo="DIRECCION_AJENA")
    return fila


def _asegurar_texto_libre(
    db: Session, id_cliente: int, texto: str, *, excepto: int | None = None
) -> None:
    consulta = select(ContratanteDireccion.id_direccion).where(
        ContratanteDireccion.id_contratante == id_cliente, ContratanteDireccion.direccion == texto
    )
    if excepto is not None:
        consulta = consulta.where(ContratanteDireccion.id_direccion != excepto)
    if db.scalar(consulta) is not None:
        raise Conflicto(
            "El cliente ya tiene registrada esa dirección.", codigo="DIRECCION_DUPLICADA"
        )


def _quitar_principal(db: Session, id_cliente: int) -> None:
    # Primero se libera la principal anterior: el índice único no admite dos a la vez.
    db.execute(
        update(ContratanteDireccion)
        .where(
            ContratanteDireccion.id_contratante == id_cliente,
            ContratanteDireccion.es_principal.is_(True),
        )
        .values(es_principal=False),
        execution_options={"synchronize_session": "fetch"},
    )


def agregar_direccion(
    db: Session, actor: Actor, id_cliente: int, *, direccion: str, es_principal: bool
) -> ContratanteDireccion:
    obtener_cliente(db, id_cliente, bloquear=True)
    texto = " ".join(direccion.split())
    _asegurar_texto_libre(db, id_cliente, texto)
    if es_principal:
        _quitar_principal(db, id_cliente)
    fila = ContratanteDireccion(
        id_contratante=id_cliente, direccion=texto, es_principal=es_principal, activa=True
    )
    db.add(fila)
    db.flush()
    registrar(
        db,
        actor,
        accion=Accion.CREAR,
        entidad=Entidad.DIRECCION,
        id_entidad=fila.id_direccion,
        despues={"id_cliente": id_cliente, "direccion": texto, "es_principal": es_principal},
    )
    db.commit()
    return fila


def actualizar_direccion(
    db: Session, actor: Actor, id_cliente: int, id_direccion: int, cambios: dict[str, Any]
) -> ContratanteDireccion:
    obtener_cliente(db, id_cliente, bloquear=True)
    fila = _obtener_direccion(db, id_cliente, id_direccion, bloquear=True)
    cambios = dict(cambios)

    if "direccion" in cambios:
        texto = " ".join(cambios["direccion"].split())
        if texto != fila.direccion:
            en_uso = db.scalar(
                select(func.count()).where(
                    Comprobante.id_contratante == id_cliente,
                    Comprobante.id_direccion == id_direccion,
                )
            )
            if en_uso:
                raise ReglaNegocio(
                    "La dirección figura en comprobantes y no puede modificarse: registre una "
                    "dirección nueva y desactive esta.",
                    codigo="DIRECCION_EN_USO",
                )
            _asegurar_texto_libre(db, id_cliente, texto, excepto=id_direccion)
        cambios["direccion"] = texto

    sera_principal = cambios.get("es_principal", fila.es_principal)
    sera_activa = cambios.get("activa", fila.activa)
    if sera_principal and not sera_activa:
        raise ReglaNegocio(
            "La dirección principal debe estar activa: asigne otra principal antes de "
            "desactivarla.",
            codigo="PRINCIPAL_INACTIVA",
        )
    if cambios.get("es_principal") and not fila.es_principal:
        _quitar_principal(db, id_cliente)
        db.refresh(fila)

    antes, despues = aplicar_cambios(fila, cambios)
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.DIRECCION,
            id_entidad=id_direccion,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return fila
