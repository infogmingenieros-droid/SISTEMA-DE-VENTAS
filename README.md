# GM Ventas Backend

API REST del sistema de ventas y facturación de **GM Ingenieros y Consultores S.A.C.** (RUC 20555841095).

Cubre proyectos y contratos, comprobantes (facturas `01` y notas de crédito `07`), detracciones (SPOT), cobranzas y conciliación con estados de cuenta bancarios, cuentas por cobrar y reportes gerenciales y de experiencia de la empresa.

> **Estado:** en evolución de API de solo lectura a sistema transaccional completo. Completado: plataforma, identidad, permisos, auditoría, saneamiento del esquema, maestros, facturación, detracciones, cobranzas, cuentas por cobrar y reportes. En curso: migración histórica (correcciones exactas aplicadas).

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

# 4. Migraciones de esquema pendientes (ver migrations/README.md)
uv run python -m app.herramientas.migrar --aplicar

# 5. Primer administrador (solo la primera vez; la clave se pide de forma oculta)
uv run python -m app.herramientas.crear_admin --usuario <usuario> --correo <correo> --nombre "<Nombre>"

# 6. API en http://127.0.0.1:8000 (documentación interactiva en /docs)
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

## Seguridad: autenticación, permisos y auditoría

**Sesión.** `POST /api/v1/auth/login` devuelve un token de acceso JWT de 15 minutos, que el frontend envía en `Authorization: Bearer`. También fija una cookie `httpOnly`, `Secure` y `SameSite` con el token de refresco: JavaScript no puede leerla. `POST /api/v1/auth/refrescar` canjea la cookie por un token nuevo y la **rota**. Si alguien presenta una cookie ya canjeada (señal de robo), se cierra la sesión completa. Una sesión dura como máximo 12 horas.

**Validación en cada solicitud.** Además de la firma del token, la API comprueba en la base que el usuario siga activo y que su sesión no se haya cerrado. Los permisos también se leen de la base: un cambio de rol o una desactivación surten efecto de inmediato.

**Contraseñas.** Se guardan con hash Argon2id; nunca se guardan ni se registran en claro. La política sigue NIST SP 800-63B: mínimo 12 caracteres, sin claves comunes y sin contener el usuario o el correo. Tras 5 intentos fallidos el usuario se bloquea 15 minutos. Un administrador puede desbloquearlo antes. Las claves asignadas por un administrador son temporales y deben cambiarse en el primer ingreso.

**Permisos (RBAC).** Cada endpoint exige un permiso `modulo:accion`. Matriz aprobada:

| Permiso | Administrador | Gerencia | Ventas | Contabilidad | Practicante |
|---|:-:|:-:|:-:|:-:|:-:|
| usuarios:gestionar, parametros:gestionar | ✔ | | | | |
| auditoria:leer | ✔ | ✔ | | | |
| clientes:leer, proyectos:leer, comprobantes:leer, detracciones:leer, cobranzas:leer, reportes:leer | ✔ | ✔ | ✔ | ✔ | asignable |
| clientes:escribir, proyectos:escribir | ✔ | ✔ | ✔ | | |
| comprobantes:borrador | ✔ | ✔ | ✔ | ✔ | |
| comprobantes:emitir, comprobantes:anular, detracciones:gestionar | ✔ | ✔ | | ✔ | |
| cobranzas:registrar, conciliacion:gestionar, ajustes:aprobar_menor | ✔ | ✔ | | ✔ | |
| ajustes:aprobar_mayor, reportes:gerenciales | ✔ | ✔ | | | |

Al Practicante se le asignan individualmente permisos de lectura de los módulos operativos que corresponda. La base de datos impide asignarle cualquier otro permiso.

**Auditoría.** Cada inicio de sesión (exitoso o fallido), bloqueo, cierre de sesión y cambio administrativo queda en `aud_evento`. Cada evento registra quién lo hizo, qué cambió (antes y después), cuándo, desde qué IP y con qué `request_id`. El evento se guarda en la misma transacción que la operación, y los triggers de la base impiden modificarlo o borrarlo. Se consulta en `GET /api/v1/auditoria`.

## Reglas del modelo de ventas protegidas en la base

