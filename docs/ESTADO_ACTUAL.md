# Estado actual — saneamiento histórico (Fase 9)

Corte: 2026-12-22 · base de desarrollo `gmingenieros` (Docker 127.0.0.1:3308) · rama `dev`.
Al retomar el trabajo, leer este archivo primero. El detalle de cada hallazgo está en
`docs/migracion-historica.md` (consultar por sección, no completo). Lo que espera decisión de Gerencia o
Contabilidad está en `docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md`.

## Cerrado: lotes 1–15 (migraciones 025–041, aplicadas)

| Mig. | Lote | Mig. | Lote |
|---|---|---|---|
| 025 + 026 | 1 proyectos y contratos (+ cierre) | 031 | 6 GEOCONSULT |
| 027 | 2 CESEL | 032 | 7 monitoreo ocupacional |
| 028 | 3 ECOCEL | 033 | 8 Consejo Fiscal |
| 029 | 4 FCISA | 034 | 9 OHLA |
| 030 | 5 GBO | 035 / 036 | 10 SIGT / 11 PM PERU (PR #24) |
| 037 | 12 comprobantes 2023–2026 (8 clientes) | 038 | 13 resto de comprobantes (402/402 cubiertos) |
| 039 | 14 detracciones (constancias SPOT) | 040 / 041 | 15A / 15B pagos y depósitos (EECC BCP y BBVA) |

Suite: 920 pruebas. Migraciones 001–041 aplicadas.

## Cifras de control (2026-12-22, con los servicios de la API)

- Comprobantes 402 (324 F + 78 NC): cubiertos por 025–038 = 402; pendientes = 0. Proyectos: 70.
- Saldos: deuda mayor que la tolerancia 18 fact. / S/ 69,362.47 + USD 4,300.00 (E001-89); en tolerancia 43 fact.
  / S/ 20.80 y 25 negativas / S/ −5.38; a favor 3 fact. / S/ −10,810.94 (CARE E001-77 −9,499.00, SIGT E001-34
  −831.94, ECOCEL E001-264 −480.00); pagadas 234. Σ saldos sin corte = 62,866.95 (solo control de regresión).
- Detracciones 324: NO_APLICA 117 · NO_UBICADA 21 (22,409) · PENDIENTE 1 (E001-288, 1,274) · REGISTRADA 185
  (418,797; sin `DepositadoPor` solo E001-34 y -48, SIGT).
- Depósitos 286 vigentes (S/ 3,179,102.87; BBVA 128, BCP 158), todos con la cuenta de su banco: 246 sin N.º de
  operación, 274 sin canal, 36 sin voucher; sin aplicar solo #262 (S/ 0.60) y #329 (S/ 3,240.00).
  `tes_cuenta_empresa`: 3 cuentas en soles (corrientes BBVA y BCP, detracciones BN). `tes_movimiento_bancario`
  y `tes_movimiento_detraccion` vacías.
- Facturas desde 2021-09-01 sin `CondicionPago`: 1 de 143 (E001-182: su PDF no tiene forma de pago).

Diagnóstico reproducible (solo lectura): `docs/db/verificacion_bloque1_global.sql` y, para pagos y depósitos,
`docs/db/verificacion_lote15.sql` y `docs/db/verificacion_lote15b.sql` (escrito antes de la 041).

## Plan aprobado: Bloque 1 (lotes 12–15), en este orden

1. ✅ **Lote 12 — comprobantes 2023–2026** (037): 57 de 8 clientes contra sus PDF; P38 fusionado en P67, E001-313
   pasó de CVLL (96) a CVSSM (95) con sus depósitos 182/208, tipo PAC «Levantamiento topográfico» (Id 44). Sin
   contratos; ningún saldo cambió (324 facturas iguales con la API). Detalle en `docs/migracion-historica.md`.
2. ✅ **Lote 13 — resto de comprobantes** (038): los 144 pendientes (71 clientes) contra sus PDF; 402/402 cubiertos
   (12 sin nada que corregir quedan como REVISION). Cursos en P131 (CAPACITACION/CURSO; P20 y P31 fusionados), SST
   no cursos a P142, ESPARTANAS a P143, P68 fusionado en P72 «Venta de activos», tipo AMBIENTAL «EIA» (Id 47), importe
   de NC E001-48 (H-05) y E001-159 (H-35, nuevo), condición de pago de 68 facturas + 18 cuotas. Sin contratos;
   ningún saldo cambió. Los «?» y erratas que imprime SUNAT se conservan. Detalle en `docs/migracion-historica.md`.
3. ✅ **Lote 14 — detracciones** (039), contra las constancias SPOT en Drive: E001-99 y E001-285 (bajo S/ 700) y
   E001-93 y E001-241 (anuladas) a NO_APLICA (E001-99 sin la constancia 306342986, de una compra de GM); 19 cursos
   anulados con su fila NO_APLICA; depositante de 137 REGISTRADA (124 cliente, 13 GM) y código de 135 (4 con 037);
   céntimos ECOCEL E001-39…42 (único cambio de saldo: S/ −1.56). Errores de cuenta BN y código 027 solo anotados.
   Las 22 por depositar (21 NO_UBICADA con E001-83, y E001-288) esperan el extracto histórico del BN: en Drive,
   BANCO NACION solo tiene enero de 2026 (`26.01.31.EECC BN ENE.pdf`; su abono de CVLL E001-304 ya está registrado).
4. ✅ **Lote 15A — pagos y depósitos** (040), con los EECC del BCP y del BBVA: 3 cuentas en soles de GM y la de
   su banco en los 284 depósitos; fechas del 40 (2028→2018-11-15) y del 160; operación de 16 depósitos; céntimos
   de CVSSM y HARIUS; abono único EPCM-GEOCONSULT (S/ 3,811.95; el duplicado 296 se elimina); reasignaciones ISE
   652 y ECOCEL 77; reparto ECOCEL E001-39…42; abonos que faltaban de ISE E001-324 (44,000) y ZANELLI E001-299
   (5,021, autodetracción); E001-12 con su constancia. 16 saldos cambian: Σ 117,598.04 → 74,454.76.
5. ✅ **Lote 15B — correcciones objetivas** (041), con los EECC: abonos que faltaban de CROVISA E001-81
   (BBVA 05/07/2019, op. 399, depósito 364) y CESEL E001-144 (BCP 29/03/2021, op. 070010, depósito 365); op. 453
   del 52 (E001-80); PUENTES PIURA #196 a S/ 13,525.12 (op. 815); CARE: op. de 6 depósitos y #316/#317/#318 del
   BCP al BBVA (H-39, nuevo); E001-77 depositada por el cliente; E001-76 con detracción 3,000 (NC E001-14).
   5 saldos cambian: Σ 74,454.76 → 62,866.95. Excluidos: NC E001-67 (céntimo imposible con IGV generado).
6. **Siguiente — lista de cierre** (`docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md`), caso por caso con Gerencia y
   Contabilidad: SIGT (#281, ajuste 1, #329, depositante E001-34/48); CARE (op. 313, #319, #287, E001-67, sobrepago
   8,699); EECC y extracto BN faltantes; abonos «YCA» (2,550) y decisiones contables; facturas sin pago en los
   EECC; y el cierre de tolerancias (43 + 25 facturas) con ajustes aprobados por Contabilidad.

Cambio de código del lote 15 (PR #30, sin migración): aviso «pago anterior a la emisión», sin bloquear, en el plazo
de detracción y al aplicar un depósito. La API ya rechaza depósitos con fecha futura (`FECHA_FUTURA`).

## Reglas vigentes

- Nunca conectarse a Aiven (producción). Solo Docker local 3308; `gmingenieros_test` la recrean las pruebas.
- Cambios de datos solo con migraciones numeradas; una aplicada nunca se edita. Cada lote: una transacción,
  tablas temporales con columnas explícitas, bitácora `sis_correccion_historica` + `aud_evento`, `sis_exigir`
  (mensaje ≤ 128 caracteres), condición `@loteNNN_aplica` por cliente, ensayo con rollback antes de aplicar.
- Flujo Git: `feature/*` → PR a `dev` (merge tras CI verde); nunca a `main` sin autorización.
- No versionar Excel/CSV con datos reales ni `.env`; no imprimir credenciales.
- No tocar `usuarios`, `seg*`, `cuentasbancarias`, `contactos` ni módulos ajenos a ventas.
