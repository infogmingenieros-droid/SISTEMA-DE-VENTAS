"""Contratos de los reportes: cuentas por cobrar, estado de cuenta, experiencia y gerencial."""

from datetime import date
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

Formato = Literal["json", "xlsx", "pdf"]
Agrupacion = Literal["CLIENTE", "FACTURA"]
OrdenExperiencia = Literal["FECHA", "MONTO"]


class Tramos(BaseModel):
    """Saldo por días de atraso respecto de cada vencimiento."""

    por_vencer: Decimal
    de_1_a_30: Decimal
    de_31_a_60: Decimal
    de_61_a_90: Decimal
    de_91_a_180: Decimal
    de_181_a_360: Decimal
    mas_de_360: Decimal


# ----------------------------------------------------------------------------- cartera


class FacturaCartera(BaseModel):
    id_comprobante: int
    numero_comprobante: str
    fecha_emision: date
    id_contratante: int
    cliente_razon_social: str
    cliente_numero_documento: str
    moneda: str
    condicion_pago: str | None = Field(description="CONTADO, CREDITO o vacío (histórico).")
    total: Decimal
    importe_neto: Decimal
    saldo: Decimal
    vencido: Decimal
    proximo_vencimiento: date | None = Field(description="Vencimiento pendiente más antiguo.")
    dias_de_atraso: int
    tramos: Tramos


class ClienteCartera(BaseModel):
    id_contratante: int
    cliente_razon_social: str
    cliente_numero_documento: str
    moneda: str
    facturas: int
    saldo: Decimal
    vencido: Decimal
    dias_de_atraso: int
    tramos: Tramos


class TotalCartera(BaseModel):
    moneda: str
    facturas: int
    saldo: Decimal
    vencido: Decimal
    tramos: Tramos
    a_favor: Decimal = Field(description="Pagos de más (saldo negativo) por devolver o aplicar.")
    facturas_a_favor: int


class Cartera(BaseModel):
    corte: date
    clientes: list[ClienteCartera]
    facturas: list[FacturaCartera]
    totales: list[TotalCartera]


# ----------------------------------------------------------------------------- estado de cuenta


class MovimientoCuenta(BaseModel):
    fecha: date
    tipo: Literal["FACTURA", "NOTA_CREDITO", "DETRACCION", "PAGO", "AJUSTE"]
    documento: str
    referencia: str | None = Field(description="Factura a la que corresponde.")
    detalle: str
    cargo: Decimal
    abono: Decimal
    saldo: Decimal = Field(description="Saldo acumulado.")


class FacturaPendiente(BaseModel):
    numero_comprobante: str
    fecha_emision: date
    saldo: Decimal = Field(description="Por cobrar en las cuentas de GM.")
    detraccion_por_depositar: Decimal = Field(
        description="A depositar por el cliente en la cuenta de detracciones de GM."
    )


class EstadoDeCuenta(BaseModel):
    id_contratante: int
    cliente_razon_social: str
    cliente_numero_documento: str
    moneda: str
    desde: date
    hasta: date
    saldo_inicial: Decimal
    movimientos: list[MovimientoCuenta]
    total_cargos: Decimal
    total_abonos: Decimal
    saldo_final: Decimal = Field(description="Lo que el cliente debe en total al cierre.")
    detraccion_por_depositar: Decimal = Field(
        description="Parte del saldo final que es detracción."
    )
    pendientes: list[FacturaPendiente]


# ----------------------------------------------------------------------------- experiencia


class EvidenciaCancelacion(BaseModel):
    fecha: date
    banco: str
    numero_operacion: str | None
    monto: Decimal
    voucher: str | None


class FilaExperiencia(BaseModel):
    numero: int
    id_comprobante: int
    cliente: str
    ruc: str
    objeto: str
    contrato: str | None = Field(description="Contrato u orden de servicio, si está registrado.")
    comprobante: str
    fecha_emision: date
    fecha_cancelacion: date | None
    fecha_conformidad: date | None
    experiencia_proveniente_de: str | None = Field(description="Consorcio, si corresponde.")
    porcentaje_participacion: Decimal | None
    moneda: str
    importe: Decimal = Field(description="Facturado neto de notas de crédito en la especialidad.")
    tipo_cambio: Decimal | None = Field(
        description="Del comprobante; verificar el tipo de cambio venta SBS al declararlo."
    )
    monto_soles: Decimal
    acumulado_soles: Decimal = Field(description="Monto facturado acumulado.")
    cancelada: bool
    saldo: Decimal
    evidencia: list[EvidenciaCancelacion]
    constancia_detraccion: str | None
    enlace_comprobante: str | None
    enlace_conformidad: str | None


class Experiencia(BaseModel):
    desde: date
    hasta: date
    cantidad: int
    total_soles: Decimal
    filas: list[FilaExperiencia]


# ----------------------------------------------------------------------------- gerencial


class MesGerencial(BaseModel):
    mes: int
    facturas: int
    valor_venta: Decimal
    total: Decimal
    notas_credito: Decimal
    neto: Decimal
    cobrado: Decimal


class MontoNombrado(BaseModel):
    nombre: str
    monto: Decimal


class AlertasDetraccion(BaseModel):
    vencidas: int
    monto_vencido: Decimal
    autodetracciones_requeridas: int


class ResumenGerencial(BaseModel):
    anio: int
    total_facturado: Decimal
    total_neto: Decimal = Field(description="Facturado menos notas de crédito.")
    total_cobrado: Decimal
    meses: list[MesGerencial]
    por_linea_servicio: list[MontoNombrado] = Field(description="Valor de venta en soles.")
    por_banco: list[MontoNombrado]
    por_cobrar: list[TotalCartera]
    detracciones: AlertasDetraccion
