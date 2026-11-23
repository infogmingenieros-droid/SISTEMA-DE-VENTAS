"""Contratos de la conciliación con los estados de cuenta de las cuentas de GM."""

from datetime import date
from decimal import Decimal
from typing import Annotated, Literal, Self

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

from app.schemas.cobranza import (
    AplicacionEntrada,
    Canal,
    Monto,
    NumeroOperacion,
)
from app.schemas.comun import Enlace, FechaHoraUTC, Texto150, Texto500

EstadoMovimiento = Literal["PENDIENTE", "CONCILIADO", "OBSERVADO", "NO_COBRANZA"]
ResultadoImportacion = Literal["DUPLICADO", "PENDIENTE", "CONCILIADO", "OBSERVADO"]


class MovimientoEntrada(BaseModel):
    """Un abono del estado de cuenta (los cargos no se importan)."""

    model_config = ConfigDict(extra="forbid")

    fecha_operacion: date
    numero_operacion: NumeroOperacion
    descripcion: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=250)
    ]
    referencia: Texto150 | None = Field(default=None, description="Ordenante u otra referencia.")
    monto: Monto = Field(description="Abono, en la moneda de la cuenta.")


class ImportacionExtracto(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_cuenta_empresa: int = Field(ge=1, description="Cuenta corriente o de ahorros de GM.")
    movimientos: list[MovimientoEntrada] = Field(min_length=1, max_length=1000)


class ResultadoMovimiento(BaseModel):
    fecha_operacion: date
    numero_operacion: str
    monto: Decimal
    resultado: ResultadoImportacion
    id_movimiento: int | None
    id_deposito: int | None
    observacion: str | None


class ResultadoExtracto(BaseModel):
    importados: int
    duplicados: int
    conciliados: int
    observados: int
    pendientes: int
    detalle: list[ResultadoMovimiento]


class Reproceso(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_cuenta_empresa: int = Field(ge=1)


class ResultadoReproceso(BaseModel):
    revisados: int
    conciliados: int
    observados: int
    pendientes: int
    detalle: list[ResultadoMovimiento]


class MovimientoSalida(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id_movimiento: int
    id_cuenta_empresa: int
    fecha_operacion: date
    numero_operacion: str
    descripcion: str
    referencia: str | None
    monto: Decimal
    id_deposito: int | None
    estado: EstadoMovimiento
    observacion: str | None
    importado_en: FechaHoraUTC
    conciliado_en: FechaHoraUTC | None


class ConciliacionManual(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_deposito: int = Field(ge=1, description="Depósito registrado que corresponde al abono.")


class DepositoDesdeMovimiento(BaseModel):
    """Registra el depósito de un abono que no estaba registrado y lo deja conciliado."""

    model_config = ConfigDict(extra="forbid")

    canal: Canal
    depositado_por: Texto150 | None = None
    hipervinculo_voucher: Enlace | None = None
    observacion: Texto500 | None = None
    aplicaciones: list[AplicacionEntrada] = Field(default_factory=list, max_length=50)

    @model_validator(mode="after")
    def _validar(self) -> Self:
        if self.canal == "EFECTIVO" and not self.depositado_por:
            raise ValueError("En un depósito en efectivo se indica quién lo realizó.")
        ids = [a.id_comprobante for a in self.aplicaciones]
        if len(ids) != len(set(ids)):
            raise ValueError("Cada factura se indica una sola vez.")
        return self


class Exclusion(BaseModel):
    model_config = ConfigDict(extra="forbid")

    motivo: Texto500 = Field(
        description="Por qué el abono no es una cobranza (p. ej., transferencia entre cuentas)."
    )


class Reapertura(BaseModel):
    model_config = ConfigDict(extra="forbid")

    motivo: Texto500


class Totales(BaseModel):
    cantidad: int
    monto: Decimal


class ResumenConciliacion(BaseModel):
    id_cuenta_empresa: int
    banco: str
    numero_cuenta: str
    moneda: str
    desde: date
    hasta: date
    abonos_por_estado: dict[str, Totales] = Field(
        description="Abonos del estado de cuenta en el periodo, por estado."
    )
    depositos_registrados: Totales = Field(description="Depósitos vigentes de la cuenta.")
    depositos_conciliados: Totales
    depositos_sin_estado_de_cuenta: Totales = Field(
        description="Registrados pero sin abono conciliado en el estado de cuenta."
    )
    abonos_por_identificar: Totales = Field(
        description="Abonos pendientes u observados: cobranzas sin depósito registrado."
    )
    depositos_historicos_sin_cuenta: Totales = Field(
        description="Depósitos del mismo banco y moneda sin cuenta asignada (histórico)."
    )
    conciliado: bool = Field(description="Sin abonos por identificar ni depósitos sin respaldo.")
