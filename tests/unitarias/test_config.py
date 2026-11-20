from pathlib import Path
from typing import Any

import pytest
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
    with pytest.raises(ValidationError, match="DB_SSL_CA es obligatorio"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com")


def test_produccion_rechaza_certificado_inexistente(tmp_path: Path) -> None:
    with pytest.raises(ValidationError, match="No existe el certificado"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(tmp_path / "no-existe.pem"))


def test_produccion_con_certificado_admite_base_remota(tmp_path: Path) -> None:
    ca = tmp_path / "ca.pem"
    ca.write_text("certificado")

    config = _config(
        ENTORNO=Entorno.PRODUCCION, DB_HOST="mysql-x.aivencloud.com", DB_SSL_CA=str(ca)
    )

    assert config.es_produccion
    assert config.ruta_ssl_ca == ca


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


def test_produccion_exige_cookie_segura(tmp_path: Path) -> None:
    ca = tmp_path / "ca.pem"
    ca.write_text("certificado")

    with pytest.raises(ValidationError, match="COOKIE_SEGURA debe ser true"):
        _config(ENTORNO=Entorno.PRODUCCION, DB_SSL_CA=str(ca), COOKIE_SEGURA=False)


def test_la_clave_de_firma_no_aparece_al_imprimir_la_configuracion() -> None:
    config = _config(JWT_SECRETO="s" * 40)

    assert "s" * 40 not in repr(config)
    assert "s" * 40 not in str(config.model_dump())
