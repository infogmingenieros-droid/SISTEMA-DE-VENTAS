# Migración histórica: correcciones identificadas

Registro de las inconsistencias detectadas en los datos históricos (base `gmingenieros` y el Excel de control de facturación) y de la regla con que se corregirá cada una en la **Fase 9 (migración histórica)**.

Mientras tanto, los datos históricos **no se modifican**. Las reglas nuevas del sistema (triggers, restricciones y validaciones de la API) rigen para los registros nuevos o modificados. Cada corrección se aplicará con una migración numerada, revisable y auditada.

## Avance de la Fase 9

Cada corrección es una migración numerada con verificaciones: si los datos no son los esperados, la migración falla y no aplica nada. Cada valor cambiado queda en la bitácora inmutable `sis_correccion_historica`, con su valor anterior y el nuevo, la migración y el hallazgo; con ella cualquier corrección se puede auditar o revertir.

Decisiones de Eleazar (2026-11-22):
- Los datos que vienen del Excel se cargan con migraciones versionadas.
- La base de producción está congelada, así que la copia de desarrollo está al día.
- Las 71 diferencias dentro de la tolerancia se cierran con una sola migración, con la conformidad de Contabilidad.
- Los seis textos ambiguos del catálogo y el proyecto 38 se clasifican como se indica abajo.

| Entrega | Migración | Hallazgo | Resultado en la base de desarrollo |
|---|---|---|---|
| 1 | 015 | — | Bitácora `sis_correccion_historica` y verificación `sis_exigir`. |
| 1 | 016 | H-15 | Emisor GM en los 402 comprobantes. |
| 1 | 016 | H-03 | Tipo de operación en 285 facturas: 209 con 1001 y 76 con 0101. Las 39 facturas de H-02 lo reciben en la entrega 2. |
| 1 | 016 | H-17 | Unidad de medida en los 324 conceptos: ZZ, y NIU en las 4 ventas de activo. |
| 1 | 017 | H-23 | Código, porcentaje y monto de las 34 detracciones por depositar; S/ 26,079 de monto completado en 25. |
| 1 | 018 | Catálogo | 320 conceptos con su entregable (las 4 ventas de activo no llevan). |
| 1 | 019 | H-13 | Línea de servicio en 70 de los 72 proyectos (los otros 2 solo tienen ventas de activo). |
| 2 | 020 | H-09 | Voucher en 246 de los 283 depósitos: cada voucher del Excel se emparejó con un único pago de la misma factura, fecha y monto. |
| 2 | 021 | H-02, H-03 | Detracción de las 39 facturas que no la tenían: 37 anuladas (no aplica), E001-212 pendiente con el enlace a su constancia y E001-288 con autodetracción pendiente de GM. Todas las facturas tienen ya tipo de operación (248 con 1001 y 76 con 0101). |
| 2 | 022 | H-19 | Tipo de nota SUNAT de las 78 notas de crédito según el prefijo de su motivo (01: 64, 02: 3, 03: 1, 04: 2, 05: 4, 13: 4) y una línea de detalle por nota. |
| 2 | 023 | H-12 | Dirección principal de los 75 clientes que tienen direcciones (la del comprobante más reciente) y la dirección de E001-101 tomada del Excel. |
| Lote 1 | 025 | H-13, H-14 | 10 proyectos de Naylamp Ingenieros, Ecocel y los consorcios Hidro Naylamp, Peruano Puentes Piura y Peruano Puentes Ancash, con los datos de sus contratos firmados: nombre oficial, ámbito (16 ubicaciones), 10 contratos principales y la adenda de 11 Puentes (S/ 71,517.69). Las 45 facturas quedan vinculadas a su contrato. Las 20 líneas de 11 Puentes y Puente Coishco pasan a «Servicio PAC». Cada cambio queda también en `aud_evento` («sistema:migracion_025»). |
| Lote 1 | 026 | H-14 | Cierre del lote con los contratos firmados: el contrato de Fortaleza queda con su número exacto (ECO-GG-CPS-18-002), el objeto literal de su Cláusula Segunda y su plazo en la observación. Las 6 líneas de Juanjuí (5 facturas y la NC E001-15) pasan a «Servicio PAC». Bitácora y `aud_evento` («sistema:migracion_026»). |
| Lote 2 | 027 | H-13, H-14, H-04, H-18, H-20, H-29 | CESEL S.A.: 6 proyectos con nombre oficial, línea y ámbito (11 ubicaciones). El Corredor Vial Apurímac - Cusco T3 ST3, partido en 3 proyectos, queda en uno (el 21) con su contrato, 2 adendas y sus 9 facturas; el 49 pasa a ser el EIA-SD de los tramos 3 y 5 (E001-148 y E001-149) y el 66, vacío, se elimina. Las NC E001-59 y E001-60 modifican E001-231 (al crédito) y registran sus cuotas; 15 líneas cambian de entregable; 2 descripciones y la fecha de una detracción quedan como en sus documentos. Bitácora y `aud_evento` («sistema:migracion_027»). |
| Lote 3 | 028 | H-13, H-14, H-18, H-21, H-22, H-30 | ECOCEL Soluciones Ambientales: 7 proyectos con nombre oficial, línea y ámbito (9 ubicaciones). Los caminos vecinales de Cajamarca, partidos en 2 proyectos, quedan en el 25 con sus 4 facturas; el 22, vacío, se elimina con sus 4 filas de objetos de estudio. Contrato de Cerro Blanco (ECO-GG-CPS-18-001, S/ 13,011.86) con sus 4 facturas. E001-245 pasa a «Expedientes individuales» de PAC; E001-250 y E001-296 quedan con la fecha de su PDF; E001-293 y E001-303 son al crédito con su cuota; 9 detracciones pendientes quedan registradas con su constancia SPOT. Bitácora (80 cambios) y `aud_evento` (30 eventos, «sistema:migracion_028»). |
| Lote 4 | 029 | H-09, H-13, H-14, H-18, H-21, H-22 | FCISA: 2 proyectos con nombre oficial (Vía Expresa Santa Rosa y Quebrada León) y el ámbito de Santa Rosa (3 distritos del Callao). Contrato principal de Santa Rosa (S/ 275,133.50, sin número) con E001-189 y E001-212; Quebrada León queda sin contrato. E001-195 pasa a «Expedientes individuales» de PAC; E001-189 es al contado y E001-195 y E001-212 al crédito con su cuota; la detracción de E001-212 queda registrada con su constancia SPOT y las 3, depositadas por el cliente con el código 022. El abono de E001-189 del 14/02/2022 pasa de S/ 10,529.00 a S/ 10,529.38 (operación 1061 del BBVA) y la factura queda pagada. Bitácora (27 cambios) y `aud_evento` (16 eventos, «sistema:migracion_029»). |
| Lote 5 | 030 | H-09, H-13, H-18, H-23, H-31 | GBO Ingenieros: el proyecto de la Carretera Longitudinal de la Sierra PE-3N queda con su nombre oficial y ámbito en el departamento de Cajamarca, sin contrato (no hay contrato ni orden de servicio). E001-187, E001-257 y E001-258 son al contado; E001-187 registra la observación de su PDF, y la observación de su detracción no ubicada indica que el PDF no trae la leyenda SPOT. Los abonos de E001-257 y E001-258 registran su número de operación (1682 y 1696 del BBVA) y su canal. No se crean contratos, pagos ni constancias. Bitácora (11 cambios) y `aud_evento` (8 eventos, «sistema:migracion_030»). |
| Lote 6 | 031 | H-13, H-14, H-18, H-21, H-31, H-32 | GEOCONSULT: los proyectos 29 (Huancayo - Izcuchaca, consorcio GEOCONSULT - PM PERU) y 23 (Evitamiento de Huancayo, consorcio EPCM - GEOCONSULT) quedan con su nombre oficial y su ámbito. Contrato principal del 29 (orden de servicio S/N, S/ 14,959.06) con E001-13, -14, -59 (anulada) y -60. E001-49 y su NC E001-6 pasan a EPCM CONSULTING con su dirección (H-32) y la dirección de EPCM copiada en el consorcio se desactiva. Los 15 comprobantes del 23 pasan de «Propuesta técnica» a «Trabajo de campo» (10) o «Servicio PAC» (5). E001-207 es al contado; E001-83 registra la observación de su PDF; las 5 detracciones registradas indican quién depositó (E001-176 es autodetracción) y su código. No se tocan pagos, depósitos ni constancias. Bitácora (44 cambios) y `aud_evento` (32 eventos, «sistema:migracion_031»). |
| Lote 7 | 032 | H-13, H-14, H-21, H-29, H-33 | Monitoreo ocupacional (SAN ANTONIO y PACIFIC PERU CARGO): el servicio de 2018 (propuesta PTE-2018-55) sale del proyecto genérico 40 a un proyecto nuevo (el 133 en desarrollo), de SST, con ámbito en Santa Anita y los dos clientes. Contratos principales de las órdenes de servicio OS-00000592 (S/ 2,784.80) y OS-00001705 (S/ 2,773.00), cada una con sus 2 facturas (E001-51 y -55; E001-52 y -56), facturadas al 100 %. Sus descripciones quedan literales como en su PDF y sus 4 detracciones indican quién depositó (el cliente), el código 037 y el número de operación. PACIFIC PERU CARGO pasa a su razón social de SUNAT, con «S.A.C.» (H-33, nuevo). No se tocan pagos, depósitos, constancias, la condición de pago, los comprobantes de 2017 ni los del otro cliente. Bitácora (32 cambios) y `aud_evento` (16 eventos, «sistema:migracion_032»). |
| Lote 8 | 033 | H-09, H-13, H-14, H-18, H-21 | SECRETARIA TECNICA DEL CONSEJO FISCAL (MEF): el proyecto 41 («MONITOREO OCUPACIONAL TECNICO»), con el mismo ID, pasa a «Estudio del Sistema de Ventilación Mecánica y Natural para las Oficinas de la Secretaría Técnica del Consejo Fiscal», de SST, con ámbito en Magdalena del Mar. Era VIAL porque las migraciones 018 y 019 clasificaron el texto «EVALUACION-DISEÑO» como evaluación de diseño vial. Contrato principal de la Orden de Servicio N° 0000101 (OS-0000101, 20/09/2022, S/ 5,664.00, sin fechas de inicio ni de fin; el 59 en desarrollo) con E001-210 al 100 %. La línea de E001-210 pasa a «Monitoreo ocupacional» (SST); la factura es al crédito, con 1 cuota al 13/10/2022 por S/ 4,984.00; su detracción indica quién depositó (el cliente), el código 022 y el número de operación; el abono del 18/10/2022 (BCP) registra su operación (985153) y su canal. No se tocan montos, pagos, constancias, el voucher ni la dirección. Bitácora (13 cambios) y `aud_evento` (8 eventos, «sistema:migracion_033»). |
| Lote 9 | 034 | H-09, H-12, H-13, H-18, H-21, H-30, H-31, H-34 | OBRASCON HUARTE LAIN S.A.SUC.DEL PERU (OHLA): el proyecto 48, con el mismo ID, pasa a «Plan de Cierre de Instalaciones Auxiliares, Acompañamiento y Levantamiento Topográfico - Red Vial N° 4 (Pativilca - Puerto Salaverry)». Tiene ámbito en Áncash, La Libertad y Lima, sigue en AMBIENTAL y sigue sin contrato, porque no hay contrato firmado. El catálogo suma el tipo AMBIENTAL / «Levantamiento topográfico», al que pasan E001-205, E001-208, E001-213, E001-226 y la NC E001-57. La NC E001-51 queda con la fecha de su PDF (23/02/2022). E001-192 es al contado. Las otras 10 facturas quedan al crédito con la cuota de su PDF; la de E001-226 la corrige la NC tipo 13 E001-57. Tres facturas registran la observación «CREDITO A 7 DIAS». Las 9 detracciones registradas indican quién depositó (el cliente), su código (037 en E001-215) y su número de operación. Los 8 abonos del BCP registran su operación y su canal. Dos pasan a la fecha del estado de cuenta (H-34, nuevo) y el abono de E001-204 y E001-205 pierde un voucher equivocado. La dirección del cliente queda como en los PDF. No se tocan montos, pagos, constancias, el saldo de E001-200 ni la cuenta de destino. Bitácora (83 cambios) y `aud_evento` (51 eventos, «sistema:migracion_034»). |
| Lote 10 | 035 | H-13, H-14, H-21, H-29 | SIGT S.A. INGENIEROS CONSULTORES: el proyecto 18 («CORREDOR VIAL APURIMAC CUSCO T 1-2»), con el mismo ID, pasa a «Estudios del Componente de Afectaciones Prediales, Monitoreo Ambiental y Biológico - Corredor Vial Apurímac - Cusco (Tramo 1: Progreso - Dv. Pamputa y Tramo 2: Dv. Pamputa - Puente Ichuray)», con ámbito en Apurímac, y sigue en PAC. Contrato principal de locación de servicios del 24/05/2018 (sin número ni fechas de inicio y fin; el 63 en desarrollo) por S/ 358,731.35 con IGV, el monto de la Liquidación N° 001, con sus 9 facturas, también las 3 anuladas: facturado S/ 358,172.44 y por facturar S/ 558.91. Las 9 facturas cambian el texto genérico del Excel por el literal de su PDF. Las 6 detracciones registradas reciben el código 022 y 4 de ellas una observación (el número de operación o el importe exacto de la constancia); quién depositó queda vacío. No se tocan montos, pagos, depósitos, ajustes, constancias, la dirección, la condición de pago ni los saldos (SIGT S/ −831.58; cartera S/ 117,599.60). Bitácora (31 cambios) y `aud_evento` (26 eventos, «sistema:migracion_035»). |
| Lote 11 | 036 | H-05, H-12, H-13, H-14, H-18, H-19, H-21, H-29, H-31 | PROJECT MANAGEMENT PERU S.A.C (PM PERU): los proyectos 34 (Lircay - Lagunillas), 35 (Llata - Tingo Chico) y 44 (Nuevo Siasme - Saramiriza), con el mismo ID, pasan a su nombre oficial con su ámbito y siguen en PAC. El servicio de Pte. Pallar - Pte. Chagual sale del proyecto 53 (compartido con el CONSORCIO VIAL LA LIBERTAD, que queda intacto) a un proyecto nuevo de PAC en La Libertad, con sus 3 facturas (mismos IDs), y el cliente deja el 53. Las 4 órdenes de servicio como contratos principales sin fechas de inicio y fin, con todas sus facturas (también las anuladas): por facturar S/ 0.01, 0.02, 248,700.00 (Llata, pospuesto) y 0.00. E001-141, -174 y -201 pasan de «Propuesta técnica» a «Servicio PAC». La NC E001-54 queda por S/ 27,140.00, como su PDF (H-05): el facturado neto del cliente pasa de S/ 202,315.08 a S/ 202,316.26. Motivo literal de 3 NC (H-19), descripción literal de 14 facturas (H-29), condición de pago de 8 facturas y cuotas de 6 (H-18), una observación (H-31), dos comprobantes a la dirección principal y la duplicada inactiva (H-12), y depositante, código 022 y número de operación de las 13 detracciones registradas (H-21). No se tocan la razón social, pagos, depósitos, ajustes ni saldos (PM PERU S/ 6.92; cartera S/ 117,599.60). Bitácora (121 cambios) y `aud_evento` (79 eventos, «sistema:migracion_036»). |
| Lote 12 | 037 | H-03, H-12, H-13, H-18, H-19, H-29, H-30, H-31, H-32, H-33 | Los 57 comprobantes de 2023 a 2026 que no estaban en ningún lote: 44 facturas y 13 NC de 8 clientes (ISE, CVLL, ZANELLI, CVE, LIZANA, TÉCNICA Y PROYECTOS, CVSSM y OVENTENI). 12 proyectos, con el mismo ID y su línea, pasan a su nombre oficial con su ámbito (15 ubicaciones). El 38 («MATARA SOCIOAMBIENTAL») se fusiona en el 67 (Tambillo, la misma obra AY-125): E001-300 y E001-301 pasan al 67 y el 38 se elimina. E001-313 pasa del CONSORCIO VIAL LA LIBERTAD (96) al CONSORCIO VIAL SSM (95), con la dirección 83 y sus dos depósitos (H-32); la 86 se desactiva y el 96 deja el proyecto 16. Razón social de ISE y OVENTENI (H-33) y texto de las direcciones 79 y 87 (H-12). Tipo de entregable nuevo PAC «Levantamiento topográfico» (Id 44 en desarrollo) y entregable de 15 líneas. Fecha de E001-311 (H-30), E001-285 a 0101 (H-03), motivo de 5 NC (H-19), descripción de 31 facturas (H-29), condición de pago de las 44 facturas y 7 cuotas, una de ellas de la NC E001-75 (H-18), y 15 observaciones (H-31). Sin contratos. No se tocan montos, pagos, depósitos, detracciones, NC ni ajustes, y ningún saldo cambia (cartera S/ 117,599.60). Bitácora (164 cambios) y `aud_evento` (142 eventos, «sistema:migracion_037»). |
| Lote 13 | 038 | H-05, H-12, H-13, H-18, H-19, H-29, H-31, H-35 | Los 144 comprobantes que no estaban en ningún lote (111 facturas y 33 NC de 71 clientes, de 2017 a 2025) y la condición de pago de las 69 facturas desde el 2021-09-01. Con este lote, los 402 comprobantes quedan cubiertos por las migraciones 025–038. Los cursos de los proyectos 131, 20 y 31 quedan en el 131, «Cursos y capacitaciones virtuales (SST y Ambiental)», de CAPACITACION, con el entregable «Curso o taller»; el 20 y el 31 se eliminan. Las 4 facturas SST del 131 que no son cursos pasan al proyecto nuevo 142, y las de ESPARTANAS salen del 40 al 143. El 68 se fusiona en el 72, «Venta de activos», sin línea. El 11 pasa a «Camposanto Ancón» (150102). El 15 y el 51 pasan a AMBIENTAL, el 15 con 080704 y 080707. Tipo de entregable nuevo AMBIENTAL «Estudio de impacto ambiental» (Id 47 en desarrollo), que usan 13 líneas; 113 líneas cambian de entregable. Importe de la NC E001-48 (H-05) y de la factura E001-159 (H-35), las dos ya anuladas. Dirección 80 (H-12), motivo de 10 NC (H-19), descripción de 8 facturas (H-29), condición de pago de 68 facturas y 18 cuotas (H-18) y 13 observaciones (H-31). Los 12 comprobantes sin nada que corregir quedan como REVISION. Sin contratos. No se tocan pagos, depósitos, detracciones ni ajustes, y ningún saldo cambia (S/ 117,599.60). Bitácora (301 filas) y `aud_evento` (259 eventos, «sistema:migracion_038»). |
| Lote 14 | 039 | H-02, H-03, H-21, H-36, H-37 | Detracciones, con las constancias SPOT revisadas en Drive. E001-99 y E001-285 (no superan S/ 700) y E001-93 y E001-241 (anuladas) pasan a «no aplica» (H-36, nuevo); E001-99 pierde la constancia 306342986, que era de una compra de GM, y pasa a 0101 (H-03). Los 19 cursos anulados de 2020–2021 sin fila de detracción reciben la suya, «no aplica» (H-02). De las 141 registradas incompletas, 137 reciben su depositante según la constancia (124 el cliente y 13 GM, el mismo que la API ya deducía) y las 135 sin código el suyo: 037 en E001-5, -80, -81 y -211 y 022 en las demás (H-21). E001-39 a E001-42 (ECOCEL) quedan con el depositado de su constancia (S/ 390.36 y S/ 933.42): es el único cambio de saldo, S/ −1.56 (Σ S/ 117,598.04). Observaciones en E001-298, -299, -300, -302 y -303 (H-21 y H-37, nuevo). E001-83 sigue no ubicada y E001-299, E001-34, E001-48 y E001-77 siguen sin depositante (lote 15). Bitácora (323 filas) y `aud_evento` (164 eventos, «sistema:migracion_039»). |
| Lote 15A | 040 | H-07, H-08, H-09, H-10, H-11, H-21, H-24, H-26, H-28, H-34, H-38 | Depósitos y pagos verificados con los estados de cuenta del BCP y del BBVA. Quedan registradas las 3 cuentas en soles de GM (las corrientes del BBVA y del BCP, con su CCI, y la de detracciones del BN) y los 284 depósitos con la cuenta de su banco. Fechas del abono de E001-44 (2028 → 15/11/2018) y del de E001-287 (09/06 → 16/08/2025); número de operación de 16 depósitos y enlace al estado de cuenta de su mes en 5. Céntimos truncados de CVSSM (E001-313 y E001-314) y HARIUS (E001-216). El abono único de EPCM-GEOCONSULT (S/ 3,811.95: S/ 3,500.00 a E001-76 y S/ 311.95 a E001-83), registrado como dos depósitos: el duplicado (296) se elimina. Sobrepagos reasignados dentro de su depósito (ISE S/ 652.00 de E001-301 a E001-300; ECOCEL S/ 77.00 de E001-246 a E001-245) y reparto de ECOCEL E001-39 a E001-42 según su neto. Dos abonos que faltaban (H-38): ISE E001-324 (S/ 44,000.00) y ZANELLI E001-299 (S/ 5,021.00, la detracción que el cliente pagó a GM); E001-299 pasa a autodetracción y E001-12 queda con el monto de su constancia. Cambian 16 saldos (Σ S/ 117,598.04 → 74,454.76). Bitácora (375 filas) y `aud_evento` (306 eventos, «sistema:migracion_040»). |
| Lote 15B | 041 | H-08, H-09, H-10, H-21, H-38, H-39 | Correcciones objetivas de depósitos, pagos y detracciones con los EECC del BCP y del BBVA. Dos abonos que faltaban (H-38): CROVISA E001-81 (S/ 3,577.69, BBVA, 05/07/2019, operación 399, transferencia) y CESEL E001-144 (S/ 5,000.00, BCP, 29/03/2021, operación 070010). Número de operación del abono de E001-80 (453) y de 6 de CARE (H-09); 3 abonos de CARE pasan del BCP al BBVA y a su cuenta (H-39, nuevo). Céntimos de PUENTES PIURA E001-116 (S/ 13,525.12, operación 815) (H-10). Detracción de E001-77 depositada por el cliente (H-21) y de E001-76 recalculada con la NC E001-14 (S/ 3,000.00) (H-10). Cambian 5 saldos (Σ S/ 74,454.76 → 62,866.95). Bitácora (38 filas) y `aud_evento` (15 eventos, «sistema:migracion_041»). Lo que requiere decisión queda en `docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md`. |
| Lote 15C | 042 | H-09, H-10 | Cierre de los datos de los depósitos con los EECC del BCP y del BBVA en Drive. 11 depósitos con los céntimos truncados y su única aplicación (H-10): #191 (E001-14), #307 (E001-60), #309 (E001-65), #194 (E001-70), #193 (E001-20), #320 (E001-84), #321 (E001-86), #323 (E001-216), #201 (E001-255), #202 (E001-256) y #205 (E001-303). Número de operación, canal y enlace al voucher de esos 11 y de otros 22 depósitos sin voucher (H-09). Cambian 11 saldos (Σ S/ 62,866.95 → 62,861.87; facturas pagadas 234 → 240). Quedan 3 depósitos sin voucher: #281 (SIGT), #311 (CARE) y #88 (BCP, noviembre de 2021). Bitácora (122 filas) y `aud_evento` (44 eventos, «sistema:migracion_042»). |

