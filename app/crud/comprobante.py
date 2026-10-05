from typing import Any

from sqlalchemy import case, select
from sqlalchemy.orm import Session

from app.models.comprobante import (
    Comprobante,
    ComprobanteConcepto,
    Proyecto,
    TipoComprobante,
)
from app.models.contratante import (
    Contratante,
    ContratanteDireccion,
)
from app.models.notacredito import NotaCredito


# ============================================================
# CONSULTA BASE DE COMPROBANTES
# ============================================================

def _base_select():
    return (
        select(
            Comprobante.id_comprobante,
            TipoComprobante.codigo_sunat,
            case(
                (
                    TipoComprobante.codigo_sunat == "01",
                    "FACTURA",
                ),
                else_="NC",
            ).label("tipo_comprobante"),
            Comprobante.serie,
            Comprobante.correlativo,
            Comprobante.fecha_emision,
            Comprobante.valor_venta,
            Comprobante.tasa_igv,
            Comprobante.igv,
            Comprobante.total,
            Comprobante.moneda,
        )
        .join(
            TipoComprobante,
            TipoComprobante.id_tipo_comprobante
            == Comprobante.id_tipo_comprobante,
        )
    )


# ============================================================
# LISTAR COMPROBANTES
# ============================================================

def listar_comprobantes(
    db: Session,
    tipo: str,
    limite: int,
    desplazamiento: int,
) -> list[dict[str, Any]]:

    consulta = (
        _base_select()
        .where(
            TipoComprobante.codigo_sunat == tipo
        )
        .order_by(
            Comprobante.fecha_emision.desc(),
            Comprobante.id_comprobante.desc(),
        )
        .limit(limite)
        .offset(desplazamiento)
    )

    return [
        dict(fila)
        for fila
        in db.execute(
            consulta
        ).mappings().all()
    ]


# ============================================================
# OBTENER COMPROBANTE COMPLETO
# ============================================================

