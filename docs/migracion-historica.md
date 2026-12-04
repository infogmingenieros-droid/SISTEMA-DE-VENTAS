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

Para la revisión de Contabilidad: E001-83, E001-99 y E001-285 no superan S/ 700, pero su detracción figura pendiente o no ubicada. Su monto se calculó con la misma regla que la API. Hay que confirmar si la detracción procede, lo que ocurre si la operación total (el contrato) supera S/ 700. También E001-138 y E001-140: son servicios de S/ 1,180 con la detracción marcada como «no aplica». Y E001-220 (anulada): el Excel enlaza un documento de detracción con monto 0; el enlace quedó en la observación de su detracción.

## Comprobantes y tasas

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-01 | La factura E001-15 (diciembre de 2017) registra una detracción de 12 %. En esa fecha la tasa era 10 % (R.S. 203-2014; el 12 % rige desde el 01/04/2018 por R.S. 071-2018). | Recalcular con la tasa vigente en la fecha de emisión (`par_tasa`), previa conformidad de Contabilidad. |
| H-02 | Hay 39 facturas de más de S/ 700 sin fila de detracción. | Revisar cada una contra el Excel y registrar su estado: REGISTRADA, NO_APLICA, NO_UBICADA o autodetracción. |
| H-20 | Fechas de depósito de detracción erróneas: una ~20 años antes de su factura, otra ~3 años después y una anterior a la emisión. | Corregir con la constancia (la base ya impide fechas anteriores a la factura o futuras en datos nuevos). |
| H-21 | Las 175 detracciones registradas no indican quién depositó (cliente o GM). | Marcar como PROVEEDOR los ~15 casos de autodetracción identificados y como CLIENTE el resto, contra el Excel y las constancias. |
| H-22 | 11 detracciones PENDIENTES tienen número de constancia pero datos incompletos (sin fecha). | Completar con la constancia o el extracto de la cuenta de detracciones (la importación del extracto las concilia por número). |
| H-23 | Las 23 detracciones NO_UBICADAS no tienen monto ni porcentaje calculados; con el extracto de la cuenta de detracciones, 34 detracciones figuran por depositar y vencidas (la más antigua desde 2018) y en 5 el cliente pagó el total (autodetracción pendiente de GM). | Calcular su monto por fecha (la API ya lo hace al registrar la constancia), importar el extracto del Banco de la Nación y revisar con Contabilidad las autodetracciones pendientes. |
| H-03 | Ningún comprobante tiene tipo de operación SUNAT (catálogo 51). | Derivarlo: 1001 si la operación está sujeta a detracción y 0101 en otro caso (por ejemplo, venta de activo fijo). |
| H-15 | Los 402 comprobantes tienen vacío el emisor (`IdEmpresaEmisora`). | Asignar GM (único emisor registrado; toda la serie E001 es suya). |
| H-16 | En 6 casos, un correlativo posterior tiene una fecha de emisión anterior a la del número previo. | Revisar contra los PDF y CDR; los comprobantes nuevos ya no lo permiten. |
| H-17 | La unidad de medida histórica es `UNIDAD`, no un código SUNAT. | Pasar a `ZZ` (servicios) o `NIU` (bienes, p. ej. venta de activo). |
| H-18 | Ningún comprobante tiene condición de pago (contado o crédito) ni cuotas. | Completar desde el Excel si se cuenta con el dato; si no, dejar sin cuotas. |
| H-19 | Las 78 notas de crédito no tienen líneas de detalle ni tipo de nota SUNAT (catálogo 09). | Asignar el código según el tipo de afectación (ANULACION → 01, DESCUENTO → 04, etc.) y registrar una línea con su motivo. |

## Notas de crédito

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-04 | Las NC E001-59 y E001-60 (2023, cliente 18) referencian a la factura E001-321 (2026, de otro cliente). Son NC de ajuste por importe 0. | Reasignar a la factura correcta según el Excel. |
| H-05 | Dos anulaciones superan en 1.18 el total de su factura. | Revisar los importes contra los PDF y CDR de SUNAT. |
| H-06 | Las facturas 606 y 662 tienen dos NC cada una. | Validar que la suma afectada no supere el total (la base ya lo exige para datos nuevos). |