Decisiones de la entrega 2 (Eleazar, 2026-11-23):
- **Contratos (H-14):** el Excel no trae número ni fecha de suscripción, así que no se inventan contratos. Ventas los registra con los documentos reales a partir de la hoja de revisión, que tiene 105 facturas de 29 proyectos y 88 enlaces a constancias y expedientes. La hoja se generó fuera del repositorio porque contiene datos de clientes.
- **Quién depositó cada detracción (H-21):** lo determina la importación del extracto de la cuenta de detracciones del Banco de la Nación, según el RUC de cada constancia. No se infiere de los pagos.
- **Direcciones (H-12):** en 30 de los 31 comprobantes sin dirección el Excel no la trae. Los 18 clientes sin ninguna dirección figuran en la hoja de revisión, para completarlos con la consulta RUC de SUNAT.

Decisiones del lote 1 (Eleazar, 2026-12-04, con los PDF de los contratos y de la NC E001-16):
- **Contratos (H-14):** se registran los 10 contratos del lote con sus datos firmados y su monto con IGV. No se inventan números de contrato: solo Fortaleza tiene uno (ECO-GG-CPS-18-002, corregido en la 026). Los plazos de Juanjuí (135 días calendario) y Fortaleza (40 días desde la suscripción) van en su observación, sin calcular una fecha de fin.
- **Yura - Patahuasi:** se registra el monto literal del contrato, S/ 21,717.08 («incluido IGV»). Como se facturó S/ 21,717.08 más IGV (S/ 25,626.16), el contrato figura con S/ 3,909.08 facturados de más; la observación lo explica.
- **NC E001-16 (H-06, factura 606 = E001-93):** según su PDF es una NC tipo 03 («error en la descripción») por S/ 0.00, pero la base la registra por S/ 22,655.20. Por eso la factura E001-93 queda acreditada dos veces: también la anula E001-19. Se corrige desde la web con «Corregir el registro», que admite corregir una nota anterior a la anulación de su factura. Con eso, 11 Puentes suma S/ 205,182.14 facturados netos.
- **Cierre (migración 026):**
  - **Juanjuí (proyecto 73):** sus 6 líneas pasan a «Servicio PAC». La Cláusula Segunda de su contrato es una consultoría en afectaciones prediales, no una propuesta técnica.
  - **Fortaleza (proyecto 43):** su contrato queda con el número exacto del PDF, el objeto literal de la Cláusula Segunda y la observación «Plazo: 40 días calendario desde la suscripción. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C.».
  - **Puentes Norte (proyecto 58):** sigue sin ámbito. Su contrato solo dice «Zona Norte del País»; los departamentos se cargarán desde la web cuando el ingeniero los confirme.

Decisiones del lote 2 (Eleazar, 2026-12-07, con los PDF de SUNAT, los contratos firmados y la constancia SPOT; diagnóstico de solo lectura en `docs/db/verificacion_lote2_cesel.sql`):
- **Corredor Vial Apurímac - Cusco T3 ST3 (proyecto 21):** sus 9 facturas y la NC E001-13 estaban en 3 proyectos (21, 49 y 66). Queda el 21, que conserva su relación histórica de objetos de estudio. El 49 se reutiliza para el EIA-SD de los tramos 3 y 5 (E001-148 y E001-149, que estaban mezcladas en el 21). El 66 queda sin ninguna referencia y se elimina; la bitácora y la auditoría guardan su nombre, su línea y su cliente.
- **Contrato del T3 ST3 (H-14):** principal del 21/02/2019 por S/ 566,831.88 con IGV, sin número (la observación cita la Propuesta N° 0101008-PTE-20-001 Rev. 1); Adenda N° 1 (04/03/2019) sin cambio de monto; Adenda N° 2 (13/03/2020) con una reducción de S/ 187,697.88. Monto vigente S/ 379,134.00, facturado neto S/ 345,863.91 (91.22 %), saldo por facturar S/ 33,270.09. La Adenda N° 1 explica la NC E001-13: el 20 % inicial de E001-64 (S/ 96,073.20 sin IGV) se dividió en adelanto (S/ 36,952.52) y despliegue a campo (S/ 59,120.68), que se volvió a facturar en E001-65.
- **NC E001-59 y E001-60 (H-04, H-18):** según sus PDF modifican E001-231 de CESEL, no E001-321 de otro cliente. E001-231 es al crédito con una cuota original de S/ 16,014.96 al 10/11/2023 (el total, sin descontar la detracción). Por eso se emitieron las dos NC tipo 13, con cuotas al 10/11/2023 de S/ 14,092.96 (total menos la detracción redondeada) y S/ 14,093.16 (menos el 12 % sin redondear). El cronograma vigente es el de E001-60, que coincide con el pago registrado.
- **Entregables:** los Ejes Viales 4 Amazonas (proyectos 69 y 70) pasan de «Propuesta técnica» a «Servicio PAC»: sus PDF dicen «PLAN DE TRABAJO 10%» y «CORRESPONDE AL 40% DE LOS TRABAJOS REALIZADOS», que es ejecución del estudio. Las NC E001-59 y E001-60 toman el de su factura (Conservación vial). Cerro Negro (Conservación vial), el AIJCH (Supervisión ambiental) y el T3 ST3 no cambian.
- **Ámbito:** T3 ST3 en Apurímac y Cusco (departamentos: los documentos no detallan provincias); EIA-SD en Apurímac y Chumbivilcas (sin repetir Cusco); Cerro Negro en los distritos de Andahuaylas y Pampachiri; AIJCH en el Callao; Tramo 3 en Condorcanqui y Manseriche; Tramo 2 en Imaza y Nieva.
- **Fuera del lote:** el saldo de E001-144 (S/ 15,768.00, igual en la base y en el Excel), los céntimos por redondeo de 15 facturas de CESEL (para el ajuste de H-11) y las otras dos NC tipo 13 de la base (IdComprobante 352 y 634, de otros clientes), que tienen el mismo problema que H-04: factura sin condición de crédito y sin cuotas.

Decisiones del lote 3 (Eleazar, 2026-12-07, con los PDF de SUNAT, el contrato firmado, las constancias SPOT y los estados de cuenta; diagnóstico de solo lectura en `docs/db/verificacion_lote3_ecocel.sql`):
- **Caminos vecinales de Cajamarca (proyectos 22 y 25):** sus 4 facturas estaban en 2 proyectos. Queda el 25, que ya tenía 3 y es PAC; E001-245 se le traslada. El 22 se elimina: sus 4 filas de la tabla heredada `bkproyectoxobjetoestudio` (sin llave foránea ni uso en el sistema) se borran y quedan completas en la bitácora para poder reponerlas; la auditoría guarda su nombre, su línea y su cliente.
- **Contrato de Cerro Blanco (proyecto 39, H-14):** ECO-GG-CPS-18-001 del 20/03/2018 por S/ 13,011.86 con IGV, el monto literal del PDF, con sus 4 facturas (E001-23, -28, -39 y -40). Como las facturas suman S/ 13,011.88, el saldo por facturar figura en −0.02 por redondeo. La observación cita la propuesta PTE-18-005, los dos plazos de monitoreo y la razón social anterior (Geogismap Proyectos S.A.C.).
- **Ámbito:** Cerro Blanco en Paramonga (150202; el 150203 es Pativilca); Chachapoyas en Chachapoyas y Rodríguez de Mendoza; Cajamarca en El Prado y San Bernardino; Jaén en el distrito de Jaén; Faucett en la provincia del Callao; Puentes Huánuco - Ucayali en ambos departamentos; el Corredor Vial Alimentador queda sin ámbito.
- **Entregables:** solo E001-245 cambia: de AMBIENTAL a PAC («Expedientes individuales»), como las otras 3 facturas de su servicio.
- **Fechas de emisión (H-30):** E001-250 se emitió el 16/08/2024 (la base decía 20/07/2024) y E001-296 el 22/09/2025 (decía 29/09/2025).
- **Crédito (H-18):** E001-293 vence el 04/09/2025 (cuota de S/ 13,207.18) y E001-303 el 17/11/2025 (S/ 11,968.03). Cada cuota es el total menos la detracción.
- **Detracciones (H-22, H-21):** las 9 pendientes con constancia (E001-263 a 266, 269, 270, 293, 306 y 307) quedan registradas, depositadas por el cliente, con la fecha y el monto de su constancia (06/09/2025 y 05/05/2026). En E001-263 y E001-269 se conserva el monto de la factura (S/ 346 y S/ 475) y el depositado es el de la constancia (S/ 347 y S/ 476). Se limpia la observación «pendiente completar datos», que queda en la bitácora.
- **Efecto en los saldos:** E001-263 pasa de 0.01 a −0.99, E001-264 de 0.00 a −480.00 y E001-269 de 250.00 a 249.00. El saldo de ECOCEL baja de S/ 13,942.68 a S/ 13,460.68.
- **Fuera del lote (solo reportados, sin tocar pagos):**
  - E001-264: el depósito de S/ 4,000.00 del 03/12/2024 es real según el estado de cuenta del BCP, y la constancia muestra que ECOCEL también depositó la detracción de S/ 480. El sobrepago de −480.00 refleja fielmente el banco y SUNAT. El voucher del depósito es el mismo archivo que el de los depósitos de E001-263, 265 y 266.
  - E001-245 (+77) y E001-246 (−77): los adelantos de S/ 2,000.00 y S/ 2,361.00 se aplicaron cruzados por S/ 77.
  - E001-269: no hay ningún abono de S/ 250 registrado.
  - E001-259: detracción no ubicada (S/ 126); el cliente pagó el neto.
  - E001-305: detracción no ubicada (S/ 2,400); el cliente pagó el total, así que la autodetracción de GM está pendiente desde el 23/12/2025.
  - E001-29 (Fortaleza, lote 1): no tiene ningún pago registrado (saldo S/ 13,690.08), aunque su detracción sí está registrada.