Además de la API, la base de datos impide estados inválidos aunque alguien escriba directamente en ella (detalle en `migrations/README.md`):

- **Numeración:** cada serie (`fac_serie`) lleva su último correlativo. Un número no puede repetirse ni saltar al siguiente disponible, y la numeración de un comprobante registrado no se modifica.
- **Notas de crédito:** una NC modifica una o varias facturas del mismo cliente y moneda, con el importe afectado en cada una. Ninguna factura recibe más crédito que su total, y una NC no reparte más que su propio total. Si modifica varias facturas, la API exige el sustento (regla SUNAT).
- **Depósitos:** cada depósito registra su canal. En EFECTIVO se exige quién depositó. La cuenta de destino debe coincidir con el banco y la moneda, y el número de operación no se repite entre los depósitos vigentes. Un depósito se anula (no se borra) y solo si no tiene pagos ni está conciliado; uno anulado ya no se modifica ni recibe pagos.
- **Ajustes de saldo:** solo en facturas, con su naturaleza (faltante o excedente) y un ciclo de aprobación que la base hace cumplir (pendiente → aprobado o rechazado; aprobado → anulado). Su importe, tipo y factura no cambian después del registro.
- **Tasas:** el IGV y la detracción se aplican según la fecha de emisión (por ejemplo, 10 % hasta el 31/03/2018 y 12 % desde el 01/04/2018). Los periodos de vigencia no se superponen, y el comprobante guarda la tasa usada.
- **Catálogo:** cada concepto facturado apunta a una línea de servicio y un tipo de entregable.
- **Clientes:** el tipo de documento sigue el catálogo SUNAT 06, y la base valida el dígito verificador del RUC. Cada cliente tiene una sola dirección principal y debe estar activa.
- **Proyectos y contratos:** el ámbito del proyecto se registra con códigos de ubigeo INEI (departamento, provincia o distrito). Las adendas dependen de un contrato principal del mismo cliente, proyecto y moneda. Si GM contrató en consorcio, el principal registra el nombre del consorcio y el porcentaje de participación.

## Facturación

1. **Borrador.** Ventas (o Contabilidad) prepara la factura: cliente, dirección, proyecto, contrato, moneda, condición de pago, líneas con el servicio del catálogo y, si es al crédito, las cuotas. La respuesta incluye una vista previa con las tasas del día: valor de venta, IGV, total, detracción y neto pendiente.
2. **Emisión.** Contabilidad emite el borrador. En una sola transacción, el sistema:
   - asigna el siguiente número de la serie (bloqueándola, para que no se repita);
   - toma el IGV y la detracción vigentes en la fecha de emisión;
   - copia los datos del cliente al comprobante;
   - registra las cuotas y la detracción (`PENDIENTE` si corresponde y `NO_APLICA` si no).

   La fecha no puede ser futura ni romper el orden de la serie.
3. **Archivos.** Después de emitir en el portal de SUNAT, se registran los enlaces https al PDF, XML y CDR.

**Detracción:** procede si la operación está sujeta (por defecto, código 022) y el total en soles supera el monto mínimo (S/ 700). Se calcula en soles y se redondea a soles enteros. En dólares se usa el tipo de cambio del comprobante.

**Crédito:** las cuotas deben vencer después de la emisión y sumar el neto pendiente de pago (total menos detracción), como exige la R.S. 193-2020/SUNAT.

**Notas de crédito:** se elige el tipo del catálogo SUNAT 09. El cliente, la moneda y el proyecto se toman de la factura. Una nota puede modificar varias facturas indicando el importe de cada una y el sustento. Las anulaciones y devoluciones totales:
- copian las líneas de la factura si no se indican;
- deben cubrir todo lo pendiente;
- requieren el permiso `comprobantes:anular`;
- dejan sin efecto la detracción si aún no se había depositado.

Lo emitido en SUNAT se corrige con una nota de crédito. El **registro** de un comprobante sí admite mantenimiento:

