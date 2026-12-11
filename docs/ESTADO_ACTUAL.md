# Estado actual — saneamiento histórico (Fase 9)

Corte: 2026-12-11 · base de desarrollo `gmingenieros` (Docker 127.0.0.1:3308) · rama `dev`.
Al retomar el trabajo, leer este archivo primero. El detalle de cada hallazgo está en
`docs/migracion-historica.md` (consultar por sección, no completo).

## Cerrado: lotes 1–12 (migraciones 025–037, aplicadas)

| Mig. | Lote | Mig. | Lote |
|---|---|---|---|
| 025 + 026 | 1 proyectos y contratos (+ cierre) | 031 | 6 GEOCONSULT |
| 027 | 2 CESEL | 032 | 7 monitoreo ocupacional |
| 028 | 3 ECOCEL | 033 | 8 Consejo Fiscal |
| 029 | 4 FCISA | 034 | 9 OHLA |
| 030 | 5 GBO | 035 / 036 | 10 SIGT / 11 PM PERU (PR #24) |
| 037 | 12 comprobantes 2023–2026 (8 clientes) | | |

Suite: 827 pruebas, cobertura 98.40 %. Migraciones 001–037 aplicadas.

## Cifras de control (2026-12-11, con los servicios de la API)

- Comprobantes 402 (324 F + 78 NC): cubiertos por 025–037 = 258; pendientes = 144 (111 F + 33 NC, 71 clientes).
- Cartera del dashboard (corte hoy): PEN 127,523.86 (68 fact.) + USD 4,300.00 (1); a favor PEN 9,393.65 (31 sobrepagadas).
  En tolerancia 46 fact. / S/ 23.97; deuda real 22 fact. / S/ 127,499.89 (S/ 122,669.28 al corregir el depósito 40).
  Σ saldos sin corte = 117,599.60 (mezcla monedas y negativos: solo control de regresión).
- Detracciones 305: NO_APLICA 94 · NO_UBICADA 23 (26,001) · PENDIENTE 3 (1,352) · REGISTRADA 185 (418,797;
  141 sin `DepositadoPor`, 135 sin `CodigoBienServicio`, todas con enlace). Vencidas 26 / S/ 27,353; autodetracciones 5.
- Depósitos 283 vigentes (S/ 3,122,403.42): 271 sin N.º de operación, 272 sin canal, 38 sin voucher.
  `tes_cuenta_empresa`, `tes_movimiento_bancario` y `tes_movimiento_detraccion` vacías.
- Facturas desde 2021-09-01 sin `CondicionPago`: 69 de 143.

Diagnóstico reproducible (solo lectura): `docs/db/verificacion_bloque1_global.sql`.

## Plan aprobado: Bloque 1 (lotes 12–15), en este orden

1. ✅ **Lote 12 — comprobantes 2023–2026** (037): 57 de 8 clientes contra sus PDF; P38 fusionado en P67, E001-313
   pasó de CVLL (96) a CVSSM (95) con sus depósitos 182/208, tipo PAC «Levantamiento topográfico» (Id 44). Sin
   contratos; ningún saldo cambió (324 facturas iguales con la API). Detalle en `docs/migracion-historica.md`.
2. **Lote 13 — resto de comprobantes pendientes y correcciones generales** (144: los de 2017–2022 fuera de lote,
   con ingeniería, cursos SST P131 y P40, y los 11 de 2023+ de HARIUS, SAMLI, MYPES, ESPARTANAS y PYUNGHWA):
   «?» de E001-124/169 y descripción corta de E001-135; condición de pago de 69 facturas; NC E001-48 (1.18)
   y NC E001-32 (350 vs 413). **No tocar los «?» de E001-30 (SIGT): el PDF de SUNAT los imprime así.** No mueve saldos.
3. **Lote 14 — detracciones**: 5 a NO_APLICA (E001-83/99/285 bajo S/ 700; E001-93/241 anuladas); resolver las otras
   21 con extracto BN o constancia; completar depositante y código de las 141 REGISTRADA (constancias en Drive);
   céntimos ECOCEL E001-39…42; E001-263/269 (monto depositado +1); E001-264; cuenta BN mal digitada en los PDF de
   E001-298/302 (00012023366 por 00012026633). Saldo solo cambia con constancia.
4. **Lote 15 — pagos y depósitos (último)**: fechas de los depósitos 40 (2028→2018-11-15), 182, 183 y demás
   anteriores a la emisión (183 comparte voucher con ZANELLI 157/158/160); E001-320 (15,000.01 vs PDF 15,000.00)
   y NC E001-67 (485.99 vs PDF 486.00); reasignaciones (ISE 652, ECOCEL 77, CARE 5,899, GEOCONSULT 901.95, SIGT,
   PM PERU E001-141/E001-12, CROVISA E001-80/81, ECOCEL E001-29); al final, ajustes de tolerancia y lista de deuda real.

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