Decisiones del lote 4 (Eleazar, 2026-12-07, con los PDF de SUNAT, el contrato firmado, las constancias SPOT y los estados de cuenta del BBVA; diagnóstico de solo lectura en `docs/db/verificacion_lote4_fcisa.sql`):
- **Proyectos:** el 71 pasa a «Plan de Afectaciones, Interferencias, Permisología y Trabajo de Campo - Vía Expresa Santa Rosa (Ruta PE-20I): Expediente Liberación y Reasentamiento», con ámbito en los distritos de Callao, Bellavista y La Perla (070101, 070102 y 070104). El 60 pasa a «Elaboración de 26 Expedientes y Búsqueda Catastral - Proyecto Quebrada León (P008-07-2021-BESALCO-05)» y queda sin ámbito ni contrato, porque sus documentos no los indican. Los dos ya eran PAC.
- **Contrato de Santa Rosa (H-14):** principal suscrito el 02/12/2021, con inicio el 01/12/2021, por S/ 275,133.50; sin número ni fecha de fin, porque el contrato no los indica. El objeto y la observación son literales. Solo se vinculan E001-189 y E001-212 (E001-195 es de Quebrada León). Facturado neto S/ 80,813.72 (29.37 %); saldo por facturar S/ 194,319.78.
- **Entregables:** E001-195 pasa a «Expedientes individuales» (los 26 expedientes); E001-189 y E001-212 siguen como «Servicio PAC».
- **Condición de pago (H-18):** E001-189 es al contado. E001-195 es al crédito, con vencimiento el 15/03/2022 (S/ 1,485.40), y E001-212 vence el 24/11/2022 (S/ 10,586.34). Cada cuota es el total menos la detracción.
- **Detracciones (H-22, H-21):** la de E001-212, pendiente desde la 021, queda registrada con la constancia 183930165 del 11/11/2022 por S/ 1,444.00. Su observación pasa a «Operación 1702054944, periodo 202210 (constancia SPOT del 11/11/2022 16:32:34)» y la anterior queda en la bitácora. Las 3 detracciones las depositó FCISA y quedan con el código 022. En E001-189 y E001-195 se verificó en los PDF de SUNAT (operaciones 1777061225, periodo 202201, y 1711063542, periodo 202203).
- **Abono de E001-189 (H-09):** el estado de cuenta del BBVA de febrero de 2022 muestra el 14/02 la operación 1061 por S/ 10,529.38, pero el depósito 198 y su aplicación 202 decían S/ 10,529.00. Se corrigen el monto y el número de operación, y E001-189 pasa de un saldo de 0.38 a pagada. El voucher del depósito queda vacío y se enlazará desde la web: el enlace del depósito 197 no permite comprobar que sea ese estado de cuenta.
- **Vouchers compartidos (sin cambios):** los depósitos 103 y 106, y los 117 y 118, comparten voucher porque es el estado de cuenta mensual del BBVA, con abonos de dos clientes:
  - `4.BBVA_EECC_ABR22.pdf`: operación 1082 del 11/04/2022 (FCISA, S/ 1,485.40) y operación 1086 del 19/04/2022 (HARIUS, S/ 5,756.92).
  - `11.BBVA_EECC_NOV22.pdf`: operación 1166 del 08/11/2022 (PMP, S/ 10,747.00) y operación 1176 del 28/11/2022 (FCISA, S/ 10,586.34).

Decisiones del lote 5 (Eleazar, 2026-12-07, con los PDF de SUNAT y el estado de cuenta del BBVA de octubre de 2024; diagnóstico de solo lectura en `docs/db/verificacion_lote5_gbo.sql`):
- **Proyecto 36:** pasa a «Elaboración del Informe de Afectaciones Prediales - Estudio Definitivo para la Culminación de las Obras de la Carretera Longitudinal de la Sierra PE-3N (Cajamarca)», con ámbito en el departamento de Cajamarca (06): las facturas y las carpetas no indican provincia ni distrito. Ya era PAC, y sus 3 facturas siguen como «Servicio PAC».
- **Sin contrato:** la carpeta del cliente en Drive está vacía (no hay contrato ni orden de servicio), así que no se registra ninguno.
- **Condición de pago (H-18):** según sus PDF, las 3 facturas son al contado, sin cuotas.
- **Observación de E001-187 (H-31, hallazgo nuevo):** se registra la de su PDF, «1RO 30%- INFORME TECNICO N° 01».
- **Descripción de E001-258:** «LA ARRETERA» queda como está, porque es el texto emitido en SUNAT.
- **Detracciones (H-23):** las 3 siguen no ubicadas, sin constancia ni depositante, hasta cruzarlas con el extracto del Banco de la Nación.
  - E001-257 (S/ 480) y E001-258 (S/ 360) coinciden con la leyenda SPOT de su PDF (código 022, 12 %).
  - El PDF de E001-187 no trae leyenda SPOT, pero el servicio (código 022, más de S/ 700) está sujeto. Su detracción de S/ 1,274.00 se mantiene, y la observación lo explica; la anterior queda en la bitácora.
- **Abonos (H-09):** el estado de cuenta del BBVA de octubre de 2024 confirma los dos abonos por Banca por Internet: operación 1682 del 06/10/2024 por S/ 3,520.00 (E001-257) y operación 1696 del 15/10/2024 por S/ 2,640.00 (E001-258). Se registran el número de operación y el canal (transferencia). El monto, la fecha, el banco y el voucher no cambian; el voucher es el estado de cuenta, que solo comparten estos dos abonos.
- **Saldo:** no cambia. E001-257 y E001-258 están pagadas, porque cada abono es el neto. E001-187 no tiene ningún pago registrado: la API la muestra sin pago por S/ 9,346.00 (S/ 10,620.00 menos la detracción a cargo del cliente).
- **Fuera del lote:** el proyecto 37 («…CAJAMARCA-SAN MARCOS», de otro cliente), con E001-188 emitida el mismo día que E001-187, no se toca.

Decisiones del lote 6 (Eleazar, 2026-12-07, con los PDF de SUNAT, la orden de servicio firmada, las constancias SPOT y el estado de cuenta del BBVA de octubre de 2019; diagnóstico de solo lectura en `docs/db/verificacion_lote6_geoconsult.sql`):
- **Proyecto 29 (consorcio GEOCONSULT - PM PERU, RUC 20602039723):**
  - Pasa a «Elaboración del Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil: Carretera Longitudinal de la Sierra, Tramo IV (Proyecto GE-006-17 Huancayo - Izcuchaca)».
  - Ámbito: la provincia de Huancayo (1201) y el distrito de Izcuchaca (090108, en Huancavelica).
  - Ya era PAC, y sus 5 comprobantes siguen como «Servicio PAC».
- **Contrato del 29 (H-14):**
  - Es la orden de servicio S/N (formato FOR-020 v03, proyecto GE_006_17), emitida el 23/10/2017 y firmada el 22/11/2017 bajo la razón social anterior (Geogismap Proyectos S.A.C.), por S/ 14,959.06 con IGV. No tiene número ni fechas de ejecución.
  - Forma de pago: 30 % a la firma, 20 % por el informe de avance, 40 % por el informe del componente y 10 % por la aprobación del estudio.
  - E001-13 (30 %), E001-14 (20 %) y E001-60 (40 %) suman S/ 13,463.16 (90.00 %). El 10 % de la aprobación (S/ 1,495.90) no se facturó.
  - E001-59 (anulada por la NC E001-8 y reemitida como E001-60) también se vincula, con el criterio de los lotes 1 a 4. La NC no se vincula.
- **Proyecto 23 (consorcio EPCM - GEOCONSULT, RUC 20602039448):** pasa a «Estudio Definitivo para la Construcción y Mejoramiento de la Vía de Evitamiento de Huancayo (Componente de Afectaciones Prediales y Trabajo de Campo)», con ámbito en la provincia de Huancayo. No tiene contrato.
- **E001-49 y NC E001-6 (H-32, hallazgo nuevo):**
  - El PDF de E001-49 es de EPCM CONSULTING SAC (RUC 20546233481, Cal. José Gonzales 668, Miraflores). Por eso se anuló («error de razón social») y se reemitió al día siguiente como E001-50, a nombre del consorcio. Es el mismo caso de E001-175 (EPCM CONSULTING, NC E001-46), reemitida como E001-176.
  - La base tenía las dos a nombre del consorcio, con la dirección de EPCM CONSULTING copiada como dirección del consorcio.
  - Pasan a EPCM CONSULTING con su dirección (la 128, del mismo texto). La copia del consorcio (la 60) se desactiva para que no aparezca al facturarle.
  - No tenían pagos, ajustes, cuotas ni contrato, y el facturado neto de los dos clientes no cambia porque la factura está anulada.
- **Entregables del 23 (catálogo):** antes figuraban como «Propuesta técnica». Según cada PDF quedan así:
  - «Trabajo de campo»: E001-49, -50, -72, -73, -76, -83, -90 y -91, y las NC E001-6 y E001-14.
  - «Servicio PAC»: E001-37, -175, -176 y -207, y la NC E001-46 (adelantos por el servicio del estudio definitivo).
- **Condición de pago (H-18):** E001-207 es al contado. Las demás siguen sin condición porque sus PDF no la indican.
- **Observación de E001-83 (H-31):** «COMPENSA CALCULO ERROR EN NC E001-14», literal del PDF.
- **Detracciones (H-21):**
  - El cliente depositó las de E001-13, -14, -60 y -207. La de E001-176 es autodetracción de GM, porque el cliente pagó el total.
  - Las 5 quedan con el código 022. E001-176 y E001-207 llevan en la observación el número de operación de su constancia (1500086326 y 1650358619).
  - La constancia, el monto y la fecha ya coincidían.
  - Las 8 detracciones no ubicadas del 23 no cambian. La de E001-83 sigue no ubicada (no «no aplica») porque es parte de la operación de E001-76, que supera S/ 700.
- **Saldo:** no cambia.
  - El consorcio GEOCONSULT - PM PERU debe S/ 1.21 en céntimos.
  - El consorcio EPCM - GEOCONSULT figura con S/ −1,448.90: el sobrepago de E001-76 y E001-83 (H-10) más céntimos.
- **Fuera del lote (solo reportados, sin tocar pagos ni detracciones):**
  - E001-76, E001-83 y la NC E001-14 (H-10):
    - El valor de venta de E001-76 (S/ 25,354.48) era el importe pactado con IGV, y el total salió con el IGV encima (S/ 29,918.29).
    - La NC E001-14 lo bajó a S/ 25,000.00, y E001-83 cobra los S/ 354.48 que descontó de más.
    - El cliente pagó el 88 % de S/ 25,354.48: S/ 22,311.95 = 15,000.00 + 3,500.00 + 3,811.95.
  - El estado de cuenta del BBVA de octubre de 2019 tiene un único abono el 10/10/2019: S/ 3,811.95, operación 183, concepto «PRESTAMO HCYO».
    - La base lo registra como dos depósitos: el 314, de S/ 3,811.00 sin voucher (E001-76), y el 296, de S/ 901.95 (E001-83). Sobran S/ 901.00.
    - Para el lote de pagos: un solo depósito de S/ 3,811.95, con S/ 3,500.00 aplicados a E001-76 y S/ 311.95 a E001-83.
    - La detracción de E001-76 (S/ 3,590, calculada sobre S/ 29,918.29) se revisa con el extracto del Banco de la Nación: el cliente habría retenido S/ 3,000.00.
  - Céntimos truncados en depósitos, para el lote de pagos:
    - E001-14: S/ 2,692.00 frente a S/ 2,692.81.
    - E001-60: S/ 5,265.00 frente a S/ 5,265.63.
    - E001-76: S/ 3,811.00 frente a S/ 3,811.95.
  - E001-73 figura con S/ 14,999.99 frente a los S/ 15,000.00 del PDF (H-27). La base calcula el IGV del valor de venta y, con 2 decimales, no hay valor de venta que dé S/ 15,000.00. El cliente pagó como si fuera S/ 15,000.00.
  - Pagos anteriores a la emisión (H-08):
    - E001-37: un día antes.
    - E001-60: los pagos del 23/01/2019 corresponden a E001-59, emitida el 22/01 y reemitida.
  - Vouchers:
    - El del depósito 195 (E001-91) es un enlace a una hoja de cálculo.
    - El del 291 (S/ 15,000.00, E001-76) es el mismo de los depósitos 52 y 294 (E001-79 de EPCM CONSULTING).
  - GEOMETRICA (RUC 20563186314) y el proyecto vial de EPCM CONSULTING (55) no se tocan.

Decisiones del lote 7 (Eleazar, 2026-12-07, con los PDF de SUNAT, las dos órdenes de servicio y las constancias SPOT; diagnóstico de solo lectura en `docs/db/verificacion_lote7_monitoreo_ocupacional.sql`):
- **Clientes:** EMPRESA DE SERVICIOS MULTIPLES SAN ANTONIO S.A.C. (RUC 20467491467) y PACIFIC PERU CARGO S.A.C. (RUC 20514527475). Comparten el local de Calle las Hiedras N° 197, Urb. Primavera, Santa Anita.
- **Proyecto 40 («MONITOREO OCUPACIONAL»):** mezclaba tres servicios.
  - 2017: E001-3 (San Antonio) y E001-4, anulada por la NC E001-1 («ANULACIÓN POR ERROR EN EL RUC») y reemitida como E001-5 a PACIFIC por el mismo monto.
  - 2018: la propuesta PTE-2018-55 (.1 y .2), con una orden de servicio por empresa.
  - 2024: ESPARTANAS EN LA INGENIERIA S.A.C. (E001-251 y E001-256).
- **Proyecto del servicio de 2018 (H-13):** se crea «Servicio de Monitoreo Ocupacional / SSOMA (Propuesta PTE-2018-55)», de SST, con ámbito en Santa Anita (150137) y los dos clientes. E001-51, -52, -55 y -56 pasan a él con el mismo ID. Es la primera migración que crea un proyecto: la auditoría lo registra como CREAR. El 40 no cambia: conserva los servicios de 2017 y 2024, sin ámbito ni contrato, hasta contar con sus documentos.
- **Contratos (H-14):** las órdenes de servicio del 07/12/2018, con ejecución del 07/12/2018 al 20/12/2018. El monto es con IGV.
  - OS-00000592 de San Antonio (propuesta PTE-2018-55.1), por S/ 2,784.80: E001-51 (30 %, S/ 835.44) y E001-55 (70 %, S/ 1,949.36).
  - OS-00001705 de PACIFIC (PTE-2018-55.2), por S/ 2,773.00: E001-52 (30 %, S/ 831.90) y E001-56 (70 %, S/ 1,941.10).
  - El objeto es el de la orden, con «agente psicosocial» (las facturas dicen «AGENTE PSICOLOGICO»). La observación cita la orden de compra, la forma de pago (30 % de adelanto y 70 % al finalizar), la garantía de 1 año, el lugar y la razón social anterior, Geogismap Proyectos S.A.C. (RUC 20555841095).
  - Las facturas del 70 % (11/01/2019) son posteriores a la fecha de fin: la orden fija el plazo de ejecución, no el de facturación.
- **Descripciones (H-29):** en la base faltaba el inicio «PAGO DEL 30% POR INICIO DE SERVICIO SEGUN OS-…» o «PAGO DEL 70% COMO TERMINO DE SERVICIO SEGUN OS-…». Quedan literales como en su PDF: E001-51 y E001-52 terminan sin punto, y «ILIMINACION» de E001-52 se conserva porque es el texto emitido en SUNAT.
- **Entregables:** los 4 siguen como «Monitoreo ocupacional» (SST).
- **Condición de pago (H-18):** sin cambios, porque los PDF no la indican.
- **Detracciones (H-21):** las 4 registradas las depositó el cliente y quedan con el código 037 («Demás servicios gravados con el IGV», 12 %), que figura en sus constancias. Su observación es el número de operación: E001-51 506238389, E001-52 506394283, E001-55 511499558 y E001-56 511538240. La constancia, el monto y la fecha ya coincidían.
- **Razón social (H-33, hallazgo nuevo):** PACIFIC figuraba como «PACIFIC PERU CARGO», sin «S.A.C.». Pasa a la de SUNAT y de sus PDF. También se ve en E001-5 (2017), porque los comprobantes históricos no guardan copia del nombre del cliente.
- **Direcciones:** sin cambios, por decisión de Eleazar. La de PACIFIC dice «ESPALDA GRIFO MIGUEL GRAU» y su PDF «ESPALDA DEL GRIFO MIGUEL GRAU»; la de San Antonio dice «ESPALDA GRIFI», como su PDF. Se pueden corregir desde la web, con auditoría.
- **Saldo:** no cambia. Las 4 facturas están pagadas y los dos clientes tienen saldo 0.00.
- **Fuera del lote (solo reportados):**
  - Los comprobantes de 2017 (E001-3, E001-4, la NC E001-1 y E001-5) quedan en el proyecto 40 hasta contar con la propuesta u orden de ese servicio.
  - ESPARTANAS (E001-251 y E001-256) queda en el 40. E001-256 debe S/ 0.40 en céntimos (H-11).
  - Vouchers compartidos (sin cambios): los depósitos 44 y 45, y los 282 y 332, comparten voucher porque es el estado de cuenta mensual del BBVA (diciembre de 2018 y enero de 2019). Están bien enlazados; se revisan en el lote de pagos.

