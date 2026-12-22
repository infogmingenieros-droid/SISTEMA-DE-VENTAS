# Pendientes para Gerencia y Contabilidad (lista de cierre)

Corte: 2026-12-22, con las migraciones 001–042 aplicadas (lote 15C cerrado). Saldos calculados con los
servicios de la API (`saldos.cobranzas`, sin fecha de corte), en soles salvo que se indique.

Este documento reúne lo que la migración histórica **no corrige por sí misma**: casos que requieren una
decisión de Gerencia o de Contabilidad, o un documento que no está en Drive. Cada caso se revisa uno por uno;
una vez decidido, se aplica con una migración numerada (con bitácora y auditoría), como los lotes anteriores.

Control: 324 facturas; Σ saldos = **62,861.87** (control de regresión: mezcla monedas y saldos negativos).

| Grupo | Facturas | Saldo |
|---|---:|---:|
| Deuda mayor que la tolerancia (PEN) | 18 | 69,362.47 |
| Deuda en dólares (E001-89) | 1 | US$ 4,300.00 |
| Faltantes dentro de la tolerancia (≤ S/ 5.00) | 37 | 15.90 |
| Excedentes dentro de la tolerancia | 25 | −5.56 |
| Saldos a favor del cliente (sobrepagos) | 3 | −10,810.94 |
| Pagadas (saldo 0.00) | 240 | 0.00 |

Depósitos: 286 vigentes (S/ 3,179,107.95; BBVA 128, BCP 158). Sin aplicar: #262 (S/ 0.60) y #329
(S/ 3,240.00). Sin voucher: 3 (sección 6). Detracciones registradas sin depositante: E001-34 y E001-48 (SIGT).

---

## 1. SIGT S.A. Ingenieros Consultores (RUC 20294921312)

Contrato del 24/05/2018 por S/ 358,731.35 con IGV, cerrado con la Liquidación N° 001. Facturas hasta la
liquidación: E001-34, -35, -47 y -48 (S/ 272,119.40). La base tiene cobrado S/ 270,859.40 (depósitos
S/ 238,205.07 + constancias S/ 32,654.33): **faltan S/ 1,260.00** frente a lo facturado. La Liquidación
lista S/ 272,678.31 (S/ 358,731.35 − S/ 86,053.04 de E001-147 y E001-150): S/ 1,818.91 más que la base
(S/ 1,260.00 + S/ 558.91 no facturados).

| # | Caso | Estado en la base | Decisión requerida |
|---|---|---|---|
| 1.1 | Depósito **#281** (BBVA, 31/05/2019, S/ 100,000.00, aplicado a E001-48, sin voucher) | No figura en ningún Excel ni EECC disponible: es un registro global | Reemplazarlo por las 7 partidas reales de la Liquidación N° 001 (S/ 101,818.91): cheque BCP S/ 80,000.00; abono BBVA (Yuri) S/ 1,000.00; F001-3 S/ 3,050.60; SUNARP S/ 2,720.00; Emerson S/ 13,848.31; dos partidas de S/ 600.00 sin voucher. Definir cuáles son abonos bancarios y cuáles compensaciones. |
| 1.2 | **Ajuste #1** (LIQUIDACION, FALTANTE S/ 21,636.27, APROBADA, en E001-35) | Sin fecha, documento de sustento ni aprobador (H-25) | Confirmar su origen con la Liquidación N° 001, registrar fecha, enlace y aprobador, o reemplazarlo por las partidas reales. |
| 1.3 | Depósito **#329** (BBVA, 31/05/2019, S/ 10,000.00): S/ 6,760.00 aplicados a E001-47, **S/ 3,240.00 libres** (H-24) | Sin aplicar | Indicar a qué factura corresponde el saldo libre, o su destino (devolución o compensación). |
| 1.4 | **E001-34** (saldo −831.94) y **E001-48** (saldo 0.00): detracción registrada sin depositante | La API decide por cercanía (H-21) | Confirmar quién depositó cada constancia (S/ 4,305.00 y S/ 12,000.00); el saldo de E001-34 se mueve según el depositante y el cuadre de 1.1–1.3. |
| 1.5 | Céntimos: E001-147 y E001-150 (0.18 cada una) | En tolerancia | Se cierran con el resto de las tolerancias (sección 5). |

