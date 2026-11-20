from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """
    Lee automáticamente las variables del archivo .env
    Si una variable falta, Python lanzará un error claro al iniciar.
    """

    # .env es compartido con docker-compose (MYSQL_*): se ignoran variables ajenas a la API.
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    DB_HOST: str
    DB_PORT: int
    DB_NAME: str
    DB_USER: str
    DB_PASSWORD: str
    DB_SSL_CA: str = ""


settings = Settings()
