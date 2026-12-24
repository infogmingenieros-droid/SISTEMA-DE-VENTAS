# syntax=docker/dockerfile:1
# Imagen de producción de la API (Railway u otra plataforma de contenedores).
#
#   docker build -t gm-ventas-backend .
#   docker run --rm -p 8000:8000 --env-file .env.produccion gm-ventas-backend
#
# Las imágenes base van fijadas por versión y digest (cadena de suministro): al
# actualizarlas, cambie ambos. Las migraciones NO se ejecutan al arrancar: se aplican
# a mano con `python -m app.herramientas.migrar` (ver README, «Despliegue»).

# ---------------------------------------------------------------- dependencias
FROM ghcr.io/astral-sh/uv:0.13.8@sha256:5cc1805e2426484abca4ad46ea783bab281fdb225fd82d8ce6d66a81254bac85 AS uv

FROM python:3.13-slim@sha256:8ecf205d1da0963036b80808e1d91b2a92c6eb305ecf9e663b5b4934e33d0f1f AS dependencias

COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/app/.venv
WORKDIR /app

# Solo las dependencias de producción, exactamente las de uv.lock.
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

# ---------------------------------------------------------------- ejecución
FROM python:3.13-slim@sha256:8ecf205d1da0963036b80808e1d91b2a92c6eb305ecf9e663b5b4934e33d0f1f

# La API solo recibe tráfico a través del proxy de la plataforma (y del frontend): se
# confía en sus cabeceras X-Forwarded-* para el esquema https y la IP de auditoría.
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/app/.venv/bin:$PATH" \
    PORT=8000 \
    FORWARDED_ALLOW_IPS="*"

RUN useradd --system --uid 10001 --no-create-home --shell /usr/sbin/nologin api

WORKDIR /app
COPY --from=dependencias /app/.venv /app/.venv
COPY main.py ./
COPY app ./app
COPY migrations ./migrations

USER api
EXPOSE 8000

# HOST permite escuchar en IPv6 (`::`) si la red privada de la plataforma lo requiere.
CMD ["sh", "-c", "exec uvicorn main:app --host \"${HOST:-0.0.0.0}\" --port \"${PORT:-8000}\" --proxy-headers --no-server-header"]
