"""Reportes: cuentas por cobrar, estado de cuenta, experiencia y resumen gerencial.

Cada reporte se entrega en JSON o, con `formato=xlsx` o `formato=pdf`, como archivo.
Lectura operativa (cartera y estado de cuenta): `reportes:leer`. Experiencia para licitaciones
y resumen gerencial: `reportes:gerenciales`.
"""

from datetime import date
from typing import Annotated, Any
from urllib.parse import quote

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.errores import ReglaNegocio, respuestas_error
from app.core.tiempo import hoy_peru
from app.exportacion import reportes as exportables
from app.exportacion.excel import a_excel
from app.exportacion.pdf import a_pdf
from app.exportacion.tabla import Reporte, ascii_de, nombre_de_archivo
from app.models.catalogo import LineaServicioDB, TipoEntregableDB
from app.schemas.comprobante import numero_comprobante
from app.schemas.reporte import (
    Agrupacion,
    AlertasDetraccion,
    Cartera,
    ClienteCartera,
    EstadoDeCuenta,
    EvidenciaCancelacion,
    Experiencia,
    FacturaCartera,
    FacturaPendiente,
    FilaExperiencia,
    Formato,
    MesGerencial,
    MontoNombrado,
    MovimientoCuenta,
    OrdenExperiencia,
    ResumenGerencial,
    TotalCartera,
    Tramos,
)
from app.seguridad.dependencias import UsuarioActual, requiere
from app.seguridad.permisos import Permiso
from app.services import cxc, experiencia, gerencial

router = APIRouter(
    prefix="/reportes",
    tags=["Reportes"],
    responses=respuestas_error(401, 403, 422, 503),
)

BaseDatos = Annotated[Session, Depends(get_db)]
Lector = Annotated[UsuarioActual, Depends(requiere(Permiso.REPORTES_LEER))]
Gerente = Annotated[UsuarioActual, Depends(requiere(Permiso.REPORTES_GERENCIALES))]
FormatoConsulta = Annotated[Formato, Query(description="json, xlsx (Excel) o pdf.")]

XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
ARCHIVOS: dict[int | str, dict[str, Any]] = {
    200: {
        "content": {XLSX: {}, "application/pdf": {}},
        "description": "JSON, o el archivo si se pidió formato xlsx o pdf.",
    }
}


def descarga(nombre: str, extension: str) -> str:
    """Cabecera Content-Disposition (RFC 6266 y RFC 5987) con un nombre natural: `filename*`
    en UTF-8 (tildes y espacios) y `filename` en ASCII para los clientes antiguos. `filename*`
    va primero porque el frontend toma el primer nombre de la cabecera."""
    archivo = f"{nombre_de_archivo(nombre)}.{extension}"
    alternativo = f"{ascii_de(nombre)}.{extension}"
    return f"attachment; filename*=UTF-8''{quote(archivo, safe='')}; filename=\"{alternativo}\""


def _autor(actual: UsuarioActual) -> str:
    """Nombre completo de quien genera el reporte (o su usuario, si no lo tiene)."""
    return (actual.nombre_completo or "").strip() or actual.usuario


def _archivo(reporte: Reporte, formato: Formato) -> Response:
    if formato == "xlsx":
        contenido, tipo, extension = a_excel(reporte), XLSX, "xlsx"
    else:
        contenido, tipo, extension = a_pdf(reporte), "application/pdf", "pdf"
    return Response(
        content=contenido,
        media_type=tipo,
        headers={"Content-Disposition": descarga(reporte.nombre_archivo, extension)},
    )


def _hasta(fecha: date | None) -> date:
    hoy = hoy_peru()
    if fecha is not None and fecha > hoy:
        raise ReglaNegocio("La fecha de corte no puede ser futura.", codigo="FECHA_FUTURA")
    return fecha or hoy


def _anios_antes(fecha: date, anios: int) -> date:
    try:
        return fecha.replace(year=fecha.year - anios)
    except ValueError:  # 29 de febrero en un año no bisiesto
        return fecha.replace(year=fecha.year - anios, day=28)


