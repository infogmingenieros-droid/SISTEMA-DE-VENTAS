"""Operaciones sobre comprobantes ya emitidos.

Un comprobante emitido no se edita: sus importes, cliente y líneas son los que se
declararon a SUNAT (para corregirlos se emite una nota de crédito). Solo se registran los
enlaces a sus archivos (PDF, XML y constancia de recepción CDR), que se obtienen del
portal de SUNAT después de emitir.
"""

from typing import Any

from sqlalchemy.orm import Session

from app.models.comprobante import Comprobante
from app.services.auditoria import Accion, Actor, Entidad, registrar
from app.services.comun import aplicar_cambios, obtener

_CAMPOS = {"pdf": "hipervinculo_pdf", "xml": "hipervinculo_xml", "cdr": "hipervinculo_cdr"}


def registrar_enlaces(
    db: Session, actor: Actor, id_comprobante: int, cambios: dict[str, Any]
) -> Comprobante:
    comprobante = obtener(
        db, Comprobante, id_comprobante, "Comprobante no encontrado.", bloquear=True
    )
    antes, despues = aplicar_cambios(
        comprobante, {_CAMPOS[campo]: valor for campo, valor in cambios.items()}
    )
    if despues:
        registrar(
            db,
            actor,
            accion=Accion.ACTUALIZAR,
            entidad=Entidad.COMPROBANTE,
            id_entidad=id_comprobante,
            antes=antes,
            despues=despues,
        )
    db.commit()
    return comprobante
