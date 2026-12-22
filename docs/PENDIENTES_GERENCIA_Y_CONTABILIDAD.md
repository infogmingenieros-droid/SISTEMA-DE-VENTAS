# Pendientes para Gerencia y Contabilidad (lista de cierre)

Corte: 2026-12-22, con las migraciones 001–041 aplicadas (lote 15B cerrado). Saldos calculados con los
servicios de la API (`saldos.cobranzas`, sin fecha de corte), en soles salvo que se indique.

Este documento reúne lo que la migración histórica **no corrige por sí misma**: casos que requieren una
decisión de Gerencia o de Contabilidad, o un documento que no está en Drive. Cada caso se revisa uno por uno;
una vez decidido, se aplica con una migración numerada (con bitácora y auditoría), como los lotes anteriores.

Control: 324 facturas; Σ saldos = **62,866.95** (control de regresión: mezcla monedas y saldos negativos).

| Grupo | Facturas | Saldo |
|---|---:|---:|
| Deuda mayor que la tolerancia (PEN) | 18 | 69,362.47 |
| Deuda en dólares (E001-89) | 1 | US$ 4,300.00 |
| Faltantes dentro de la tolerancia (≤ S/ 5.00) | 43 | 20.80 |
| Excedentes dentro de la tolerancia | 25 | −5.38 |
| Saldos a favor del cliente (sobrepagos) | 3 | −10,810.94 |
| Pagadas (saldo 0.00) | 234 | 0.00 |

Depósitos: 286 vigentes (S/ 3,179,102.87; BBVA 128, BCP 158). Sin aplicar: #262 (S/ 0.60) y #329
(S/ 3,240.00). Detracciones registradas sin depositante: E001-34 y E001-48 (SIGT).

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

No se tocaron los depósitos #287, #311 y #312 ni la operación 313.

## 3. Documentos y estados de cuenta que faltan en Drive

| # | Documento | Afecta | Uso |
|---|---|---|---|
| 3.1 | EECC del BBVA de marzo y abril de 2020 | PUENTES PIURA E001-116 (saldo **10,000.00**) | El correo `CORREO_deposito_jlopez.pdf` anuncia un abono de S/ 10,000.00 (el Excel original lo fecha el 20/03/2020, antes de la emisión de E001-116), pero no figura en ningún EECC disponible. No se registró. |
| 3.2 | `07.EECC_BCP_JUL.pdf` (2019) y `04.BBVA_ABR-19.pdf` | CARE y abonos de abril y julio de 2019 | Están escaneados sin texto (sin OCR): no se pueden verificar operaciones ni glosas. |
| 3.3 | EECC del BBVA de noviembre de 2019 completo | Abonos de noviembre de 2019 | Falta parte del mes. |
| 3.4 | EECC del BCP de julio y octubre de 2021 y del BBVA de octubre de 2021 | Facturas de 2021 sin abono ubicado (sección 4.3) | Rastrear pagos. |
| 3.5 | EECC de marzo a mayo de 2025 | LIZANA E001-252, -253 y -267 (S/ 7,253.01) | El Excel anota S/ 4,050 / 2,700 / 1,700 sin fecha ni banco. |
| 3.6 | Extracto histórico de la cuenta de detracciones del BN (00-012-026633) | 22 detracciones por depositar: 21 no ubicadas (S/ 22,409.00, entre ellas E001-76 con S/ 3,000.00 y E001-83) y E001-288 (pendiente, S/ 1,274.00) | Importarlo en `tes_movimiento_detraccion`: concilia las constancias por número. Drive solo tiene enero de 2026. |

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
acumulada por factura). Total: **68 facturas**, 43 faltantes (S/ 20.80) y 25 excedentes (S/ −5.38).

Casos con origen identificado:
- **E001-320** (ISE, 0.01): la base tiene S/ 15,000.01 y el PDF S/ 15,000.00 (H-27). No se alteran el valor
  de venta ni el IGV.
