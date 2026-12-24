import ssl
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID
from pydantic import ValidationError

from app.core.config import Entorno, Settings

BASE: dict[str, Any] = {
    "DB_HOST": "127.0.0.1",
    "DB_PORT": 3308,
    "DB_NAME": "gmingenieros",
    "DB_USER": "app",
    "DB_PASSWORD": "secreto",
}


def _config(**cambios: Any) -> Settings:
    return Settings(_env_file=None, **{**BASE, "ENTORNO": Entorno.DESARROLLO, **cambios})


@pytest.fixture(scope="module")
def ca_pem() -> str:
    """Certificado de una CA autofirmada (PEM), como el que entrega un proveedor de MySQL."""
    llave = ec.generate_private_key(ec.SECP256R1())
    nombre = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "CA de prueba")])
    ahora = datetime.now(UTC)
    certificado = (
        x509.CertificateBuilder()
        .subject_name(nombre)
        .issuer_name(nombre)
        .public_key(llave.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(ahora - timedelta(days=1))
        .not_valid_after(ahora + timedelta(days=30))
        .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
        .sign(llave, hashes.SHA256())
    )
    return certificado.public_bytes(serialization.Encoding.PEM).decode("ascii")


@pytest.fixture
def ca(tmp_path: Path, ca_pem: str) -> Path:
    archivo = tmp_path / "ca.pem"
    archivo.write_text(ca_pem, encoding="ascii")
    return archivo


def test_desarrollo_con_base_local_es_valido() -> None:
    config = _config()

    assert config.ENTORNO is Entorno.DESARROLLO
    assert not config.es_produccion


@pytest.mark.parametrize(
    "host", ["mysql-gm-proyecto.aivencloud.com", "MYSQL-X.AIVENCLOUD.COM", "db.aiven.io"]
)
def test_desarrollo_no_puede_conectarse_a_aiven(host: str) -> None:
    with pytest.raises(ValidationError, match="base administrada"):
        _config(DB_HOST=host)


def test_desarrollo_rechaza_hosts_no_locales() -> None:
    with pytest.raises(ValidationError, match="solo admite bases locales"):
        _config(DB_HOST="10.0.0.25")


def test_hosts_locales_adicionales_explicitos() -> None:
    config = _config(DB_HOST="mysql-dev", DB_HOSTS_LOCALES_EXTRA=["mysql-dev"])

    assert config.DB_HOST == "mysql-dev"


def test_pruebas_exige_base_con_sufijo_test() -> None:
    with pytest.raises(ValidationError, match="_test"):
        _config(ENTORNO=Entorno.PRUEBAS, DB_NAME="gmingenieros")

    assert _config(ENTORNO=Entorno.PRUEBAS, DB_NAME="gmingenieros_test").DB_NAME.endswith("_test")


def test_produccion_exige_certificado_tls() -> None:
    with pytest.raises(ValidationError, match="DB_SSL_CA o DB_SSL_CA_PEM es obligatorio"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com")


def test_produccion_rechaza_certificado_inexistente(tmp_path: Path) -> None:
    with pytest.raises(ValidationError, match="No existe el certificado"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(tmp_path / "no-existe.pem"))


def test_produccion_con_certificado_admite_base_remota(ca: Path) -> None:
    config = _config(
        ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com", DB_SSL_CA=str(ca)
    )

    assert config.es_produccion
    assert config.ruta_ssl_ca == ca
    contexto = config.contexto_tls()
    assert contexto is not None
    assert contexto.verify_mode is ssl.CERT_REQUIRED and contexto.check_hostname


def test_produccion_con_certificado_en_variable_de_entorno(ca_pem: str) -> None:
    # Las plataformas que guardan la variable en una sola línea escriben los saltos como \n.
    for contenido in (ca_pem, ca_pem.replace("\n", "\\n")):
        config = _config(
            ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com", DB_SSL_CA_PEM=contenido
        )

        contexto = config.contexto_tls()
        assert contexto is not None and contexto.check_hostname
        assert config.ruta_ssl_ca is None


def test_produccion_rechaza_certificado_invalido(tmp_path: Path) -> None:
    falso = tmp_path / "ca.pem"
    falso.write_text("no es un certificado")

    with pytest.raises(ValidationError, match="DB_SSL_CA_PEM no es un certificado CA válido"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA_PEM="no es un certificado")
    with pytest.raises(ValidationError, match="DB_SSL_CA no es un certificado CA válido"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(falso))


def test_produccion_rechaza_dos_certificados(ca: Path, ca_pem: str) -> None:
    with pytest.raises(ValidationError, match="no ambos"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(ca), DB_SSL_CA_PEM=ca_pem)


@pytest.mark.parametrize("host", ["mysql.railway.internal", "MySQL.Railway.Internal."])
def test_produccion_en_la_red_privada_admite_conexion_sin_tls(host: str) -> None:
    config = _config(ENTORNO=Entorno.PRODUCCION, DB_HOST=host)

    assert config.en_red_privada and config.contexto_tls() is None


def test_la_red_privada_no_se_confunde_con_un_host_publico() -> None:
    with pytest.raises(ValidationError, match="obligatorio"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_HOST="railway.internal.ejemplo.com")


def test_sin_certificado_la_conexion_local_no_usa_tls() -> None:
    assert _config().contexto_tls() is None


def test_ruta_relativa_del_certificado_se_resuelve_desde_el_proyecto() -> None:
    ruta = _config(DB_SSL_CA="certs/ca.pem").ruta_ssl_ca

    assert ruta is not None
    assert ruta.is_absolute()
    assert ruta.parts[-2:] == ("certs", "ca.pem")


def test_clave_de_firma_corta_es_rechazada() -> None:
    with pytest.raises(ValidationError, match="JWT_SECRETO debe tener al menos 32"):
        _config(JWT_SECRETO="corta")


def test_samesite_none_exige_cookie_segura() -> None:
    with pytest.raises(ValidationError, match="COOKIE_SAMESITE=none"):
        _config(COOKIE_SAMESITE="none", COOKIE_SEGURA=False)


def test_produccion_exige_cookie_segura(ca: Path) -> None:
    with pytest.raises(ValidationError, match="COOKIE_SEGURA debe ser true"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(ca), COOKIE_SEGURA=False)


def test_la_clave_de_firma_no_aparece_al_imprimir_la_configuracion() -> None:
    config = _config(JWT_SECRETO="s" * 40)

    assert "s" * 40 not in repr(config)
    assert "s" * 40 not in str(config.model_dump())


def test_un_error_de_configuracion_no_muestra_los_secretos() -> None:
    secreto = "clave-de-firma-muy-secreta-" + "z" * 20

    with pytest.raises(ValidationError) as error:
        _config(ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com", JWT_SECRETO=secreto)

    assert "zzzz" not in str(error.value) and "secreto" not in str(error.value)
