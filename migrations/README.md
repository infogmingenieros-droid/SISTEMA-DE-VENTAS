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

## Flujo de aplicación

1. Se aplica **primero en el MySQL local de Docker** (`127.0.0.1:3308`).
2. Se revisa y audita en MySQL Workbench.
3. Solo con aprobación explícita se aplica en el entorno de despliegue.