## 2. Consultores y Constructores CARE S.A.C. (RUC 20574718326)

Tras la migración 041: E001-58 0.00; E001-67 **800.00**; E001-77 **−9,499.00**. **Saldo neto a favor del
cliente: S/ 8,699.00.**

| # | Caso | Estado en la base | Decisión requerida |
|---|---|---|---|
| 2.1 | Operación **313** del BBVA, S/ 2,200.00 del 21/05/2019 (agencia Ayacucho) | No registrada en la base | Confirmar si es un abono de CARE y a qué factura corresponde (podría completar E001-67, que debe S/ 800.00). |
| 2.2 | Depósito **#319** (BBVA, 26/06/2019, S/ 3,635.00, operación 368, aplicado a E001-77) | Con voucher, pero no figura en `ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf` | Confirmar que corresponde a CARE. |
| 2.3 | Depósito **#287** (BBVA, registrado el 28/03/2019, S/ 5,000.00, aplicado a E001-67) | Fecha no confirmada en el EECC | Confirmar la fecha real del abono con el EECC del BBVA. |
| 2.4 | **E001-67** (saldo 800.00; detracción S/ 2,400.00 del cliente) | Pagos por S/ 16,800.00 frente a un neto de S/ 17,600.00 | Definir si los S/ 800.00 se cobran, se compensan con el saldo a favor de E001-77 o se cubren con 2.1. |
| 2.5 | **Sobrepago de S/ 8,699.00** (E001-77: pagos S/ 35,899.00 frente a un neto de S/ 26,400.00) | Saldo a favor | Destino: devolución, compensación con otra factura o anticipo; registrar el documento de sustento. |

No se tocaron los depósitos #287, #311 y #312 ni la operación 313. La migración 042 solo completó el canal y
el voucher de #316 y #318 (`ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf`).

## 3. Documentos y estados de cuenta que faltan en Drive

| # | Documento | Afecta | Uso |
|---|---|---|---|
| 3.1 | EECC del BBVA de marzo y abril de 2020 | PUENTES PIURA E001-116 (saldo **10,000.00**) | El correo `CORREO_deposito_jlopez.pdf` anuncia un abono de S/ 10,000.00 (el Excel original lo fecha el 20/03/2020, antes de la emisión de E001-116), pero no figura en ningún EECC disponible. No se registró. |
| 3.2 | `07.EECC_BCP_JUL.pdf` (2019) y `04.BBVA_ABR-19.pdf` | CARE y abonos de abril y julio de 2019; depósito **#311** (CARE, BBVA, 17/04/2019, S/ 2,000.00, E001-67, sin voucher) | Están escaneados sin texto (sin OCR): no se pueden verificar operaciones ni glosas. El #311 se enlaza cuando se verifique a la vista en `04.BBVA_ABR-19.pdf`. |
| 3.3 | EECC del BBVA de noviembre de 2019 completo | Abonos de noviembre de 2019 | Falta parte del mes. |
| 3.4 | EECC del BCP de julio y octubre de 2021 y del BBVA de octubre de 2021 | Facturas de 2021 sin abono ubicado (sección 4.3) | Rastrear pagos. |
| 3.5 | EECC de marzo a mayo de 2025 | LIZANA E001-252, -253 y -267 (S/ 7,253.01) | El Excel anota S/ 4,050 / 2,700 / 1,700 sin fecha ni banco. |
| 3.6 | Extracto histórico de la cuenta de detracciones del BN (00-012-026633) | 22 detracciones por depositar: 21 no ubicadas (S/ 22,409.00, entre ellas E001-76 con S/ 3,000.00 y E001-83) y E001-288 (pendiente, S/ 1,274.00) | Importarlo en `tes_movimiento_detraccion`: concilia las constancias por número. Drive solo tiene enero de 2026. |
| 3.7 | EECC del BCP de noviembre de 2021 completo | Depósito **#88** (BCP, 06/11/2021, S/ 50.00, E001-146, RUC 20605469231, sin voucher) | El Excel de Drive solo cubre del 19 al 30/11/2021: falta el abono del 06/11. |