- **NC E001-67 / E001-253** (LIZANA, 0.01): la NC imprime S/ 486.00 y la base tiene S/ 485.99. El IGV y el
  total son columnas generadas: ningún valor de venta da S/ 486.00 (411.86 da 485.99 y 411.87 da 486.01).
  El céntimo está dentro del saldo de E001-253 (2,318.01, sección 4.3).
- **E001-83** (EPCM-GEOCONSULT, −0.47): queda igual tras la 041.
- **CESEL**: el cliente paga el neto con la detracción exacta (12 % con céntimos) y la constancia se deposita
  redondeada. Depósito #262 con S/ 0.60 libres (céntimos de la detracción de E001-280 y E001-281), E001-279
  0.12 y E001-283 0.33.

Faltantes (43; S/ 20.80):

| Factura | Saldo | Factura | Saldo | Factura | Saldo |
|---|---:|---|---:|---|---:|
| E001-12 | 0.01 | E001-84 | 0.52 | E001-206 | 0.01 |
| E001-14 | 0.81 | E001-85 | 0.28 | E001-216 | 1.35 |
| E001-20 | 0.94 | E001-88 | 0.28 | E001-218 | 0.30 |
| E001-23 | 0.30 | E001-98 | 1.60 | E001-219 | 0.30 |
| E001-25 | 1.00 | E001-112 | 0.01 | E001-230 | 0.39 |
| E001-26 | 1.00 | E001-115 | 0.01 | E001-239 | 0.44 |
| E001-27 | 1.00 | E001-128 | 0.29 | E001-255 | 0.37 |
| E001-28 | 0.36 | E001-129 | 0.01 | E001-256 | 0.40 |
| E001-38 | 0.43 | E001-147 | 0.18 | E001-268 | 0.01 |
| E001-60 | 0.63 | E001-149 | 0.31 | E001-279 | 0.12 |
| E001-65 | 1.40 | E001-150 | 0.18 | E001-283 | 0.33 |
| E001-68 | 4.62 | E001-174 | 0.06 | E001-303 | 0.01 |
| E001-70 | 0.10 | E001-186 | 0.04 | E001-316 | 0.01 |
| E001-75 | 0.28 | E001-201 | 0.09 | E001-320 | 0.01 |
| | | | | E001-321 | 0.01 |

Excedentes (25; S/ −5.38):

| Factura | Saldo | Factura | Saldo | Factura | Saldo |
|---|---:|---|---:|---|---:|
| E001-2 | −1.00 | E001-86 | −0.02 | E001-148 | −0.29 |
| E001-13 | −0.23 | E001-92 | −0.20 | E001-228 | −0.20 |
| E001-37 | −0.17 | E001-101 | −0.20 | E001-231 | −0.20 |
| E001-39 | −0.02 | E001-124 | −0.01 | E001-236 | −0.09 |
| E001-50 | −0.25 | E001-125 | −0.01 | E001-237 | −0.45 |
| E001-64 | −0.02 | E001-126 | −0.01 | E001-238 | −0.09 |
| E001-73 | −0.01 | E001-133 | −0.01 | E001-263 | −0.99 |
| E001-83 | −0.47 | E001-136 | −0.01 | E001-291 | −0.08 |
| | | | | E001-292 | −0.35 |

## 6. Enlaces de Drive y depósitos sin voucher

Enlaces que no están registrados en la base (no se inventan; se completan cuando se suban a Drive):

| Documento | Depósito | Nota |
|---|---|---|
| `07. BBVA JUL19.pdf` (EECC BBVA julio de 2019) | #364, CROVISA E001-81, operación 399 | Depósito creado por la 041 sin enlace. |
| `03.EECC_BCP_MARZO.pdf` (EECC BCP marzo de 2021) | #365, CESEL E001-144, operación 070010 | Depósito creado por la 041 sin enlace. |
| `9.BBVA EECC SET.pdf` (EECC BBVA setiembre de 2020) | #196, PUENTES PIURA E001-116, operación 815 | Sin enlace. |
| `ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf` (vouchers de CARE) | #316 (operación 413) y #318 (operación 371) | Sin voucher; #317 conserva el suyo. |

Depósitos vigentes sin voucher (36):