def obtener_comprobante_por_id(
    db: Session,
    id_comprobante: int,
) -> dict[str, Any] | None:

    # ========================================================
    # 1. CABECERA + CLIENTE + DIRECCIÓN + PROYECTO
    # ========================================================

    consulta = (
        select(
            Comprobante.id_comprobante,
            TipoComprobante.codigo_sunat,

            case(
                (
                    TipoComprobante.codigo_sunat == "01",
                    "FACTURA",
                ),
                else_="NC",
            ).label("tipo_comprobante"),

            Comprobante.serie,
            Comprobante.correlativo,
            Comprobante.fecha_emision,
            Comprobante.valor_venta,
            Comprobante.tasa_igv,
            Comprobante.igv,
            Comprobante.total,
            Comprobante.moneda,

            # Cliente
            Contratante.id_contratante,
            Contratante.nombre_empresa,
            Contratante.tipo,
            Contratante.nro_documento,

            # Dirección
            ContratanteDireccion.id_direccion,
            ContratanteDireccion.direccion,

            # Proyecto
            Proyecto.id_proyecto,
            Proyecto.nombre.label("nombre_proyecto"),
            Proyecto.servicio,
        )

        .join(
            TipoComprobante,
            TipoComprobante.id_tipo_comprobante
            == Comprobante.id_tipo_comprobante,
        )

        .join(
            Contratante,
            Contratante.id_contratante
            == Comprobante.id_contratante,
        )

        .outerjoin(
            ContratanteDireccion,
            (
                (
                    ContratanteDireccion.id_direccion
                    == Comprobante.id_direccion
                )
                &
                (
                    ContratanteDireccion.id_contratante
                    == Comprobante.id_contratante
                )
            ),
        )

        .outerjoin(
            Proyecto,
            Proyecto.id_proyecto
            == Comprobante.id_proyecto,
        )

        .where(
            Comprobante.id_comprobante
            == id_comprobante
        )
    )

    fila = (
        db.execute(consulta)
        .mappings()
        .first()
    )

    if fila is None:
        return None

    fila = dict(fila)

    # ========================================================
    # 2. CLIENTE
    # ========================================================

    cliente = {
        "id_contratante": fila["id_contratante"],
        "nombre_empresa": fila["nombre_empresa"],
        "tipo": fila["tipo"],
        "nro_documento": fila["nro_documento"],
    }

    # ========================================================
    # 3. DIRECCIÓN
    # ========================================================

    direccion = None

    if fila["id_direccion"] is not None:
        direccion = {
            "id_direccion": fila["id_direccion"],
            "direccion": fila["direccion"],
        }

    # ========================================================
    # 4. PROYECTO
    # ========================================================

    proyecto = None

    if fila["id_proyecto"] is not None:
        proyecto = {
            "id_proyecto": fila["id_proyecto"],
            "nombre": fila["nombre_proyecto"],
            "servicio": fila["servicio"],
        }

    # ========================================================
    # 5. CONCEPTOS
    # ========================================================

    conceptos_consulta = (
        select(
            ComprobanteConcepto.id_comprobante_concepto,
            ComprobanteConcepto.orden_detalle,
            ComprobanteConcepto.clasificacion_servicio,
            ComprobanteConcepto.descripcion,
            ComprobanteConcepto.cantidad,
            ComprobanteConcepto.unidad_medida,
            ComprobanteConcepto.valor_unitario,
            ComprobanteConcepto.importe,
        )
        .where(
            ComprobanteConcepto.id_comprobante
            == id_comprobante
        )
        .order_by(
            ComprobanteConcepto.orden_detalle,
            ComprobanteConcepto.id_comprobante_concepto,
        )
    )

    conceptos = [
        dict(concepto)
        for concepto
        in db.execute(
            conceptos_consulta
        ).mappings().all()
    ]

    # ========================================================
    # 6. NOTA DE CRÉDITO
    # ========================================================

    nota_credito_consulta = (
        select(
            NotaCredito.id_comprobante_nc,
            NotaCredito.id_comprobante_referencia,
            NotaCredito.tipo_afectacion,
            NotaCredito.afecta_saldo,
            NotaCredito.motivo,
        )
        .where(
            NotaCredito.id_comprobante_nc
            == id_comprobante
        )
    )

    nota_fila = (
        db.execute(
            nota_credito_consulta
        )
        .mappings()
        .first()
    )

    nota_credito = None
    comprobante_referencia = None

    if nota_fila is not None:

        nota_fila = dict(nota_fila)

        nota_credito = {
            "id_comprobante_nc":
                nota_fila["id_comprobante_nc"],

            "id_comprobante_referencia":
                nota_fila["id_comprobante_referencia"],

            "tipo_afectacion":
                nota_fila["tipo_afectacion"],

            "afecta_saldo":
                nota_fila["afecta_saldo"],

            "motivo":
                nota_fila["motivo"],
        }

        # ====================================================
        # 7. FACTURA REFERENCIADA
        # ====================================================

        referencia_consulta = (
            select(
                Comprobante.id_comprobante,
                TipoComprobante.codigo_sunat,
                Comprobante.serie,
                Comprobante.correlativo,
            )
            .join(
                TipoComprobante,
                TipoComprobante.id_tipo_comprobante
                == Comprobante.id_tipo_comprobante,
            )
            .where(
                Comprobante.id_comprobante
                == nota_fila[
                    "id_comprobante_referencia"
                ]
            )
        )

        referencia_fila = (
            db.execute(
                referencia_consulta
            )
            .mappings()
            .first()
        )

        if referencia_fila is not None:

            referencia_fila = dict(
                referencia_fila
            )

            tipo_referencia = (
                "FACTURA"
                if referencia_fila[
                    "codigo_sunat"
                ] == "01"
                else "NC"
            )

            comprobante_referencia = {
                "id_comprobante":
                    referencia_fila[
                        "id_comprobante"
                    ],

                "codigo_sunat":
                    referencia_fila[
                        "codigo_sunat"
                    ],

                "tipo_comprobante":
                    tipo_referencia,

                "serie":
                    referencia_fila[
                        "serie"
                    ],

                "correlativo":
                    referencia_fila[
                        "correlativo"
                    ],
            }

    # ========================================================
    # 8. RESPUESTA
    # ========================================================

    return {
        "id_comprobante":
            fila["id_comprobante"],

        "codigo_sunat":
            fila["codigo_sunat"],

        "tipo_comprobante":
            fila["tipo_comprobante"],

        "serie":
            fila["serie"],

        "correlativo":
            fila["correlativo"],

        "fecha_emision":
            fila["fecha_emision"],

        "valor_venta":
            fila["valor_venta"],

        "tasa_igv":
            fila["tasa_igv"],

        "igv":
            fila["igv"],

        "total":
            fila["total"],

        "moneda":
            fila["moneda"],

        "cliente":
            cliente,

        "direccion":
            direccion,

        "proyecto":
            proyecto,

        "conceptos":
            conceptos,

        "nota_credito":
            nota_credito,

        "comprobante_referencia":
            comprobante_referencia,
    }


# ============================================================
# LISTAR TIPOS DE COMPROBANTE
# ============================================================

def listar_tipos_comprobante(
    db: Session,
) -> list[dict[str, Any]]:

    consulta = (
        select(
            TipoComprobante.id_tipo_comprobante,
            TipoComprobante.codigo_sunat,
            TipoComprobante.descripcion,
        )
        .order_by(
            TipoComprobante.codigo_sunat
        )
    )

    return [
        dict(fila)
        for fila
        in db.execute(
            consulta
        ).mappings().all()
    ]