- **Datos internos** (proyecto, contrato, observación): se editan en cualquier momento (`comprobantes:borrador` o `comprobantes:emitir`), por ejemplo para reasignar facturas cuando un proyecto se divide en dos. Si cambia el proyecto y no se indica contrato, el del proyecto anterior se quita.
- **Corrección** (`comprobantes:emitir`): si el registro no coincide con el comprobante emitido (cliente, fecha, importes, líneas, cuotas), se abre un borrador con sus datos. Al emitirlo, reemplaza al registro con la misma serie y número y, salvo que se indique otra, la misma fecha. La auditoría guarda el antes y el después (acción `CORREGIR`).
- **Eliminación** (`comprobantes:anular`): para un registro hecho por error, por ejemplo duplicado. Su número queda libre para registrarlo de nuevo.

Corregir y eliminar solo son posibles si nada depende del registro: pagos aplicados, notas de crédito, ajustes de saldo, detracción con constancia o depósito, u otros borradores en curso. El detalle del comprobante lista estos `bloqueos`.

La **nota tipo 13** (ajuste de montos y/o fechas de pago) reprograma las cuotas de una factura al crédito:
- se emite por 0.00 (no altera el valor de venta ni el IGV);
- sus cuotas deben sumar el saldo neto pendiente: total, menos detracción, menos notas de crédito, menos pagos;
- la factura conserva sus cuotas originales, y el detalle muestra el **cronograma vigente** (el de su última nota tipo 13).

## Detracciones

- **Plazos** (R.S. 183-2004/SUNAT, art. 16), calculados con días hábiles (sin sábados, domingos ni los feriados registrados):
  - **Cliente:** debe depositar hasta su primer pago o hasta el quinto día hábil del mes siguiente a la emisión, lo que ocurra primero. La anotación en su Registro de Compras se asume en el mes de emisión, así que el vencimiento es estimado.
  - **GM (autodetracción):** si el cliente pagó el total sin depositar, GM debe depositar dentro del quinto día hábil siguiente.

  `GET /detracciones/vencimientos` lista lo pendiente por fecha de vencimiento.
- **Constancias:**
  - se registra el número (único), la fecha, el monto depositado, quién depositó y el enlace https;
  - si el monto difiere del calculado, se exige una observación;
  - `no-ubicada` marca las constancias que el cliente informa pero que no aparecen.
- **Conciliación:** se importa el extracto de la cuenta de detracciones del Banco de la Nación (`POST /detracciones/movimientos`). El sistema concilia y registra la constancia solo con evidencia inequívoca:
  - el mismo número de constancia;
  - el comprobante informado en el depósito, si el RUC depositante es el del cliente o el de GM;
  - un único candidato del cliente por el mismo monto.

  Lo demás queda pendiente u observado para conciliar a mano. Un depósito ya importado no se duplica.

## Cobranzas

- **Depósitos:**
  - se registran en una cuenta corriente o de ahorros de GM, de la que toman el banco y la moneda;
  - el número de operación es obligatorio y la fecha de abono no puede ser futura;
  - los pagos en efectivo se registran como el depósito bancario final (`canal = EFECTIVO`) con quién lo depositó;
  - un depósito se corrige (`PATCH`) o se anula con su motivo; nunca se borra.
- **Aplicación de pagos:** un depósito se aplica a una o varias facturas de un mismo cliente, y una factura recibe pagos de varios depósitos. Cada pago tiene dos topes:
  - el de la factura (`tope_pago`): el saldo más la tolerancia, o el total si la detracción aún no se depositó (autodetracción);
  - lo disponible en el depósito.

  Si las monedas difieren, el pago indica el tipo de cambio. Un pago aplicado por error se revierte con su motivo.
- **Estado de cobranza** (`GET /cobranzas/facturas/{id}`): saldo = total − notas de crédito − detracción a cargo del cliente − pagos ∓ ajustes.
  - La detracción se descuenta si la deposita el cliente.
  - Si la deposita GM (autodetracción), el cliente paga el total.
  - Mientras no esté depositada, lo pagado se interpreta como el neto o como el total, según a cuál se acerque más.
- **Ajustes de saldo:** cierran diferencias por redondeo, comisiones bancarias, tipo de cambio, penalidades, compensaciones o liquidaciones, siempre con su sustento.
  - Contabilidad los aprueba mientras la suma de ajustes aprobados de la factura no supere S/ 5.00 o US$ 2.00 (`par_parametro`).
  - Por encima aprueba Gerencia: el ajuste queda pendiente hasta su aprobación o rechazo.
  - Al aprobar se verifica que el ajuste siga cabiendo en el saldo.