Decisiones del lote 8 (Eleazar, 2026-12-07, con la orden de servicio, el PDF de SUNAT de E001-210, la constancia SPOT y el estado de cuenta del BCP de octubre de 2022; diagnóstico de solo lectura en `docs/db/verificacion_lote8_consejo_fiscal.sql`):
- **Cliente:** SECRETARIA TECNICA DEL CONSEJO FISCAL (RUC 20601644691, Unidad Ejecutora 011 del MEF). Tiene un solo servicio y una sola factura (E001-210), y ningún otro cliente comparte su proyecto. La razón social y la dirección (la 56, principal) son idénticas a las del PDF y no cambian.
- **Proyecto 41 (H-13):** conserva su ID y pasa a «Estudio del Sistema de Ventilación Mecánica y Natural para las Oficinas de la Secretaría Técnica del Consejo Fiscal», con ámbito en el distrito de Magdalena del Mar (150120; Calle Contralmirante Montero N° 411, Of. 1402).
- **Error de clasificación (línea VIAL):** la migración 018 asignó el texto histórico «EVALUACION-DISEÑO» a «Evaluación de diseño» de Ingeniería Vial, y la 019 tomó de ahí la línea del proyecto. El servicio es un estudio de ventilación con monitoreo y medición de CO2. Por eso el proyecto pasa a SST y la línea de E001-210 a «Monitoreo ocupacional». El tipo «Evaluación de diseño» (VIAL) sigue activo en el catálogo, sin uso.
- **Contrato (H-14):** la Orden de Servicio N° 0000101 del 20/09/2022 (OS-0000101), por S/ 5,664.00 con IGV, emitida directamente a GM INGENIEROS Y CONSULTORES S.A.C. No tiene fecha de inicio ni de fin, porque la orden no las indica.
  - El objeto es el servicio de la orden.
  - La observación cita la UE 011, el expediente SIAF 0000000143, el cuadro de adquisición 000102, el proceso ASP, el código SIGA y el lugar.
  - E001-210 la factura al 100 %.
- **Condición de pago (H-18):** según su PDF, E001-210 es al crédito, con 1 cuota al 13/10/2022 por S/ 4,984.00 (el total menos la detracción). El cliente pagó el 18/10/2022, 5 días después del vencimiento.
- **Detracción (H-21):** la constancia 181757744 del 18/10/2022 (S/ 680.00, 12 %, periodo 202209, N° de pago 0001849407950) ya coincidía. Se completan quién depositó (el cliente), el código 022 («Otros servicios empresariales») y la observación «Operación 1689956504».
- **Abono (H-09):** el estado de cuenta del BCP de octubre de 2022 (cuenta 191-2408553-0-17) muestra el 18/10/2022 un abono de S/ 4,984.00 con la operación 985153 y la descripción «NACION 0000» / «VEN SUC LIMA». Así rotula el BCP las transferencias interbancarias recibidas: fue un pago electrónico SIAF desde el Banco de la Nación. Se registran el número de operación y el canal (transferencia). El monto, la fecha, el voucher y el depositante no cambian.
- **Cuenta de destino:** la 191-2408553-0-17 (cuenta corriente en soles del BCP) no se registra en la migración. Se dará de alta desde la web, con auditoría, y quedará disponible para la conciliación.
- **Saldo:** no cambia. E001-210 está pagada y el cliente tiene saldo 0.00.
- **Fuera del lote:** el depósito 113 (E001-208 de OBRASCON HUARTE LAIN, S/ 17,814.37 del 17/10/2022) comparte voucher con el 115 porque es el mismo estado de cuenta mensual del BCP. Se revisa en el lote de OHLA.

Decisiones del lote 9 (Eleazar, 2026-12-07). Sustento: los PDF de SUNAT de las 11 facturas y 3 NC, las 9 constancias SPOT y los estados de cuenta del BCP. El diagnóstico de solo lectura está en `docs/db/verificacion_lote9_ohla.sql`.
- **Alcance:** el cliente 24 (RUC 20425123115) tiene 11 facturas (E001-192 a E001-226) y 3 NC (E001-51, -52 y -57), todas del proyecto 48. Su facturado neto es S/ 369,970.12 y no cambia.
- **Sin contrato:** la carpeta `CONTRATOS/OHLA` está vacía. «CT-004» del Excel era solo la suma de las 9 facturas vigentes, así que no se crea ningún contrato.
- **Proyecto 48 (H-13):** conserva su ID y pasa a su nombre oficial. Su ámbito son los departamentos de la Red Vial N° 4 (02 Áncash, 13 La Libertad y 15 Lima), igual que el proyecto 43, y su línea sigue siendo AMBIENTAL.
- **Catálogo:** se crea el tipo AMBIENTAL / LEVANTAMIENTO_TOPOGRAFICO («Levantamiento topográfico»), con auditoría.
  - Pasan a él las facturas cuyo importe mayor es la topografía: E001-205, E001-213, E001-226 y E001-208. E001-208 estaba en PAC / Propuesta técnica.
  - La NC E001-57 sigue a su factura.
  - El plan de cierre, su acompañamiento y las NC E001-51 y E001-52 siguen en AMBIENTAL / Plan de cierre.
  - Las descripciones de las líneas ya coincidían con los PDF, así que no hay corrección de texto (H-29).
- **Fecha de la NC E001-51 (H-30):** su PDF dice «Fecha de Emisión: 23/02/2022» y la base tenía el 22/02/2022.
- **Condición de pago y cuotas (H-18):**
  - E001-192 (anulada) es al contado y no tiene cuotas.
  - Las otras 10 facturas, incluida E001-193 (anulada), son al crédito con la cuota única de su PDF.
  - La cuota original de E001-226 (S/ 26,443.00 al 18/07/2023, su valor de venta) se conserva como en su PDF. El cronograma vigente es el de la NC tipo 13 E001-57: S/ 27,458.74 al 18/07/2023, el total menos la detracción.
- **Observaciones (H-31):** «CREDITO A 7 DIAS», literal del PDF, en E001-193, E001-194 y E001-200.
- **Detracciones (H-21):**
  - Las 9 registradas coinciden con su constancia SPOT en número, fecha y monto.
  - Se completan quién depositó (el cliente), el código (022, salvo E001-215, cuya constancia dice 037) y la observación «Operación n».
  - E001-204 y E001-205 se pagaron en la misma operación (1647255570).
- **Abonos (H-09):** los 8 abonos del BCP (cuenta 191-2408553-0-17) registran el número de operación del estado de cuenta y el canal transferencia (Telecrédito). Los montos y las aplicaciones no cambian.
- **Fechas de los abonos (H-34, hallazgo nuevo):**
  - El abono de E001-198 (depósito 105) pasa del 15/05/2022 al 17/05/2022.
  - El abono de E001-204 y E001-205 (depósito 8, S/ 96,750.85, operación 132634) pasa del 06/02/2023 al 27/07/2022. En el estado de cuenta de febrero de 2023 no hay ningún abono de ese monto: ese mes solo tuvo S/ 48,605.67 en abonos.
- **Vouchers:**
  - El depósito 8 tenía enlazado el estado de cuenta de febrero de 2023. Era equivocado y se quita. Ese estado de cuenta sigue enlazado al depósito 119 (E001-215), que sí es de ese mes.
  - El depósito 330 (E001-213, operación 643714 del 10/11/2022) sigue sin voucher.
  - Eleazar enlazará desde la web los estados de cuenta de julio y noviembre de 2022, junto con el depósito 198 de FCISA.
  - El depósito 113 (E001-208) conserva su voucher: es el estado de cuenta de octubre de 2022, donde figura su abono.
- **Dirección (H-12):** la dirección 15, la principal, pasa de «URB.MIRAFLORES» a «URB. MIRAFLORES», como en todos los PDF de SUNAT. La API no permite cambiar el texto de una dirección que ya figura en comprobantes (`DIRECCION_EN_USO`). La migración lo hace como corrección histórica aprobada, porque el texto queda igual al de los documentos emitidos.
- **Sin cambios:** montos, pagos y aplicaciones, constancias, IDs y la cuenta 191-2408553-0-17. La cuenta se dará de alta desde la web.
- **Saldo:** no cambia. E001-200 sigue debiendo S/ 1,053.00 (H-28): no se registra ningún abono por esa diferencia hasta que Contabilidad la revise. Es el único saldo del cliente; las demás facturas están pagadas, salvo las dos anuladas.

Decisiones del lote 10 (Eleazar, 2026-12-08). Sustento: el contrato de locación de servicios del 24/05/2018, la Liquidación N° 001, los PDF de SUNAT de las 9 facturas y 3 NC y las 6 constancias SPOT. El diagnóstico de solo lectura está en `docs/db/verificacion_lote10_sigt.sql`.
- **Alcance:** el cliente 22 (RUC 20294921312) tiene 9 facturas (E001-30 a E001-150) y 3 NC tipo 01 (E001-3, -4 y -5, que anulan E001-30, -31 y -33), todas del proyecto 18. Su facturado neto es S/ 358,172.44 y no cambia. Las fechas, los valores de venta, el IGV y los totales ya coincidían con los PDF. La razón social y la dirección 14 (principal) no cambian.
- **Proyecto 18 (H-13):** conserva su ID y pasa a su nombre oficial, de 189 caracteres. Su ámbito es el departamento de Apurímac (03): los tramos 1 y 2 van de Progreso a Dv. Pamputa y de ahí al puente Ichuray. Su línea sigue siendo PAC.
- **Contrato (H-14):** el contrato de locación de servicios suscrito el 24/05/2018 con la razón social anterior (Geogismap Proyectos S.A.C., mismo RUC 20555841095). No consigna número ni fechas de inicio y fin, y su Cláusula Tercera remite a la propuesta técnico-económica.
  - Importe: S/ 358,731.35 con IGV, el «MONTO TOTAL INCLUIDO IGV» que imprime la Liquidación N° 001 (tramo 1 S/ 149,200.24 y tramo 2 S/ 209,531.11). Es el monto inicial de los tramos 1 y 2 (S/ 420,247.85) menos el componente social (S/ 61,516.49); la resta da 358,731.36 y el céntimo de diferencia viene del IGV sin redondear.
  - Se vinculan las 9 facturas, también las 3 anuladas, como en los lotes anteriores; las NC no. Lo facturado neto es S/ 358,172.44 y quedan S/ 558.91 por facturar, que la liquidación cubre con gastos y pagos.
  - La observación (448 caracteres) resume todo lo anterior.
- **Descripciones (H-29):** las 9 facturas tenían el mismo texto genérico del Excel. Quedan con el literal de su PDF, tal como se emitió: con los «?» del propio PDF de E001-30, «APURIMACCUSCO» en E001-35 y «CUSCO,MONITOREO» en E001-150. Las NC conservan su texto.
- **Línea y entregable:** PAC / «Servicio PAC» en los 12 comprobantes, sin cambios.
- **Detracciones (H-21, en parte):**
  - Las 6 registradas coinciden con su constancia SPOT en número, fecha y porcentaje (12 %). Las de las 3 facturas anuladas siguen como «no aplica».
  - Las 6 reciben el código 022 («Otros servicios empresariales»).
  - Observación «Operación 1473293132» en E001-147 y «Operación 1488492868» en E001-150.
  - **Quién depositó queda vacío.** Sin depositante, la API decide por cercanía de lo pagado. Si se marcaran como depositadas por el cliente, el saldo de SIGT pasaría de S/ −831.58 a S/ −17,136.58: E001-48 quedaría en S/ −12,000.00 y E001-34 en S/ −5,136.94.
  - **Céntimos:** las constancias de E001-34 y E001-35 son por S/ 4,304.78 y S/ 8,609.55, y la base registra S/ 4,305.00 y S/ 8,610.00. Los montos no cambian: con el importe exacto, E001-35 quedaría con S/ 0.45 pendientes. La observación lo anota: «Constancia SPOT por S/ …; pendiente de ajustar con el lote de pagos».
- **Sin cambios:** la condición de pago, las cuotas y la observación de los comprobantes (ningún PDF las consigna), los montos, los 16 depósitos y sus aplicaciones, el ajuste LIQUIDACION de E001-35 (S/ 21,636.27), las constancias y los IDs.
- **Saldo:** no cambia. SIGT queda en S/ −831.58: E001-34 figura sobrepagada en S/ 831.94, porque la API toma su detracción como depositada por el proveedor (por cercanía), y E001-147 y E001-150 deben S/ 0.18 cada una. La cartera total sigue en S/ 117,599.60.
- **Para el lote de pagos:**
  - La Liquidación N° 001 confirma que SIGT pagó las detracciones: lista las 4 de 2018 y 2019 entre sus pagos (total S/ 272,678.31).
  - El Excel cargó depósitos globales sin descontarlas bien. El depósito 281 (S/ 100,000.00 del 31/05/2019, sin voucher, aplicado a E001-48) junto con los abonos de 2018 explican el salto a S/ −17,136.58 que aparece al marcar al cliente como depositante.
  - Ese lote concilia los pagos con la liquidación, completa quién depositó y ajusta los céntimos de E001-34 y E001-35.

Decisiones del lote 11 (Eleazar, 2026-12-08). Sustento: las 4 órdenes de servicio (formato F-CO-004), los PDF de SUNAT de las 18 facturas y 5 NC y las 13 constancias SPOT. El diagnóstico de solo lectura está en `docs/db/verificacion_lote11_pm_peru.sql`.
- **Alcance:** el cliente 35 (RUC 20506559201) tiene 18 facturas (E001-12 a E001-223) y 5 NC tipo 01 (E001-9, -10, -47, -54 y -55), en 4 servicios. Las fechas, los valores de venta y el IGV de las facturas coinciden con sus PDF.
- **Razón social:** no cambia. El padrón de SUNAT imprime «PROJECT MANAGEMENT PERU S.A.C», sin punto final, igual que la base.
- **Proyectos (H-13):** los cuatro siguen en PAC.
  - Caso 1, proyecto 34 («LIRCAY-LAGUNILLAS»): «Elaboración del Plan de Compensación y Reasentamiento Involuntario (PACRI) - Estudio de Preinversión a Nivel de Perfil de la Carretera Huancavelica - Emp. PE-3S, Tramo: Lircay - Lagunillas - Emp. Ruta PE-3S». Ámbito: Huancavelica (09).
  - Caso 2: el servicio de 2020 estaba en el proyecto 53 («PTE. PALLAR - CHAGUAL»), compartido con el CONSORCIO VIAL LA LIBERTAD, que tiene allí otro servicio. Pasa a un proyecto nuevo, «Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Pte. Pallar - Pte. Chagual», con ámbito en La Libertad (13), y se le llevan E001-141, -174 y -201 con sus mismos IDs (en desarrollo es el proyecto 135, con los contratos 71 a 74). El cliente deja de estar vinculado al 53, que conserva su nombre, su línea, el consorcio y sus comprobantes.
  - Caso 3, proyecto 35 («LLATA»): «Estudio de Afectaciones Prediales - Estudio Definitivo: Rehabilitación y Mejoramiento de la Carretera Emp. Ruta AN-111 - Huamanín - Progreso - Poque - Llata - Cochapata (Túnel Tantamayo) - Nuevas Flores - Quivilla - Tingo Chico». Ámbito: Áncash (02) y Huánuco (10).
  - Caso 4, proyecto 44 («NUEVO SIASME PROYECTO SARAMIRIZA»): «Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Nuevo Siasme - Saramiriza». Ámbito: la provincia de Condorcanqui (0104) y el distrito de Manseriche (160703), como el proyecto 70 de CESEL en la misma carretera (lote 2).
- **Contratos (H-14):** las 4 órdenes de servicio, principales, en soles y sin fechas de inicio ni de fin (no las consignan). Se vinculan todas las facturas, también las anuladas; las NC no.
  - OS-061-2017 (19/10/2017, bajo la razón social anterior Geogismap Proyectos S.A.C.): S/ 15,388.12; facturado S/ 15,388.11; por facturar S/ 0.01.
  - OS-016-2020 (01/12/2020): S/ 39,918.17; facturado S/ 39,918.15; por facturar S/ 0.02.
  - OS-0022-2021 (10/06/2021; las facturas la citan como «OT 0022-2021»): S/ 355,000.00 en 8 hitos; facturado S/ 106,300.00 (29.94 %); por facturar S/ 248,700.00. El proyecto quedó inconcluso y pospuesto (NC E001-55).
  - OS-040-2021 (16/11/2021): S/ 40,710.00; facturado completo. El 3.er y 4.º pago (S/ 20,355.00) se facturaron en dos mitades de S/ 10,177.50 (E001-218 y E001-219).
  - La observación de cada contrato resume su plazo y su forma de pago.