| Depósito | Banco | Fecha | Monto | Operación | Paga | Cliente (RUC) |
|---|---|---|---:|---|---|---|
| 192 | BCP | 2018-05-09 | 3,000.00 | | E001-20 | 20546233481 |
| 300 | BCP | 2018-08-10 | 10,000.00 | | E001-34 | 20294921312 |
| 299 | BCP | 2018-08-17 | 5,000.00 | | E001-34 | 20294921312 |
| 304 | BBVA | 2018-08-24 | 10,000.00 | | E001-35 | 20294921312 |
| 302 | BBVA | 2018-10-01 | 5,000.00 | | E001-35 | 20294921312 |
| 306 | BBVA | 2019-01-08 | 20,000.00 | | E001-47 | 20294921312 |
| 191 | BCP | 2019-01-18 | 1,192.00 | | E001-14 | 20602039723 |
| 307 | BBVA | 2019-01-23 | 2,265.00 | | E001-60 | 20602039723 |
| 309 | BCP | 2019-03-19 | 26,390.00 | | E001-65 | 20101064191 |
| 311 | BBVA | 2019-04-17 | 2,000.00 | | E001-67 | 20574718326 |
| 281 | BBVA | 2019-05-31 | 100,000.00 | | E001-48 | 20294921312 |
| 194 | BCP | 2019-06-10 | 7,519.00 | | E001-70 | 20477905731 |
| 313 | BBVA | 2019-06-14 | 10,700.00 | | E001-73 | 20602039448 |
| 318 | BBVA | 2019-06-27 | 2,264.00 | 371 | E001-77 | 20574718326 |
| 364 | BBVA | 2019-07-05 | 3,577.69 | 399 | E001-81 | 20507667300 |
| 316 | BBVA | 2019-07-13 | 10,000.00 | 413 | E001-77 | 20574718326 |
| 193 | BBVA | 2019-08-01 | 733.00 | | E001-20 | 20546233481 |
| 320 | BCP | 2019-10-30 | 19,975.00 | | E001-84 | 20101064191 |
| 321 | BCP | 2020-01-17 | 18,535.00 | | E001-86 | 20101064191 |
| 196 | BBVA | 2020-09-21 | 13,525.12 | 815 | E001-116 | 20605135537 |
| 339 | BCP | 2020-12-14 | 400.00 | | E001-145 | 20604407355 |
| 365 | BCP | 2021-03-29 | 5,000.00 | 070010 | E001-144 | 20101064191 |
| 88 | BCP | 2021-11-06 | 50.00 | | E001-146 | 20605469231 |
| 198 | BBVA | 2022-02-14 | 10,529.38 | 1061 | E001-189 | 20543616967 |
| 8 | BCP | 2022-07-27 | 96,750.85 | 132634 | E001-204, E001-205 | 20425123115 |
| 330 | BCP | 2022-11-10 | 71,256.49 | 643714 | E001-213 | 20425123115 |
| 323 | BBVA | 2023-01-27 | 529.00 | | E001-216 | 20601074240 |
| 200 | BCP | 2024-09-12 | 60.00 | | E001-254 | 20570763564 |
| 201 | BCP | 2024-09-23 | 4,646.00 | | E001-255 | 20570763564 |
| 202 | BCP | 2024-10-07 | 588.00 | | E001-256 | 20610271571 |
| 203 | BBVA | 2024-11-09 | 2,500.00 | 1719 | E001-262 | 20611950161 |
| 204 | BBVA | 2024-11-23 | 4,053.00 | 1736 | E001-262 | 20611950161 |
| 205 | BCP | 2025-12-18 | 5,984.00 | | E001-303 | 20570763564 |
| 207 | BCP | 2026-04-24 | 4,506.00 | | E001-310 | 20570763564 |
| 210 | BBVA | 2026-06-08 | 23,300.00 | | E001-317 | 20521694450 |
| 211 | BBVA | 2026-07-31 | 22,800.00 | | E001-322 | 20521694450 |

Regla para completarlos: el enlace es el voucher del abono o, si no hay, el EECC del mismo banco y mes ya
registrado en otro depósito. Se cargan con una migración (H-09), con la misma verificación de banco y mes
que la 040.
