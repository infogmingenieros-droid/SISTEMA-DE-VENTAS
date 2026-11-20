"""Tokens de acceso (JWT firmado) y de refresco (opaco, rotativo).

- Acceso: JWT HS256 de vida corta. Lleva el id de usuario (`sub`) y la familia de sesión
  (`sid`). En cada solicitud se verifica además que la sesión siga vigente en la base,
  por lo que cerrar sesión o desactivar un usuario surte efecto de inmediato.
- Refresco: valor aleatorio de 256 bits. En la base solo se guarda su SHA-256.
"""

import hashlib
import secrets
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

import jwt

from app.core.config import Settings
from app.core.errores import NoAutenticado

ALGORITMO = "HS256"
AUDIENCIA = "gm-ventas-api"
TIPO_ACCESO = "acceso"


@dataclass(frozen=True)
class TokenAcceso:
    token: str
    expira_en_segundos: int


@dataclass(frozen=True)
class ReclamosAcceso:
    id_usuario: int
    familia: str


def emitir_acceso(config: Settings, *, id_usuario: int, familia: str) -> TokenAcceso:
    ahora = datetime.now(UTC)
    duracion = timedelta(minutes=config.ACCESO_MINUTOS)
    reclamos = {
        "iss": config.JWT_EMISOR,
        "aud": AUDIENCIA,
        "sub": str(id_usuario),
        "sid": familia,
        "typ": TIPO_ACCESO,
        "jti": uuid.uuid4().hex,
        "iat": ahora,
        "nbf": ahora,
        "exp": ahora + duracion,
    }
    token = jwt.encode(reclamos, config.JWT_SECRETO.get_secret_value(), algorithm=ALGORITMO)
    return TokenAcceso(token=token, expira_en_segundos=int(duracion.total_seconds()))


def leer_acceso(config: Settings, token: str) -> ReclamosAcceso:
    """Valida firma, emisor, audiencia y vigencia. Cualquier fallo es `NoAutenticado`."""
    try:
        reclamos = jwt.decode(
            token,
            config.JWT_SECRETO.get_secret_value(),
            algorithms=[ALGORITMO],
            audience=AUDIENCIA,
            issuer=config.JWT_EMISOR,
            leeway=5,
            options={"require": ["exp", "iat", "nbf", "sub", "sid", "typ"]},
        )
        if reclamos["typ"] != TIPO_ACCESO:
            raise jwt.InvalidTokenError("tipo de token incorrecto")
        return ReclamosAcceso(id_usuario=int(reclamos["sub"]), familia=str(reclamos["sid"]))
    except jwt.ExpiredSignatureError as exc:
        raise NoAutenticado("La sesión expiró.", codigo="TOKEN_EXPIRADO") from exc
    except (jwt.InvalidTokenError, ValueError) as exc:
        raise NoAutenticado("Token de acceso inválido.", codigo="TOKEN_INVALIDO") from exc


def nuevo_token_refresco() -> str:
    return secrets.token_urlsafe(32)


def nueva_familia() -> str:
    return secrets.token_hex(16)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()
