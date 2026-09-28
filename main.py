from fastapi import FastAPI, Depends
from sqlalchemy.orm import Session
from sqlalchemy import text
from app.core.database import get_db

app = FastAPI(
    title="GM Ventas Backend",
    description="Sistema interno de Ventas y Facturación - GM Ingenieros y Consultores",
    version="1.0.0",
    docs_url="/docs",       
    redoc_url="/redoc"      
)

@app.get("/", tags=["Sistema"])
def root():
    """Endpoint de bienvenida — confirma que la API está activa."""
    return {
        "sistema": "GM Ventas Backend",
        "version": "1.0.0",
        "estado": "activo"
    }

@app.get("/ping-db", tags=["Sistema"])
def ping_db(db: Session = Depends(get_db)):
    """
    Endpoint de prueba de conexión a la base de datos.
    Si responde 'pong', la conexión a AivenCloud funciona.
    """
    db.execute(text("SELECT 1"))
    return {"base_de_datos": "conectada", "mensaje": "pong"}