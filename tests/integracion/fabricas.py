"""Fábricas de datos de prueba.

Insertan registros mínimos y válidos respetando las mismas restricciones (FK, CHECK y
triggers) de la base real. Todo se revierte al final de cada prueba.
"""

from collections.abc import Sequence
from datetime import date
from decimal import Decimal
from itertools import count

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.services import usuarios
from app.services.auditoria import Actor

_secuencia = count(1)


def _siguiente() -> int:
    return next(_secuencia)


def _insertar(db: Session, sql: str, **parametros: object) -> int:
    resultado = db.execute(text(sql), parametros)
    return int(resultado.lastrowid)  # type: ignore[attr-defined]


def crear_cliente(db: Session, *, nombre: str | None = None, ruc: str | None = None) -> int:
    n = _siguiente()
    return _insertar(
        db,
        "INSERT INTO contratantes (NombreEmpresa, Tipo, NroDocumento) VALUES (:n, 'RUC', :r)",
        n=nombre or f"CLIENTE PRUEBA {n} S.A.C.",
        r=ruc or f"20{n:09d}",
    )


def crear_direccion(
    db: Session, id_cliente: int, *, direccion: str | None = None, principal: bool = False
) -> int:
    return _insertar(
        db,
        "INSERT INTO contratantedirecciones (IdContratante, Direccion, EsPrincipal) "
        "VALUES (:c, :d, :p)",
        c=id_cliente,
        d=direccion or f"AV. PRUEBA {_siguiente()} - LIMA",
        p=principal,
    )


def crear_proyecto(db: Session, id_cliente: int, *, nombre: str | None = None) -> int:
    id_proyecto = _insertar(
        db,
        "INSERT INTO proyectos (Nombre, Servicio) VALUES (:n, 'PAC')",
        n=nombre or f"PROYECTO PRUEBA {_siguiente()}",
    )
    db.execute(
        text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
        {"p": id_proyecto, "c": id_cliente},
    )
    return id_proyecto


def crear_comprobante(
    db: Session,
    *,
    id_cliente: int,
    codigo_sunat: str = "01",
    id_proyecto: int | None = None,
    id_direccion: int | None = None,
    serie: str = "E001",
    correlativo: str | None = None,
    fecha: date = date(2026, 1, 15),
    valor_venta: Decimal = Decimal("1000.00"),
    moneda: str = "PEN",
) -> int:
    return _insertar(
        db,
        """
        INSERT INTO comprobantespago
            (IdEmpresaEmisora, IdContratante, IdDireccion, IdProyecto, IdTipoComprobante,
             Serie, Correlativo, FechaEmision, ValorVenta, Moneda, HipervinculoComprobante)
        VALUES
            (1, :cliente, :direccion, :proyecto,
             (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = :tipo),
             :serie, :correlativo, :fecha, :valor, :moneda, 'https://ejemplo.invalid/cpe.pdf')
        """,
        cliente=id_cliente,
        direccion=id_direccion,
        proyecto=id_proyecto,
        tipo=codigo_sunat,
        serie=serie,
        correlativo=correlativo or str(_siguiente()),
        fecha=fecha,
        valor=valor_venta,
        moneda=moneda,
    )


def agregar_concepto(
    db: Session,
    id_comprobante: int,
    *,
    orden: int,
    descripcion: str = "SERVICIO DE PRUEBA",
    cantidad: Decimal = Decimal("1"),
    valor_unitario: Decimal = Decimal("1000.00"),
    clasificacion: str | None = "PAC",
) -> int:
    return _insertar(
        db,
        """
        INSERT INTO comprobanteconceptos
            (IdComprobante, OrdenDetalle, ClasificacionServicio, Descripcion,
             Cantidad, UnidadMedida, ValorUnitario)
        VALUES (:c, :o, :cl, :d, :q, 'ZZ', :v)
        """,
        c=id_comprobante,
        o=orden,
        cl=clasificacion,
        d=descripcion,
        q=cantidad,
        v=valor_unitario,
    )


def crear_nota_credito(
    db: Session,
    *,
    id_nc: int,
    id_factura: int,
    tipo_afectacion: str = "ANULACION",
    motivo: str = "ANULACION DE LA OPERACION",
) -> None:
    db.execute(
        text(
            "INSERT INTO notascredito "
            "(IdComprobanteNC, IdComprobanteReferencia, TipoAfectacion, AfectaSaldo, Motivo) "
            "VALUES (:nc, :f, :t, 1, :m)"
        ),
        {"nc": id_nc, "f": id_factura, "t": tipo_afectacion, "m": motivo},
    )


def crear_detraccion(
    db: Session,
    id_comprobante: int,
    *,
    estado: str = "REGISTRADA",
    monto: Decimal | None = Decimal("142.00"),
    porcentaje: Decimal | None = Decimal("12.00"),
) -> int:
    registrada = estado == "REGISTRADA"
    return _insertar(
        db,
        """
        INSERT INTO detracciones
            (IdComprobante, NumeroConstancia, MontoDetraccion, FechaDetraccion,
             PorcentajeDetraccion, Estado)
        VALUES (:c, :n, :m, :f, :p, :e)
        """,
        c=id_comprobante,
        n=f"CONST-{_siguiente()}" if registrada else None,
        m=monto if estado in ("REGISTRADA", "PENDIENTE", "NO_UBICADA") else None,
        f=date(2026, 1, 16) if registrada else None,
        p=porcentaje if estado in ("REGISTRADA", "PENDIENTE", "NO_UBICADA") else None,
        e=estado,
    )


# ----------------------------------------------------------------------------- identidad

CLAVE_PRUEBAS = "Clave-Prueba-Segura-2026"  # solo existe en la base de pruebas
_ACTOR_PRUEBAS = Actor(id_usuario=None, usuario="pruebas")


def crear_usuario(
    db: Session,
    *,
    roles: Sequence[str] = ("VENTAS",),
    permisos: Sequence[str] = (),
    debe_cambiar_clave: bool = False,
    activo: bool = True,
    clave: str = CLAVE_PRUEBAS,
) -> tuple[int, str]:
    """Crea un usuario del sistema de ventas. Devuelve (id, nombre de usuario)."""
    n = _siguiente()
    nombre = f"usuario{n}"
    creado = usuarios.crear(
        db,
        _ACTOR_PRUEBAS,
        usuarios.DatosNuevoUsuario(
            usuario=nombre,
            correo=f"{nombre}@pruebas.local",
            nombre_completo=f"Usuario de Prueba {n}",
            clave_temporal=clave,
            roles=list(roles),
            permisos=list(permisos),
        ),
        debe_cambiar_clave=debe_cambiar_clave,
    )
    if not activo:
        creado.activo = False
        db.commit()
    return creado.id_usuario, nombre
