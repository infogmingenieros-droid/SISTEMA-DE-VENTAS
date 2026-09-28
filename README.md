# GM Ventas Backend

Sistema interno de gestión de ventas y facturación para GM Ingenieros y Consultores.

## Stack Tecnológico
- Backend: Python + FastAPI
- Base de datos: MySQL (AivenCloud)
- ORM: SQLAlchemy

## Configuración
1. Clonar el repositorio
2. Crear entorno virtual: `python -m venv venv`
3. Activar entorno: `venv\Scripts\activate`
4. Instalar dependencias: `pip install -r requirements.txt`
5. Copiar `.env.ejemplo` a `.env` y completar con tus credenciales
6. Ejecutar: `uvicorn main:app --reload`