- **Entregable:** E001-141, -174 y -201 pasan de «Propuesta técnica» a «Servicio PAC»: sus PDF facturan la ejecución del estudio. Los demás ya eran «Servicio PAC».
- **NC E001-54 (H-05):** su PDF es por S/ 27,140.00 (valor de venta S/ 23,000.00 e IGV S/ 4,140.00), igual que E001-222, que anula. La base la tenía por S/ 27,141.18 (valor de venta S/ 23,001.00). Se corrigen su valor de venta, su línea y el importe que anula. El facturado neto del cliente pasa de S/ 202,315.08 a S/ 202,316.26; el saldo no cambia porque E001-222 está anulada y sin pagos. Queda la otra anulación que supera su factura en S/ 1.18: la NC E001-48 (E001-182, de otro cliente).
- **Motivo de las NC (H-19):** se reemplaza solo el texto después de «/» por el literal del PDF, en la nota y en su línea: E001-9 «PM PERU NO TIENE APROBACION DE FONDOS PARA ESTE PAGO», E001-47 «ERROR EN DIRECCION» y E001-54 «ERROR EN EL MONTO CONSIGANDO» (así, con la errata del PDF). E001-10 y E001-55 ya coincidían.
- **Descripciones (H-29):** 14 facturas quedan con el literal de su PDF, tal como se emitió («PE-38», «PRORGESO», «TRAMO_LIRCAY»...). E001-53 y E001-54 tenían «PE - 39» y «PE - 40», un error de arrastre del Excel. El PDF de E001-214 dice «SEGUNDO PAGO 40%», aunque factura el 30 % de la orden; se registra tal cual. E001-15, -141, -174 y -201 ya coincidían.
- **Direcciones (H-12):** E001-174 y E001-201 pasan a la dirección principal (la 26). La 28 tenía el mismo texto salvo los guiones y se desactiva, sin borrarse. E001-180 y la NC E001-47 siguen sin dirección: sus PDF no la imprimen (por eso se anuló E001-180).
- **Condición de pago y cuotas (H-18):** E001-186 y E001-196 al contado. E001-201, -214, -218, -219, -222 y -223 al crédito, con la cuota única de su PDF. Las cuotas de E001-218 y E001-219 son de S/ 8,956.20: el PDF descontó la detracción sin redondear, y la detracción depositada es de S/ 1,221.00. Las demás facturas siguen sin condición porque sus PDF no la indican.
- **Observación (H-31):** «OPERACION AFECTA AL SPOT 12%» en E001-219, literal del PDF.
- **Detracciones (H-21):**
  - Las 13 registradas coinciden con su constancia SPOT en número, fecha, porcentaje y monto depositado. Las de las 5 facturas anuladas siguen como «no aplica».
  - Las 13 reciben el código 022. El cliente depositó 12; la de E001-15 es autodetracción de GM (depósito del 17/01/2021, al 12 %).
  - Quién depositó coincide en las 13 con lo que la API ya deducía por cercanía, así que ningún saldo cambia.
  - La observación anota el número de operación de la constancia, salvo en E001-12: su constancia es por S/ 461.64 y la base registra S/ 462.00. El monto no cambia (con el exacto, el saldo del cliente pasaría a S/ 7.28), y la observación lo anota para el lote de pagos.
- **Sin cambios:** la razón social, los montos de las facturas, los 18 pagos y sus depósitos, los ajustes, las constancias y los IDs.
- **Saldo:** no cambia. PM PERU queda en S/ 6.92: E001-141 debe S/ 6.19, más allá de la tolerancia; E001-218 y E001-219, S/ 0.30 cada una (el cliente pagó la cuota del PDF), y el resto son céntimos (E001-12 tiene S/ 0.35 a favor). La cartera total sigue en S/ 117,599.60.
- **Para el lote de pagos:** el faltante de E001-141, los céntimos de E001-12, los vouchers compartidos entre depósitos del cliente y la tasa de E001-15 (H-01).

Decisiones del lote 12 (Eleazar, 2026-12-11). Sustento: los 57 PDF de SUNAT (carpeta de Drive). El diagnóstico de solo lectura está en `docs/db/verificacion_lote12.sql`.
- **Alcance:** 57 comprobantes de 2023 a 2026 que no estaban en ningún lote: 44 facturas (36 vigentes y 8 anuladas) y 13 NC, de 8 clientes, con un facturado neto de S/ 774,143.92. Los 11 comprobantes de 2023 en adelante de otros 5 clientes (HARIUS, SAMLI, MYPES, ESPARTANAS y PYUNGHWA) pasan al lote 13.
- **Razón social (H-33):** la del padrón de SUNAT para el cliente 43, «INGENIERIA SONDEOS Y EXPLORACIONES DEL PERU S.A.C. - INGESONDEX PERU S.A.C.», y para el 94, «CONSORCIO VIAL OVENTENI». TÉCNICA Y PROYECTOS (34) y el CONSORCIO VIAL ENVIRONMENTAL (93) no cambian: «S.A» sin punto, «TOTTU» y «SUM:36475699» son literales de SUNAT.
- **Direcciones (H-12):** la 79 (ZANELLI) queda con guiones, «CAL. FLORA TRISTÁN 486 LIMA-LIMA-SAN ISIDRO», y la 87 (CVLL) con «URB. MUNICIPAL». Las direcciones 84, 85 y 87 de CVLL son domicilios fiscales sucesivos y se conservan.
- **Proyectos (H-13):** los 12 conservan su ID y su línea de servicio, y pasan a su nombre oficial con su ámbito (ubigeo del INEI):
  - 67 (ISE, PAC): «Estudio Definitivo: Mejoramiento del Servicio de Transitabilidad Vial Urbana Ruta AY-125 Tambillo - Tambochuco - Matará - Emp. PE-3S (Dv. Ocros) (CUI 265375)». Ámbito: Tambillo (050113). No se agrega la provincia (0501), que sería redundante con el distrito, y Matará no es un distrito de Ayacucho.
  - El 38 («MATARA SOCIOAMBIENTAL», ISE, PAC) es la misma obra AY-125 (CUI 265375): se fusiona en el 67. E001-300 y E001-301 pasan al 67 con sus mismos IDs y el 38 se elimina, porque queda sin comprobantes y no tiene contratos, ubicaciones, estudios ni borradores.
  - 46 (ISE, Ambiental): «Estudio de Impacto Ambiental Semidetallado - Puente Pichari (Componente Biológico)». Ámbito: Pichari (080910, Cusco).
  - 63 (ISE, PAC): «Estudio Definitivo: Mejoramiento del Camino Vecinal Pacobamba - Huironay - Ccercabamba - Abra Cusqueña (Afectaciones Prediales)». Ámbito: Pacobamba (030208). El código 030210 que se había indicado es Pampachiri en el INEI.
  - 53 (CVLL, PAC): «Estudio Definitivo: Mejoramiento de la Carretera Emp. Acceso Nuevo Puente Pallar - Puente Chagual». No se separa: todos sus comprobantes son de la misma carretera. Ámbito: Chugay (130902) y Cochorco (130903).
  - 19 (ZANELLI, Social): «Gestión, Mejoramiento y Conservación del Corredor Vial N.º 42 (Sama, Tacna)». Ámbito: Sama (230109).
  - 24 (ZANELLI, Ambiental): «Ampliación del Servicio de Movilidad Urbana Av. Universitaria - Av. Metropolitana - Av. José Granda (CUI 2619225)». Ámbito: Comas (150110), Los Olivos (150117) y San Martín de Porres (150135).
  - 33 (ZANELLI, Social): «Mejoramiento del Servicio de Movilidad Urbana: Interconexión Estación Central Metropolitano y Estación Miguel Grau - Línea 1 del Metro de Lima». Ámbito: Lima (150101).
  - 13 (CVE, PAC): «Estudio Definitivo: Mejoramiento de la Ruta Nacional PE-8B, Tramo Chachapoyas - Rodríguez de Mendoza». Ámbito: las provincias de Chachapoyas (0101) y Rodríguez de Mendoza (0106).
  - 16 (CVSSM, PAC): «Estudio de Preinversión: Mejoramiento de Transitabilidad Vial Interurbana Emp. PE-5N Corral Quemado - Emp. PE-08B Pte. Utcubamba». Ámbito: Amazonas (01). CVLL deja de estar vinculado: su única factura allí era E001-313, que es de CVSSM.
  - 56 (OVENTENI, PAC): «Estudio Definitivo: Mejoramiento de la Carretera Puerto Ocopa - Atalaya, Tramo Puerto Ocopa - Dv. Pto. Prado - Dv. Oventeni». Ámbito: Junín (12) y Ucayali (25).
  - 45 (TÉCNICA Y PROYECTOS, Ambiental): «Autorización y Permiso para Investigaciones Geotécnicas ante la ANA (OP SE3147-OP-001-D01)». Sin ámbito.
  - 32 (LIZANA, Ambiental): «Elaboración y Presentación del Levantamiento de Observaciones planteadas por el OEFA». Sin ámbito.
- **Contratos (H-14):** no se crean, porque no hay contratos firmados en la carpeta. Se registrarán si aparecen.
- **E001-313 (H-32):** su PDF la emite al CONSORCIO VIAL SSM, pero estaba en el CONSORCIO VIAL LA LIBERTAD con la dirección 86, una copia del texto de la 83 de CVSSM. Pasa al cliente 95 con la dirección 83. Sus depósitos 182 (S/ 8,382.00) y 208 (S/ 321.00) solo la pagan a ella y pasan con ella sin cambios. La 86 queda inactiva, sin borrarse. A diferencia de la migración 031, se admite una factura con pagos: se verifica que ninguno de sus depósitos pague comprobantes de otro cliente.
- **Entregables:** 15 líneas cambian.
  - CVLL: E001-271, -272, -289 y -290 y las NC E001-71 y E001-73 pasan de «Propuesta técnica» a «Servicio PAC». E001-304 (informe 1 ambiental) pasa de Ambiental «Propuesta técnica» a PAC «Componente socioambiental». E001-311 y E001-321 pasan al tipo nuevo PAC «Levantamiento topográfico» (en desarrollo, el 44).
  - CVSSM: E001-313 y E001-314 pasan de «Propuesta técnica» a «Servicio PAC».
  - ISE: E001-301 (Social «Monitoreo»), E001-308 y la NC E001-77 (Supervisión técnica) pasan a PAC «Componente socioambiental», como E001-309.
  - ZANELLI: E001-295 pasa de «IGA» a «EVAP», como E001-286 y E001-288.
- **Fecha de emisión (H-30):** E001-311 se emitió el 12/03/2026, no el 13/03/2026. Su detracción, del 18/03/2026, sigue siendo posterior a la emisión.
- **Tipo de operación (H-03):** E001-285 (ZANELLI, S/ 590.00) pasa de 1001 a 0101 porque su PDF no tiene leyenda de detracción. Ninguna regla de la API ni ningún trigger lo relaciona con la detracción, que sigue pendiente (S/ 71) hasta el lote 14. La migración exige que el total no supere el mínimo de la detracción (S/ 700) y que la detracción no esté registrada.
- **Motivo de las NC (H-19):** con el formato «TIPO / SUSTENTO» de la 036, en la nota y en su línea.
  - E001-71: «ANULACION DE LA OPERACION / NO SE LLEVO A CABO EL SERVICIO».
  - E001-77: «ANULACIÓN DE LA OPERACIÓN / ERROR CALCULO IMPORTE».
  - E001-78: «ANULACIÓN DE LA OPERACIÓN / NO SE REALIZO EL SERVICIO». Se agrega la «/».
  - E001-62 «ANULACION DE LA OPERACION» y E001-63 «ANULACION DE OPERACION» no tienen sustento: se reemplaza el texto completo.
- **Descripciones (H-29):** 31 facturas quedan con el literal de su PDF, tal como se emitió, con sus erratas: «SOCIAMBIENTAL», «AMBENTALY», «TRANSITIBILIDAD», «PE-35», «METROPOLITATANA», «MEJORMAMIENTO», «SANCHEZ CERRO», «CHUGUY», «PE- 8B»...
- **Condición de pago y cuotas (H-18):** las 44 facturas la tienen.
  - Al crédito, con la cuota única de su PDF (neta de detracción): E001-301 (13/11/2025, S/ 17,653.00), E001-272 (anulada; 27/03/2025, S/ 37,480.01), E001-292 (15/08/2025, S/ 16,736.65), E001-299 (11/11/2025, S/ 36,820.03), E001-298 (anulada; 13/11/2025, S/ 2,596.00) y E001-302 (21/11/2025, S/ 5,192.00).
  - La NC E001-75 (tipo 13) reprograma E001-299: cuota del 17/11/2025 por S/ 36,820.03 en la propia nota.
  - Las otras 38 facturas, al contado y sin cuotas.
- **Observaciones (H-31):** 15 facturas reciben la observación literal de su PDF (por ejemplo, E001-299: «CORRESPONDE 40% Y 15% SEGUN CONTRATO»). Las demás no tienen.
- **Sin cambios:** los montos, los pagos, los depósitos, las detracciones, las NC y los ajustes, y ningún ID salvo el del proyecto 38, que se elimina.
- **Saldo:** no cambia. Con los servicios de la API, las 324 facturas tienen el mismo saldo antes y después de la migración (Σ S/ 117,599.60); solo E001-313 cambia de cliente.
- **Para el lote 14 (detracciones):** la detracción de E001-285 pasa a «no aplica». En los PDF de E001-298 y E001-302 (TÉCNICA Y PROYECTOS) el emisor digitó la cuenta del Banco de la Nación 00012023366 en vez de 00012026633.
- **Para el lote 15 (pagos y depósitos):**
  - E001-320 (ISE): su PDF imprime el valor unitario 12,711.867 (valor de venta S/ 12,711.87 e IGV S/ 2,288.14) y un total de S/ 15,000.00; la base tiene S/ 15,000.01 (H-27).
  - NC E001-67 (LIZANA): su PDF es por S/ 486.00 (valor de venta S/ 411.86 e IGV S/ 74.14); la base la tiene por S/ 485.99.
  - El depósito 182 (S/ 8,382.00, E001-313) figura el 15/12/2024, 16 meses antes de la emisión (15/04/2026).
  - El depósito 183 (S/ 10,000.00, E001-314) figura el 09/06/2025, antes de la emisión (15/04/2026), y tiene el mismo voucher que los depósitos 157, 158 y 160 de ZANELLI, de ese día.
  - Ambos se revisan con el estado de cuenta.

Para la revisión de Contabilidad: E001-99 y E001-285 no superan S/ 700, pero su detracción figura pendiente o no ubicada. Su monto se calculó con la misma regla que la API. Hay que confirmar si la detracción procede, lo que ocurre si la operación total (el contrato) supera S/ 700. E001-285 ya figura como venta interna (0101) desde la migración 037, porque su PDF no tiene leyenda de detracción; su detracción pasó a «no aplica» en el lote 14 (migración 039), como la de E001-99. (E001-83 se resolvió en el lote 6: es parte de la operación de E001-76.) También E001-138 y E001-140: son servicios de S/ 1,180 con la detracción marcada como «no aplica». Y E001-220 (anulada): el Excel enlaza un documento de detracción con monto 0; el enlace quedó en la observación de su detracción.

Decisiones del lote 13 (Eleazar, 2026-12-19). Sustento: los PDF de SUNAT de los 144 comprobantes pendientes y de las 69 facturas desde el 2021-09-01 (carpeta de Drive). El diagnóstico de solo lectura está en `docs/db/verificacion_lote13.sql`. Con este lote, los 402 comprobantes quedan cubiertos por las migraciones 025–038.
- **Importes (sin mover saldos):**
  - NC E001-48 (H-05, PUENTES PIURA): su PDF imprime S/ 11,327.59 + 2,038.97 = 13,366.56, el total de E001-182, que anula. La base la tenía por S/ 11,328.59 / 13,367.74. Se corrige primero el monto afectado y luego el valor de venta y la línea, como la NC E001-54 en la 036. El contrato 28 queda cuadrado.
  - E001-159 (H-35, nuevo, BIM MANAGEMENT): el error estaba en la factura, no en la NC E001-32. Su PDF imprime S/ 296.61 + 53.39 = 350.00, igual que la NC que la anula. Se corrige la factura (cabecera y línea) y la NC queda intacta. El neto de BIM pasa de S/ 63.00 a S/ 0.00.
  - Las dos facturas ya figuraban anuladas, sin pagos ni ajustes: su saldo sigue en 0.
