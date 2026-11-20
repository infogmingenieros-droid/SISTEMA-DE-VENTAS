# Migraciones de base de datos

Todo cambio de esquema se hace mediante archivos SQL numerados en esta carpeta. Nunca se modifica el esquema a mano ni desde el ORM.

## Convención

```
migrations/
  001_descripcion_corta.sql
  002_descripcion_corta.sql
  ...
```

- Numeración correlativa de tres dígitos, sin saltos ni reutilización.
- Un archivo por cambio lógico, con encabezado: objetivo, autor, fecha y forma de revertirlo.
- Una migración aplicada **nunca se edita**. Para corregirla se crea una nueva.
- Las migraciones de datos (saneamiento) se separan de las de estructura.

## Línea base

El punto de partida es `docs/db/esquema.sql`: el volcado de estructura (sin datos) de la base `gmingenieros`. La migración `001` se aplica sobre ese estado.

## Ejecutor

```powershell
uv run python -m app.herramientas.migrar             # estado: aplicadas y pendientes
uv run python -m app.herramientas.migrar --aplicar   # aplica las pendientes en orden
```

- Usa la base de `.env` (`DB_HOST`, `DB_PORT`, `DB_NAME`) con el usuario `MIGRACIONES_DB_USER` (o `DB_USER`). Fuera de producción solo acepta bases locales; en producción exige además `--confirmar-produccion`.
- Cada migración aplicada queda en la tabla `sis_migracion` con su checksum SHA-256. Si un archivo aplicado cambia, el ejecutor se detiene.
- MySQL confirma cada sentencia DDL por separado: si una migración falla a mitad, el ejecutor indica la sentencia, se corrige a mano y se vuelve a ejecutar.
- Las pruebas de integración aplican estas mismas migraciones sobre `gmingenieros_test`, así que todo cambio de esquema queda probado en el CI.

## Flujo de aplicación

1. Se aplica **primero en el MySQL local de Docker** (`127.0.0.1:3308`).
2. Se revisa y audita en MySQL Workbench.
3. Solo con aprobación explícita se aplica en el entorno de despliegue.

## Historial

| Versión | Contenido |
|---|---|
| 001 | Identidad y acceso (`iam_*`: usuarios, roles, permisos, sesiones), auditoría inmutable (`aud_evento`) y matriz de permisos aprobada. No modifica la tabla heredada `usuarios`. |
