"""Contratos de la API de proyectos, contratos (y adendas) y documentos de contrato."""

from datetime import date
from decimal import Decimal
from typing import Annotated, ClassVar, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.schemas.comun import CambiosParciales, Enlace, Texto150, Texto500, Texto2000

NombreProyecto = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=3, max_length=500)
]
CodigoUbigeo = Annotated[str, StringConstraints(pattern=r"^(\d{2}|\d{4}|\d{6})$")]
Moneda = Literal["PEN", "USD"]
TipoContrato = Literal["PRINCIPAL", "ADENDA", "MODIFICATORIA"]
TipoDocumentoContrato = Literal["INSTRUMENTO", "CONSTANCIA", "EXPEDIENTE", "OTRO"]
Importe = Annotated[Decimal, Field(ge=0, max_digits=18, decimal_places=2)]
# Variación de una adenda: positiva (adicional), negativa (reducción).
Variacion = Annotated[Decimal, Field(max_digits=18, decimal_places=2)]
Participacion = Annotated[Decimal, Field(gt=0, lt=100, max_digits=5, decimal_places=2)]

_SIN_EXTRAS = ConfigDict(extra="forbid")


# ----------------------------------------------------------------------------- salida


class UbicacionSalida(BaseModel):
    codigo_ubigeo: str
    nivel: Literal["DEPARTAMENTO", "PROVINCIA", "DISTRITO"]
    departamento: str
    provincia: str | None
    distrito: str | None


class ClienteDelProyecto(BaseModel):
    id_contratante: int
    nombre_empresa: str
    nro_documento: str


class LineaDelProyecto(BaseModel):
    id_linea_servicio: int
    codigo: str
    nombre: str


class DocumentoContratoSalida(BaseModel):
    id_documento: int
    tipo_documento: TipoDocumentoContrato
    numero_documento: str | None
    fecha_documento: date | None
    hipervinculo: str | None
    observacion: str | None
    activo: bool


class ContratoSalida(BaseModel):
    id_contrato: int
    id_proyecto: int
    id_contratante: int
    tipo_contrato: TipoContrato
    id_contrato_padre: int | None
    numero_documento: str | None
    objeto: str | None
    fecha_suscripcion: date | None
    fecha_inicio: date | None
    fecha_fin: date | None
    importe_total: Decimal | None = Field(description="Monto original (solo el principal).")
    variacion_importe: Decimal | None = Field(
        description="Adendas: aumento (+) o reducción (-) del monto; null si no lo cambia."
    )
    importe_vigente: Decimal | None = Field(
        description="Principal: monto original más las variaciones de sus adendas activas."
    )
    facturas: int = Field(description="Facturas vinculadas a este contrato (o adenda).")
    facturado_neto: Decimal = Field(
        description="Total de esas facturas (en la moneda del contrato) menos lo que les "
        "acreditan las notas de crédito."
    )
    facturado_acumulado: Decimal | None = Field(
        description="Principal: lo facturado neto en el contrato y en sus adendas y modificatorias."
    )
    saldo_por_facturar: Decimal | None = Field(
        description="Principal: monto vigente menos lo facturado acumulado; negativo si se "
        "facturó más que el monto vigente."
    )
    moneda: Moneda
    nombre_consorcio: str | None
    porcentaje_participacion: Decimal | None
    observacion: str | None
    activo: bool
    documentos: list[DocumentoContratoSalida]
    modificaciones: list["ContratoSalida"] = Field(
        default_factory=list, description="Adendas y modificatorias de un contrato principal."
    )


class ProyectoResumen(BaseModel):
    id_proyecto: int
    nombre: str
    linea_servicio: LineaDelProyecto | None
    clientes: list[ClienteDelProyecto]


class ProyectoDetalle(ProyectoResumen):
    ubicaciones: list[UbicacionSalida]
    contratos: list[ContratoSalida] = Field(
        description="Contratos principales, cada uno con sus adendas y modificatorias."
    )


# ----------------------------------------------------------------------------- proyectos


class ProyectoCrear(BaseModel):
    model_config = _SIN_EXTRAS

    nombre: NombreProyecto
    id_linea_servicio: int | None = Field(default=None, ge=1)
    clientes: list[Annotated[int, Field(ge=1)]] = Field(min_length=1)
    ubicaciones: list[CodigoUbigeo] = Field(
        default_factory=list,
        description="Departamento (2 dígitos), provincia (4) o distrito (6) del ubigeo INEI.",
    )


class ProyectoActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"nombre", "ubicaciones"})

    nombre: NombreProyecto | None = None
    id_linea_servicio: int | None = Field(default=None, ge=1)
    ubicaciones: list[CodigoUbigeo] | None = Field(
        default=None, description="Reemplaza el ámbito completo del proyecto."
    )


class AsociacionCliente(BaseModel):
    model_config = _SIN_EXTRAS

    id_contratante: int = Field(ge=1)


# ----------------------------------------------------------------------------- contratos


class ContratoCrear(BaseModel):
    model_config = _SIN_EXTRAS

    id_contratante: int = Field(ge=1, description="Cliente del proyecto que suscribe.")
    tipo_contrato: TipoContrato = "PRINCIPAL"
    id_contrato_padre: int | None = Field(
        default=None, ge=1, description="Obligatorio en adendas y modificatorias."
    )
    numero_documento: Texto150 | None = Field(
        default=None,
        description="Número del contrato, adenda u orden de servicio; vacío si el documento no "
        "tiene número.",
    )
    objeto: Texto2000 | None = None
    fecha_suscripcion: date | None = None
    fecha_inicio: date | None = None
    fecha_fin: date | None = None
    importe_total: Importe | None = Field(default=None, description="Solo el contrato principal.")
    variacion_importe: Variacion | None = Field(
        default=None,
        description="Solo adendas y modificatorias: aumento (+) o reducción (-); null si la "
        "adenda no cambia el monto.",
    )
    moneda: Moneda = "PEN"
    nombre_consorcio: Texto150 | None = Field(
        default=None, description="Solo en el contrato principal, si GM contrató en consorcio."
    )
    porcentaje_participacion: Participacion | None = None
    observacion: Texto500 | None = None


class ContratoActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"moneda", "activo"})

    numero_documento: Texto150 | None = None
    objeto: Texto2000 | None = None
    fecha_suscripcion: date | None = None
    fecha_inicio: date | None = None
    fecha_fin: date | None = None
    importe_total: Importe | None = None
    variacion_importe: Variacion | None = None
    moneda: Moneda | None = None
    nombre_consorcio: Texto150 | None = None
    porcentaje_participacion: Participacion | None = None
    observacion: Texto500 | None = None
    activo: bool | None = None


class DocumentoContratoCrear(BaseModel):
    model_config = _SIN_EXTRAS

    tipo_documento: TipoDocumentoContrato
    numero_documento: Texto150 | None = None
    fecha_documento: date | None = None
    hipervinculo: Enlace | None = Field(
        default=None, description="Enlace https al documento (p. ej. Google Drive)."
    )
    observacion: Texto500 | None = None


class DocumentoContratoActualizar(CambiosParciales):
    no_anulables: ClassVar[frozenset[str]] = frozenset({"activo"})

    numero_documento: Texto150 | None = None
    fecha_documento: date | None = None
    hipervinculo: Enlace | None = None
    observacion: Texto500 | None = None
    activo: bool | None = None