- **Conciliación bancaria:** se importan los abonos del estado de cuenta de cada cuenta de GM (BCP, BBVA). El sistema concilia automáticamente solo con evidencia inequívoca:
  - el mismo número de operación y monto;
  - o un único depósito y un único abono con la misma fecha y monto (transferencias desde otros bancos).

  El resto queda por identificar. A mano se concilia con un depósito, se registra el depósito desde el abono o se marca `NO_COBRANZA` (p. ej., una transferencia entre cuentas propias). `GET /cobranzas/conciliacion` resume la cuenta en un periodo.

## Cuentas por cobrar y reportes

Todos los reportes parten del mismo **saldo único** de cada factura (el del estado de cobranza), calculado a una **fecha de corte**: solo cuentan las notas de crédito, los pagos, los ajustes y los depósitos de detracción fechados hasta ese día. Se entregan en JSON o como archivo (`formato=xlsx` o `formato=pdf`).

- **Cuentas por cobrar** (`GET /reportes/cuentas-por-cobrar`): antigüedad de saldos por cliente y por factura en tramos (por vencer, 1-30, 31-60, 61-90, 91-180, 181-360 y más de 360 días).
  - Las facturas al crédito vencen según su cronograma vigente (la última nota tipo 13 o sus cuotas); al contado, en la emisión.
  - Los pagos cubren primero las cuotas más antiguas.
  - Los pagos de más se informan aparte.
- **Estado de cuenta** (`GET /reportes/estado-de-cuenta`): la cuenta corriente del cliente en una moneda, con saldo inicial y saldo acumulado.
  - Cargos: las facturas.
  - Abonos: las notas de crédito, la detracción que depositó el cliente, los pagos y los ajustes.
  - El saldo final incluye la detracción que el cliente aún debe depositar en el Banco de la Nación, y se informa aparte.
- **Experiencia del postor en la especialidad** (`GET /reportes/experiencia`): los comprobantes de pago que acreditan experiencia para las licitaciones (Ley 32069), con los datos del anexo de experiencia de las bases estándar.
  - Datos de cada comprobante: cliente, objeto, contrato u O/S, fechas del comprobante, de la cancelación y de la conformidad, consorcio y porcentaje, moneda, importe, tipo de cambio, monto en soles y monto facturado acumulado.
  - Acreditación de la cancelación: los depósitos y la constancia de detracción.
  - Por línea de servicio o entregable, solo cuenta la parte de los conceptos de esa especialidad.
  - Por defecto incluye solo los comprobantes cancelados de los últimos 15 años. `orden=MONTO&limite=20` arma las 20 contrataciones de mayor monto.
- **Resumen gerencial** (`GET /reportes/resumen-gerencial`): facturación, notas de crédito y cobranza del año por mes, valor de venta por línea de servicio, cobranza por banco, cuentas por cobrar y alertas de detracciones.

## Módulos de la API (v1)