def _tramos(por_tramo: dict[str, Any]) -> Tramos:
    return Tramos(**{codigo.lower(): monto for codigo, monto in por_tramo.items()})


# ----------------------------------------------------------------------------- cartera


@router.get(
    "/cuentas-por-cobrar",
    response_model=Cartera,
    summary="Cuentas por cobrar: antigüedad de saldos a una fecha de corte",
    responses=ARCHIVOS,
)
def cuentas_por_cobrar(
    actual: Lector,
    db: BaseDatos,
    corte: Annotated[date | None, Query(description="Por defecto, hoy.")] = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    moneda: Annotated[str | None, Query(pattern="^(PEN|USD)$")] = None,
    agrupar: Annotated[Agrupacion, Query(description="Solo para Excel y PDF.")] = "CLIENTE",
    formato: FormatoConsulta = "json",
) -> Cartera | Response:
    """Saldo único de cada factura a la fecha de corte, repartido por días de atraso desde
    cada vencimiento (cronograma vigente; al contado, desde la emisión)."""
    datos = cxc.cartera(db, corte=_hasta(corte), id_contratante=id_contratante, moneda=moneda)
    if formato != "json":
        reporte = exportables.cartera(
            datos,
            agrupar=agrupar,
            emisor=exportables.emisor(db),
            usuario=_autor(actual),
            moneda=moneda,
            id_contratante=id_contratante,
        )
        return _archivo(reporte, formato)
    return Cartera(
        corte=datos.corte,
        clientes=[
            ClienteCartera(
                id_contratante=c.id_contratante,
                cliente_razon_social=c.razon_social,
                cliente_numero_documento=c.numero_documento,
                moneda=c.moneda,
                facturas=c.facturas,
                saldo=c.saldo,
                vencido=c.vencido,
                dias_de_atraso=c.dias_de_atraso,
                tramos=_tramos(c.por_tramo),
            )
            for c in datos.por_cliente()
        ],
        facturas=[
            FacturaCartera(
                id_comprobante=f.cobranza.factura.id_comprobante,
                numero_comprobante=numero_comprobante(
                    f.cobranza.factura.serie, f.cobranza.factura.correlativo
                ),
                fecha_emision=f.cobranza.factura.fecha_emision,
                id_contratante=f.cobranza.factura.id_contratante,
                cliente_razon_social=f.cobranza.razon_social,
                cliente_numero_documento=f.cobranza.numero_documento,
                moneda=f.cobranza.factura.moneda,
                condicion_pago=f.cobranza.factura.condicion_pago,
                total=f.cobranza.movimientos.total,
                importe_neto=f.cobranza.saldo.importe_neto,
                saldo=f.cobranza.saldo.saldo,
                vencido=f.antiguedad.vencido,
                proximo_vencimiento=f.antiguedad.proximo_vencimiento,
                dias_de_atraso=f.antiguedad.dias_de_atraso,
                tramos=_tramos(f.antiguedad.por_tramo),
            )
            for f in datos.filas
        ],
        totales=[
            TotalCartera(
                moneda=t.moneda,
                facturas=t.facturas,
                saldo=t.saldo,
                vencido=t.vencido,
                tramos=_tramos(t.por_tramo),
                a_favor=t.a_favor,
                facturas_a_favor=t.facturas_a_favor,
            )
            for t in datos.totales
        ],
    )


# ----------------------------------------------------------------------------- estado de cuenta


