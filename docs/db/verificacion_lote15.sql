-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 15: pagos, depósitos, tesorería y cierre de cartera.
-- Diagnóstico previo a la migración 040 (lote 15A, aplicada el 2026-12-19). Es el único
-- lote que mueve saldos. Sigue siendo válido después de la 040: el escenario de la
-- sección 5 solo se simula si la 040 no está aplicada; con ella, «15A» es el estado actual.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la transacción se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- sobre una tabla real fallaría). Solo usa tablas TEMPORARY propias de esta sesión
-- (tmp_v15_*): se crean antes de la transacción y se borran después (MySQL no admite DDL,
-- ni siquiera de tablas temporales, dentro de una transacción READ ONLY), y se llenan
-- dentro de ella (el DML sobre tablas temporales sí está permitido).
--
-- El saldo se calcula con la regla de la API (app/dominio/cobranza.py y services/saldos.py),
-- sin fecha de corte. Se verificó igual a `saldos.cobranzas` en las 324 facturas:
--   NC aplicadas = Σ MontoAfectado; anulada = alguna NC de tipo de afectación ANULACION.
--   cubierto = Σ pagos + ajustes FALTANTE − ajustes EXCEDENTE (solo APROBADOS).
--   Detracción: NO_APLICA o sin fila → no se descuenta. REGISTRADA con DepositadoPor
--   CLIENTE → se descuenta MontoDepositado; PROVEEDOR → 0. Sin DepositadoPor o por
--   depositar: si 2·cubierto > 2·(total − NC) − monto, el cliente pagó el total
--   (PROVEEDOR, 0); si no, CLIENTE (se descuenta el monto).
--   saldo = total − NC − detracción descontada − cubierto; anulada: saldo = −cubierto.
-- La única factura en USD (E001-89) no tiene detracción, así que no hace falta convertirla
-- (0.1 lo verifica).
--
-- La sección 5 simula en tmp_v15_simulada el escenario 15A (casos objetivos del bloque 3)
-- con la misma regla: solo cambia los importes de las tablas temporales. Es la
-- simulación previa al plan: la 040 aplicó además E001-324, E001-299 y las operaciones y
-- céntimos que confirmaron los estados de cuenta, y dejó PUENTES PIURA para el 15B.
--
-- Cifras de control esperadas (2026-12-19, tras la 039):
--   283 depósitos VIGENTES (S/ 3,122,403.42), todos en PEN: BBVA 123 y BCP 160; ninguno con
--   cuenta de destino; 38 sin voucher; 2 con saldo sin aplicar (#262 S/ 0.60 y #329
--   S/ 3,240.00). tes_cuenta_empresa, tes_movimiento_bancario y tes_movimiento_detraccion
--   vacías. 1 ajuste (LIQUIDACION S/ 21,636.27 en E001-35). 40 depósitos con abono anterior
--   a la emisión (17 de cursos, 2 de SST y 21 de ingeniería) y 1 con fecha futura (#40).
--   Saldo: 324 facturas, Σ 117,598.04 (igual a la API factura por factura); en tolerancia 46
--   positivas (S/ 23.19) y 26 negativas (S/ −6.02).
--   Escenario 15A (sin PUENTES PIURA): Σ 118,456.42; en tolerancia 45 positivas
--   (S/ 22.44) y 24 negativas (S/ −5.36).
-- Tras la 040 (2026-12-19):
--   284 depósitos VIGENTES (S/ 3,170,525.06): BBVA 124 y BCP 160, todos con la cuenta de
--   su banco; 30 con número de operación; 34 sin voucher (S/ 516,050.72); los mismos 2 con
--   saldo sin aplicar. tes_cuenta_empresa con las 3 cuentas. El 40 en 2018-11-15: ninguno
--   con fecha futura. Saldo: Σ 74,454.76 (igual a la API factura por factura): 165
--   pagadas, 52 parciales, 11 sin pago, 29 sobrepagadas y 67 anuladas; en tolerancia 43
--   positivas (S/ 20.80) y 25 negativas (S/ −5.38).
-- =====================================================================================

SET @tol_pen = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_PEN');
SET @tol_usd = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_USD');
SET @hoy = DATE(UTC_TIMESTAMP() - INTERVAL 5 HOUR);
SET SESSION group_concat_max_len = 8192;
SET @v15_040 = EXISTS (SELECT 1 FROM sis_migracion WHERE Version = '040');

DROP TEMPORARY TABLE IF EXISTS tmp_v15_factura, tmp_v15_simulada, tmp_v15_deposito, tmp_v15_escenario;

CREATE TEMPORARY TABLE tmp_v15_factura (
  IdComprobante   INT           NOT NULL PRIMARY KEY,
  Correlativo     INT UNSIGNED  NOT NULL,
  Factura         VARCHAR(20)   NOT NULL,
  FechaEmision    DATE          NOT NULL,
  Moneda          CHAR(3)       NOT NULL,
  IdCliente       INT           NOT NULL,
  Ruc             VARCHAR(20)   NULL,
  Cliente         VARCHAR(300)  NULL,
  IdProyecto      INT           NULL,
  Linea           VARCHAR(20)   NULL,
  Total           DECIMAL(18,2) NOT NULL,
  NC              DECIMAL(18,2) NOT NULL,
  Anulada         TINYINT       NOT NULL,
  Pagado          DECIMAL(18,2) NOT NULL,
  AjFaltante      DECIMAL(18,2) NOT NULL,
  AjExcedente     DECIMAL(18,2) NOT NULL,
  Cubierto        DECIMAL(18,2) NOT NULL,
  EstadoDet       VARCHAR(12)   NOT NULL COMMENT 'SIN_FILA si la factura no tiene detracción',
  Constancia      VARCHAR(100)  NULL,
  MontoDet        DECIMAL(18,2) NULL,
  MontoDepositado DECIMAL(18,2) NULL,
  DepositadoPor   VARCHAR(10)   NULL,
  FechaDet        DATE          NULL,
  Porcentaje      DECIMAL(5,2)  NULL,
  Tolerancia      DECIMAL(18,2) NOT NULL,
  Depositada      DECIMAL(18,2) NULL COMMENT 'Lo que la API descontaría si la deposita el cliente',
  ACargo          VARCHAR(10)   NULL,
  Descontada      DECIMAL(18,2) NOT NULL DEFAULT 0,
  Saldo           DECIMAL(18,2) NOT NULL DEFAULT 0,
  Estado          VARCHAR(12)   NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Misma estructura, para el escenario 15A.
CREATE TEMPORARY TABLE tmp_v15_simulada LIKE tmp_v15_factura;

CREATE TEMPORARY TABLE tmp_v15_deposito (
  IdDeposito      INT           NOT NULL PRIMARY KEY,
  Banco           VARCHAR(50)   NOT NULL,
  Moneda          CHAR(3)       NOT NULL,
  FechaAbono      DATE          NOT NULL,
  Monto           DECIMAL(18,2) NOT NULL,
  Operacion       VARCHAR(100)  NULL,
  Canal           VARCHAR(20)   NULL,
  ConVoucher      TINYINT       NOT NULL,
  IdCuenta        INT UNSIGNED  NULL,
  Aplicado        DECIMAL(18,2) NOT NULL,
  Disponible      DECIMAL(18,2) NOT NULL,
  Facturas        VARCHAR(2000) NULL COMMENT 'E001-n=monto aplicado',
  PrimeraEmision  DATE          NULL COMMENT 'Emisión más antigua de las facturas que paga',
  IdCliente       INT           NULL,
  Ruc             VARCHAR(20)   NULL,
  Cliente         VARCHAR(300)  NULL,
  Comparte        VARCHAR(500)  NULL COMMENT 'Otros depósitos con el mismo enlace de voucher',
  Observacion     VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Escenario 15A: casos del bloque 3 probados con estado de cuenta, voucher o constancia.
CREATE TEMPORARY TABLE tmp_v15_escenario (
  Correlativo     INT UNSIGNED  NOT NULL PRIMARY KEY,
  Ruc             VARCHAR(20)   NOT NULL,
  DeltaPagado     DECIMAL(18,2) NOT NULL DEFAULT 0,
  DepositadoPor   VARCHAR(10)   NULL,
  MontoDepositado DECIMAL(18,2) NULL,
  Nota            VARCHAR(200)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

INSERT INTO tmp_v15_factura
  (IdComprobante, Correlativo, Factura, FechaEmision, Moneda, IdCliente, Ruc, Cliente, IdProyecto, Linea, Total, NC,
   Anulada, Pagado, AjFaltante, AjExcedente, Cubierto, EstadoDet, Constancia, MontoDet, MontoDepositado,
   DepositadoPor, FechaDet, Porcentaje, Tolerancia)
SELECT cp.IdComprobante, cp.Correlativo, CONCAT(cp.Serie, '-', cp.Correlativo), cp.FechaEmision, cp.Moneda,
       k.IdContratante, k.NroDocumento, k.NombreEmpresa, cp.IdProyecto, ls.Codigo, cp.Total,
       (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
         WHERE x.IdComprobanteFactura = cp.IdComprobante),
       EXISTS (SELECT 1 FROM notacredito_referencia x
                 JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante),
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'FALTANTE'),
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'EXCEDENTE'),
       0, COALESCE(d.Estado, 'SIN_FILA'), d.NumeroConstancia, d.MontoDetraccion, d.MontoDepositado,
       d.DepositadoPor, d.FechaDetraccion, d.PorcentajeDetraccion,
       IF(cp.Moneda = 'USD', @tol_usd, @tol_pen)
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
LEFT JOIN proyectos pr ON pr.IdProyecto = cp.IdProyecto
LEFT JOIN cat_linea_servicio ls ON ls.IdLineaServicio = pr.IdLineaServicio
LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

UPDATE tmp_v15_factura SET Cubierto = Pagado + AjFaltante - AjExcedente;

INSERT INTO tmp_v15_deposito
  (IdDeposito, Banco, Moneda, FechaAbono, Monto, Operacion, Canal, ConVoucher, IdCuenta, Aplicado, Disponible,
   Facturas, PrimeraEmision, IdCliente, Ruc, Cliente, Comparte, Observacion)
SELECT d.IdDepositoBancario, b.descripcion, d.Moneda, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion,
       d.Canal, d.HipervinculoVoucher IS NOT NULL, d.IdCuentaEmpresa,
       COALESCE(SUM(p.MontoConsumidoDeposito), 0),
       d.MontoTotalDepositado - COALESCE(SUM(p.MontoConsumidoDeposito), 0),
       GROUP_CONCAT(CONCAT(c.Serie, '-', c.Correlativo, '=', p.MontoAplicado) ORDER BY c.Correlativo SEPARATOR ' '),
       MIN(c.FechaEmision), MIN(k.IdContratante), MIN(k.NroDocumento), MIN(k.NombreEmpresa),
       (SELECT GROUP_CONCAT(x.IdDepositoBancario ORDER BY x.IdDepositoBancario)
          FROM depositosbanco x
         WHERE x.HipervinculoVoucher = d.HipervinculoVoucher AND x.IdDepositoBancario <> d.IdDepositoBancario),
       d.Observacion
FROM depositosbanco d
JOIN bancos b ON b.IdBanco = d.IdBanco
LEFT JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDepositoBancario
LEFT JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
LEFT JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE d.Estado = 'VIGENTE'
GROUP BY d.IdDepositoBancario;

INSERT INTO tmp_v15_escenario (Correlativo, Ruc, DeltaPagado, DepositadoPor, MontoDepositado, Nota) VALUES
  (299, '20608898019',  5021.00, 'PROVEEDOR', NULL, 'ZANELLI: abono BBVA 27/11/2025 op. 2219 S/ 5,021.00 y detracción 290448958 depositada por GM'),
  (301, '20521694450',  -652.00, NULL, NULL, 'ISE: S/ 652.00 del depósito 171 (op. 2180) pasan a E001-300'),
  (300, '20521694450',   652.00, NULL, NULL, 'ISE: recibe S/ 652.00 del depósito 171'),
  (246, '20570763564',   -77.00, NULL, NULL, 'ECOCEL: S/ 77.00 del depósito 274 pasan a E001-245'),
  (245, '20570763564',    77.00, NULL, NULL, 'ECOCEL: recibe S/ 77.00 del depósito 274'),
  ( 39, '20570763564',    -0.36, NULL, NULL, 'ECOCEL: depósito 336 → 2,862.61 (quedan S/ 0.02 sin aplicar)'),
  ( 40, '20570763564',     0.34, NULL, NULL, 'ECOCEL: depósito 336 → 2,862.61'),
  ( 41, '20570763564',    -0.42, NULL, NULL, 'ECOCEL: depósito 337 → 6,845.12'),
  ( 42, '20570763564',     0.42, NULL, NULL, 'ECOCEL: depósito 337 → 6,845.12'),
  ( 76, '20602039448',  -311.00, NULL, NULL, 'EPCM-GEOCONSULT: depósitos 314 + 296 → un abono BBVA 10/10/2019 op. 183 de 3,811.95: 3,500.00 aquí'),
  ( 83, '20602039448',  -590.00, NULL, NULL, 'EPCM-GEOCONSULT: del abono único, 311.95 aquí'),
  ( 12, '20506559201',     0.00, NULL, 461.64, 'PM PERU: depositado según la constancia (S/ 461.64)');

-- Con la 040 aplicada, sus cambios ya están en los datos: no se simulan otra vez.
DELETE FROM tmp_v15_escenario WHERE @v15_040;

INSERT INTO tmp_v15_simulada SELECT * FROM tmp_v15_factura;

UPDATE tmp_v15_simulada s
JOIN tmp_v15_escenario e ON e.Correlativo = s.Correlativo AND e.Ruc = s.Ruc
   SET s.Pagado = s.Pagado + e.DeltaPagado,
       s.Cubierto = s.Cubierto + e.DeltaPagado,
       s.DepositadoPor = COALESCE(e.DepositadoPor, s.DepositadoPor),
       s.MontoDepositado = COALESCE(e.MontoDepositado, s.MontoDepositado);

-- Saldo con la regla de la API (el mismo cálculo en las dos tablas).
UPDATE tmp_v15_factura
   SET Depositada = CASE WHEN EstadoDet IN ('SIN_FILA', 'NO_APLICA') THEN NULL
                         WHEN EstadoDet = 'REGISTRADA' THEN COALESCE(MontoDepositado, MontoDet)
                         ELSE MontoDet END;
UPDATE tmp_v15_factura
   SET ACargo = CASE WHEN Anulada OR Depositada IS NULL THEN NULL
                     WHEN EstadoDet = 'REGISTRADA' AND DepositadoPor IS NOT NULL THEN DepositadoPor
                     WHEN Depositada <= 0 THEN NULL
                     WHEN 2 * Cubierto > 2 * (Total - NC) - Depositada THEN 'PROVEEDOR'
                     ELSE 'CLIENTE' END;
UPDATE tmp_v15_factura
   SET Descontada = IF(ACargo = 'CLIENTE', Depositada, 0),
       Saldo = IF(Anulada, -Cubierto, Total - NC - IF(ACargo = 'CLIENTE', Depositada, 0) - Cubierto);
UPDATE tmp_v15_factura
   SET Estado = CASE WHEN Anulada THEN 'ANULADA' WHEN Saldo = 0 THEN 'PAGADA' WHEN Saldo < 0 THEN 'SOBREPAGADA'
                     WHEN Pagado = 0 AND AjFaltante = 0 AND AjExcedente = 0 THEN 'SIN_PAGO' ELSE 'PARCIAL' END;

UPDATE tmp_v15_simulada
   SET Depositada = CASE WHEN EstadoDet IN ('SIN_FILA', 'NO_APLICA') THEN NULL
                         WHEN EstadoDet = 'REGISTRADA' THEN COALESCE(MontoDepositado, MontoDet)
                         ELSE MontoDet END;
UPDATE tmp_v15_simulada
   SET ACargo = CASE WHEN Anulada OR Depositada IS NULL THEN NULL
                     WHEN EstadoDet = 'REGISTRADA' AND DepositadoPor IS NOT NULL THEN DepositadoPor
                     WHEN Depositada <= 0 THEN NULL
                     WHEN 2 * Cubierto > 2 * (Total - NC) - Depositada THEN 'PROVEEDOR'
                     ELSE 'CLIENTE' END;
UPDATE tmp_v15_simulada
   SET Descontada = IF(ACargo = 'CLIENTE', Depositada, 0),
       Saldo = IF(Anulada, -Cubierto, Total - NC - IF(ACargo = 'CLIENTE', Depositada, 0) - Cubierto);
UPDATE tmp_v15_simulada
   SET Estado = CASE WHEN Anulada THEN 'ANULADA' WHEN Saldo = 0 THEN 'PAGADA' WHEN Saldo < 0 THEN 'SOBREPAGADA'
                     WHEN Pagado = 0 AND AjFaltante = 0 AND AjExcedente = 0 THEN 'SIN_PAGO' ELSE 'PARCIAL' END;

-- -------------------------------------------------------------------------------------
-- 0. CONTROL
-- -------------------------------------------------------------------------------------

-- 0.1 Depósitos por banco y moneda, y tablas de tesorería (esperado: 283 vigentes, sin cuenta)
SELECT Banco, Moneda, COUNT(*) AS Depositos, SUM(Monto) AS Monto, SUM(IdCuenta IS NOT NULL) AS ConCuenta,
       SUM(Operacion IS NULL) AS SinOperacion, SUM(Canal IS NULL) AS SinCanal, SUM(NOT ConVoucher) AS SinVoucher,
       MIN(FechaAbono) AS Desde, MAX(FechaAbono) AS Hasta
FROM tmp_v15_deposito GROUP BY Banco, Moneda WITH ROLLUP;

SELECT (SELECT COUNT(*) FROM depositosbanco WHERE Estado <> 'VIGENTE') AS DepositosAnulados,
       (SELECT COUNT(*) FROM tes_cuenta_empresa) AS CuentasEmpresa,
       (SELECT COUNT(*) FROM tes_movimiento_bancario) AS MovimientosBanco,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion) AS MovimientosBN,
       (SELECT COUNT(*) FROM regularizacionesfactura) AS Ajustes,
       (SELECT COUNT(*) FROM comprobantespago cp JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
         WHERE cp.Moneda <> 'PEN' AND d.Estado <> 'NO_APLICA') AS UsdConDetraccion;

-- 0.2 Saldo: Σ y por estado (esperado: 324 facturas, Σ 117,598.04, igual a la API)
SELECT Estado, COUNT(*) AS Facturas, SUM(Saldo) AS Saldo FROM tmp_v15_factura GROUP BY Estado WITH ROLLUP;

-- -------------------------------------------------------------------------------------
-- 1. VERIFICACIÓN DEL LOTE 14 Y CUENTAS DE LA EMPRESA
-- -------------------------------------------------------------------------------------

-- 1.1 Código de E001-51, -52, -55 y -56 (esperado: 037, desde la migración 032) y todas las 037
SELECT Factura, Ruc, LEFT(Cliente, 40) AS Cliente, EstadoDet, Constancia, MontoDet, DepositadoPor,
       (SELECT d.CodigoBienServicio FROM detracciones d WHERE d.IdComprobante = f.IdComprobante) AS Codigo,
       (SELECT GROUP_CONCAT(CONCAT(b.Migracion, ': ', COALESCE(b.ValorAnterior, 'NULL'), ' → ', b.ValorNuevo))
          FROM sis_correccion_historica b
         WHERE b.Registro = CONCAT('01-', f.Factura) AND b.Columna = 'CodigoBienServicio') AS Bitacora
FROM tmp_v15_factura f
WHERE f.IdComprobante IN (SELECT d.IdComprobante FROM detracciones d WHERE d.CodigoBienServicio = '037')
   OR (f.Correlativo IN (51, 52, 55, 56))
ORDER BY f.Correlativo;

-- 1.2 Estructura de tes_cuenta_empresa y de la cuenta de destino del depósito
SELECT TABLE_NAME AS Tabla, COLUMN_NAME AS Columna, COLUMN_TYPE AS Tipo, IS_NULLABLE AS Nulo,
       COLUMN_DEFAULT AS PorDefecto, COLUMN_COMMENT AS Comentario
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
  AND (TABLE_NAME = 'tes_cuenta_empresa'
       OR (TABLE_NAME = 'depositosbanco' AND COLUMN_NAME IN ('IdBanco', 'IdCuentaEmpresa', 'Moneda'))
       OR (TABLE_NAME = 'tes_movimiento_detraccion' AND COLUMN_NAME = 'IdCuentaEmpresa'))
ORDER BY TABLE_NAME, ORDINAL_POSITION;

SELECT tc.CONSTRAINT_NAME AS Restriccion, cc.CHECK_CLAUSE AS Condicion
FROM information_schema.TABLE_CONSTRAINTS tc
JOIN information_schema.CHECK_CONSTRAINTS cc
  ON cc.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA AND cc.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
WHERE tc.TABLE_SCHEMA = DATABASE() AND tc.TABLE_NAME = 'tes_cuenta_empresa';

-- 1.3 Las 3 cuentas confirmadas en los estados de cuenta de Drive: validez del formato,
-- si ya existen y cuántos depósitos vigentes son del mismo banco y moneda. El trigger
-- sp_validar_cuenta_deposito exige que la cuenta sea del banco y la moneda del depósito, y
-- la API solo acepta cuentas CORRIENTE o AHORROS en los depósitos (la DETRACCIONES va en
-- tes_movimiento_detraccion). Las dos de cobro son cuentas corrientes en soles (BBVA según
-- la cabecera de su estado de cuenta; BCP, lote 8). La 040 las registra (YaExiste = 1).
SELECT x.Banco, b.IdBanco, x.Moneda, x.NumeroCuenta, x.TipoCuenta,
       x.NumeroCuenta REGEXP '^[0-9-]{6,30}$' AS FormatoValido,
       (SELECT COUNT(*) FROM tes_cuenta_empresa c WHERE c.IdBanco = b.IdBanco AND c.NumeroCuenta = x.NumeroCuenta) AS YaExiste,
       (SELECT COUNT(*) FROM depositosbanco d WHERE d.IdBanco = b.IdBanco AND d.Moneda = x.Moneda AND d.Estado = 'VIGENTE') AS DepositosMismoBanco,
       x.Uso
FROM (SELECT 'BBVA' AS Banco, 'PEN' AS Moneda, '0011-0108-0100040023-82' AS NumeroCuenta,
             'CORRIENTE' AS TipoCuenta, 'Depósitos (IdCuentaEmpresa) y estado de cuenta' AS Uso
      UNION ALL SELECT 'BCP', 'PEN', '191-2408553-0-17', 'CORRIENTE', 'Depósitos (IdCuentaEmpresa) y estado de cuenta'
      UNION ALL SELECT 'BN', 'PEN', '00-012-026633', 'DETRACCIONES', 'Solo tes_movimiento_detraccion (extracto BN)') x
LEFT JOIN bancos b ON b.descripcion = x.Banco;

-- -------------------------------------------------------------------------------------
-- 2. DEPÓSITOS CON FECHA ERRADA
-- -------------------------------------------------------------------------------------

-- 2.1 Depósito 40 y depósitos con fecha futura (esperado: solo el 40, 2028-11-15; tras la
-- 040, el 40 en 2018-11-15 y ninguno con fecha futura)
SELECT d.IdDeposito, d.Banco, d.FechaAbono, d.Monto, d.Operacion, d.Facturas, d.Ruc, LEFT(d.Cliente, 30) AS Cliente,
       d.ConVoucher, d.Comparte, d.FechaAbono > @hoy AS Futura
FROM tmp_v15_deposito d WHERE d.IdDeposito = 40 OR d.FechaAbono > @hoy;

-- 2.2 Factura de E001-44: sin corte está pagada; con corte de hoy el pago fechado en 2028 aún
-- no cuenta y la factura figura con S/ 4,830.61 por cobrar.
SELECT Factura, FechaEmision, Total, EstadoDet, MontoDet, DepositadoPor, Cubierto, Saldo AS SaldoSinCorte, Estado,
       Total - NC - Descontada - (SELECT COALESCE(SUM(p.MontoAplicado), 0) FROM pagosfactura p
                               JOIN depositosbanco d ON d.IdDepositoBancario = p.IdDepositoBancario
                              WHERE p.IdComprobante = f.IdComprobante AND d.FechaAbono <= @hoy) AS SaldoCorteHoy
FROM tmp_v15_factura f WHERE f.Correlativo = 44 AND f.Ruc = '20477905731';

-- 2.3 Depósitos con abono anterior a la emisión de la factura que pagan (esperado: 40 =
-- 17 cursos de P131, 2 SST de P142 y 21 de ingeniería; tras la 040, los mismos). «Comparte»: otros depósitos con el
-- mismo enlace (los estados de cuenta mensuales se usan como voucher de varios depósitos).
SELECT CASE WHEN f.Linea = 'CAPACITACION' THEN 'CURSO' WHEN f.Linea = 'SST' THEN 'SST' ELSE 'INGENIERIA' END AS Grupo,
       d.IdDeposito, f.Factura, f.Ruc, LEFT(f.Cliente, 30) AS Cliente, f.Linea, f.FechaEmision, d.FechaAbono,
       DATEDIFF(f.FechaEmision, d.FechaAbono) AS DiasAntes, d.Monto, p.MontoAplicado, d.Banco,
       d.Operacion, d.ConVoucher, d.Comparte
FROM tmp_v15_deposito d
JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDeposito
JOIN tmp_v15_factura f ON f.IdComprobante = p.IdComprobante
WHERE d.FechaAbono < f.FechaEmision
ORDER BY Grupo DESC, DiasAntes DESC;

-- -------------------------------------------------------------------------------------
-- 3. REASIGNACIONES Y PAGOS FALTANTES: facturas (saldo actual y en el escenario 15A) y
--    depósitos de cada cliente
-- -------------------------------------------------------------------------------------

-- 3.1 Facturas de los casos: saldo actual (API) → escenario 15A (PUENTES PIURA E001-116,
-- CARE, SIGT, CROVISA y PM PERU E001-141 quedan para el 15B)
SELECT f.Factura, f.Ruc, LEFT(f.Cliente, 28) AS Cliente, f.FechaEmision, f.Total, f.NC, f.Pagado,
       f.AjFaltante - f.AjExcedente AS Ajustes, f.EstadoDet, f.Constancia, f.MontoDet, f.MontoDepositado,
       f.DepositadoPor, f.ACargo, f.Saldo, f.Estado, s.Pagado AS Pagado15A, s.DepositadoPor AS DepositadoPor15A,
       s.ACargo AS ACargo15A, s.Saldo AS Saldo15A, s.Estado AS Estado15A, e.Nota
FROM tmp_v15_factura f
JOIN tmp_v15_simulada s ON s.IdComprobante = f.IdComprobante
LEFT JOIN tmp_v15_escenario e ON e.Correlativo = f.Correlativo AND e.Ruc = f.Ruc
WHERE (f.Ruc = '20608898019' AND f.Correlativo = 299)                                    -- ZANELLI
   OR (f.Ruc = '20521694450' AND f.Correlativo IN (300, 301))                             -- ISE
   OR (f.Ruc = '20605135537' AND f.Correlativo = 116)                                     -- PUENTES PIURA
   OR (f.Ruc = '20570763564' AND f.Correlativo IN (23, 28, 29, 39, 40, 41, 42, 245, 246, 264, 269))  -- ECOCEL
   OR (f.Ruc = '20574718326' AND f.Correlativo IN (58, 67, 77))                           -- CARE
   OR (f.Ruc = '20602039448' AND f.Correlativo IN (76, 83))                               -- EPCM-GEOCONSULT
   OR (f.Ruc = '20294921312')                                                             -- SIGT
   OR (f.Ruc = '20507667300' AND f.Correlativo IN (80, 81))                               -- CROVISA
   OR (f.Ruc = '20506559201' AND f.Correlativo IN (12, 15, 141))                          -- PM PERU
ORDER BY f.Cliente, f.Correlativo;

-- 3.2 Depósitos de esos clientes, con lo aplicado, lo disponible y el voucher compartido
SELECT LEFT(d.Cliente, 28) AS Cliente, d.IdDeposito, d.Banco, d.FechaAbono, d.Monto, d.Operacion, d.Canal,
       d.Aplicado, d.Disponible, d.Facturas, d.ConVoucher, d.Comparte, d.Observacion
FROM tmp_v15_deposito d
WHERE d.Ruc IN ('20608898019', '20521694450', '20605135537', '20570763564', '20574718326', '20602039448',
                '20294921312', '20507667300', '20506559201')
ORDER BY d.Cliente, d.FechaAbono, d.IdDeposito;

-- 3.3 PUENTES PIURA: ¿está cargado el abono de S/ 10,000.00 del correo? (esperado: ninguno
-- de 10,000 es del cliente; del 18 al 23 de marzo solo hay un abono de CESEL de 2019)
SELECT d.IdDeposito, d.Banco, d.FechaAbono, d.Monto, d.Facturas, LEFT(d.Cliente, 30) AS Cliente
FROM tmp_v15_deposito d
WHERE d.Monto = 10000.00 OR (MONTH(d.FechaAbono) = 3 AND DAY(d.FechaAbono) BETWEEN 18 AND 23)
ORDER BY d.FechaAbono;

-- 3.4 ECOCEL E001-39 a E001-42: netos tras la 039 frente a los depósitos 336 y 337
SELECT d.IdDeposito, d.Monto, d.Facturas AS AplicacionActual,
       SUM(f.Total - f.Descontada) AS SumaNetos, d.Monto - SUM(f.Total - f.Descontada) AS Diferencia
FROM tmp_v15_deposito d
JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDeposito
JOIN tmp_v15_factura f ON f.IdComprobante = p.IdComprobante
WHERE d.IdDeposito IN (336, 337)
GROUP BY d.IdDeposito, d.Monto, d.Facturas;

-- 3.5 EPCM-GEOCONSULT: la NC E001-14 y la operación de E001-76 + E001-83
SELECT CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision, nc.Total, n.TipoAfectacion, n.CodigoTipoNota,
       n.Motivo, CONCAT(fa.Serie, '-', fa.Correlativo) AS Factura, r.MontoAfectado
FROM notascredito n
JOIN comprobantespago nc ON nc.IdComprobante = n.IdComprobanteNC
JOIN notacredito_referencia r ON r.IdComprobanteNC = n.IdComprobanteNC
JOIN comprobantespago fa ON fa.IdComprobante = r.IdComprobanteFactura
JOIN contratantes k ON k.IdContratante = fa.IdContratante
WHERE k.NroDocumento = '20602039448';

-- (la 040 ya dejó el abono único: con ella, PagadoHoy es PagadoConAbonoUnico)
SELECT SUM(Total - NC) AS Operacion, ROUND(SUM(Total - NC) * 0.12, 4) AS Detraccion12,
       SUM(Pagado) AS PagadoHoy,
       SUM(Pagado) - IF(@v15_040, 0, 901.00) AS PagadoConAbonoUnico,
       SUM(Total - NC) - (SUM(Pagado) - IF(@v15_040, 0, 901.00)) AS DiferenciaConAbonoUnico
FROM tmp_v15_factura WHERE Ruc = '20602039448' AND Correlativo IN (76, 83);

-- 3.6 SIGT: cuadre de E001-34, -35, -47 y -48 (proyecto 18) con la Liquidación N° 001, que
-- lista pagos por S/ 272,678.31 (lote 10). Constancias con céntimos: 4,304.78 (E001-34) y
-- 8,609.55 (E001-35).
SELECT SUM(f.Total) AS Facturado,
       SUM(f.Pagado) AS DepositosAplicados,
       (SELECT d.Disponible FROM tmp_v15_deposito d WHERE d.IdDeposito = 329) AS Libre329,
       SUM(CASE f.Correlativo WHEN 34 THEN 4304.78 WHEN 35 THEN 8609.55 ELSE f.MontoDet END) AS Constancias,
       SUM(f.AjFaltante) AS AjusteLiquidacion
FROM tmp_v15_factura f WHERE f.Ruc = '20294921312' AND f.Correlativo IN (34, 35, 47, 48);

-- -------------------------------------------------------------------------------------
-- 4. DEPÓSITOS CON SALDO SIN APLICAR Y SIN VOUCHER
-- -------------------------------------------------------------------------------------

-- 4.1 Saldo sin aplicar (esperado: #262 S/ 0.60 y #329 S/ 3,240.00)
SELECT d.IdDeposito, d.Banco, d.FechaAbono, d.Monto, d.Aplicado, d.Disponible, d.Facturas, d.Ruc,
       LEFT(d.Cliente, 30) AS Cliente, d.ConVoucher, d.Comparte
FROM tmp_v15_deposito d WHERE d.Disponible <> 0;

-- 4.2 Sin voucher, por año y cliente (esperado: 38, S/ 528,036.72; ninguno sin aplicar;
-- tras la 040, 34 y S/ 516,050.72: el #208, #209, #314 y #324 recibieron su estado de
-- cuenta)
SELECT YEAR(d.FechaAbono) AS Anio, d.Ruc, LEFT(d.Cliente, 32) AS Cliente, COUNT(*) AS Depositos, SUM(d.Monto) AS Monto,
       GROUP_CONCAT(CONCAT('#', d.IdDeposito, ' ', d.Banco, ' ', d.FechaAbono, ' ', d.Monto, ' ', d.Facturas)
                    ORDER BY d.FechaAbono SEPARATOR ' | ') AS Detalle
FROM tmp_v15_deposito d WHERE NOT d.ConVoucher
GROUP BY YEAR(d.FechaAbono), d.Ruc, d.Cliente WITH ROLLUP;

-- 4.3 Los ya ubicados en lotes anteriores (FCISA #198, OHLA #8 y #330): siguen sin voucher
SELECT d.IdDeposito, d.Banco, d.FechaAbono, d.Monto, d.Operacion, d.Canal, d.Facturas, LEFT(d.Cliente, 30) AS Cliente,
       d.ConVoucher
FROM tmp_v15_deposito d WHERE d.IdDeposito IN (8, 198, 330);

-- -------------------------------------------------------------------------------------
-- 5. TOLERANCIA Y CÉNTIMOS RESIDUALES (|saldo| ≤ S/ 5.00 o US$ 2.00)
-- -------------------------------------------------------------------------------------

-- 5.1 Escenario 15A: Σ y estados (esperado antes de la 040: Σ 118,456.42; solo cambian las facturas de
-- tmp_v15_escenario; tras la 040, el escenario es el estado actual: Σ 74,454.76)
SELECT COUNT(*) AS Facturas, SUM(f.Saldo) AS SaldoActual, SUM(s.Saldo) AS Saldo15A,
       SUM(f.Saldo <> s.Saldo) AS CambianSaldo,
       SUM(f.Saldo <> s.Saldo AND NOT EXISTS (SELECT 1 FROM tmp_v15_escenario e
                                               WHERE e.Correlativo = f.Correlativo AND e.Ruc = f.Ruc)) AS CambianFueraDelEscenario
FROM tmp_v15_factura f JOIN tmp_v15_simulada s ON s.IdComprobante = f.IdComprobante;

-- 5.2 Residuo de tolerancia, actual y en 15A, por signo
SELECT 'ACTUAL' AS Escenario, SIGN(Saldo) AS Signo, COUNT(*) AS Facturas, SUM(Saldo) AS Monto
FROM tmp_v15_factura WHERE Saldo <> 0 AND ABS(Saldo) <= Tolerancia GROUP BY SIGN(Saldo);
SELECT '15A' AS Escenario, SIGN(Saldo) AS Signo, COUNT(*) AS Facturas, SUM(Saldo) AS Monto
FROM tmp_v15_simulada WHERE Saldo <> 0 AND ABS(Saldo) <= Tolerancia GROUP BY SIGN(Saldo);

-- 5.3 Detalle del residuo en 15A, con su tratamiento según la lógica actual:
--   CENTIMOS_DETRACCION: el saldo es exactamente la diferencia entre la detracción con
--     céntimos (redondeada o truncada) y la entera registrada: se corrige el monto
--     depositado con la constancia (sin ajuste), si la constancia trae esos céntimos.
--   AJUSTE: regularización REDONDEO (o COMISION_BANCARIA si la diferencia es una comisión)
--     FALTANTE si el saldo es positivo y EXCEDENTE si es negativo; la aprueba Contabilidad
--     mientras la suma de ajustes aprobados de la factura no supere la tolerancia.
SELECT s.Factura, s.Ruc, LEFT(s.Cliente, 28) AS Cliente, s.FechaEmision, s.Total, s.EstadoDet, s.MontoDet,
       s.MontoDepositado, s.ACargo, s.Saldo,
       ROUND((s.Total - s.NC) * s.Porcentaje / 100, 2) AS DetraccionRedondeada,
       TRUNCATE((s.Total - s.NC) * s.Porcentaje / 100, 2) AS DetraccionTruncada,
       CASE WHEN s.ACargo = 'CLIENTE' AND (s.MontoDepositado IS NULL OR s.MontoDepositado = s.MontoDet)
             AND (s.Saldo = ROUND((s.Total - s.NC) * s.Porcentaje / 100, 2) - s.Descontada
                  OR s.Saldo = TRUNCATE((s.Total - s.NC) * s.Porcentaje / 100, 2) - s.Descontada)
            THEN 'CENTIMOS_DETRACCION'
            WHEN s.Saldo > 0 THEN 'AJUSTE FALTANTE'
            ELSE 'AJUSTE EXCEDENTE' END AS Tratamiento,
       MOD(s.Total * 100, 100) = 1 AS TotalTerminaEn01
FROM tmp_v15_simulada s
WHERE s.Saldo <> 0 AND ABS(s.Saldo) <= s.Tolerancia
ORDER BY Tratamiento, s.Correlativo;

-- 5.4 Lo que queda fuera de la tolerancia en 15A (deuda real o casos de decisión)
SELECT s.Factura, s.Ruc, LEFT(s.Cliente, 30) AS Cliente, s.FechaEmision, s.Moneda, s.Total, s.NC, s.Pagado,
       s.EstadoDet, s.DepositadoPor, s.ACargo, s.Saldo, s.Estado
FROM tmp_v15_simulada s
WHERE ABS(s.Saldo) > s.Tolerancia
ORDER BY s.Saldo DESC;

COMMIT;
SET SESSION TRANSACTION READ WRITE;
DROP TEMPORARY TABLE IF EXISTS tmp_v15_factura, tmp_v15_simulada, tmp_v15_deposito, tmp_v15_escenario;