## Depósitos y cobranzas

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-07 | Un depósito tiene fecha 15/11/2028; lo más probable es que sea 2018. Paga la factura E001-44 (S/ 4,830.61), que por eso figura pendiente en los reportes con fecha de corte hasta que se corrija. | Corregir la fecha con sustento (voucher o estado de cuenta). |
| H-08 | 41 depósitos tienen fecha anterior a la emisión de su factura (37 facturas): 35 dentro de los 30 días previos, que pueden ser pagos recibidos antes de emitir el comprobante, y 6 con más de 30 días (hasta 486), probablemente errores de fecha. | Revisar contra los estados de cuenta. El sistema no bloquea este caso en datos nuevos: puede tratarse de un pago anticipado. |
| H-09 | Los 283 depósitos tienen vacíos el número de operación, el canal, la cuenta de destino y el voucher. | Completar desde el Excel (unos 260 enlaces a vouchers) y los estados de cuenta. |
| H-10 | Hay sobrepagos (E001-34, E001-77 y E001-83, entre otros). La factura E001-83 compensa a la E001-76 (indicado por Gerencia). Con el saldo de la Fase 7, 6 facturas superan la tolerancia por S/ 8,908.41 en total: E001-34, E001-76, E001-77 (S/ 5,899.00, el mayor), E001-83, E001-246 y E001-301. | Registrar la compensación como ajuste de saldo (COMPENSACION, aprobado por Gerencia) y revisar los demás sobrepagos. |
| H-11 | Con el saldo de la Fase 7 hay 71 facturas con diferencias dentro de la tolerancia: 48 faltantes (S/ 24.36 en total) y 23 excedentes (S/ 4.25). Además, en 23 facturas el cliente pagó el total y la detracción corresponde a GM (autodetracción). En 18 ya está registrada. | Registrar ajustes de saldo (REDONDEO o COMISION_BANCARIA) dentro de la tolerancia aprobada, y marcar como PROVEEDOR las constancias de autodetracción (H-21). |
| H-24 | Dos depósitos tienen saldo sin aplicar (S/ 3,240.60 en total). | Aplicarlo a la factura que corresponda o registrar su destino (devolución o compensación). |
| H-25 | La única regularización histórica (LIQUIDACION, S/ 21,636.27) no tiene fecha, documento de sustento ni aprobador. La migración 014 la dejó APROBADA. | Completar la fecha y el enlace al documento de liquidación. |
| H-26 | Ningún depósito histórico tiene cuenta de destino ni número de operación (H-09), así que solo se pueden conciliar por fecha y monto. | Importar los estados de cuenta de BCP y BBVA: la conciliación completa la cuenta y el número de operación de cada depósito conciliado. |
| H-27 | Validación de la Fase 8 contra el Excel de control. Están las mismas 324 facturas y el total coincide en 323; en 14 la diferencia es de un céntimo de IGV. Hay dos errores en el Excel: en E001-87 la celda de IGV repite el valor de venta (el total correcto es S/ 7,210.64) y la fecha de E001-255 es «#VALUE!». Con eso, la facturación por año coincide en todos los años. | Corregir las dos celdas del Excel y revisar los céntimos contra el XML de cada comprobante. |
| H-28 | El estado de pago coincide con el Excel en 302 de 324 facturas, y 9 no tienen estado en el Excel. Las 13 restantes se explican así: 6 ya están marcadas en el Excel como pendientes o por revisar (E001-144, -168, -200, -262, -269 y -300); E001-212 no tiene fila de detracción (H-02); E001-67 y E001-245 dicen PAGADO, pero el saldo del propio Excel coincide con el del sistema (S/ 800.00 y S/ 77.00); en E001-109 y E001-116 faltan pagos en la base; E001-141 debe S/ 6.19, sobre la tolerancia; y E001-145 está marcada NO UBICADO aunque tiene su pago registrado. | Revisar cada una con Contabilidad: registrar los pagos que falten o los ajustes de saldo que correspondan. |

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

## Maestros

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-12 | 18 clientes no tienen dirección, y ninguna de las 88 direcciones existentes está marcada como principal. | Completar con la dirección fiscal (consulta RUC) y marcarla como principal. |
| H-13 | Los 72 proyectos no tienen línea de servicio ni ámbito geográfico. | Completar desde el Excel y los contratos. |
| H-14 | No hay contratos registrados (`contratosdeproyectos` vacío). El Excel tiene datos de contrato y unos 99 enlaces a constancias y expedientes. | Cargar contratos, adendas y documentos con enlace https. |
