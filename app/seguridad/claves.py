"""Contraseñas: hash Argon2id y política de calidad.

- Argon2id con los parámetros recomendados por RFC 9106 (perfil de memoria reducida)
  que trae `argon2-cffi`. Si los parámetros cambian, los hashes antiguos se actualizan
  de forma transparente en el siguiente inicio de sesión (`requiere_rehash`).
- Política alineada con NIST SP 800-63B: se prioriza la longitud sobre reglas de
  composición, y se rechazan claves triviales o derivadas del usuario.
"""

from functools import lru_cache

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

from app.core.errores import ReglaNegocio

LONGITUD_MINIMA = 12
LONGITUD_MAXIMA = 128

_hasher = PasswordHasher()

# Claves frecuentes o predecibles en el contexto de la empresa (comparación sin mayúsculas).
_CLAVES_PROHIBIDAS = frozenset(
    {
        "123456789012",
        "contraseña123",
        "contrasena123",
        "password1234",
        "qwertyuiop12",
        "gmingenieros",
        "gmingenieros1",
        "gmingenieros123",
        "geogismap123",
        "administrador",
        "administrador1",
    }
)


def hashear(clave: str) -> str:
    return _hasher.hash(clave)


def verificar(hash_clave: str, clave: str) -> bool:
    """Compara en tiempo constante. Un hash inválido equivale a una clave incorrecta."""
    try:
        return _hasher.verify(hash_clave, clave)
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False


def requiere_rehash(hash_clave: str) -> bool:
    return _hasher.check_needs_rehash(hash_clave)


@lru_cache(maxsize=1)
def _hash_señuelo() -> str:
    return hashear("clave-señuelo-para-igualar-tiempos")


def simular_verificacion(clave: str) -> None:
    """Consume el mismo tiempo que una verificación real cuando el usuario no existe.

    Evita que el tiempo de respuesta revele qué nombres de usuario existen.
    """
    verificar(_hash_señuelo(), clave)


def validar_politica(clave: str, *, usuario: str, correo: str) -> None:
    """Lanza `ReglaNegocio` (código CLAVE_DEBIL) si la clave no cumple la política."""
    problemas: list[str] = []
    if len(clave) < LONGITUD_MINIMA:
        problemas.append(f"debe tener al menos {LONGITUD_MINIMA} caracteres")
    if len(clave) > LONGITUD_MAXIMA:
        problemas.append(f"no debe superar {LONGITUD_MAXIMA} caracteres")

    normalizada = clave.casefold()
    if len(set(normalizada)) < 4:
        problemas.append("debe contener al menos 4 caracteres distintos")
    if normalizada in _CLAVES_PROHIBIDAS:
        problemas.append("es una clave demasiado común")
    local_correo = correo.split("@", 1)[0].casefold()
    for dato in (usuario.casefold(), local_correo):
        if len(dato) >= 3 and dato in normalizada:
            problemas.append("no debe contener el usuario ni el correo")
            break

    if problemas:
        raise ReglaNegocio("La contraseña " + "; ".join(problemas) + ".", codigo="CLAVE_DEBIL")
