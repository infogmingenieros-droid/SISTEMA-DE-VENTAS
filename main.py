import logging

from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.api.v1 import clientes, comprobante, detraccion
from app.core.database import get_db

logging.basicConfig(level=logging.INFO)

app = FastAPI(
    title="GM Ventas Backend",
    version="0.1.0",
    description="API interna de ventas para GM Ingenieros y Consultores",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://localhost:5173",
        "http://127.0.0.1:5173",
    ],
    allow_credentials=False,
    allow_methods=["GET"],
    allow_headers=["Authorization", "Content-Type"],
)

app.include_router(comprobante.router, prefix="/api/v1")
app.include_router(clientes.router, prefix="/api/v1")
app.include_router(
    detraccion.router,
    prefix="/api/v1",
)


@app.get("/")
def root() -> dict[str, str]:
    return {"sistema": "GM Ventas Backend", "estado": "activo"}


@app.get("/ping-db")
def ping_db(db: Session = Depends(get_db)) -> dict[str, str]:
    try:
        db.execute(text("SELECT 1"))
        return {"db": "ok"}
    except Exception as exc:
        return {"db": "error", "detalle": str(exc)}
