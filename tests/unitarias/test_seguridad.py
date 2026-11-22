"""Contraseñas (Argon2id + política) y tokens (JWT de acceso, refresco)."""

from collections.abc import Callable
from datetime import UTC, datetime, timedelta

import jwt
import pytest
from argon2 import PasswordHasher

from app.core.config import settings
from app.core.errores import NoAutenticado, ReglaNegocio
from app.seguridad import claves, tokens

# ----------------------------------------------------------------------------- claves


def test_hash_argon2id_verificable_y_nunca_en_claro() -> None:
    hash_clave = claves.hashear("Una-Clave-Larga-2026")

    assert hash_clave.startswith("$argon2id$")
    assert "Una-Clave-Larga-2026" not in hash_clave
    assert claves.verificar(hash_clave, "Una-Clave-Larga-2026")
    assert not claves.verificar(hash_clave, "otra-clave-distinta")


def test_hash_invalido_equivale_a_clave_incorrecta() -> None:
    assert not claves.verificar("texto-plano-heredado", "texto-plano-heredado")


def test_detecta_hash_con_parametros_antiguos() -> None:
    debil = PasswordHasher(time_cost=1, memory_cost=8, parallelism=1).hash("Una-Clave-Larga-2026")

    assert claves.requiere_rehash(debil)
    assert not claves.requiere_rehash(claves.hashear("Una-Clave-Larga-2026"))


def test_simular_verificacion_no_falla() -> None:
    claves.simular_verificacion("cualquier-cosa")


@pytest.mark.parametrize(
    ("clave", "motivo"),
    [
        ("corta", "al menos 12"),
        ("x" * 129, "no debe superar"),
        ("aaaaaaaaaaaaaaa", "4 caracteres distintos"),
        ("GMIngenieros123", "demasiado común"),
        ("mi-jperez-clave-2026", "usuario ni el correo"),
        ("Clave.de.juan.perez.2026", "usuario ni el correo"),
    ],
)
def test_politica_rechaza_claves_debiles(clave: str, motivo: str) -> None:
    with pytest.raises(ReglaNegocio) as error:
        claves.validar_politica(clave, usuario="jperez", correo="juan.perez@gm.com.pe")

    assert error.value.codigo == "CLAVE_DEBIL"
    assert motivo in error.value.detalle


def test_politica_acepta_frase_larga() -> None:
    claves.validar_politica(
        "caballo correcto batería grapa", usuario="jperez", correo="jp@gm.com.pe"
    )


# ----------------------------------------------------------------------------- tokens


def test_token_de_acceso_ida_y_vuelta() -> None:
    emitido = tokens.emitir_acceso(settings, id_usuario=7, familia="f" * 32)

    reclamos = tokens.leer_acceso(settings, emitido.token)

    assert reclamos.id_usuario == 7
    assert reclamos.familia == "f" * 32
    assert emitido.expira_en_segundos == settings.ACCESO_MINUTOS * 60


def _firmar(**cambios: object) -> str:
    ahora = datetime.now(UTC)
    reclamos: dict[str, object] = {
        "iss": settings.JWT_EMISOR,
        "aud": tokens.AUDIENCIA,
        "sub": "7",
        "sid": "f" * 32,
        "typ": tokens.TIPO_ACCESO,
        "iat": ahora,
        "nbf": ahora,
        "exp": ahora + timedelta(minutes=5),
        **cambios,
    }
    return jwt.encode(reclamos, settings.JWT_SECRETO.get_secret_value(), algorithm="HS256")


def test_token_expirado() -> None:
    vencido = _firmar(exp=datetime.now(UTC) - timedelta(minutes=1))

    with pytest.raises(NoAutenticado) as error:
        tokens.leer_acceso(settings, vencido)

    assert error.value.codigo == "TOKEN_EXPIRADO"


@pytest.mark.parametrize(
    "fabricar",
    [
        lambda: _firmar(typ="refresco"),
        lambda: _firmar(aud="otra-api"),
        lambda: _firmar(iss="otro-emisor"),
        lambda: _firmar(sub="no-numerico"),
        lambda: jwt.encode({"sub": "7"}, "x" * 40, algorithm="HS256"),
        lambda: "no-es-un-jwt",
    ],
    ids=["tipo", "audiencia", "emisor", "sujeto", "firma-y-reclamos", "basura"],
)
def test_tokens_invalidos(fabricar: Callable[[], str]) -> None:
    # El token se firma al ejecutar la prueba (no al cargar el módulo): así su vigencia
    # no depende de cuánto tarde la suite en llegar hasta aquí.
    with pytest.raises(NoAutenticado) as error:
        tokens.leer_acceso(settings, fabricar())

    assert error.value.codigo == "TOKEN_INVALIDO"


def test_rechaza_algoritmo_none() -> None:
    sin_firma = jwt.encode({"sub": "7"}, key=None, algorithm="none")  # type: ignore[arg-type]

    with pytest.raises(NoAutenticado):
        tokens.leer_acceso(settings, sin_firma)


def test_token_de_refresco_aleatorio_y_solo_su_hash() -> None:
    uno, otro = tokens.nuevo_token_refresco(), tokens.nuevo_token_refresco()

    assert uno != otro
    assert len(uno) >= 43
    assert tokens.hash_token(uno) == tokens.hash_token(uno)
    assert len(tokens.hash_token(uno)) == 64
    assert len(tokens.nueva_familia()) == 32
