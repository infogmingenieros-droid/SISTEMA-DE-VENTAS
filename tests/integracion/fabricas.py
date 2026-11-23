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

from app.dominio.documentos import digito_verificador_ruc
from app.services import usuarios
from app.services.auditoria import Actor

_secuencia = count(1)


def _siguiente() -> int:
    return next(_secuencia)


def _insertar(db: Session, sql: str, **parametros: object) -> int:
    resultado = db.execute(text(sql), parametros)
    return int(resultado.lastrowid)  # type: ignore[attr-defined]


def ruc_valido(n: int | None = None, *, prefijo: str = "20") -> str:
    """RUC con dígito verificador válido (único por prueba si no se indica `n`)."""
    base = f"{prefijo}{(n if n is not None else _siguiente()) % 10**8:08d}"
    return base + str(digito_verificador_ruc(base))


def crear_cliente(
    db: Session, *, nombre: str | None = None, ruc: str | None = None, activo: bool = True
) -> int:
    n = _siguiente()
    return _insertar(
        db,
        "INSERT INTO contratantes (NombreEmpresa, TipoDocumento, NroDocumento, Activo) "
        "VALUES (:n, '6', :r, :a)",
        n=nombre or f"CLIENTE PRUEBA {n} S.A.C.",
        r=ruc or ruc_valido(n),
        a=activo,
    )


UBIGEOS_PRUEBA = [
    ("080101", "CUSCO", "CUSCO", "CUSCO"),
    ("080108", "CUSCO", "CUSCO", "WANCHAQ"),
    ("081301", "CUSCO", "URUBAMBA", "URUBAMBA"),
    ("150101", "LIMA", "LIMA", "LIMA"),
]


def cargar_ubigeos(db: Session) -> None:
    """La base de pruebas no trae datos del INEI: se cargan algunos distritos."""
    for codigo, departamento, provincia, distrito in UBIGEOS_PRUEBA:
        db.execute(
            text(
                "INSERT IGNORE INTO ubigeo (idubigeo, nomdep, nomprov, nomdist) "
                "VALUES (:c, :d, :p, :t)"
            ),
            {"c": codigo, "d": departamento, "p": provincia, "t": distrito},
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
        "INSERT INTO proyectos (Nombre) VALUES (:n)",
        n=nombre or f"PROYECTO PRUEBA {_siguiente()}",
    )
    db.execute(
        text("INSERT INTO proyectoxcontratante (IdProyecto, IdContratante) VALUES (:p, :c)"),
        {"p": id_proyecto, "c": id_cliente},
    )
    return id_proyecto


def siguiente_correlativo(db: Session, codigo_sunat: str = "01", serie: str = "E001") -> int:
    """Siguiente número de la serie, como lo asignará la emisión real."""
    return int(
        db.execute(
            text(
                "SELECT s.UltimoCorrelativo + 1 FROM fac_serie s "
                "JOIN tiposcomprobante t ON t.IdTipoComprobante = s.IdTipoComprobante "
                "WHERE t.CodigoSunat = :tipo AND s.Serie = :serie"
            ),
            {"tipo": codigo_sunat, "serie": serie},
        ).scalar_one()
    )


def crear_comprobante(
    db: Session,
    *,
    id_cliente: int,
    codigo_sunat: str = "01",
    id_proyecto: int | None = None,
    id_direccion: int | None = None,
    serie: str = "E001",
    correlativo: int | None = None,
    fecha: date = date(2026, 1, 15),
    valor_venta: Decimal = Decimal("1000.00"),
    moneda: str = "PEN",
    tipo_cambio: Decimal | None = None,
) -> int:
    """Inserta un comprobante ya emitido (como el histórico), sin pasar por la API."""
    return _insertar(
        db,
        """
        INSERT INTO comprobantespago
            (IdEmpresaEmisora, IdContratante, IdDireccion, IdProyecto, IdTipoComprobante,
             Serie, Correlativo, FechaEmision, ValorVenta, Moneda, TipoCambio,
             HipervinculoComprobante)
        VALUES
            (1, :cliente, :direccion, :proyecto,
             (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = :tipo),
             :serie, :correlativo, :fecha, :valor, :moneda, :tc,
             'https://ejemplo.invalid/cpe.pdf')
        """,
        cliente=id_cliente,
        direccion=id_direccion,
        proyecto=id_proyecto,
        tipo=codigo_sunat,
        serie=serie,
        correlativo=correlativo or siguiente_correlativo(db, codigo_sunat, serie),
        fecha=fecha,
        valor=valor_venta,
        moneda=moneda,
        tc=tipo_cambio if tipo_cambio is not None or moneda == "PEN" else Decimal("3.7500"),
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
    entregable: int | None = None,
) -> int:
    return _insertar(
        db,
        """
        INSERT INTO comprobanteconceptos
            (IdComprobante, OrdenDetalle, ClasificacionServicio, IdTipoEntregable, Descripcion,
             Cantidad, UnidadMedida, ValorUnitario)
        VALUES (:c, :o, :cl, :e, :d, :q, 'ZZ', :v)
        """,
        c=id_comprobante,
        o=orden,
        cl=clasificacion,
        e=entregable,
        d=descripcion,
        q=cantidad,
        v=valor_unitario,
    )


def entregable(db: Session, linea: str, codigo: str) -> int:
    """Id de un tipo de entregable del catálogo sembrado (migración 003)."""
    return int(
        db.execute(
            text(
                "SELECT e.IdTipoEntregable FROM cat_tipo_entregable e "
                "JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio "
                "WHERE l.Codigo = :l AND e.Codigo = :c"
            ),
            {"l": linea, "c": codigo},
        ).scalar_one()
    )