| Módulo | Rutas | Permisos |
|---|---|---|
| Autenticación | `/auth/login`, `/auth/refrescar`, `/auth/logout`, `/auth/yo`, `/auth/cambiar-clave` | sesión |
| Usuarios y roles | `/usuarios`, `/roles`, `/permisos` | `usuarios:gestionar` |
| Auditoría | `/auditoria` | `auditoria:leer` |
| Clientes | `/clientes`, `/clientes/{id}/direcciones` | `clientes:leer` / `clientes:escribir` |
| Proyectos y contratos | `/proyectos`, `/proyectos/{id}/clientes`, `/proyectos/{id}/contratos`, `/contratos/{id}`, `/contratos/{id}/documentos` | `proyectos:leer` / `proyectos:escribir` |
| Catálogo de servicios | `/catalogo/lineas-servicio`, `/catalogo/entregables` | lectura con sesión / `parametros:gestionar` |
| Parámetros, tasas y series | `/parametros`, `/tasas`, `/tasas/vigente`, `/series` | lectura con sesión / `parametros:gestionar` |
| Cuentas de la empresa | `/cuentas-empresa` | `cobranzas:leer` / `conciliacion:gestionar` |
| Referencias | `/bancos`, `/monedas`, `/ubigeos` | sesión |
| Facturación | `/borradores`, `/borradores/{id}/emitir`, `/borradores/{id}/descartar`, `/borradores/correcciones` | `comprobantes:leer` / `comprobantes:borrador` / `comprobantes:emitir` (+ `comprobantes:anular` para anulaciones) |
| Comprobantes | `/comprobantes`, `/comprobantes/{id}` (GET y PATCH), `/comprobantes/{id}/enlaces`, `/comprobantes/{id}/eliminar` | `comprobantes:leer` / `comprobantes:borrador` o `comprobantes:emitir` / `comprobantes:anular` |
| Detracciones | `/detracciones`, `/detracciones/vencimientos`, `/detracciones/resumen`, `/detracciones/{id}/constancia`, `/detracciones/{id}/no-ubicada`, `/detracciones/movimientos` (extracto y conciliación) | `detracciones:leer` / `detracciones:gestionar` |
| Feriados | `/feriados` | lectura con sesión / `parametros:gestionar` |
| Cobranzas | `/cobranzas/depositos`, `/cobranzas/depositos/{id}/aplicaciones`, `/cobranzas/depositos/{id}/anular`, `/cobranzas/aplicaciones/{id}/revertir`, `/cobranzas/facturas` | `cobranzas:leer` / `cobranzas:registrar` |
| Ajustes de saldo | `/cobranzas/ajustes`, `/cobranzas/ajustes/{id}/aprobar`, `/rechazar`, `/anular` | `cobranzas:leer` / `cobranzas:registrar` / `ajustes:aprobar_menor` / `ajustes:aprobar_mayor` |
| Reportes | `/reportes/cuentas-por-cobrar`, `/reportes/estado-de-cuenta` (JSON, Excel o PDF) | `reportes:leer` |
| Reportes gerenciales | `/reportes/experiencia`, `/reportes/resumen-gerencial` (JSON, Excel o PDF) | `reportes:gerenciales` |
| Conciliación bancaria | `/cobranzas/movimientos`, `/cobranzas/movimientos/reprocesar`, `/cobranzas/movimientos/{id}/conciliar`, `/registrar-deposito`, `/excluir`, `/reabrir`, `/cobranzas/conciliacion` | `cobranzas:leer` / `conciliacion:gestionar` |

Los listados devuelven una página (`items`, `total`, `limite`, `desplazamiento`). Las ediciones usan `PATCH` parcial: solo cambian los campos enviados, y los obligatorios no aceptan `null`. Los maestros no se borran: se desactivan. Toda alta o cambio queda en la auditoría con los valores anteriores y nuevos.

## Convenciones de la API

- **Autenticación:** `401` cuando falta la sesión o no es válida (cabecera `WWW-Authenticate: Bearer`); `403` cuando falta el permiso. El `codigo` distingue cada caso, por ejemplo `TOKEN_EXPIRADO`, `SESION_INVALIDA`, `USUARIO_BLOQUEADO`, `CAMBIO_CLAVE_REQUERIDO` o `PERMISO_DENEGADO`.
- **Errores:** formato estándar [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457) (`application/problem+json`) con `type`, `title`, `status`, `detail`, `instance`, más `codigo` (estable, para el frontend), `request_id` y, en validaciones, `errores[]` con el campo inválido. Los detalles técnicos nunca se exponen.
- **Trazabilidad:** cada respuesta incluye `X-Request-ID`. Si el cliente envía uno válido, se reutiliza. El mismo identificador aparece en los logs (formato JSON en producción).
- **Reglas en la base:** cuando un trigger rechaza una operación (`SIGNAL 45000`), la API responde `422 REGLA_NEGOCIO` con el mensaje del trigger.
- **Salud:** `GET /salud` (proceso vivo) y `GET /salud/listo` (base de datos disponible), para el orquestador de despliegue.
- **Seguridad de configuración:** fuera de producción la API se niega a arrancar si la base no es local. En producción exige TLS verificado (`DB_SSL_CA` o `DB_SSL_CA_PEM`), salvo en la red privada de Railway.

## Despliegue (Railway)

