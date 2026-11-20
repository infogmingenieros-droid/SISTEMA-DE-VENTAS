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
uv run pytest                           # suite completa (requiere Docker en ejecución)
uv run pytest --cov                     # con reporte de cobertura
uv run pytest tests/unitarias/test_api_basica.py::test_raiz   # una sola prueba
```

**Pruebas de integración aisladas.** Al iniciar, la suite recrea la base `gmingenieros_test` en el MySQL local a partir de `docs/db/esquema.sql` (tablas, vistas, triggers y procedimientos reales). Cada prueba crea sus propios datos y se ejecuta dentro de una transacción que se revierte al terminar. Nunca se leen ni modifican los datos de desarrollo. Requiere `MYSQL_ROOT_PASSWORD` en `.env`.

El CI ejecuta lint, formato, tipos y pruebas unitarias; luego la suite completa contra un MySQL 8.4 efímero, con una cobertura mínima del 90 %.

## Convenciones de la API

- **Errores:** formato estándar [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457) (`application/problem+json`) con `type`, `title`, `status`, `detail`, `instance`, más `codigo` (estable, para el frontend), `request_id` y, en validaciones, `errores[]` con el campo inválido. Los detalles técnicos nunca se exponen.
- **Trazabilidad:** cada respuesta incluye `X-Request-ID`. Si el cliente envía uno válido, se reutiliza. El mismo identificador aparece en los logs (formato JSON en producción).
- **Reglas en la base:** cuando un trigger rechaza una operación (`SIGNAL 45000`), la API responde `422 REGLA_NEGOCIO` con el mensaje del trigger.
- **Salud:** `GET /salud` (proceso vivo) y `GET /salud/listo` (base de datos disponible), para el orquestador de despliegue.
- **Seguridad de configuración:** fuera de producción la API se niega a arrancar si la base no es local. En producción exige TLS (`DB_SSL_CA`).

## Estructura

```
main.py              punto de entrada ASGI (uvicorn main:app)
app/aplicacion.py    fábrica de la aplicación: middleware, manejadores de error y routers
app/api/salud.py     endpoints de salud
app/api/v1/          endpoints REST (versión 1)
app/crud/            consultas a la base de datos
app/models/          mapeo ORM de las tablas existentes
app/schemas/         contratos de entrada y salida (Pydantic)
app/core/            configuración, conexión, errores, registro (logs) y middleware
migrations/          cambios de esquema en SQL numerado (ver migrations/README.md)
docs/db/esquema.sql  esquema de referencia de la base (sin datos)
tests/unitarias/     pruebas sin base de datos
tests/integracion/   pruebas contra MySQL real (base aislada gmingenieros_test)
```

## Flujo de trabajo con Git

- `main`: producción. Solo recibe merges desde `dev` (o `hotfix/*`), cada uno con su versión.
- `dev`: integración. Siempre debe pasar el CI.
- `feature/*`, `fix/*`: una rama por tarea, creada desde `dev` y fusionada mediante pull request.
- Mensajes de commit con [Conventional Commits](https://www.conventionalcommits.org/es/) en español (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`).