## 4. Abonos «YCA» y decisiones contables

### 4.1 Abonos «YCA» del Excel original (fuera de banco, S/ 2,550.00)

No figuran en ningún EECC; el Excel los anota como «YCA». No se registraron.

| Factura | Cliente | Abono YCA | Saldo actual |
|---|---|---:|---:|
| E001-300 | INGENIERIA SONDEOS Y EXPLORACIONES DEL PERU (ISE) | 2,000.00 | 2,001.00 |
| E001-262 | CONSORCIO VIAL ENVIRONMENTAL | 300.00 | 300.00 |
| E001-269 | ECOCEL SOLUCIONES AMBIENTALES | 250.00 | 249.00 |

Decisión: si son cobros reales (efectivo u otra vía), registrar el depósito final con su canal y quién lo
depositó; si no, mantener la deuda.

### 4.2 Decisiones de Contabilidad o Gerencia

| Factura | Cliente | Saldo | Caso |
|---|---|---:|---|
| E001-15 | PROJECT MANAGEMENT PERU | 0.00 | H-01: detracción al 12 % en diciembre de 2017, cuando regía el 10 %. Su constancia (autodetracción del 17/01/2021) es de S/ 369.00 al 12 %. Confirmar si se mantiene como figura en la constancia. |
| E001-138 y E001-140 | MARAN JALPA | 0.00 | Facturas de S/ 1,180.00 sin leyenda SPOT en el PDF; registradas como «no aplica». Confirmar el tratamiento. |
| E001-141 | PROJECT MANAGEMENT PERU | 6.19 | Supera la tolerancia de S/ 5.00 (H-28): requiere Gerencia (ajuste o cobro). |
| E001-264 | ECOCEL | −480.00 | El cliente pagó el total (S/ 4,000.00) y además depositó la detracción (S/ 480.00, constancia 282642711): sobrepago por el monto de la detracción. Definir devolución o compensación. |

### 4.3 Facturas cuyo pago no figura en los EECC disponibles

| Factura | Cliente | Saldo |
|---|---|---:|
| E001-29 | ECOCEL SOLUCIONES AMBIENTALES | 13,690.08 |
| E001-168 | GEOMETRICA INGENIERIA DE PROYECTOS | 11,699.19 |
| E001-144 | CESEL (tras el abono de S/ 5,000.00 del 29/03/2021) | 10,768.00 |
| E001-187 | GBO INGENIEROS | 9,346.00 |
| E001-252 | LIZANA AGUILAR SEVERINO FRANCISCO | 3,477.00 |
| E001-253 | LIZANA AGUILAR SEVERINO FRANCISCO | 2,318.01 |
| E001-294 | CONSORCIO VIAL ENVIRONMENTAL | 1,713.00 |
| E001-267 | LIZANA AGUILAR SEVERINO FRANCISCO | 1,458.00 |
| E001-200 | OBRASCON HUARTE LAIN (OHLA) | 1,053.00 |
| E001-74 | CLINICA SAN FELIPE (curso) | 236.00 |
| E001-132 | HIDELEMIN (curso) | 130.00 |
| E001-109 | INDUSTRIA PERUANA DE VELAS (curso) | 118.00 |
| E001-89 | ANALYTICAL LABORATORY | US$ 4,300.00 |

