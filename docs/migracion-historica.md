# Migración histórica: correcciones identificadas

Registro de las inconsistencias detectadas en los datos históricos (base `gmingenieros` y el Excel de control de facturación) y de la regla con que se corregirá cada una en la **Fase 9 (migración histórica)**.

Mientras tanto, los datos históricos **no se modifican**. Las reglas nuevas del sistema (triggers, restricciones y validaciones de la API) rigen para los registros nuevos o modificados. Cada corrección se aplicará con una migración numerada, revisable y auditada.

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

## Maestros

| # | Hallazgo | Corrección prevista |
|---|---|---|
| H-12 | 18 clientes no tienen dirección, y ninguna de las 88 direcciones existentes está marcada como principal. | Completar con la dirección fiscal (consulta RUC) y marcarla como principal. |
| H-13 | Los 72 proyectos no tienen línea de servicio ni ámbito geográfico. | Completar desde el Excel y los contratos. |
| H-14 | No hay contratos registrados (`contratosdeproyectos` vacío). El Excel tiene datos de contrato y unos 99 enlaces a constancias y expedientes. | Cargar contratos, adendas y documentos con enlace https. |
