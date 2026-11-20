from pydantic import BaseModel


class DireccionResumen(BaseModel):
    id_direccion: int
    direccion: str
    es_principal: bool | None


class ClienteResumen(BaseModel):
    id_contratante: int
    nombre_empresa: str
    tipo: str | None
    nro_documento: str | None
