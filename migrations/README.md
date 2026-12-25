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
| 002 | Retiro de los procedimientos y vistas heredados del flujo de ventas anterior (sin uso, confirmado por Gerencia) y de la tabla vacía `pagoscuotas`. |
| 003 | Catálogo de servicios en dos niveles (`cat_linea_servicio`, `cat_tipo_entregable`), entregable por concepto y tipo de operación SUNAT (catálogo 51). |
| 004 | Notas de crédito que modifican una o varias facturas (`notacredito_referencia`) con importe afectado y sustento; validaciones de cliente, moneda, fecha y totales. |
| 005 | Cuentas de la empresa (`tes_cuenta_empresa`) y trazabilidad de depósitos: canal, quién depositó (obligatorio en efectivo), cuenta destino, voucher y número de operación único. |
| 006 | Tasas de IGV y detracción por vigencia (`par_tasa`, sin superposición) y parámetros del negocio (`par_parametro`: umbral de detracción y tolerancias). |
| 007 | Series (`fac_serie`) y correlativos numéricos: sin duplicados, sin saltos y sin renumeración. |
| 008 | Corrección de la semilla del catálogo: SST / SPCI (Sistema de Protección Contra Incendios) y PAC / Locación de servicios. |
| 009 | Maestros: tipo de documento SUNAT (cat. 06) con validación del RUC en la base, una sola dirección principal por cliente, línea de servicio y ámbito (`proyecto_ubicacion`) del proyecto, y datos de experiencia del contrato (objeto, suscripción, consorcio). |
| 010 | Adendas y modificatorias con variación de importe con signo (adicional o reducción); el monto vigente del contrato lo calcula la API. |
| 011 | Facturación: borradores (`fac_borrador` y detalle), copia de los datos del adquirente y enlaces XML/CDR en el comprobante, cuotas de facturas al crédito (`comprobante_cuota`) y tipo de nota de crédito del catálogo SUNAT 09. |
| 012 | Nota de crédito tipo 13 (ajuste de montos y/o fechas de pago): solo sobre facturas al crédito, con importe 0.00 y su propio cronograma de cuotas. |
| 013 | Detracciones: monto depositado, depositante (cliente o GM, autodetracción), constancia única y fecha validada; extracto de la cuenta de detracciones (`tes_movimiento_detraccion`) y feriados (`par_feriado`, 2024-2027) para los plazos. |
| 014 | Cobranzas: depósitos con anulación (sin borrado) y número de operación único entre vigentes; quién aplicó cada pago; ajustes de saldo con naturaleza (faltante o excedente) y ciclo de aprobación; abonos de los estados de cuenta bancarios (`tes_movimiento_bancario`) para la conciliación. |
| 015 | Migración histórica: bitácora inmutable de correcciones (`sis_correccion_historica`) y verificación `sis_exigir`. |
| 016 | Histórico: emisor GM (H-15), tipo de operación de las facturas (H-03) y unidad de medida SUNAT (H-17). |
| 017 | Histórico: cálculo de las detracciones por depositar sin porcentaje o monto (H-23). |
| 018 | Histórico: reclasificación de los 49 textos de servicio al catálogo de entregables. |
| 019 | Histórico: línea de servicio de los proyectos según lo facturado (H-13). |
| 020 | Histórico: voucher de 246 depósitos tomado del Excel de control (H-09). |
| 021 | Histórico: detracción de las 39 facturas sin ella y su tipo de operación (H-02, H-03). |
| 022 | Histórico: tipo de nota SUNAT y línea de detalle de las 78 notas de crédito (H-19). |
| 023 | Histórico: dirección principal de los clientes y dirección faltante tomada del Excel (H-12). |
| 024 | Corrección del registro de un comprobante: el borrador guarda el comprobante que reemplazará al emitirse (`IdComprobanteCorregido`) y el motivo. |
| 025 | Lote 1 (Naylamp y consorcios): nombre oficial, línea y ámbito de 10 proyectos; sus 10 contratos y la adenda de 11 Puentes; vínculo de 45 facturas con su contrato; entregable «Servicio PAC» en 11 Puentes y Puente Coishco. Bitácora y `aud_evento`. |
| 026 | Cierre del lote 1: número exacto, objeto y observación del contrato de Fortaleza; entregable «Servicio PAC» en las 6 líneas de Juanjuí. Bitácora y `aud_evento`. |
| 027 | Lote 2 (CESEL S.A.): nombre oficial, línea y ámbito de 6 proyectos; consolidación del Corredor Vial Apurímac - Cusco T3 ST3 (partido en 3 proyectos: uno se reutiliza para su EIA-SD y otro, vacío, se elimina); su contrato y 2 adendas con 9 facturas vinculadas; las NC E001-59 y E001-60 (tipo 13) pasan a modificar E001-231, con sus cuotas (H-04, H-18); entregables, 2 descripciones (H-29) y la fecha de una detracción (H-20). Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote2_cesel.sql`. |
| 028 | Lote 3 (ECOCEL Soluciones Ambientales): nombre oficial, línea y ámbito de 7 proyectos; los caminos vecinales de Cajamarca quedan en un solo proyecto (el vacío se elimina con sus 4 filas de `bkproyectoxobjetoestudio`, guardadas en la bitácora) y E001-245 pasa a «Expedientes individuales» de PAC; contrato de Cerro Blanco con sus 4 facturas (H-14); fecha de emisión de E001-250 y E001-296 (H-30); E001-293 y E001-303 al crédito con su cuota (H-18); 9 detracciones pendientes quedan registradas con su constancia SPOT, depositadas por el cliente (H-22, H-21). Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote3_ecocel.sql`. |
| 029 | Lote 4 (FCISA): nombre oficial de 2 proyectos y ámbito de la Vía Expresa Santa Rosa; su contrato principal con 2 facturas (H-14); E001-195 pasa a «Expedientes individuales» de PAC; condición de pago y cuotas de las 3 facturas (H-18); la detracción de E001-212 queda registrada con su constancia SPOT y las 3, depositadas por el cliente con el código 022 (H-22, H-21); monto y número de operación del abono de E001-189 del 14/02/2022 según el estado de cuenta del BBVA (H-09). Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote4_fcisa.sql`. |
| 030 | Lote 5 (GBO Ingenieros): nombre oficial y ámbito (departamento) de su proyecto, sin contrato; condición de pago al contado de sus 3 facturas (H-18); observación del PDF de E001-187 (H-31) y de su detracción no ubicada, cuyo PDF no trae leyenda SPOT (H-23); número de operación y canal de 2 abonos según el estado de cuenta del BBVA (H-09). Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote5_gbo.sql`. |
| 031 | Lote 6 (GEOCONSULT): nombre oficial y ámbito de los proyectos de los consorcios GEOCONSULT - PM PERU y EPCM - GEOCONSULT; contrato principal de la orden de servicio S/N con sus 4 facturas (H-14); E001-49 y su NC E001-6 pasan a EPCM CONSULTING con su dirección y se desactiva la dirección de EPCM copiada en el consorcio (H-32, nuevo); entregables de los 15 comprobantes de Evitamiento de Huancayo; E001-207 al contado (H-18); observación del PDF de E001-83 (H-31); depositante, código y número de operación de 5 detracciones (H-21). No toca pagos, depósitos ni constancias. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote6_geoconsult.sql`. |
| 032 | Lote 7 (monitoreo ocupacional de SAN ANTONIO y PACIFIC PERU CARGO): el servicio de 2018 (propuesta PTE-2018-55) sale del proyecto genérico «MONITOREO OCUPACIONAL» a un proyecto nuevo de SST con ámbito en Santa Anita y los dos clientes (H-13; primera migración que crea un proyecto); contratos principales de las órdenes de servicio OS-00000592 y OS-00001705, cada una con sus 2 facturas (H-14); descripciones literales de su PDF (H-29); depositante, código 037 y número de operación de 4 detracciones (H-21); razón social de PACIFIC PERU CARGO S.A.C. según SUNAT (H-33, nuevo). Los comprobantes conservan su ID. No toca pagos, depósitos, constancias, condición de pago, direcciones ni los comprobantes de 2017 y del otro cliente. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote7_monitoreo_ocupacional.sql`. |
| 033 | Lote 8 (SECRETARIA TECNICA DEL CONSEJO FISCAL, MEF): nombre oficial, ámbito (Magdalena del Mar) y línea SST del proyecto, con el mismo ID; la línea VIAL venía de clasificar «EVALUACION-DISEÑO» como evaluación de diseño vial (018 y 019) (H-13); contrato principal de la Orden de Servicio N° 0000101, sin fechas de inicio ni de fin, con E001-210 al 100 % (H-14); E001-210 pasa a «Monitoreo ocupacional» (SST) y queda al crédito con su cuota (H-18); depositante, código 022 y número de operación de su detracción (H-21); número de operación y canal de su abono del BCP (H-09). No toca montos, pagos, constancias, vouchers ni la dirección. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote8_consejo_fiscal.sql`. |
| 034 | Lote 9 (OBRASCON HUARTE LAIN S.A.SUC.DEL PERU, OHLA). Proyecto (H-13), con el mismo ID: nombre oficial, ámbito de la Red Vial N° 4 (Áncash, La Libertad y Lima), línea AMBIENTAL y sin contrato, porque no hay contrato firmado. Catálogo: nuevo tipo AMBIENTAL / «Levantamiento topográfico», al que pasan 4 facturas y la NC E001-57. Fecha de la NC E001-51 según su PDF (H-30). Condición de pago de las 11 facturas y cuotas de 10 facturas y de la NC tipo 13 E001-57 (H-18). Observación «CREDITO A 7 DIAS» en 3 facturas (H-31). Depositante, código y número de operación de 9 detracciones (H-21). Número de operación y canal de 8 abonos del BCP (H-09), la fecha del estado de cuenta en 2 de ellos (H-34, nuevo) y el retiro de un voucher equivocado. Texto de la dirección del cliente según sus PDF (H-12). Si el cliente no existe, no hace nada. No toca montos, pagos, constancias, IDs ni el saldo de E001-200. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote9_ohla.sql`. |
| 035 | Lote 10 (SIGT S.A. INGENIEROS CONSULTORES). Proyecto 18 (H-13), con el mismo ID: nombre oficial y ámbito en Apurímac; sigue en PAC. Contrato principal sin número del 24/05/2018 por S/ 358,731.35 con IGV (Liquidación N° 001) con sus 9 facturas, también las 3 anuladas; deja por facturar S/ 558.91 (H-14). Descripción literal del PDF en las 9 facturas (H-29). Código 022 y observación de las 6 detracciones registradas, sin depositante (H-21, en parte). Si el cliente no existe, no hace nada. No toca montos, pagos, depósitos, ajustes, constancias, la dirección, IDs ni saldos. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote10_sigt.sql`. |
| 036 | Lote 11 (PROJECT MANAGEMENT PERU S.A.C). Proyectos 34, 35 y 44 (H-13), con el mismo ID: nombre oficial y ámbito; siguen en PAC. El servicio de Pte. Pallar - Pte. Chagual sale del proyecto 53, compartido con otro cliente (que queda intacto), a un proyecto nuevo de PAC con sus 3 facturas, y el cliente deja el 53. Las 4 órdenes de servicio como contratos principales con todas sus facturas, también las anuladas (H-14). Entregable «Servicio PAC» en 3 facturas. Importe de la NC E001-54 según su PDF (H-05). Motivo literal de 3 NC (H-19) y descripción literal de 14 facturas (H-29). Condición de pago de 8 facturas, cuotas de 6 (H-18) y una observación (H-31). Dos comprobantes a la dirección principal y la duplicada inactiva (H-12). Depositante, código 022 y número de operación de las 13 detracciones registradas, con el depositante que la API ya deducía (H-21). Si el cliente no existe, no hace nada. No toca la razón social, pagos, depósitos, ajustes, constancias, IDs ni saldos. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote11_pm_peru.sql`. |
| 037 | Lote 12 (los 57 comprobantes de 2023 a 2026 de ISE, CVLL, ZANELLI, CVE, LIZANA, TÉCNICA Y PROYECTOS, CVSSM y OVENTENI). Nombre oficial, línea y ámbito de 12 proyectos, con el mismo ID (H-13); el 38 se fusiona en el 67. E001-313 pasa de CVLL a CVSSM con sus depósitos (H-32). Razón social de ISE y OVENTENI (H-33) y texto de 2 direcciones (H-12). Tipo de entregable PAC «Levantamiento topográfico». Fecha de E001-311 (H-30), E001-285 a 0101 (H-03), motivo de 5 NC (H-19), descripciones (H-29), condición de pago y cuotas (H-18) y observaciones (H-31). Sin contratos; ningún saldo cambia. Bitácora y `aud_evento`. Diagnóstico previo de solo lectura: `docs/db/verificacion_lote12.sql`. |
| 038 | Lote 13 (los 144 comprobantes restantes, de 71 clientes): con él, los 402 comprobantes quedan cubiertos por 025–038. Cursos en el proyecto 131 (CAPACITACION; el 20 y el 31 se fusionan en él), servicios SST y ESPARTANAS en proyectos nuevos, «Venta de activos» y EIA (H-13); tipo de entregable AMBIENTAL «Estudio de impacto ambiental». Importe de la NC E001-48 (H-05) y de E001-159 (H-35). Dirección (H-12), motivo de 10 NC (H-19), descripciones (H-29), condición de pago de 68 facturas y sus cuotas (H-18) y observaciones (H-31); los comprobantes sin nada que corregir quedan como REVISION. Sin contratos; ningún saldo cambia. Bitácora y `aud_evento`. Diagnóstico previo: `docs/db/verificacion_lote13.sql`. |
| 039 | Lote 14 (detracciones, según las constancias SPOT). Pasan a «no aplica» E001-99 y E001-285, que no superan S/ 700, y E001-93 y E001-241, anuladas (H-36); E001-99 pierde la constancia de una compra de GM y pasa a 0101 (H-03). Los 19 cursos anulados sin detracción reciben la suya, «no aplica» (H-02). Depositante de 137 registradas (el que la API ya deducía) y código de 135 (H-21). Céntimos de la constancia en el depositado de ECOCEL E001-39 a E001-42: el único cambio de saldo (S/ −1.56). Observaciones (H-21 y H-37). Bitácora y `aud_evento`. Diagnóstico previo: `docs/db/verificacion_lote14.sql`. |
| 040 | Lote 15A (pagos y depósitos, según los estados de cuenta del BCP y del BBVA). Registra las 3 cuentas en soles de GM (corrientes del BBVA y del BCP y la de detracciones del BN) y la cuenta de destino de cada depósito del BBVA y del BCP (H-09). Corrige la fecha de 2 abonos (H-07, H-34), el número de operación de 16 y su enlace al estado de cuenta, los céntimos truncados de CVSSM y HARIUS, el abono único de EPCM-GEOCONSULT (S/ 3,811.95; el depósito duplicado 296 se elimina) y reasigna sobrepagos dentro de su depósito (ISE, ECOCEL) (H-10, H-11). Registra 2 abonos que faltaban: ISE E001-324 y ZANELLI E001-299, que pasa a autodetracción (H-38, H-21). Cambian 16 saldos (Σ S/ 117,598.04 → 74,454.76). Verifica los 9 clientes por RUC; sin ellos no hace nada. Bitácora y `aud_evento` («sistema:migracion_040»). |
| 041 | Lote 15B (correcciones objetivas de pagos y depósitos, según los estados de cuenta del BCP y del BBVA). Registra 2 abonos que faltaban: CROVISA E001-81 (BBVA, operación 399, transferencia) y CESEL E001-144 (BCP, operación 070010) (H-38). Número de operación de 8 depósitos (CROVISA E001-80, PUENTES PIURA E001-116 y 6 de CARE) (H-09); 3 depósitos de CARE pasan del BCP al BBVA con su cuenta (H-39). Céntimos del abono de PUENTES PIURA E001-116 (H-10). Detracción de E001-77 depositada por el cliente (H-21) y monto de la no ubicada de E001-76 con la NC E001-14 (H-10). Cambian 5 saldos (Σ S/ 74,454.76 → 62,866.95). Verifica los 5 clientes por RUC y las cuentas de cobro de GM; sin los clientes no hace nada. No toca SIGT, los abonos «YCA» ni las decisiones de Gerencia y Contabilidad. Bitácora y `aud_evento` («sistema:migracion_041»). Diagnóstico previo: `docs/db/verificacion_lote15b.sql`. |
| 042 | Lote 15C (cierre de los datos de los depósitos, según los EECC del BCP y del BBVA en Drive). Céntimos truncados de 11 depósitos y de su única aplicación (H-10). Número de operación, canal del catálogo (TRANSFERENCIA o DEPOSITO_VENTANILLA) y enlace al voucher de esos 11 y de otros 22 depósitos sin voucher (H-09); en 196, 364 y 365 se quita la nota «Sin voucher» de la observación. Cambian 11 saldos (Σ S/ 62,866.95 → 62,861.87); quedan 3 depósitos sin voucher (#88, #281, #311). Verifica los 17 clientes por RUC y la cuenta de cobro de cada depósito; sin los clientes no hace nada. No toca SIGT (#281, #329, ajuste 1, depositante de E001-34 y E001-48), CARE (#287, #311, #312, operación 313), los abonos «YCA» ni las tolerancias que requieren un ajuste contable. Bitácora y `aud_evento` («sistema:migracion_042»). |
| 043 | Saneamiento final antes del despliegue (solo estructura; ningún dato cambia). Retira los 13 procedimientos heredados de ventas que quedaban (contratos de proyectos v1 y v2, proyectos por cliente y objetos de estudio), que escribían sin pasar por la API ni dejar auditoría; no toca los de los catálogos compartidos (`ListaDepartamentos/Provincia/DistritoUbigeo`, `listar_bancos`) ni los de otros sistemas. Agrega `trg_proyecto_ubicacion_bu_validar`, espejo en UPDATE de la validación del ámbito contra el ubigeo. Retira 9 índices de una columna que repetían el prefijo de otro índice (las llaves foráneas siguen cubiertas) y la columna muerta `proyectos.Servicio`, vacía (se detiene si tuviera texto). No elimina tablas: puede aplicarse también sobre la base compartida. |

## Prefijos de las tablas propias del sistema de ventas

| Prefijo | Ámbito |
|---|---|
| `iam_` | Identidad y acceso |
| `aud_` | Auditoría |
| `cat_` | Catálogos |
| `par_` | Parámetros y tasas |
| `fac_` | Facturación (series) |
| `tes_` | Tesorería (cuentas de la empresa) |
| `sis_` | Control interno (migraciones) |

Las tablas heredadas de ventas (`comprobantespago`, `notascredito`, `depositosbanco`, `pagosfactura`, `detracciones`, `contratantes`, `proyectos`, etc.) conservan su nombre. Las extensiones de una tabla heredada llevan su nombre como prefijo (`notacredito_referencia`, `proyecto_ubicacion`). Las tablas de otros módulos no se modifican.

Las correcciones de datos históricos pendientes están en `docs/migracion-historica.md`.