- **Cursos (H-13):** los comprobantes de cursos de los proyectos 131, 20 y 31 pasan a CAPACITACION / «Curso o taller», incluidos los 5 de temática ambiental y E001-172 (estaba en SST / Monitoreo), para no inflar la experiencia SST. El 20 (Colegio de Contadores) y el 31 (HIDELEMIN) se fusionan en el 131, que pasa a «Cursos y capacitaciones virtuales (SST y Ambiental)», de CAPACITACION. Las 4 filas heredadas de objetos de estudio del 20 se borran y quedan completas en la bitácora. Los proyectos 27 (ZATATEL) y 64 (CLÍNICA SAN FELIPE) siguen aparte.
- **Servicios SST del 131 que no son cursos:** E001-94 (mascarillas, SST / EPP), E001-138 y E001-140 (documentos SST) y E001-145 (inspección del SPCI, pasa a SST / SPCI) pasan al proyecto nuevo 142, «Servicios SST 2020 (documentos, EPP e inspección del SPCI)», de SST, con sus clientes.
- **Venta de activos:** el 68 (ANALYTICAL) se fusiona en el 72 (MEDINA y SAMLI), que pasa a «Venta de activos», sin línea de servicio (fuera del anexo de experiencia).
- **ESPARTANAS:** E001-251 y E001-256 salen del 40 al proyecto nuevo 143, «Monitoreo Ocupacional - Espartanas en la Ingeniería (2024)», de SST, con el entregable SST / Monitoreo (sus PDF son monitoreos ocupacionales). El 40 queda con los monitoreos de 2017 (SAN ANTONIO y PACIFIC). La dirección 80 termina en «LIMA-LIMA-SAN MIGUEL» (H-12).
- **Otros proyectos:**
  - 11 (GESTOP): «CAMPSANTO-ANCON» pasa a «Camposanto Ancón», con ámbito en Ancón (150102).
  - Tipo de entregable nuevo AMBIENTAL «Estudio de impacto ambiental» (EIA, Id 47 en desarrollo). Lo usan GEOMETRICA (proyecto 61, E001-82 y E001-168), QUISPE FLOREZ (proyecto 15, E001-179) y los EIA de CARE y BAYOVAR (proyectos 51 y 62).
  - El 15 (Colquemarca - Quiñota, ámbito 080704 y 080707) y el 51 (CARE y BAYOVAR) pasan de PAC a AMBIENTAL.
  - HARIUS (proyectos 7 y 59): de «Propuesta técnica» a «Servicio PAC», como en los lotes 6, 11 y 12.
  - Cada proyecto del lote queda vinculado justo a los clientes de sus comprobantes. No se crean contratos: no hay contratos firmados en la carpeta.
- **Condición de pago (H-18):** las 69 facturas desde el 2021-09-01 la tienen, salvo E001-182, que se anuló justamente por no llevar forma de pago y queda sin condición, como su PDF.
  - Al crédito, con la cuota única de su PDF: E001-206 (12/08/2022, S/ 58,812.82), E001-209 y E001-211 (CHINA ROAD) y 15 de CESEL (E001-228 a E001-281).
  - Las otras 50, al contado.
- **Observaciones (H-31):** 13 facturas reciben la de su PDF (por ejemplo, E001-188: «1RO 35% - A LA FIRMA DEL CONTRATO»; E001-229 y E001-230: «CRÉDITO 10 DÍAS»).
- **Motivo de las NC (H-19):**
  - Las 9 NC que decían «FACTURA EMITA POR ERROR» pasan a «FACTURA EMITIDA POR ERROR», en la nota y en su línea.
  - La NC E001-53 (HARIUS) pasa de «ERRO DE INSCRIPCION» a «ERROR EN DESCRIPCIÓN».
- **Descripciones (H-29):** 8 facturas quedan con el literal de su PDF.
  - E001-81: «TERMINO DE SERVICIO 50%», sin el «DE» antes de «JRS».
  - E001-209: «PAGO DEL 60 POR CIENTO».
  - E001-20 y E001-79: «CONTRATO 0101004-PTE-17-021».
  - E001-58: completa con «ADELANTO DE 1ER. PAGO».
  - E001-119, E001-120 y E001-162.
  - Se conservan las erratas que imprime SUNAT: los «?» de E001-30, E001-124 y E001-169, «CURSO VIRTUAL» (E001-135), «INSCRPCION», «COVID 1,», «LEY 29786» (E001-118), «AMBIENTA», «MATPE.», «HAYLLAY», «CAJABAMABA»…
- **Revisión (REVISION):** los 12 comprobantes del lote que no tienen nada que corregir quedan en la bitácora como revisados contra su PDF, sin valores (columna `HipervinculoComprobante`). Ni ellos ni el nombre, la línea o el ámbito de su proyecto cambian: E001-3, E001-4, E001-5 y la NC E001-1 (proyecto 40, 2017), E001-6 (27), E001-16 (30), E001-19 (55), E001-66 y E001-74 (64), E001-80 (42) y E001-130 y E001-178 (52).
- **Sin cambios:** los pagos, los depósitos, las detracciones, los ajustes, los saldos y los ID de clientes y comprobantes. Solo se eliminan los proyectos 20, 31 y 68, fusionados.
- **Saldo:** no cambia. Con los servicios de la API, las 324 facturas tienen el mismo saldo antes y después de la migración (Σ S/ 117,599.60).
- **Para el lote 14 (detracciones):** ECOCEL E001-303 también imprimió la cuenta del Banco de la Nación 00012023366 en vez de 00012026633, igual que E001-298 y E001-302 (TÉCNICA Y PROYECTOS).
- **Para el lote 15 (pagos y depósitos):** ECOCEL E001-305 tiene el redondeo de SUNAT de H-27. Su PDF imprime el valor unitario 16,949.155: 16,949.16 + 3,050.85 = 20,000.00.

Decisiones del lote 14 (Eleazar, 2026-12-19). Sustento: en Drive, las constancias SPOT de las facturas incompletas, las de ECOCEL E001-39 a E001-42, las autodetracciones pagadas con el usuario SOL GALENEWA de GM y la carpeta BANCO NACION. El diagnóstico de solo lectura está en `docs/db/verificacion_lote14.sql`.
- **«No aplica» (H-36, nuevo):**
  - No superan S/ 700: E001-99 (CORPORACION EDIFICIOS INTELIGENTES, S/ 59.00, un curso) y E001-285 (ZANELLI, S/ 590.00; su PDF no trae la leyenda SPOT). Están anuladas: E001-93 (PUENTES PIURA) y E001-241 (CVE).
  - La constancia 306342986 (02/06/2026) registrada en E001-99 es de una compra de GM: LABORATORIO TECNOLOGICO Y AMBIENTAL (RUC 20607185001), S/ 360.00, código 037, por su factura E001-99. Se borran la constancia y su fecha, que quedan en la observación de la detracción y en la bitácora. E001-99 pasa a 0101 (H-03), como E001-285 en la 037.
  - La constancia 181868034 (otra compra de GM, por la factura E001-66 de Melvin Quintos) no figura en ninguna detracción de venta. La migración verifica que ninguna de las dos quede en una.
  - Ningún saldo cambia: la API ya no descontaba su detracción (las facturas están anuladas o se pagaron completas). La migración lo verifica.
  - E001-83 (EPCM-GEOCONSULT) sigue no ubicada, como se decidió en el lote 6: es parte de la operación de E001-76, que supera S/ 700. Se resuelve en el lote 15, con E001-76 y la NC E001-14.
- **Cursos anulados (H-02):** los 19 de 2020–2021 sin fila de detracción (E001-96, 108, 143, 154, 155, 157, 158, 160 a 166 y 169 a 173, de hasta S/ 400) reciben la suya, «no aplica», como las demás anuladas.
- **Quién depositó (H-21), según la constancia:**
  - El cliente, en 124: todas las que la API deducía como del cliente, salvo E001-299.
  - GM (autodetracción), en 13:
    - ZANELLI: E001-284, -286, -287, -291, -292 y -295 (usuario SOL GALENEWA).
    - PUENTES PIURA: E001-142, -184, -206, -224 y -227 (usuario SOL GALENEWA). Su E001-116 es del cliente (usuario SOL NOLLAZZL).
    - GESTOP: E001-17 y E001-21 (constancias presenciales del BN del 28/02/2018; el cliente pagó el 100 %).
  - En las 137 es el mismo que la API ya deducía de lo pagado, así que el saldo no cambia (la migración lo verifica). Sí baja el tope de pago de las 120 que pasan al cliente: sin depositante, la API aceptaba pagos hasta el total, por si fuera autodetracción.
  - Siguen sin depositante hasta el lote 15:
    - E001-299 (ZANELLI): su constancia 290448958 del 27/11/2025, de S/ 5,021.00, la pagó GM con el usuario GALENEWA, pero solo figura el abono del neto (S/ 36,820.03). Marcar al cliente contradice a SUNAT, y marcar a GM subiría el saldo a S/ 5,021.00 antes de revisar el estado de cuenta de noviembre de 2025. Lo anota su observación.
    - SIGT E001-34 y E001-48 (lote 10).
    - CARE E001-77: tiene un voucher presencial del BN del cliente por S/ 3,600.00, código 022, pero espera el reacomodo de depósitos.
- **Código (H-21):** las 135 sin código reciben el de su constancia.
  - 037 («Demás servicios gravados con el IGV»): PACIFIC E001-5 (constancia 68581320), CROVISA E001-80 y E001-81 (104475073 y 104475074) y CHINA ROAD E001-211 (185610889).
  - 022: las 131 restantes, también E001-300 (ISE). La constancia del cliente consignó por error el 027; lo anota su observación (H-37).
  - La migración verifica que cada código tenga en `par_tasa` la tasa de su detracción a la fecha de emisión.
- **Céntimos (H-21), el único cambio de saldo:**
  - Las constancias de ECOCEL del 05/10/2018 (1818A0500933807, 1818A0500940376, 1818A0500944356 y 1818A0500949575, código 022) son por S/ 390.36 (E001-39 y E001-40) y S/ 933.42 (E001-41 y E001-42).
  - El monto depositado pasa a esos importes y la detracción calculada sigue en S/ 390 y S/ 933, como en E001-263 y E001-269 (migración 028).
  - Saldos: E001-39 pasa de 0.00 a −0.36 y E001-41 de 0.00 a −0.42 (sobrepagadas en céntimos); E001-40 de 0.70 a 0.34 y E001-42 de 0.84 a 0.42. Σ de saldos: S/ 117,599.60 → 117,598.04.
- **Errores en documentos de terceros (H-37, nuevo), solo anotados:** el PDF de E001-298 y E001-302 (TÉCNICA Y PROYECTOS) y el de E001-303 (ECOCEL) consignan la cuenta del BN 00012023366 en vez de 00012026633. Las detracciones de E001-302 y E001-303 se acreditaron en la cuenta correcta. La constancia de E001-300 trae el código 027.
- **Sin cambios:**
  - E001-263, E001-264 y E001-269 (decididos en la 028).
  - Los céntimos de SIGT E001-35 (lote 10) y GBO E001-187 (sin leyenda SPOT; lo decide Contabilidad).
  - Los pagos, los depósitos, las NC, los ajustes y los ID.
- **Por depositar (22), sin cambios:** las 21 no ubicadas (E001-83 incluida) y E001-288 (autodetracción pendiente de GM). La carpeta BANCO NACION de Drive solo tiene el estado de cuenta de enero de 2026 (`26.01.31.EECC BN ENE.pdf`), con el abono de S/ 10,222 de CVLL E001-304, ya registrado. Se resolverán al importar el extracto histórico del BN desde su web.
- **Saldo:** con los servicios de la API solo cambian las 4 de ECOCEL (Σ S/ −1.56). Las otras 320 facturas quedan con el mismo saldo y estado (Σ S/ 117,598.04).

Decisiones del lote 15A (Eleazar, 2026-12-19). Sustento: los estados de cuenta (EECC) mensuales del BCP y del BBVA en Drive, que son el voucher de los depósitos. El diagnóstico de solo lectura está en `docs/db/verificacion_lote15.sql`; sigue siendo válido tras la 040.
- **Cuentas de GM (H-09, H-26):** GM tuvo una sola cuenta en soles por banco de 2017 a 2026. La migración registra, si no existen, la corriente del BBVA 0011-0108-0100040023-82 (CCI 01110800010004002382), la corriente del BCP 191-2408553-0-17 (CCI 00219100240855301758) y la de detracciones del BN 00-012-026633. Los 282 depósitos vigentes del BBVA y del BCP quedan con la cuenta de su banco (también los 2 nuevos). La del BN no recibe depósitos: es la del extracto de detracciones.
- **Fechas (H-07, H-34, H-08):**
  - NAYLAMP: el abono de E001-44 (depósito 40) es del 15/11/2018, operación 088904, no de 2028; E001-44 deja de figurar pendiente con fecha de corte. El de E001-43 (depósito 39, operación 056025) es otro abono, del 13/11/2018.
  - ZANELLI: el abono de E001-287 (depósito 160) es del 16/08/2025, operación 2091, no del 09/06/2025. Su enlace pasa al EECC de agosto de 2025.
  - Los adelantos anteriores a la emisión son reales y conservan su fecha: CVSSM E001-313 y E001-314 (depósitos 182 y 183, operaciones 1758 y 1966), ISE E001-300 (170, operación 2134) y CONSORCIO VIAL ENVIRONMENTAL E001-262 (203 y 204, operaciones 1719 y 1736). La API avisa, sin bloquear, cuando un pago es anterior a la emisión.
- **Número de operación (H-09):** los 16 depósitos del lote: los 8 anteriores y el 161 (2016), 169 (2193), 171 (2180), 208 (2335), 209 (2336), 272 (1186), 314 (183) y 324 (1188). Con los 12 de las migraciones 029 a 034, 30 depósitos tienen número de operación.
- **Céntimos truncados (H-10):**
  - CVSSM: los abonos del 17/04/2026 (depósitos 208 y 209) son de S/ 321.76 y S/ 7,407.52, con el EECC de abril de 2026. E001-313 y E001-314 quedan pagadas.
  - HARIUS: el depósito 324 es de S/ 447.36 (operación 1188, EECC de diciembre de 2022). E001-216 pasa de S/ 1.71 a S/ 1.35, que queda para el cierre de tolerancias.
- **EPCM-GEOCONSULT (H-10):** el abono único del 10/10/2019 (S/ 3,811.95, operación 183) figuraba como dos depósitos con el mismo enlace: el 314 (S/ 3,811.00) y el 296 (S/ 901.95).
  - El 314 queda con S/ 3,811.95, la operación, el enlace y la observación, aplicado S/ 3,500.00 a E001-76 y S/ 311.95 a E001-83.
  - El 296 y su aplicación se eliminan en vez de anularse: era un registro duplicado, y la anulación exige un usuario que anula. Todos sus valores quedan en la bitácora y en `aud_evento` (REVERTIR y ELIMINAR, con el motivo).
  - E001-76 pasa de S/ −901.00 a −590.00 y E001-83 de S/ −547.47 a −0.47 (con el pago menor, la API ya no supone que el cliente pagó también la detracción de E001-83). Lo que falta es la detracción de E001-76 y E001-83 con la NC E001-14 (lote 15B).
- **Reasignaciones dentro del mismo depósito (H-10):**
  - ISE: S/ 652.00 del depósito 171 pasan de E001-301 a E001-300. E001-301 queda pagada y E001-300 pasa de S/ 2,653.00 a S/ 2,001.00.
  - ECOCEL: S/ 77.00 del depósito 274 pasan de E001-246 a E001-245. Las dos quedan pagadas.
- **ECOCEL E001-39 a E001-42 (H-11):** los depósitos 336 y 337 (04/10/2018) se reparten según el neto de cada factura, con el monto depositado de su constancia (migración 039): el 336, S/ 2,862.63 a E001-39 y S/ 2,862.61 a E001-40; el 337, S/ 6,845.12 a cada una. E001-40, -41 y -42 quedan pagadas y E001-39 con S/ −0.02.
- **Abonos que faltaban (H-38, nuevo):**
  - ISE E001-324: S/ 44,000.00 el 24/08/2026, operación 2473 («DEP OB 009 N.53555297 DISP 02»). El enlace es el único EECC del BBVA de agosto de 2026 que hay en la base (el del depósito 189), por el patrón de un EECC por mes.
  - ZANELLI E001-299: S/ 5,021.00 el 27/11/2025, operación 2219 («PAGO PARA DETRAC»), con el EECC de noviembre de 2025. El cliente pagó a GM la detracción y GM la depositó con el usuario SOL GALENEWA (constancia 290448958). E001-299 pasa a autodetracción (H-21) y sigue pagada.
- **PM PERU E001-12 (H-21):** el monto depositado es el de su constancia, S/ 461.64, no S/ 462.00. El saldo pasa de S/ −0.35 a S/ 0.01.
- **Verificaciones:** cada enlace nuevo es el del EECC del mismo banco y mes de otro depósito; ningún número de operación lo tiene otro depósito del mismo banco y fecha; cada depósito del lote queda aplicado por completo y a su cliente; ningún otro comprobante ni depósito cambia.
- **Saldo:** con los servicios de la API cambian 16 facturas (Σ S/ −43,143.28, de 117,598.04 a 74,454.76). Las otras 308 quedan con el mismo saldo y estado.