Decisión por factura: deuda vigente (gestión de cobranza), incobrable (provisión o castigo) o pago a
ubicar en otro documento.

## 5. Tolerancias residuales (|saldo| ≤ S/ 5.00)

Se cierran con ajustes de saldo `REDONDEO` o `COMISION_BANCARIA` aprobados por Contabilidad (tolerancia
acumulada por factura). Total: **62 facturas**, 37 faltantes (S/ 15.90) y 25 excedentes (S/ −5.56). La
migración 042 corrigió los céntimos truncados de 11 depósitos (S/ −5.08): E001-14, -20, -70, -255, -256 y -303
quedaron pagadas, y E001-60, -65, -84, -86 y -216 cambiaron de saldo.

Casos con origen identificado:
- **E001-320** (ISE, 0.01): la base tiene S/ 15,000.01 y el PDF S/ 15,000.00 (H-27). No se alteran el valor
  de venta ni el IGV.
- **NC E001-67 / E001-253** (LIZANA, 0.01): la NC imprime S/ 486.00 y la base tiene S/ 485.99. El IGV y el
  total son columnas generadas: ningún valor de venta da S/ 486.00 (411.86 da 485.99 y 411.87 da 486.01).
  El céntimo está dentro del saldo de E001-253 (2,318.01, sección 4.3).