La API se publica como contenedor (`Dockerfile`, Python 3.13 + dependencias de `uv.lock`, usuario sin privilegios). `railway.json` indica a Railway que construya con ese Dockerfile y use `GET /salud` como verificación de salud. Arranca con:

```
uvicorn main:app --host 0.0.0.0 --port $PORT --proxy-headers
```

**Arquitectura recomendada.** El navegador solo habla con el frontend: su servidor sirve la aplicación y reenvía `/api` a esta API por la red privada de Railway (`http://<servicio>.railway.internal:8000`). Así la cookie de sesión queda en el mismo origen (`SameSite=Lax`) y la API no necesita dominio público. Fije `PORT=8000` en la API para que esa dirección sea estable.

### Variables de entorno (producción)

| Variable | Obligatoria | Valor | Notas |
|---|---|---|---|
| `ENTORNO` | Sí | `produccion` | Activa las validaciones de producción (TLS, cookie segura). |
| `PORT` | — | `8000` | Railway la inyecta; fíjela para la red privada. |
| `DB_HOST` | Sí | Host de MySQL | Con el MySQL de Railway: `${{MySQL.MYSQLHOST}}` (`mysql.railway.internal`). |
| `DB_PORT` | Sí | Puerto | `${{MySQL.MYSQLPORT}}` o el de Aiven. |
| `DB_NAME` | Sí | Base | `${{MySQL.MYSQLDATABASE}}` o `gmingenieros`. |
| `DB_USER` / `DB_PASSWORD` | Sí | Usuario de la API | Con permisos de lectura y escritura sobre la base (sin DDL). |
| `DB_SSL_CA_PEM` | Según la base | Contenido del certificado CA (PEM) | Obligatorio con una base externa (p. ej. Aiven: su `ca.pem`). Se puede pegar con saltos de línea o escritos como `\n`. |
| `DB_SSL_CA` | Según la base | Ruta al certificado CA | Alternativa a `DB_SSL_CA_PEM` (no ambas). |
| `JWT_SECRETO` | Sí | ≥ 32 caracteres aleatorios | `python -c "import secrets; print(secrets.token_urlsafe(48))"`. Cambiarla cierra todas las sesiones. |
| `CORS_ORIGENES` | Sí | `["https://<dominio-del-frontend>"]` | Lista JSON. Además de CORS, valida el `Origin` del refresco de sesión: incluya el dominio público del frontend. |
| `DOCS_HABILITADA` | Recomendada | `false` | Oculta `/docs` y `/openapi.json`. |
| `LOG_FORMATO` / `LOG_NIVEL` | Recomendada | `json` / `INFO` | Registro estructurado con `request_id`. |
| `COOKIE_SEGURA` / `COOKIE_SAMESITE` | — | `true` / `lax` | Valores por defecto; `none` solo si el frontend estuviera en otro dominio. |
| `ACCESO_MINUTOS`, `SESION_HORAS`, `LOGIN_INTENTOS_MAX`, `LOGIN_BLOQUEO_MINUTOS` | — | 15, 12, 5, 15 | Valores por defecto de la sesión y del bloqueo de ingreso. |
| `MIGRACIONES_DB_USER` / `MIGRACIONES_DB_PASSWORD` | — | Usuario con DDL | Solo para la herramienta de migraciones; por defecto usa el de la API. |
| `HOST` | — | `::` | Solo si la red privada exige IPv6 (entornos antiguos de Railway). |

**TLS de la base.** En producción la API se niega a arrancar sin un certificado CA válido (verifica certificado y nombre del servidor). La única excepción es la red privada de Railway (`*.railway.internal`), cuyo tráfico ya viaja cifrado y no sale a internet. Un error de configuración nunca muestra los valores recibidos.

### Base de datos y migraciones (manuales)

El contenedor **no** ejecuta migraciones al arrancar: se aplican a mano cuando la base está lista y revisada.