@router.get(
    "/estado-de-cuenta",
    response_model=EstadoDeCuenta,
    summary="Estado de cuenta de un cliente",
    responses={**ARCHIVOS, **respuestas_error(404)},
)
def estado_de_cuenta(
    actual: Lector,
    db: BaseDatos,
    id_contratante: Annotated[int, Query(ge=1)],
    moneda: Annotated[str, Query(pattern="^(PEN|USD)$")] = "PEN",
    desde: Annotated[date | None, Query(description="Por defecto, el 1 de enero.")] = None,
    hasta: Annotated[date | None, Query(description="Por defecto, hoy.")] = None,
    formato: FormatoConsulta = "json",
) -> EstadoDeCuenta | Response:
    """Cargos (facturas) y abonos (notas de crédito, detracción depositada por el cliente,
    pagos y ajustes) con el saldo acumulado; el saldo inicial resume lo anterior a `desde`."""
    fin = _hasta(hasta)
    datos = cxc.estado_de_cuenta(
        db,
        id_contratante=id_contratante,
        moneda=moneda,
        desde=desde or date(fin.year, 1, 1),
        hasta=fin,
    )
    if formato != "json":
        reporte = exportables.estado_de_cuenta(
            datos, emisor=exportables.emisor(db), usuario=_autor(actual)
        )
        return _archivo(reporte, formato)
    return EstadoDeCuenta(
        id_contratante=datos.id_contratante,
        cliente_razon_social=datos.razon_social,
        cliente_numero_documento=datos.numero_documento,
        moneda=datos.moneda,
        desde=datos.desde,
        hasta=datos.hasta,
        saldo_inicial=datos.saldo_inicial,
        movimientos=[
            MovimientoCuenta(
                fecha=m.fecha,
                tipo=m.tipo,
                documento=m.documento,
                referencia=m.referencia,
                detalle=m.detalle,
                cargo=m.cargo,
                abono=m.abono,
                saldo=m.saldo,
            )
            for m in datos.movimientos
        ],
        total_cargos=datos.cargos,
        total_abonos=datos.abonos,
        saldo_final=datos.saldo_final,
        detraccion_por_depositar=datos.detraccion_por_depositar,
        pendientes=[
            FacturaPendiente(
                numero_comprobante=p.numero,
                fecha_emision=p.fecha_emision,
                saldo=p.saldo,
                detraccion_por_depositar=p.detraccion_por_depositar,
            )
            for p in datos.pendientes
        ],
    )


# ----------------------------------------------------------------------------- experiencia


def _especialidad(db: Session, id_linea: int | None, id_entregable: int | None) -> str:
    if id_entregable is not None:
        entregable = db.get(TipoEntregableDB, id_entregable)
        if entregable is None:
            raise ReglaNegocio("El tipo de entregable no existe.", codigo="ENTREGABLE_INEXISTENTE")
        linea = db.get(LineaServicioDB, entregable.id_linea_servicio)
        return f"{linea.nombre if linea else ''} / {entregable.nombre}".strip(" /")
    if id_linea is not None:
        linea = db.get(LineaServicioDB, id_linea)
        if linea is None:
            raise ReglaNegocio("La línea de servicio no existe.", codigo="LINEA_INEXISTENTE")
        return linea.nombre
    return "Todas las líneas de servicio"


