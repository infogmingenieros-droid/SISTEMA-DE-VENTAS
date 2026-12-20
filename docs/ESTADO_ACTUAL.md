# Estado actual — saneamiento histórico (Fase 9)

Corte: 2026-12-19 · base de desarrollo `gmingenieros` (Docker 127.0.0.1:3308) · rama `dev`.
Al retomar el trabajo, leer este archivo primero. El detalle de cada hallazgo está en
`docs/migracion-historica.md` (consultar por sección, no completo).

## Cerrado: lotes 1–14 y 15A (migraciones 025–040, aplicadas)

| Mig. | Lote | Mig. | Lote |
|---|---|---|---|
| 025 + 026 | 1 proyectos y contratos (+ cierre) | 031 | 6 GEOCONSULT |
| 027 | 2 CESEL | 032 | 7 monitoreo ocupacional |
| 028 | 3 ECOCEL | 033 | 8 Consejo Fiscal |
| 029 | 4 FCISA | 034 | 9 OHLA |
| 030 | 5 GBO | 035 / 036 | 10 SIGT / 11 PM PERU (PR #24) |
| 037 | 12 comprobantes 2023–2026 (8 clientes) | 038 | 13 resto de comprobantes (402/402 cubiertos) |
| 039 | 14 detracciones (constancias SPOT) | 040 | 15A pagos y depósitos (EECC BCP y BBVA) |

Suite: 900 pruebas, cobertura 98.40 %. Migraciones 001–040 aplicadas.

## Cifras de control (2026-12-19, con los servicios de la API)

- Comprobantes 402 (324 F + 78 NC): cubiertos por 025–038 = 402; pendientes = 0. Proyectos: 70.
- Cartera del dashboard (corte hoy): PEN 77,961.08 (62 fact.) + USD 4,300.00 (1); a favor PEN 7,806.32 (29 sobrepagadas).
  En tolerancia 43 fact. / S/ 20.80 (y 25 negativas / S/ −5.38); deuda real 19 fact. / S/ 77,940.28.
  Σ saldos sin corte = 74,454.76 (mezcla monedas y negativos: solo control de regresión).
- Detracciones 324 (todas las facturas tienen la suya): NO_APLICA 117 · NO_UBICADA 21 (22,999) · PENDIENTE 1
  (E001-288, 1,274) · REGISTRADA 185 (418,797; todas con código y enlace; sin `DepositadoPor` solo E001-34, -48
  y -77). Vencidas 22 / S/ 24,273; autodetracciones 2.
- Depósitos 284 vigentes (S/ 3,170,525.06; BBVA 124, BCP 160), todos con la cuenta de su banco: 254 sin N.º de
  operación, 273 sin canal, 34 sin voucher; sin aplicar solo #262 (S/ 0.60) y #329 (S/ 3,240.00).
  `tes_cuenta_empresa`: 3 cuentas en soles (corrientes BBVA y BCP, detracciones BN). `tes_movimiento_bancario`
  y `tes_movimiento_detraccion` vacías.
- Facturas desde 2021-09-01 sin `CondicionPago`: 1 de 143 (E001-182: su PDF no tiene forma de pago).

Diagnóstico reproducible (solo lectura): `docs/db/verificacion_bloque1_global.sql` y, para pagos y depósitos,
`docs/db/verificacion_lote15.sql`.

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
5. **Lote 15B — pagos y depósitos (último)**: PUENTES PIURA E001-116 (abono de S/ 10,000 sin ubicar); CESEL #262
   (S/ 0.60, céntimos de la detracción de E001-280/281); detracción de E001-76 y E001-83 con la NC E001-14; SIGT
   (#329 S/ 3,240 sin aplicar; E001-34/35/47/48; depositante de E001-34/48); CARE 5,899 (E001-58/67/77; voucher
   BN del cliente de E001-77, S/ 3,600); ECOCEL E001-264/269/29; CROVISA E001-80/81; PM PERU E001-141; E001-320
   (15,000.01 vs PDF 15,000.00) y NC E001-67 (485.99 vs PDF 486.00); E001-305 (H-27); GBO E001-187 (lo decide
   Contabilidad). Al final, cierre de tolerancias (43 + 25 facturas) y lista de deuda real.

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
