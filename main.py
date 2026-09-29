from fastapi import FastAPI, Depends
from sqlalchemy.orm import Session
from sqlalchemy import text
from app.core.database import get_db
from app.api.v1 import comprobante

app = FastAPI(
    title="GM Ventas Backend",
    description="Sistema interno de Ventas y Facturación - GM Ingenieros y Consultores",
    version="1.0.0",
    docs_url="/docs",
    redoc_url="/redoc",
)

app.include_router(comprobante.router, prefix="/api/v1")


@app.get("/", tags=["Sistema"])
def root():
    return {"sistema": "GM Ventas Backend", "version": "1.0.0", "estado": "activo"}


@app.get("/ping-db", tags=["Sistema"])
def ping_db(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"base_de_datos": "conectada", "mensaje": "pong"}