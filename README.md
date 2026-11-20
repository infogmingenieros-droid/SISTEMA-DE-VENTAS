# GM Ventas Backend

API REST del sistema de ventas y facturación de **GM Ingenieros y Consultores S.A.C.** (RUC 20555841095).

Cubre proyectos y contratos, comprobantes (facturas `01` y notas de crédito `07`), detracciones (SPOT), cobranzas y conciliación con estados de cuenta bancarios, cuentas por cobrar y reportes gerenciales y de experiencia de la empresa.

> **Estado:** en evolución de API de solo lectura a sistema transaccional completo. El plan por fases está en curso.

## Stack

| Capa | Tecnología |
|---|---|
| Lenguaje | Python 3.13 |
| Framework | FastAPI + Pydantic v2 |
| Acceso a datos | SQLAlchemy 2.0 + PyMySQL |
| Base de datos | MySQL 8.4 |
| Dependencias | [uv](https://docs.astral.sh/uv/) (`pyproject.toml` + `uv.lock`) |
| Calidad | Ruff (lint y formato), mypy (modo estricto), pytest + cobertura |
| CI | GitHub Actions |

El frontend (React + Vite) vive en un repositorio separado y consume esta API únicamente vía REST.

## Puesta en marcha (desarrollo)

Requisitos: [uv](https://docs.astral.sh/uv/getting-started/installation/) y Docker Desktop.

```powershell
# 1. Configuración local
copy .env.example .env        # completar credenciales del MySQL local

# 2. Base de datos local (MySQL 8.4 en 127.0.0.1:3308)
docker compose up -d

# 3. Dependencias (uv instala Python 3.13 si hace falta)
uv sync

# 4. API en http://127.0.0.1:8000 (documentación interactiva en /docs)
uv run uvicorn main:app --reload
```

> El desarrollo y las pruebas se ejecutan **solo** contra el MySQL local de Docker, nunca contra la base de producción.

## Calidad y pruebas

```powershell
uv run ruff check .                     # lint
uv run ruff format .                    # formato
uv run mypy .                           # tipos
uv run pytest -m "not integracion"      # pruebas unitarias (no requieren base de datos)
uv run pytest                           # todas, incluidas las de integración (requieren Docker con datos)
uv run pytest tests/test_sistemas.py::test_root   # una sola prueba
```

El CI ejecuta lint, formato, tipos y pruebas unitarias en cada push y pull request hacia `dev` y `main`.

## Estructura

```
main.py              aplicación FastAPI, CORS y registro de routers
app/api/v1/          endpoints REST (versión 1)
app/crud/            consultas a la base de datos
app/models/          mapeo ORM de las tablas existentes
app/schemas/         contratos de entrada y salida (Pydantic)
app/core/            configuración y conexión a la base
migrations/          cambios de esquema en SQL numerado (ver migrations/README.md)
docs/db/esquema.sql  esquema de referencia de la base (sin datos)
tests/               pruebas automatizadas
```

## Flujo de trabajo con Git

- `main`: producción. Solo recibe merges desde `dev` (o `hotfix/*`), cada uno con su versión.
- `dev`: integración. Siempre debe pasar el CI.
- `feature/*`, `fix/*`: una rama por tarea, creada desde `dev` y fusionada mediante pull request.
- Mensajes de commit con [Conventional Commits](https://www.conventionalcommits.org/es/) en español (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`).