def crear_nota_credito(
    db: Session,
    *,
    id_nc: int,
    id_factura: int | Sequence[int],
    tipo_afectacion: str = "ANULACION",
    motivo: str = "ANULACION DE LA OPERACION",
    montos: Sequence[Decimal] | None = None,
    sustento_multiple: str | None = None,
) -> None:
    """Registra la NC y las facturas que modifica (por defecto, todo el total de la NC)."""
    facturas = [id_factura] if isinstance(id_factura, int) else list(id_factura)
    db.execute(
        text(
            "INSERT INTO notascredito "
            "(IdComprobanteNC, TipoAfectacion, AfectaSaldo, Motivo, SustentoMultiple) "
            "VALUES (:nc, :t, 1, :m, :s)"
        ),
        {"nc": id_nc, "t": tipo_afectacion, "m": motivo, "s": sustento_multiple},
    )
    if montos is None:
        total = db.execute(
            text("SELECT Total FROM comprobantespago WHERE IdComprobante = :nc"), {"nc": id_nc}
        ).scalar_one()
        montos = [total] if len(facturas) == 1 else [Decimal("0")] * len(facturas)
    for factura, monto in zip(facturas, montos, strict=True):
        db.execute(
            text(
                "INSERT INTO notacredito_referencia "
                "(IdComprobanteNC, IdComprobanteFactura, MontoAfectado) VALUES (:nc, :f, :m)"
            ),
            {"nc": id_nc, "f": factura, "m": monto},
        )


def crear_detraccion(
    db: Session,
    id_comprobante: int,
    *,
    estado: str = "REGISTRADA",
    monto: Decimal | None = Decimal("142.00"),
    porcentaje: Decimal | None = Decimal("12.00"),
    constancia: str | None = None,
    fecha_deposito: date = date(2026, 1, 16),
    depositado_por: str = "CLIENTE",
) -> int:
    """Detracción de una factura. REGISTRADA lleva constancia, fecha y monto depositado."""
    registrada = estado == "REGISTRADA"
    con_calculo = estado in ("REGISTRADA", "PENDIENTE", "NO_UBICADA")
    return _insertar(
        db,
        """
        INSERT INTO detracciones
            (IdComprobante, NumeroConstancia, MontoDetraccion, MontoDepositado, FechaDetraccion,
             DepositadoPor, PorcentajeDetraccion, CodigoBienServicio, Estado)
        VALUES (:c, :n, :m, :md, :f, :dp, :p, :cb, :e)
        """,
        c=id_comprobante,
        n=(constancia or f"CONST-{_siguiente()}") if registrada else None,
        m=monto if con_calculo else None,
        md=monto if registrada else None,
        f=fecha_deposito if registrada else None,
        dp=depositado_por if registrada else None,
        p=porcentaje if con_calculo else None,
        cb="022" if con_calculo else None,
        e=estado,
    )


def registrar_pago(
    db: Session,
    id_factura: int,
    *,
    monto: Decimal,
    fecha: date,
    banco: int = 1,
    moneda: str = "PEN",
) -> int:
    """Depósito bancario aplicado a una factura, en la moneda de la factura."""
    id_deposito = _insertar(
        db,
        "INSERT INTO depositosbanco (IdBanco, FechaAbono, MontoTotalDepositado, Moneda, Canal) "
        "VALUES (:b, :f, :m, :mo, 'TRANSFERENCIA')",
        b=banco,
        f=fecha,
        m=monto,
        mo=moneda,
    )
    _insertar(
        db,
        "INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado) "
        "VALUES (:d, :c, :m)",
        d=id_deposito,
        c=id_factura,
        m=monto,
    )
    return id_deposito


# ----------------------------------------------------------------------------- cobranzas


def crear_cuenta_empresa(
    db: Session,
    *,
    banco: int = 1,
    moneda: str = "PEN",
    tipo: str = "CORRIENTE",
    numero: str | None = None,
    activa: bool = True,
) -> int:
    """Cuenta bancaria de GM (por defecto, corriente del BCP en soles)."""
    return _insertar(
        db,
        "INSERT INTO tes_cuenta_empresa (IdBanco, Moneda, TipoCuenta, NumeroCuenta, Activa) "
        "VALUES (:b, :m, :t, :n, :a)",
        b=banco,
        m=moneda,
        t=tipo,
        n=numero or f"193-{_siguiente():07d}-0-01",
        a=activa,
    )


def crear_deposito_historico(
    db: Session, *, monto: Decimal, fecha: date, banco: int = 1, moneda: str = "PEN"
) -> int:
    """Depósito como los históricos: sin cuenta, canal ni número de operación (H-09)."""
    return _insertar(
        db,
        "INSERT INTO depositosbanco (IdBanco, FechaAbono, MontoTotalDepositado, Moneda) "
        "VALUES (:b, :f, :m, :mo)",
        b=banco,
        f=fecha,
        m=monto,
        mo=moneda,
    )


def crear_ajuste(
    db: Session,
    id_factura: int,
    *,
    monto: Decimal,
    naturaleza: str = "FALTANTE",
    estado: str = "APROBADA",
    tipo: str = "REDONDEO",
    fecha: date | None = None,
) -> int:
    """Ajuste de saldo registrado directamente (sin pasar por la aprobación de la API)."""
    return _insertar(
        db,
        "INSERT INTO regularizacionesfactura "
        "(IdComprobante, TipoRegularizacion, Naturaleza, MontoRegularizado, "
        " FechaRegularizacion, Observacion, Estado) "
        "VALUES (:c, :t, :n, :m, :f, 'Ajuste de prueba', :e)",
        c=id_factura,
        t=tipo,
        n=naturaleza,
        m=monto,
        f=fecha,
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
