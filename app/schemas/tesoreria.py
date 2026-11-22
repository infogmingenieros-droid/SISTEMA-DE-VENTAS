"""Contratos de las cuentas bancarias de la empresa."""

from typing import Annotated, ClassVar, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.schemas.comun import CambiosParciales

TipoCuenta = Literal["CORRIENTE", "AHORROS", "DETRACCIONES"]
NumeroCuenta = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[0-9-]{6,30}$")]
CCI = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^\d{20}$")]
Descripcion = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]


class CuentaEmpresaSalida(BaseModel):
    id_cuenta_empresa: int
    id_banco: int
    banco: str
    moneda: str
    tipo_cuenta: TipoCuenta
    numero_cuenta: str
    cci: str | None
    descripcion: str | None
    activa: bool


class CuentaEmpresaCrear(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id_banco: int = Field(ge=1)
    moneda: Literal["PEN", "USD"]
    tipo_cuenta: TipoCuenta
    numero_cuenta: NumeroCuenta
    cci: CCI | None = None
    descripcion: Descripcion | None = None


class CuentaEmpresaActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"activa"})

    cci: CCI | None = None
    descripcion: Descripcion | None = None
    activa: bool | None = None