| Factura | Cliente | Saldo antes | Saldo después |
|---|---|---:|---:|
| E001-12 | PM PERU | −0.35 | 0.01 |
| E001-39 | ECOCEL | −0.36 | −0.02 |
| E001-40 | ECOCEL | 0.34 | 0.00 |
| E001-41 | ECOCEL | −0.42 | 0.00 |
| E001-42 | ECOCEL | 0.42 | 0.00 |
| E001-76 | EPCM-GEOCONSULT | −901.00 | −590.00 |
| E001-83 | EPCM-GEOCONSULT | −547.47 | −0.47 |
| E001-216 | HARIUS | 1.71 | 1.35 |
| E001-245 | ECOCEL | 77.00 | 0.00 |
| E001-246 | ECOCEL | −77.00 | 0.00 |
| E001-299 | ZANELLI | 0.00 | 0.00 (autodetracción) |
| E001-300 | ISE | 2,653.00 | 2,001.00 |
| E001-301 | ISE | −652.00 | 0.00 |
| E001-313 | CVSSM | 0.76 | 0.00 |
| E001-314 | CVSSM | 0.52 | 0.00 |
| E001-324 | ISE | 44,000.00 | 0.00 |

- **Para el lote 15B:** PUENTES PIURA E001-116 (no se ubicó el abono de S/ 10,000.00 del correo); el saldo sin aplicar de CESEL (depósito 262, S/ 0.60), que son los céntimos de la detracción de E001-280 y E001-281; la detracción de E001-76 y E001-83 con la NC E001-14; SIGT (depósito 329, S/ 3,240.00 sin aplicar, y E001-34, -35, -47 y -48); CARE (E001-58, -67 y -77); ECOCEL E001-264, -269 y -29; CROVISA E001-80 y E001-81; PM PERU E001-141; E001-320 y la NC E001-67 (céntimos frente al PDF) y E001-305 (H-27). Después, el cierre de tolerancias: 43 facturas con saldo positivo (S/ 20.80) y 25 con saldo negativo (S/ −5.38).

Decisiones del lote 15B (Eleazar, 2026-12-22). Solo correcciones objetivas, con el EECC como sustento; lo que requiere una decisión de Gerencia o de Contabilidad no se toca y queda, caso por caso, en `docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md`. El diagnóstico de solo lectura está en `docs/db/verificacion_lote15b.sql`.
- **CROVISA (H-38, H-09, H-08):** el abono de E001-81 es la transferencia por banca por internet del 05/07/2019 en el BBVA (operación 399, S/ 3,577.69, glosa «R20507667300CROVISA SAC», EECC `07. BBVA JUL19.pdf`). Se registra como depósito nuevo, con canal TRANSFERENCIA, aplicado a E001-81, que queda pagada. Es anterior a la emisión (07/08/2019): un adelanto real (H-08). El depósito 52 (E001-80) recibe su operación, 453, y conserva su fecha (15/08/2019).
- **CESEL E001-144 (H-38):** abono del 29/03/2021 en el BCP, operación 070010 (TNP0JD, 16:48), S/ 5,000.00, «CESEL S.A.», referencia 1-00000144 (EECC `03.EECC_BCP_MARZO.pdf`). Se registra sin canal: el EECC no lo indica. E001-144 pasa de S/ 15,768.00 a S/ 10,768.00; el resto no figura en los EECC.
- **PUENTES PIURA E001-116 (H-10):** el depósito 196 es de S/ 13,525.12, no S/ 13,525.00 (operación 815, «DEP PB 011 N.00000029 DISP 00», EECC `9.BBVA EECC SET.pdf`). E001-116 queda en S/ 10,000.00. El abono de S/ 10,000.00 del correo `CORREO_deposito_jlopez.pdf` no se registra: no figura en ningún EECC disponible.
- **CARE (H-09, H-39, H-21):**
  - Número de operación de los depósitos 310 (BBVA 316), 292 (BCP 0738422), 319 (BBVA 368), 318 (371), 317 (385) y 316 (413).
  - Los depósitos 318 (27/06/2019, S/ 2,264.00), 317 (01/07/2019, S/ 10,000.00) y 316 (13/07/2019, S/ 10,000.00) figuraban en el BCP y están en el EECC del BBVA: pasan al BBVA y a su cuenta (H-39, nuevo). El 317 conserva su voucher; el 316 y el 318 no tienen.
  - La detracción de E001-77 (constancia 181970802606157, 08/07/2019, S/ 3,600.00) la depositó el cliente. E001-77 pasa de S/ −5,899.00 a S/ −9,499.00 y el saldo a favor de CARE, de S/ 5,099.00 a S/ 8,699.00, cuyo destino decide Gerencia.
  - No se tocan los depósitos 287, 311 y 312 ni la operación 313 del BBVA (S/ 2,200.00, 21/05/2019).
- **EPCM-GEOCONSULT E001-76 (H-10):** la detracción no ubicada se calculó sobre el total (S/ 29,918.29) antes de la NC E001-14 (S/ 4,918.29): es el 12 % de S/ 25,000.00, S/ 3,000.00, no S/ 3,590.00. Sigue no ubicada (su constancia se espera del extracto histórico del BN). E001-76 queda pagada; E001-83 (S/ −0.47) no cambia.
- **Excluidos:** la NC E001-67 (S/ 485.99 frente a S/ 486.00 en su PDF) no se corrige: el IGV y el total son columnas generadas, y ningún valor de venta da S/ 486.00 (411.86 da 485.99 y 411.87 da 486.01). Queda con E001-320 para el cierre de tolerancias (H-27). Tampoco se tocan SIGT (ajuste 1, depósitos 281 y 329, depositante de E001-34 y E001-48), los abonos «YCA» ni las decisiones de Gerencia y Contabilidad.
- **Sin voucher:** no hay en la base enlace al EECC del BBVA de julio de 2019 ni de setiembre de 2020, ni al del BCP de marzo de 2021. Los 2 depósitos nuevos y el 196 quedan sin enlace; su observación lo indica.
- **Verificaciones:** las cuentas de cobro de GM existen y son únicas en su banco; un depósito nuevo no existe ya con otra factura (mismo banco, fecha y monto); ningún número de operación lo tiene otro depósito del mismo banco y fecha; el monto nuevo de la detracción es el de su tasa sobre el total menos las NC; cada depósito del lote queda aplicado por completo y a su cliente; ningún otro comprobante ni depósito cambia.
- **Saldo:** con los servicios de la API cambian 5 facturas (Σ S/ −11,587.81, de 74,454.76 a 62,866.95). Las otras 319 quedan con el mismo saldo y estado.

| Factura | Cliente | Saldo antes | Saldo después |
|---|---|---:|---:|
| E001-76 | EPCM-GEOCONSULT | −590.00 | 0.00 |
| E001-77 | CARE | −5,899.00 | −9,499.00 |
| E001-81 | CROVISA | 3,577.69 | 0.00 |
| E001-116 | PUENTES PIURA | 10,000.12 | 10,000.00 |
| E001-144 | CESEL | 15,768.00 | 10,768.00 |