- **E001-83** (EPCM-GEOCONSULT, −0.47): queda igual tras la 041.
- **CESEL**: el cliente paga el neto con la detracción exacta (12 % con céntimos) y la constancia se deposita
  redondeada. Depósito #262 con S/ 0.60 libres (céntimos de la detracción de E001-280 y E001-281), E001-279
  0.12, E001-283 0.33 y E001-86 −0.20 (tras completar los céntimos del #321).
- **E001-239** (OVENTENI, 0.44): su único depósito (#134, BBVA, 06/04/2024) es de S/ 15,843.00 exactos. Puede
  ser otro abono con los céntimos truncados: verificarlo en el EECC del BBVA de abril de 2024 antes de cerrarlo
  con un ajuste.

Faltantes (37; S/ 15.90):

| Factura | Saldo | Factura | Saldo | Factura | Saldo |
|---|---:|---|---:|---|---:|
| E001-12 | 0.01 | E001-88 | 0.28 | E001-216 | 1.00 |
| E001-23 | 0.30 | E001-98 | 1.60 | E001-218 | 0.30 |
| E001-25 | 1.00 | E001-112 | 0.01 | E001-219 | 0.30 |
| E001-26 | 1.00 | E001-115 | 0.01 | E001-230 | 0.39 |
| E001-27 | 1.00 | E001-128 | 0.29 | E001-239 | 0.44 |
| E001-28 | 0.36 | E001-129 | 0.01 | E001-268 | 0.01 |
| E001-38 | 0.43 | E001-147 | 0.18 | E001-279 | 0.12 |
| E001-60 | 0.04 | E001-149 | 0.31 | E001-283 | 0.33 |
| E001-65 | 0.49 | E001-150 | 0.18 | E001-316 | 0.01 |
| E001-68 | 4.62 | E001-174 | 0.06 | E001-320 | 0.01 |
| E001-75 | 0.28 | E001-186 | 0.04 | E001-321 | 0.01 |
| E001-84 | 0.10 | E001-201 | 0.09 | | |
| E001-85 | 0.28 | E001-206 | 0.01 | | |

Excedentes (25; S/ −5.56):

| Factura | Saldo | Factura | Saldo | Factura | Saldo |
|---|---:|---|---:|---|---:|
| E001-2 | −1.00 | E001-86 | −0.20 | E001-148 | −0.29 |
| E001-13 | −0.23 | E001-92 | −0.20 | E001-228 | −0.20 |
| E001-37 | −0.17 | E001-101 | −0.20 | E001-231 | −0.20 |
| E001-39 | −0.02 | E001-124 | −0.01 | E001-236 | −0.09 |
| E001-50 | −0.25 | E001-125 | −0.01 | E001-237 | −0.45 |
| E001-64 | −0.02 | E001-126 | −0.01 | E001-238 | −0.09 |
| E001-73 | −0.01 | E001-133 | −0.01 | E001-263 | −0.99 |
| E001-83 | −0.47 | E001-136 | −0.01 | E001-291 | −0.08 |
| | | | | E001-292 | −0.35 |

## 6. Enlaces de Drive, vouchers y datos de los depósitos

La migración 042 completó el voucher, el número de operación y el canal de 33 de los 36 depósitos que no tenían
voucher (11 de ellos con sus céntimos truncados). Quedan **3 sin voucher**:

| Depósito | Banco | Fecha | Monto | Paga | Cliente (RUC) | Motivo |
|---|---|---|---:|---|---|---|
| 281 | BBVA | 2019-05-31 | 100,000.00 | E001-48 | SIGT (20294921312) | Registro global, sin abono en ningún EECC (caso 1.1). |
| 311 | BBVA | 2019-04-17 | 2,000.00 | E001-67 | CARE (20574718326) | Falta verificarlo a la vista en `04.BBVA_ABR-19.pdf`, escaneado sin texto (caso 3.2). |
| 88 | BCP | 2021-11-06 | 50.00 | E001-146 | 20605469231 | El EECC del BCP de noviembre de 2021 en Drive solo cubre del 19 al 30/11 (caso 3.7). |

Por revisar en el sistema web (no cambian saldos):

| # | Caso | Detalle | Acción |
|---|---|---|---|
| 6.1 | Depósito **#195** (EPCM-GEOCONSULT, BBVA, 07/02/2020, S/ 3,384.00, E001-91) | Su voucher enlaza a una hoja de cálculo de Google (`docs.google.com/spreadsheets/...`), no a un EECC ni a un voucher. | Reemplazarlo por el EECC del BBVA de febrero de 2020. |
| 6.2 | Un mismo archivo enlazado en depósitos de meses distintos | `17aIEYPH…` en #59 (28/05/2020) y #60 (02/06/2020); `1bLhiKlu…` en #338 (01/06/2020), #61 (15/06/2020), #64 y #65 (08/07/2020). Todos del BCP. | Confirmar que cada archivo es el EECC del mes de cada abono; si no, corregir el enlace. |
| 6.3 | Depósitos iguales el mismo día | #31 y #32 (BCP, 07/05/2018, S/ 2,414.80, NAYLAMP E001-25 y E001-26); #64, #65, #331 y #334 (BCP, 08/07/2020, S/ 59.00, cursos E001-103, -104, -106 y -107). | Confirmar en el EECC que son abonos distintos (2 y 4 abonos), no registros duplicados. |
| 6.4 | Enlaces con otro formato | 10 depósitos con `…/view?usp=sharing` (#59, #60, #61, #64, #65, #264, #265, #266, #332, #338) y el #195 (6.1). | Funcionan igual; se pueden dejar así. |
| 6.5 | NC **E001-16** (17/03/2020, S/ 0.00) | Es el único comprobante sin enlace a su PDF. | Subir el PDF a Drive y registrar el enlace. |
| 6.6 | Número de operación y canal | De los 286 depósitos, 224 siguen sin número de operación y 244 sin canal (casi todos con su EECC ya enlazado). | Se completan al importar los EECC en `tes_movimiento_bancario`: la conciliación automática (número de operación y monto, o fecha y monto únicos) completa el número de operación de los depósitos históricos. El canal no viene en el EECC importado: se completa por migración, como en la 042, o desde el sistema web. |

Regla para los enlaces: el voucher del abono o, si no hay, el EECC del mismo banco y mes. Se cargan con una
migración (H-09), con la misma verificación de banco y mes que la 040 y la 042.