@router.get(
    "/experiencia",
    response_model=Experiencia,
    summary="Experiencia del postor en la especialidad (licitaciones)",
    responses=ARCHIVOS,
)
def reporte_de_experiencia(
    actual: Gerente,
    db: BaseDatos,
    desde: Annotated[
        date | None, Query(description="Emisión desde. Por defecto, quince años atrás.")
    ] = None,
    hasta: Annotated[date | None, Query(description="Emisión hasta. Por defecto, hoy.")] = None,
    id_linea_servicio: Annotated[int | None, Query(ge=1)] = None,
    id_tipo_entregable: Annotated[int | None, Query(ge=1)] = None,
    id_contratante: Annotated[int | None, Query(ge=1)] = None,
    solo_canceladas: bool = True,
    orden: OrdenExperiencia = "FECHA",
    limite: Annotated[
        int | None,
        Query(ge=1, le=500, description="Por ejemplo, 20 (máximo que evalúan las bases)."),
    ] = None,
    formato: FormatoConsulta = "json",
) -> Experiencia | Response:
    """Comprobantes de pago que acreditan experiencia: monto neto de notas de crédito (solo la
    parte de la especialidad pedida), cancelación con sus depósitos, contrato, consorcio y
    conformidad, y el monto facturado acumulado en soles."""
    fin = _hasta(hasta)
    inicio = desde or _anios_antes(fin, 15)
    especialidad = _especialidad(db, id_linea_servicio, id_tipo_entregable)
    datos = experiencia.experiencia(
        db,
        desde=inicio,
        hasta=fin,
        id_linea_servicio=id_linea_servicio,
        id_tipo_entregable=id_tipo_entregable,
        id_contratante=id_contratante,
        solo_canceladas=solo_canceladas,
        orden=orden,
        limite=limite,
    )
    if formato != "json":
        reporte = exportables.experiencia(
            datos,
            especialidad=especialidad,
            emisor=exportables.emisor(db),
            usuario=_autor(actual),
            canceladas=solo_canceladas,
        )
        return _archivo(reporte, formato)
    return Experiencia(
        desde=datos.desde,
        hasta=datos.hasta,
        cantidad=len(datos.filas),
        total_soles=datos.total_soles,
        filas=[
            FilaExperiencia(
                numero=f.numero,
                id_comprobante=f.id_comprobante,
                cliente=f.cliente,
                ruc=f.ruc,
                objeto=f.objeto,
                contrato=f.contrato,
                comprobante=f.comprobante,
                fecha_emision=f.fecha_emision,
                fecha_cancelacion=f.fecha_cancelacion,
                fecha_conformidad=f.fecha_conformidad,
                experiencia_proveniente_de=f.experiencia_proveniente_de,
                porcentaje_participacion=f.porcentaje_participacion,
                moneda=f.moneda,
                importe=f.importe,
                tipo_cambio=f.tipo_cambio,
                monto_soles=f.monto_soles,
                acumulado_soles=f.acumulado_soles,
                cancelada=f.cancelada,
                saldo=f.saldo,
                evidencia=[
                    EvidenciaCancelacion(
                        fecha=e.fecha,
                        banco=e.banco,
                        numero_operacion=e.numero_operacion,
                        monto=e.monto,
                        voucher=e.voucher,
                    )
                    for e in f.evidencia
                ],
                constancia_detraccion=f.constancia_detraccion,
                enlace_comprobante=f.enlace_comprobante,
                enlace_conformidad=f.enlace_conformidad,
            )
            for f in datos.filas
        ],
    )


# ----------------------------------------------------------------------------- gerencial


@router.get(
    "/resumen-gerencial",
    response_model=ResumenGerencial,
    summary="Resumen gerencial del año",
    responses=ARCHIVOS,
)
def resumen_gerencial(
    actual: Gerente,
    db: BaseDatos,
    anio: Annotated[
        int | None, Query(ge=2000, le=2100, description="Por defecto, el actual.")
    ] = None,
    formato: FormatoConsulta = "json",
) -> ResumenGerencial | Response:
    datos = gerencial.resumen(db, anio=anio or hoy_peru().year)
    if formato != "json":
        reporte = exportables.gerencial(
            datos, emisor=exportables.emisor(db), usuario=_autor(actual)
        )
        return _archivo(reporte, formato)
    return ResumenGerencial(
        anio=datos.anio,
        total_facturado=datos.total_facturado,
        total_neto=datos.total_neto,
        total_cobrado=datos.total_cobrado,
        meses=[
            MesGerencial(
                mes=m.mes,
                facturas=m.facturas,
                valor_venta=m.valor_venta,
                total=m.total,
                notas_credito=m.notas_credito,
                neto=m.neto,
                cobrado=m.cobrado,
            )
            for m in datos.meses
        ],
        por_linea_servicio=[MontoNombrado(nombre=m.nombre, monto=m.monto) for m in datos.por_linea],
        por_banco=[MontoNombrado(nombre=m.nombre, monto=m.monto) for m in datos.por_banco],
        por_cobrar=[
            TotalCartera(
                moneda=t.moneda,
                facturas=t.facturas,
                saldo=t.saldo,
                vencido=t.vencido,
                tramos=_tramos(t.por_tramo),
                a_favor=t.a_favor,
                facturas_a_favor=t.facturas_a_favor,
            )
            for t in datos.por_cobrar
        ],
        detracciones=AlertasDetraccion(
            vencidas=datos.detracciones_vencidas,
            monto_vencido=datos.detracciones_monto_vencido,
            autodetracciones_requeridas=datos.autodetracciones_requeridas,
        ),
    )