Decisiones del lote 15C (Eleazar, 2026-12-22). Cierre de los datos de los depósitos verificados uno por uno en los EECC de Drive; no toca SIGT (#281, #329, ajuste 1, depositante de E001-34 y E001-48), CARE (#287, #311, #312, operación 313), los abonos «YCA» ni las tolerancias que requieren un ajuste contable.
- **Céntimos truncados (H-10):** 11 depósitos registrados sin sus céntimos. Sube el monto del depósito y el de su única aplicación (la migración exige que el depósito tenga una sola aplicación, a su factura y por su monto). E001-86 (CESEL) pasa de S/ −0.02 a S/ −0.20: el cliente paga el neto con la detracción exacta y la constancia se deposita redondeada (como #262).
- **Operación, canal y voucher (H-09):** de esos 11 y de 22 depósitos más. El #300 (SIGT, ENTR.EFEC. del 10/08/2018) queda sin número de operación: el EECC no permite leerlo con certeza (271604 o 271684); su observación lo indica. En 196, 364 y 365 se quita de la observación la nota «Sin voucher» que dejó la 041.
- **Canal:** solo los valores del catálogo (`chk_depositosbanco_canal`). El catálogo no tiene Telecrédito: los abonos TLC, BIE, BPI y TRANSF.BCO.CONTINENTAL son TRANSFERENCIA (en el #365 la observación conserva «TLC»). Los depósitos en efectivo en ventanilla (ENTR.EFEC., DEP PB 011 y los vouchers de CARE) son DEPOSITO_VENTANILLA; EFECTIVO no se usa porque exige saber quién depositó.
- **Voucher:** el enlace de Drive al EECC del banco y mes del abono (para #316 y #318 de CARE, `ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf`), con el formato de los demás depósitos (`…/view?usp=drive_link`). El #317 no cambia: ya tenía el enlace completo al EECC del BBVA de julio de 2019.
- **Verificaciones:** los 17 clientes por RUC (los 17 o ninguno); cada depósito por su cliente, banco, fecha, monto y una factura que paga, con la cuenta de cobro de su banco y sin conciliar; operación, canal y voucher anteriores vacíos (o ya los nuevos) y la observación anterior; ningún número de operación lo tiene otro depósito del mismo banco y fecha; el monto solo sube y solo en céntimos; cada depósito del lote queda aplicado por completo y a su cliente; ningún otro comprobante ni depósito cambia.
- **Saldo:** con los servicios de la API cambian 11 facturas (Σ S/ −5.08, de 62,866.95 a 62,861.87). Las otras 313 quedan con el mismo saldo y estado. Tolerancias: 37 faltantes (S/ 15.90) y 25 excedentes (S/ −5.56).

| Factura | Cliente | Depósito | Monto antes → después | Saldo antes | Saldo después |
|---|---|---|---|---:|---:|
| E001-14 | GEOCONSULT-PM PERU | #191 BCP 18/01/2019 | 1,192.00 → 1,192.81 | 0.81 | 0.00 |
| E001-20 | EPCM CONSULTING | #193 BBVA 01/08/2019 | 733.00 → 733.94 | 0.94 | 0.00 |
| E001-60 | GEOCONSULT-PM PERU | #307 BBVA 23/01/2019 | 2,265.00 → 2,265.59 | 0.63 | 0.04 |
| E001-65 | CESEL | #309 BCP 19/03/2019 | 26,390.00 → 26,390.91 | 1.40 | 0.49 |
| E001-70 | NAYLAMP | #194 BCP 10/06/2019 | 7,519.00 → 7,519.10 | 0.10 | 0.00 |
| E001-84 | CESEL | #320 BCP 30/10/2019 | 19,975.00 → 19,975.42 | 0.52 | 0.10 |
| E001-86 | CESEL | #321 BCP 17/01/2020 | 18,535.00 → 18,535.18 | −0.02 | −0.20 |
| E001-216 | HARIUS | #323 BBVA 27/01/2023 | 529.00 → 529.35 | 1.35 | 1.00 |
| E001-255 | ECOCEL | #201 BCP 23/09/2024 | 4,646.00 → 4,646.37 | 0.37 | 0.00 |
| E001-256 | ESPARTANAS | #202 BCP 07/10/2024 | 588.00 → 588.40 | 0.40 | 0.00 |
| E001-303 | ECOCEL | #205 BCP 18/12/2025 | 5,984.00 → 5,984.01 | 0.01 | 0.00 |

## Comprobantes y tasas

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-01 | La factura E001-15 (diciembre de 2017) registra una detracción de 12 %. En esa fecha la tasa era 10 % (R.S. 203-2014; el 12 % rige desde el 01/04/2018 por R.S. 071-2018). | Recalcular con la tasa vigente en la fecha de emisión (`par_tasa`), previa conformidad de Contabilidad. Su constancia SPOT (autodetracción de GM del 17/01/2021) es por S/ 369.00 al 12 %: la migración 036 la deja como figura en la constancia. |
| H-02 | Hay 39 facturas de más de S/ 700 sin fila de detracción. | Revisar cada una contra el Excel y registrar su estado: REGISTRADA, NO_APLICA, NO_UBICADA o autodetracción. Las 19 facturas anuladas de cursos de 2020–2021 (de hasta S/ 400) tampoco tenían fila: la migración 039 les registra «no aplica». |
| H-20 | Fechas de depósito de detracción erróneas: una ~20 años antes de su factura, otra ~3 años después y una anterior a la emisión. | Corregir con la constancia (la base ya impide fechas anteriores a la factura o futuras en datos nuevos). |
| H-21 | Las 175 detracciones registradas no indican quién depositó (cliente o GM). | Marcar como PROVEEDOR los ~15 casos de autodetracción identificados y como CLIENTE el resto, contra el Excel y las constancias. Las 6 de SIGT (migración 035) quedan sin depositante: marcarlo movería el saldo antes de conciliar los pagos con la Liquidación N° 001, así que se completa en el lote de pagos. Las 13 de PM PERU (migración 036) lo completan (12 del cliente y una autodetracción), porque coincide con lo que la API ya deducía. La migración 039 (lote 14) completa según su constancia 137 de las 141 restantes (124 del cliente y 13 autodetracciones), que también coinciden con la API, y el código de las 135 que no lo tenían; E001-299, E001-34, E001-48 y E001-77 siguen sin depositante hasta el lote 15. La migración 040 marca E001-299 como autodetracción (el cliente pagó la detracción a GM, H-38) y deja en E001-12 el monto de su constancia (S/ 461.64). |
| H-22 | 11 detracciones PENDIENTES tienen número de constancia pero datos incompletos (sin fecha). | Completar con la constancia o el extracto de la cuenta de detracciones (la importación del extracto las concilia por número). |
| H-23 | Las 23 detracciones NO_UBICADAS no tienen monto ni porcentaje calculados; con el extracto de la cuenta de detracciones, 34 detracciones figuran por depositar y vencidas (la más antigua desde 2018) y en 5 el cliente pagó el total (autodetracción pendiente de GM). | Calcular su monto por fecha (la API ya lo hace al registrar la constancia), importar el extracto del Banco de la Nación y revisar con Contabilidad las autodetracciones pendientes. La migración 039 pasa a «no aplica» E001-93 y E001-241 (anuladas) y E001-99 y E001-285 (no superan S/ 700); las 22 que siguen por depositar esperan el extracto histórico del BN. |
| H-03 | Ningún comprobante tiene tipo de operación SUNAT (catálogo 51). | Derivarlo: 1001 si la operación está sujeta a detracción y 0101 en otro caso (por ejemplo, venta de activo fijo). Si el PDF de SUNAT no tiene leyenda de detracción, se corrige con el PDF: E001-285 pasa a 0101 en la migración 037 y E001-99 en la 039, que deja la detracción de las dos en «no aplica». |
| H-15 | Los 402 comprobantes tienen vacío el emisor (`IdEmpresaEmisora`). | Asignar GM (único emisor registrado; toda la serie E001 es suya). |
| H-16 | En 6 casos, un correlativo posterior tiene una fecha de emisión anterior a la del número previo. | Revisar contra los PDF y CDR; los comprobantes nuevos ya no lo permiten. |
| H-17 | La unidad de medida histórica es `UNIDAD`, no un código SUNAT. | Pasar a `ZZ` (servicios) o `NIU` (bienes, p. ej. venta de activo). |
| H-18 | Ningún comprobante tiene condición de pago (contado o crédito) ni cuotas. | Completar desde el Excel si se cuenta con el dato; si no, dejar sin cuotas. |
| H-19 | Las 78 notas de crédito no tienen líneas de detalle ni tipo de nota SUNAT (catálogo 09). | Asignar el código según el tipo de afectación (ANULACION → 01, DESCUENTO → 04, etc.) y registrar una línea con su motivo. |
| H-29 | Hay descripciones con caracteres perdidos, guardados como «?» (por ejemplo, guiones en E001-148 y E001-149), y la de E001-148 tenía copiado el tramo de E001-149. | Corregir con el texto del PDF de SUNAT (migración 027 para E001-148 y E001-149; 032 para E001-51, -52, -55 y -56, a las que les faltaba el inicio «PAGO DEL 30/70%… SEGUN OS-…»; 035 para las 9 facturas de SIGT, que tenían el texto genérico del Excel; 036 para 14 facturas de PM PERU, entre ellas E001-53 y E001-54, con «PE - 39» y «PE - 40» arrastrados en el Excel; 037 para 31 facturas de 2023 a 2026, con las erratas que imprime el PDF). |
| H-30 | Hay fechas de emisión que no coinciden con el PDF de SUNAT: E001-250 (20/07/2024 en la base, 16/08/2024 en el PDF), E001-296 (29/09/2025 en la base, 22/09/2025 en el PDF) la NC E001-51 (22/02/2022 en la base, 23/02/2022 en el PDF) y E001-311 (13/03/2026 en la base, 12/03/2026 en el PDF). | Corregir con la fecha del PDF, verificando que la detracción, las cuotas, las NC y los ajustes de la factura no queden antes de la emisión, y que una NC no quede antes que su factura (migraciones 028, 034 y 037). |
| H-31 | Hay observaciones impresas en el PDF de SUNAT que faltan en el registro del comprobante (por ejemplo, E001-187: «1RO 30%- INFORME TECNICO N° 01»). | Registrarlas literales desde el PDF (migraciones 030, 036, 037 y 038). |
| H-32 | Hay comprobantes registrados a nombre de un cliente distinto del de su PDF. E001-49 y su NC E001-6 son de EPCM CONSULTING SAC, pero figuraban en el consorcio EPCM - GEOCONSULT, con la dirección de EPCM CONSULTING copiada como dirección del consorcio. E001-313 es del CONSORCIO VIAL SSM, pero figuraba en el CONSORCIO VIAL LA LIBERTAD con la dirección de CVSSM copiada. | Si no tienen pagos, ajustes, cuotas ni contrato, reasignar el comprobante y sus NC al cliente del PDF, con su dirección, y desactivar la dirección copiada (migración 031). Una factura con pagos se reasigna con ellos si sus depósitos no pagan comprobantes de otro cliente (migración 037). |
| H-35 | Hay facturas registradas por un importe distinto del de su PDF. E001-159 (BIM MANAGEMENT) figuraba por S/ 350.00 de valor de venta (total S/ 413.00), pero su PDF la emite por S/ 296.61 + 53.39 = 350.00, el total de la NC E001-32 que la anula. | Corregir la cabecera y la línea con el PDF si la factura no tiene pagos, ajustes ni detracción y sus NC de anulación la anulan entera con el importe nuevo (migración 038). |
| H-36 | Hay detracciones pendientes o no ubicadas en facturas que no la llevan: E001-99 y E001-285 no superan S/ 700 (y el PDF de E001-285 no trae la leyenda SPOT); E001-93 y E001-241 están anuladas. E001-99 tenía registrada la constancia 306342986, que es de una compra de GM. | Pasarlas a «no aplica» si la API ya no descuenta su detracción (el saldo no cambia), con lo que se borra en la observación y en la bitácora (migración 039). |
| H-37 | Hay documentos de terceros con datos errados: el PDF de E001-298, E001-302 y E001-303 consigna la cuenta del BN 00012023366 en vez de 00012026633, y la constancia de E001-300 (ISE) trae el código 027 en vez del 022. | No se corrigen: se anotan en la observación de la detracción (migración 039). El código registrado es el que corresponde a la tasa (022). |

## Notas de crédito

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-04 | Las NC E001-59 y E001-60 (2023, cliente 18) referencian a la factura E001-321 (2026, de otro cliente). Son NC de ajuste por importe 0. | Reasignar a la factura correcta según el Excel. |
| H-05 | Dos anulaciones superan en 1.18 el total de su factura. | Revisar los importes contra los PDF y CDR de SUNAT. La NC E001-54 (E001-222, PM PERU) se emitió por S/ 27,140.00 según su PDF: la migración 036 corrige su valor de venta, su línea y el importe que anula. La NC E001-48 (E001-182, PUENTES PIURA) se emitió por S/ 13,366.56: la migración 038 la corrige igual. |
| H-06 | Las facturas 606 y 662 tienen dos NC cada una. | Validar que la suma afectada no supere el total (la base ya lo exige para datos nuevos). |

## Depósitos y cobranzas

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-07 | Un depósito tiene fecha 15/11/2028; lo más probable es que sea 2018. Paga la factura E001-44 (S/ 4,830.61), que por eso figura pendiente en los reportes con fecha de corte hasta que se corrija. | Corregir la fecha con sustento (voucher o estado de cuenta). La migración 040 (lote 15A) la corrige al 15/11/2018 con el estado de cuenta del BCP (operación 088904). |
| H-08 | 41 depósitos tienen fecha anterior a la emisión de su factura (37 facturas): 35 dentro de los 30 días previos, que pueden ser pagos recibidos antes de emitir el comprobante, y 6 con más de 30 días (hasta 486), probablemente errores de fecha. | Revisar contra los estados de cuenta. El sistema no bloquea este caso en datos nuevos: puede tratarse de un pago anticipado. La migración 040 confirma con los estados de cuenta los adelantos de CVSSM (E001-313 y E001-314), ISE (E001-300) y CONSORCIO VIAL ENVIRONMENTAL (E001-262), que conservan su fecha, y corrige la del abono de E001-287 (H-34). La API avisa, sin bloquear, cuando un pago es anterior a la emisión. |
| H-09 | Los 283 depósitos tienen vacíos el número de operación, el canal, la cuenta de destino y el voucher. | Completar desde el Excel (unos 260 enlaces a vouchers) y los estados de cuenta. La migración 040 registra las 3 cuentas en soles de GM, la cuenta de destino de los depósitos del BBVA y del BCP, el número de operación de 16 y el enlace al estado de cuenta de su mes en 5. La migración 042 completa el número de operación, el canal y el voucher de 33 depósitos (los que no tenían voucher): quedan sin voucher #88, #281 y #311. |
| H-10 | Hay sobrepagos (E001-34, E001-77 y E001-83, entre otros). La factura E001-83 compensa a la E001-76 (indicado por Gerencia). Con el saldo de la Fase 7, 6 facturas superan la tolerancia por S/ 8,908.41 en total: E001-34, E001-76, E001-77 (S/ 5,899.00, el mayor), E001-83, E001-246 y E001-301. En el lote 6 se vio que el sobrepago de E001-76 y E001-83 (S/ 1,448.47) no es real: el 10/10/2019 hubo un único abono del BBVA de S/ 3,811.95 (operación 183), registrado como dos depósitos (S/ 3,811.00 y S/ 901.95), y la detracción no ubicada de E001-76 se calculó sobre su total antes de la NC E001-14. También hay céntimos truncados en depósitos de E001-14, E001-60 y E001-76. | Registrar la compensación como ajuste de saldo (COMPENSACION, aprobado por Gerencia) y revisar los demás sobrepagos. Para E001-76 y E001-83 (lote de pagos): un solo depósito de S/ 3,811.95, aplicado S/ 3,500.00 a E001-76 y S/ 311.95 a E001-83, y la detracción de E001-76 según el extracto del Banco de la Nación. La migración 040 deja el abono único de E001-76 y E001-83 (el depósito duplicado se elimina), corrige los céntimos truncados de CVSSM (E001-313 y E001-314) y HARIUS (E001-216) y reasigna los sobrepagos de E001-301 (a E001-300) y E001-246 (a E001-245) dentro de su depósito. Quedan E001-34, E001-77 y la detracción de E001-76 y E001-83 (lote 15B). La migración 042 corrige los céntimos truncados de 11 depósitos más (E001-14, -20, -60, -65, -70, -84, -86, -216, -255, -256 y -303). |
| H-11 | Con el saldo de la Fase 7 hay 71 facturas con diferencias dentro de la tolerancia: 48 faltantes (S/ 24.36 en total) y 23 excedentes (S/ 4.25). Además, en 23 facturas el cliente pagó el total y la detracción corresponde a GM (autodetracción). En 18 ya está registrada. | Registrar ajustes de saldo (REDONDEO o COMISION_BANCARIA) dentro de la tolerancia aprobada, y marcar como PROVEEDOR las constancias de autodetracción (H-21). La migración 040 reparte los depósitos de ECOCEL E001-39 a E001-42 según el neto de cada factura. Tras ella hay 68 facturas en la tolerancia: 43 faltantes (S/ 20.80) y 25 excedentes (S/ 5.38). |
| H-24 | Dos depósitos tienen saldo sin aplicar (S/ 3,240.60 en total). | Aplicarlo a la factura que corresponda o registrar su destino (devolución o compensación). La migración 040 no los aplica: el de CESEL (depósito 262, S/ 0.60) son los céntimos de la detracción de E001-280 y E001-281, y el de SIGT (329, S/ 3,240.00) espera el cuadre con la Liquidación N° 001 (lote 15B). |
| H-25 | La única regularización histórica (LIQUIDACION, S/ 21,636.27) no tiene fecha, documento de sustento ni aprobador. La migración 014 la dejó APROBADA. | Completar la fecha y el enlace al documento de liquidación. |
| H-26 | Ningún depósito histórico tiene cuenta de destino ni número de operación (H-09), así que solo se pueden conciliar por fecha y monto. | Importar los estados de cuenta de BCP y BBVA: la conciliación completa la cuenta y el número de operación de cada depósito conciliado. La migración 040 registra las cuentas y la cuenta de destino de todos los depósitos históricos; el número de operación queda en 30 (los 16 del lote 15A y 12 de las migraciones 029 a 034). |
| H-27 | Validación de la Fase 8 contra el Excel de control. Están las mismas 324 facturas y el total coincide en 323; en 14 la diferencia es de un céntimo de IGV. Hay dos errores en el Excel: en E001-87 la celda de IGV repite el valor de venta (el total correcto es S/ 7,210.64) y la fecha de E001-255 es «#VALUE!». Con eso, la facturación por año coincide en todos los años. Contra los PDF del lote 12: E001-320 imprime S/ 15,000.00 (valor unitario 12,711.867) y la base tiene S/ 15,000.01, y la NC E001-67 imprime S/ 486.00 y la base S/ 485.99. | Corregir las dos celdas del Excel y revisar los céntimos contra el XML de cada comprobante. E001-320 y la NC E001-67 se corrigen en el lote 15. |
| H-28 | El estado de pago coincide con el Excel en 302 de 324 facturas, y 9 no tienen estado en el Excel. Las 13 restantes se explican así: 6 ya están marcadas en el Excel como pendientes o por revisar (E001-144, -168, -200, -262, -269 y -300); E001-212 no tiene fila de detracción (H-02); E001-67 y E001-245 dicen PAGADO, pero el saldo del propio Excel coincide con el del sistema (S/ 800.00 y S/ 77.00); en E001-109 y E001-116 faltan pagos en la base; E001-141 debe S/ 6.19, sobre la tolerancia; y E001-145 está marcada NO UBICADO aunque tiene su pago registrado. | Revisar cada una con Contabilidad: registrar los pagos que falten o los ajustes de saldo que correspondan. La migración 040 corrige E001-245 (recibe S/ 77.00 de E001-246) y E001-300 (recibe S/ 652.00 de E001-301); E001-109 y E001-116 quedan para el lote 15B. |
| H-34 | Hay depósitos con una fecha distinta de la del estado de cuenta. El abono de E001-198 figuraba el 15/05/2022 y el BCP lo registra el 17/05/2022. El de E001-204 y E001-205 (S/ 96,750.85, operación 132634) figuraba el 06/02/2023, pero es del 27/07/2022: en febrero de 2023 no hubo ningún abono de ese monto. | Corregir la fecha con el estado de cuenta (migración 034). Antes se verifica que el número de operación no lo use otro depósito del mismo banco y fecha, y que la fecha nueva no sea anterior a la emisión de sus facturas. La migración 040 corrige el abono de E001-287 (ZANELLI): 16/08/2025 en vez de 09/06/2025 (operación 2091). |
| H-38 | Faltaban dos abonos que figuran en los estados de cuenta del BBVA: el de ISE por E001-324 (S/ 44,000.00, 24/08/2026, operación 2473) y el de ZANELLI por la detracción de E001-299 (S/ 5,021.00, 27/11/2025, operación 2219, «PAGO PARA DETRAC»), que el cliente pagó a GM y GM depositó. | Registrarlos con su estado de cuenta (migración 040): E001-324 queda pagada y E001-299, autodetracción pagada. La migración 041 registra dos más: CROVISA E001-81 (S/ 3,577.69, BBVA, 05/07/2019, operación 399) y CESEL E001-144 (S/ 5,000.00, BCP, 29/03/2021, operación 070010). |
| H-39 | Hay depósitos registrados en un banco distinto del de su estado de cuenta: tres abonos de CARE para E001-77 (27/06/2019 S/ 2,264.00, 01/07/2019 y 13/07/2019 S/ 10,000.00 cada uno) figuraban en el BCP y están en el EECC del BBVA (operaciones 371, 385 y 413). | Pasarlos al banco del EECC con la cuenta de ese banco (migración 041), verificando que el número de operación no lo tenga otro depósito del mismo banco y fecha. |

## Catálogo de servicios (`comprobanteconceptos.ClasificacionServicio`)

El texto libre histórico (49 variantes) se reclasifica a `IdTipoEntregable` y luego se retira la columna. Aclaraciones de Gerencia (2026-11-22):

| Texto histórico | Significado | Reclasificación |
|---|---|---|
| `SST-SCI`, `SST-SPCI` | Sistema de Protección Contra Incendios | SST / SPCI |
| `PAC-LOCALIZACION SERV.` | Error de tipeo de "Locación de servicios" | PAC / LOCACION_SERVICIOS |
| `AMBIENTAL-PTE.005`, `AMBIENTAL-PTE.04` | Código de Propuesta Técnica Económica digitado por error; el entregable real es un monitoreo ambiental | AMBIENTAL / MONITOREO |
| `PAC-PTE.001` | Código de Propuesta Técnica Económica digitado por error; el entregable real es un informe de campo | PAC / INFORME_CAMPO |
| `VENTA ACTIVO` | Venta de un activo de la empresa: no es un servicio | Sin entregable; tipo de operación 0101 |
| Variantes con errores de escritura (`SUPERVISON TECNICA`, `CONSERVACION-VIAL`, `PAC-EXPE.INDIVIDUAL`, etc.) | Corresponden a su forma correcta | Al entregable equivalente |
| `PAC - EIA-SD`, `PAC-EIA`, `EIA-PAC`, `PAC-IGA` | PAC con un componente ambiental (decisión de Eleazar) | PAC / GENERAL |
| `IGA-GESTION SOCIAL` | Gestión social (decisión de Eleazar) | SOCIAL / GESTION_SOCIAL |
| `PROPT.TECNICA` (22, proyectos 4, 7, 47, 57 y 58) | Sin otras facturas de las cuales tomar la línea (decisión de Eleazar) | PAC / PROPUESTA_TECNICA |

La reclasificación completa de los 49 textos está en la migración 018. El texto original se conserva en `ClasificacionServicio`, y cada asignación figura en la bitácora. La línea de cada proyecto (migración 019) es la de mayor importe facturado; en el único empate, el proyecto 38 (PAC y Social por S/ 17,000 cada una), Eleazar eligió PAC.

En el lote 8 (migración 033) se corrigió el único uso de `EVALUACION-DISEÑO` (E001-210): era un estudio de ventilación de oficinas con monitoreo de CO2, no una evaluación de diseño vial. Pasa a SST / MONITOREO, y su proyecto a SST. El tipo VIAL / EVALUACION_DISENO sigue en el catálogo, sin uso.

En el lote 9 (migración 034) se creó el tipo AMBIENTAL / LEVANTAMIENTO_TOPOGRAFICO («Levantamiento topográfico»), con su auditoría. Lo usan las facturas de OHLA cuyo importe mayor es el levantamiento topográfico (E001-205, -208, -213 y -226) y la NC E001-57. Desde la web se puede asignar a servicios nuevos.

## Maestros

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-12 | 18 clientes no tienen dirección, y ninguna de las 88 direcciones existentes está marcada como principal. | Completar con la dirección fiscal (consulta RUC) y marcarla como principal. Si el texto de una dirección usada en comprobantes difiere del de sus PDF, se corrige con una migración (la API no lo permite; migraciones 034 y 037). |
| H-13 | Los 72 proyectos no tienen línea de servicio ni ámbito geográfico. Algunos son genéricos y mezclan servicios distintos (por ejemplo, el 40, «MONITOREO OCUPACIONAL», con servicios de 2017, 2018 y 2024). | Completar desde el Excel y los contratos. Un servicio con documentos que está en un proyecto genérico pasa a su propio proyecto, con sus comprobantes y el mismo ID (migración 032). Si la línea calculada por la 019 no corresponde al servicio, se corrige con sus documentos (migración 033). Dos proyectos del mismo cliente y la misma obra se fusionan: los comprobantes pasan al que conserva el ID y el otro se elimina (migración 037, proyecto 38 en el 67). |
| H-14 | No hay contratos registrados (`contratosdeproyectos` vacío). El Excel tiene datos de contrato y unos 99 enlaces a constancias y expedientes. | Cargar contratos, adendas y documentos con enlace https. |
| H-33 | Hay clientes con una razón social distinta de la de SUNAT y de sus PDF: PACIFIC PERU CARGO S.A.C. figuraba sin «S.A.C.», INGENIERIA SONDEOS Y EXPLORACIONES sin el resto de su razón social y CONSORCIO VIAL OVENTENI como «CONS. VIAL OVENTENI». | Corregirla con la de SUNAT (migraciones 032 y 037). Los comprobantes históricos no guardan copia del adquirente (`ClienteRazonSocial` vacío), así que muestran el nombre corregido. |
