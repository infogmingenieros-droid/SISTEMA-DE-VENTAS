"""Configuración de la aplicación por entorno.

Las variables se leen del entorno del proceso y, en su defecto, del archivo `.env`.
Incluye salvaguardas que impiden arrancar con una configuración peligrosa, en
particular conectarse a una base remota (producción) desde desarrollo o pruebas.
"""

from enum import StrEnum
from pathlib import Path
from typing import Literal, Self

from pydantic import Field, SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

VERSION = "0.3.0"

PROJECT_ROOT = Path(__file__).resolve().parents[2]

# Hosts que se consideran "locales" fuera de producción.
HOSTS_LOCALES: frozenset[str] = frozenset({"127.0.0.1", "localhost", "::1"})

# Fragmentos de host que identifican proveedores de base de datos administrada.
# Fuera de producción, conectarse a cualquiera de ellos está prohibido.
HOSTS_REMOTOS_PROHIBIDOS: tuple[str, ...] = ("aivencloud.com", "aiven.io")


# Longitud mínima de la clave de firma de tokens (HS256 requiere al menos 256 bits).
LONGITUD_MINIMA_SECRETO = 32


class Entorno(StrEnum):
    DESARROLLO = "desarrollo"
    PRUEBAS = "pruebas"
    PRODUCCION = "produccion"


class ConfiguracionInsegura(ValueError):
    """La configuración viola una regla de seguridad del proyecto."""


class Settings(BaseSettings):
    # .env es compartido con docker-compose (MYSQL_*): se ignoran variables ajenas a la API.
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    ENTORNO: Entorno = Entorno.DESARROLLO

    # Base de datos
    DB_HOST: str
    DB_PORT: int
    DB_NAME: str
    DB_USER: str
    DB_PASSWORD: str
    DB_SSL_CA: str = ""
    # Hosts adicionales aceptados como locales (p. ej. el nombre del servicio en docker-compose).
    DB_HOSTS_LOCALES_EXTRA: list[str] = Field(default_factory=list)

    # Usuario con privilegios de esquema para las migraciones (por defecto, el de la API).
    MIGRACIONES_DB_USER: str = ""
    MIGRACIONES_DB_PASSWORD: SecretStr = SecretStr("")

    # Autenticación (JWT de acceso + token de refresco en cookie httpOnly)
    JWT_SECRETO: SecretStr = Field(
        description="Clave HMAC de firma de los tokens (mínimo 32 caracteres aleatorios)."
    )
    JWT_EMISOR: str = "gm-ventas-backend"
    ACCESO_MINUTOS: int = Field(default=15, ge=1, le=60)
    SESION_HORAS: int = Field(default=12, ge=1, le=168)
    LOGIN_INTENTOS_MAX: int = Field(default=5, ge=3, le=20)
    LOGIN_BLOQUEO_MINUTOS: int = Field(default=15, ge=1, le=1440)
    COOKIE_SEGURA: bool = True
    COOKIE_SAMESITE: Literal["lax", "strict", "none"] = "lax"

    # HTTP
    CORS_ORIGENES: list[str] = Field(
        default_factory=lambda: ["http://localhost:5173", "http://127.0.0.1:5173"]
    )
    DOCS_HABILITADA: bool = True

    # Registro (logging)
    LOG_NIVEL: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"
    LOG_FORMATO: Literal["json", "texto"] = "texto"

    @property
    def es_produccion(self) -> bool:
        return self.ENTORNO is Entorno.PRODUCCION

    @property
    def ruta_ssl_ca(self) -> Path | None:
        valor = self.DB_SSL_CA.strip()
        if not valor:
            return None
        ruta = Path(valor).expanduser()
        return ruta if ruta.is_absolute() else PROJECT_ROOT / ruta

    @model_validator(mode="after")
    def _validar_seguridad(self) -> Self:
        host = self.DB_HOST.strip().lower()

        if len(self.JWT_SECRETO.get_secret_value()) < LONGITUD_MINIMA_SECRETO:
            raise ConfiguracionInsegura(
                f"JWT_SECRETO debe tener al menos {LONGITUD_MINIMA_SECRETO} caracteres."
            )
        if self.COOKIE_SAMESITE == "none" and not self.COOKIE_SEGURA:
            raise ConfiguracionInsegura("COOKIE_SAMESITE=none exige COOKIE_SEGURA=true.")

        if self.es_produccion:
            if not self.COOKIE_SEGURA:
                raise ConfiguracionInsegura("En producción COOKIE_SEGURA debe ser true.")
            # En producción la conexión debe ir cifrada y verificada.
            ruta = self.ruta_ssl_ca
            if ruta is None:
                raise ConfiguracionInsegura("En producción DB_SSL_CA es obligatorio (TLS).")
            if not ruta.is_file():
                raise ConfiguracionInsegura(f"No existe el certificado CA indicado: {ruta}")
            return self

        # Desarrollo y pruebas: solo bases locales.
        if any(fragmento in host for fragmento in HOSTS_REMOTOS_PROHIBIDOS):
            raise ConfiguracionInsegura(
                f"Entorno '{self.ENTORNO}' no puede conectarse a una base administrada ({host})."
            )
        permitidos = HOSTS_LOCALES | {h.strip().lower() for h in self.DB_HOSTS_LOCALES_EXTRA}
        if host not in permitidos:
            raise ConfiguracionInsegura(
                f"Entorno '{self.ENTORNO}' solo admite bases locales; DB_HOST={host!r}."
            )
        if self.ENTORNO is Entorno.PRUEBAS and not self.DB_NAME.endswith("_test"):
            raise ConfiguracionInsegura(
                "En pruebas DB_NAME debe terminar en '_test' para no tocar datos reales."
            )
        return self


settings = Settings()
