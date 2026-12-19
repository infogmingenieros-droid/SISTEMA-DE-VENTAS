# Estado actual — saneamiento histórico (Fase 9)

Corte: 2026-12-19 · base de desarrollo `gmingenieros` (Docker 127.0.0.1:3308) · rama `dev`.
Al retomar el trabajo, leer este archivo primero. El detalle de cada hallazgo está en
`docs/migracion-historica.md` (consultar por sección, no completo).

## Cerrado: lotes 1–14 (migraciones 025–039, aplicadas)

| Mig. | Lote | Mig. | Lote |
|---|---|---|---|
| 025 + 026 | 1 proyectos y contratos (+ cierre) | 031 | 6 GEOCONSULT |
| 027 | 2 CESEL | 032 | 7 monitoreo ocupacional |
| 028 | 3 ECOCEL | 033 | 8 Consejo Fiscal |
| 029 | 4 FCISA | 034 | 9 OHLA |
| 030 | 5 GBO | 035 / 036 | 10 SIGT / 11 PM PERU (PR #24) |
| 037 | 12 comprobantes 2023–2026 (8 clientes) | 038 | 13 resto de comprobantes (402/402 cubiertos) |
| 039 | 14 detracciones (constancias SPOT) | | |

Suite: 879 pruebas, cobertura 98.40 %. Migraciones 001–039 aplicadas.

## Cifras de control (2026-12-19, con los servicios de la API)

- Comprobantes 402 (324 F + 78 NC): cubiertos por 025–038 = 402; pendientes = 0. Proyectos: 70.
- Cartera del dashboard (corte hoy): PEN 127,523.08 (68 fact.) + USD 4,300.00 (1); a favor PEN 9,394.43 (33 sobrepagadas).
  En tolerancia 46 fact. / S/ 23.19; deuda real 22 fact. / S/ 127,499.89 (S/ 122,669.28 al corregir el depósito 40).
  Σ saldos sin corte = 117,598.04 (mezcla monedas y negativos: solo control de regresión).
- Detracciones 324 (todas las facturas tienen la suya): NO_APLICA 117 · NO_UBICADA 21 (22,999) · PENDIENTE 1
  (E001-288, 1,274) · REGISTRADA 185 (418,797; todas con código y enlace; sin `DepositadoPor` solo E001-34, -48,
  -77 y -299). Vencidas 22 / S/ 24,273; autodetracciones 3.
- Depósitos 283 vigentes (S/ 3,122,403.42): 271 sin N.º de operación, 272 sin canal, 38 sin voucher.
  `tes_cuenta_empresa`, `tes_movimiento_bancario` y `tes_movimiento_detraccion` vacías.
- Facturas desde 2021-09-01 sin `CondicionPago`: 1 de 143 (E001-182: su PDF no tiene forma de pago).

Diagnóstico reproducible (solo lectura): `docs/db/verificacion_bloque1_global.sql`.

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
4. **Lote 15 — pagos y depósitos (último)**: fechas de los depósitos 40 (2028→2018-11-15), 182, 183 y demás
   anteriores a la emisión (183 comparte voucher con ZANELLI 157/158/160); E001-320 (15,000.01 vs PDF 15,000.00)
   y NC E001-67 (485.99 vs PDF 486.00); E001-305 (redondeo H-27 de SUNAT); reasignaciones (ISE 652, ECOCEL 77,
   CARE 5,899, GEOCONSULT 901.95, SIGT, PM PERU E001-141/E001-12, CROVISA E001-80/81, ECOCEL E001-29); al final,
   ajustes de tolerancia y lista de deuda real. Pendientes del lote 14: E001-83 con E001-76 y la NC E001-14;
   depositante de E001-299 (constancia 290448958 de S/ 5,021 pagada por GM con GALENEWA: ver el estado de cuenta
   de noviembre de 2025; marcar GM sube su saldo a S/ 5,021), de SIGT E001-34/48 y de CARE E001-77 (voucher BN
   del cliente, S/ 3,600, código 022); céntimos de SIGT E001-35; GBO E001-187 (lo decide Contabilidad).

Cambios de código aprobados (PR propio, sin migración): aviso «pago anterior a la emisión» en el plazo de
detracción (`app/dominio/plazos.py`, `app/services/detracciones.py`) y rechazo de depósitos con fecha futura en la API.

## Reglas vigentes

- Nunca conectarse a Aiven (producción). Solo Docker local 3308; `gmingenieros_test` la recrean las pruebas.
- Cambios de datos solo con migraciones numeradas; una aplicada nunca se edita. Cada lote: una transacción,
  tablas temporales con columnas explícitas, bitácora `sis_correccion_historica` + `aud_evento`, `sis_exigir`
  (mensaje ≤ 128 caracteres), condición `@loteNNN_aplica` por cliente, ensayo con rollback antes de aplicar.
- Flujo Git: `feature/*` → PR a `dev` (merge tras CI verde); nunca a `main` sin autorización.
- No versionar Excel/CSV con datos reales ni `.env`; no imprimir credenciales.
- No tocar `usuarios`, `seg*`, `cuentasbancarias`, `contactos` ni módulos ajenos a ventas.
