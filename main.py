"""Punto de entrada ASGI: `uvicorn main:app`."""

from app.aplicacion import crear_app

app = crear_app()