1. **Carga inicial** (solo con un MySQL nuevo): importar el respaldo limpio del sistema de ventas (ver «Respaldo limpio para una base nueva»). Ya incluye la tabla de control `sis_migracion`.
2. **Estado y aplicación** desde el contenedor desplegado ([CLI de Railway](https://docs.railway.com/guides/cli)):

```bash
railway ssh --service <servicio-api>
python -m app.herramientas.migrar                                      # estado: aplicadas y pendientes
python -m app.herramientas.migrar --aplicar --confirmar-produccion     # aplica lo pendiente
```

3. **Primer administrador** (solo si la base no tiene usuarios del sistema; la clave se pide de forma oculta):

```bash
python -m app.herramientas.crear_admin --usuario <usuario> --correo <correo> --nombre "<Nombre>"
```

### Respaldo limpio para una base nueva

`app.herramientas.exportar_ventas` genera, desde la base local ya migrada y revisada, un `.sql` con **solo el sistema de ventas**, listo para un MySQL nuevo (Railway) o un esquema propio en Aiven:

```powershell
uv run python -m app.herramientas.exportar_ventas --verificar   # respaldos/ventas_limpio_<fecha UTC>.sql
uv run python -m app.herramientas.exportar_ventas --salida C:\ruta\ventas.sql
```

- **Incluye** las 45 tablas del sistema (23 propias, 17 heredadas que usa la API y los catálogos compartidos `bancos`, `empresaemisora`, `monedas`, `tiposcomprobante` y `ubigeo`) con sus datos; sus triggers; los 7 procedimientos propios (`sis_exigir` y `sp_validar_*`); y `sis_migracion`, para que el ejecutor de migraciones de la base nueva sepa qué versiones ya están aplicadas.
- **Excluye** las tablas de otros sistemas de GM y las heredadas sin uso; las cláusulas `DEFINER` (los objetos quedan a nombre de quien importa); los datos de `iam_sesion`, y las credenciales. Los usuarios se conservan porque la auditoría y los registros los referencian, pero inactivos, con un hash inutilizable y con cambio de clave obligatorio. En la base nueva se crea el Administrador real con `crear_admin`, que después puede reactivar a los demás desde *Usuarios* y restablecer su clave.
- **Salvaguardas:** se niega a correr con `ENTORNO=produccion` y exige que no haya migraciones pendientes. Si una tabla propia nueva (prefijos `iam_`, `aud_`, `cat_`, `par_`, `fac_`, `tes_`, `sis_`) no está en su lista, o una llave foránea sale del respaldo, se detiene. El archivo empieza con una verificación que detiene la importación si la base de destino no está vacía, así que nunca se mezcla con una base compartida.
- `--verificar` lo importa en una base temporal del mismo MySQL local. Compara filas y `CHECKSUM TABLE` de cada tabla, y cuenta triggers y procedimientos. Al terminar, borra esa base. Requiere que el usuario de migraciones pueda crear bases; en el Docker local lo es `root`.
- La carpeta `respaldos/` está en `.gitignore`: el archivo contiene datos reales y **nunca se versiona ni se comparte**.

Importación en la base nueva, que debe estar vacía:

```bash
mysql --host=<host> --port=<puerto> --user=<usuario> -p --default-character-set=utf8mb4 <base> < ventas_limpio_<fecha>.sql
```

Crear triggers con el binlog activo puede exigir el privilegio `SUPER` o `log_bin_trust_function_creators=1`. En Railway el usuario `root` lo tiene; en Aiven, comprobarlo primero en un *fork* del servicio.

### Prueba local de la imagen

```bash
docker build -t gm-ventas-backend .
docker run --rm -p 8000:8000 --env-file .env.produccion gm-ventas-backend   # archivo local, nunca versionado
```

## Estructura

```
main.py              punto de entrada ASGI (uvicorn main:app)
Dockerfile           imagen de producción (railway.json: construcción y salud en Railway)
app/aplicacion.py    fábrica de la aplicación: middleware, manejadores de error y routers
app/api/salud.py     endpoints de salud
app/api/v1/          endpoints REST (versión 1)
app/services/        casos de uso (reglas de negocio, transacciones y auditoría)
app/crud/            consultas a la base de datos
app/models/          mapeo ORM de las tablas
app/schemas/         contratos de entrada y salida (Pydantic)
app/seguridad/       contraseñas, tokens, catálogo de permisos y dependencias de autorización
app/herramientas/    migraciones, primer administrador y respaldo limpio (línea de comandos)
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
