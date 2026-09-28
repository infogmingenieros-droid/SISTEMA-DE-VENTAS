from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    """
    Lee automáticamente las variables del archivo .env
    Si una variable falta, Python lanzará un error claro al iniciar.
    """
    DB_HOST: str
    DB_PORT: int = 10658
    DB_NAME: str
    DB_USER: str
    DB_PASSWORD: str
    DB_SSL_CA: str = ""

    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
settings = Settings()