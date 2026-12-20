-- =============================================================================
-- 040_lote15a_pagos_depositos.sql
-- -----------------------------------------------------------------------------
-- Objetivo : lote 15A, los depósitos y pagos que Eleazar verificó el 2026-12-19 con los estados
--            de cuenta (EECC) del BCP y del BBVA. Diagnóstico previo:
--            docs/db/verificacion_lote15.sql (solo lectura).
--   1. H-09: las tres cuentas en soles de GM, si no están registradas: las corrientes del BBVA
--      (0011-0108-0100040023-82) y del BCP (191-2408553-0-17), con su CCI, y la de detracciones
--      del BN (00-012-026633). GM tuvo una sola cuenta en soles por banco de 2017 a 2026: cada
--      depósito vigente en soles del BBVA y del BCP sin cuenta de destino queda con la de su banco.
--   2. Fechas. H-07: el abono de E001-44 (NAYLAMP) es del 15/11/2018, no del 15/11/2028. H-34: el
--      de E001-287 (ZANELLI) es del 16/08/2025, no del 09/06/2025.
--   3. H-09: el número de operación de 16 depósitos y el enlace al EECC de su mes en 5. Los
--      adelantos de CVSSM (E001-313 y E001-314), ISE (E001-300) y CONSORCIO VIAL ENVIRONMENTAL
--      (E001-262), anteriores a la emisión, son reales y conservan su fecha (H-08).
--   4. H-10: céntimos truncados. CVSSM: S/ 321.00 y 7,407.00 son S/ 321.76 y 7,407.52 (E001-313
--      y E001-314 quedan pagadas); HARIUS: S/ 447.00 es S/ 447.36 (E001-216). EPCM-GEOCONSULT: el
--      abono único del 10/10/2019 (S/ 3,811.95, operación 183) figuraba como dos depósitos
--      (S/ 3,811.00 y S/ 901.95): queda uno, aplicado S/ 3,500.00 a E001-76 y S/ 311.95 a E001-83,
--      y el otro se elimina. Sobrepagos que se reasignan dentro del mismo depósito: ISE, S/ 652.00
--      de E001-301 a E001-300; ECOCEL, S/ 77.00 de E001-246 a E001-245.
--   5. H-11: los dos depósitos de ECOCEL del 04/10/2018 se reparten según el neto de cada factura
--      (E001-39 a E001-42, con el monto depositado de sus constancias, migración 039).
--   6. H-38: dos abonos de los EECC que faltaban. ISE, S/ 44,000.00 el 24/08/2026 (E001-324);
--      ZANELLI, S/ 5,021.00 el 27/11/2025 («PAGO PARA DETRAC»: el cliente pagó a GM la detracción
--      de E001-299 y GM la depositó).
--   7. H-21: E001-299 pasa a autodetracción (depositada por GM) y E001-12 (PM PERU) queda con el
--      monto depositado de su constancia (S/ 461.64).
--   Saldos que cambian (S/ -43,143.28 en total): E001-324 (44,000.00 a 0.00), E001-300 (2,653.00 a
--   2,001.00), E001-301, -245, -246, -313, -314, -40, -41 y -42 (a 0.00), E001-76 (-901.00 a
--   -590.00), E001-83 (-547.47 a -0.47), E001-39 (-0.36 a -0.02), E001-216 (1.71 a 1.35) y
--   E001-12 (-0.35 a 0.01).
--   Sin cambios (lote 15B): PUENTES PIURA E001-116 (no se ubicó su abono), el saldo sin aplicar
--   de S/ 0.60 de CESEL (son los céntimos de la detracción de E001-280 y E001-281, no de E001-279
--   ni E001-283), la detracción de E001-76 y E001-83, SIGT, CARE, CROVISA y los demás saldos.
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 9 o ninguno); cada factura con su
-- cliente, en soles y con el saldo del diagnóstico (o ya el nuevo); cada depósito por su cliente,
-- banco, fecha, monto y una factura que paga (con los valores anteriores o ya los nuevos), sin
-- conciliar con un EECC importado y pagando solo facturas del lote; cada aplicación y cada
-- detracción con su valor anterior (o ya el nuevo); que cada enlace nuevo sea el del EECC del
-- mismo banco y mes en otro depósito; que el número de operación no lo tenga otro depósito del
-- mismo banco y fecha, y que una cuenta ya registrada coincida. Al final exige los saldos nuevos,
-- cada depósito del lote aplicado por completo y a su cliente, la cuenta de cada depósito del BBVA
-- y del BCP, y que nada más cambie. Si algo no coincide, se detiene sin cambios. Sin los clientes
-- (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_040», visible en la página de Auditoría), con el formato de la API: CREAR
-- cuenta y depósito, ACTUALIZAR depósito, aplicación y detracción, ELIMINAR depósito, APLICAR y
-- REVERTIR aplicación.
-- Fecha    : 2026-12-19
-- Reversión: según la bitácora (Migracion = '040'): en cada depósito, restaurar la fecha, el
--            monto, la operación, el enlace, la observación y la cuenta (vacía); en cada
--            aplicación, el monto; borrar las aplicaciones, los depósitos y las cuentas creados
--            (ValorAnterior NULL); volver a crear el depósito y la aplicación eliminados
--            (ValorNuevo NULL) y restaurar el depositante y el monto depositado de las
--            detracciones.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Clientes del lote, por RUC.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_cliente;
CREATE TEMPORARY TABLE tmp_l15_cliente (
  Ruc           CHAR(11)     NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(100) NOT NULL COMMENT 'Solo para leer el archivo',
  IdContratante INT          NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_cliente (Ruc, Cliente) VALUES
  ('20477905731', 'NAYLAMP INGENIEROS S.A.C.'),
  ('20506559201', 'PROJECT MANAGEMENT PERU S.A.C'),
  ('20521694450', 'INGESONDEX PERU S.A.C. (ISE)'),
  ('20570763564', 'ECOCEL SOLUCIONES AMBIENTALES SAC'),
  ('20601074240', 'HARIUS CONSULTING ENGINEERS'),
  ('20602039448', 'CONSORCIO EPCM-GEOCONSULT'),
  ('20608898019', 'ZANELLI CONSULTORES E.I.R.L.'),
  ('20611950161', 'CONSORCIO VIAL ENVIRONMENTAL'),
  ('20613101226', 'CONSORCIO VIAL SSM (CVSSM)');

-- H-09: cuentas en soles de GM (el banco, por su descripción en bancos).
DROP TEMPORARY TABLE IF EXISTS tmp_l15_cuenta;
CREATE TEMPORARY TABLE tmp_l15_cuenta (
  Banco        VARCHAR(50)  NOT NULL,
  Moneda       CHAR(3)      NOT NULL,
  TipoCuenta   VARCHAR(15)  NOT NULL,
  NumeroCuenta VARCHAR(30)  NOT NULL,
  CCI          CHAR(20)     NULL,
  Descripcion  VARCHAR(150) NOT NULL,
  IdBanco      INT          NULL,
  IdCuenta     INT UNSIGNED NULL,
  Crear        TINYINT      NOT NULL DEFAULT 0,
  PRIMARY KEY (Banco, NumeroCuenta)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_cuenta (Banco, Moneda, TipoCuenta, NumeroCuenta, CCI, Descripcion) VALUES
  ('BBVA', 'PEN', 'CORRIENTE', '0011-0108-0100040023-82', '01110800010004002382',
   'Cuenta corriente en soles (cobranzas)'),
  ('BCP', 'PEN', 'CORRIENTE', '191-2408553-0-17', '00219100240855301758',
   'Cuenta corriente en soles (cobranzas)'),
  ('BN', 'PEN', 'DETRACCIONES', '00-012-026633', NULL, 'Cuenta de detracciones (SPOT)');

-- Depósitos del lote. Clave: D y el número del depósito en el diagnóstico, o N y la factura si es
-- nuevo. Se identifican por su cliente, banco, fecha, monto y una factura que pagan.
-- CORREGIR: fecha y monto anteriores y nuevos (iguales si no cambian); operación, enlace al EECC
-- del mes y observación nuevos (NULL: sin cambio). CREAR: sin valores anteriores. ELIMINAR: sin
-- valores nuevos; QuedaEn es el depósito que conserva el abono. El hallazgo es el de la fecha, el
-- monto, la observación o el alta; la cuenta, la operación y el enlace son siempre H-09.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_deposito;
CREATE TEMPORARY TABLE tmp_l15_deposito (
  Clave            VARCHAR(10)   NOT NULL PRIMARY KEY,
  Hallazgo         VARCHAR(10)   NOT NULL,
  Accion           VARCHAR(10)   NOT NULL,
  Ruc              CHAR(11)      NOT NULL,
  Banco            VARCHAR(50)   NOT NULL,
  Correlativo      INT UNSIGNED  NOT NULL COMMENT 'Factura E001 que paga',
  FechaAnterior    DATE          NULL,
  MontoAnterior    DECIMAL(18,2) NULL,
  FechaNueva       DATE          NULL,
  MontoNuevo       DECIMAL(18,2) NULL,
  OperacionNueva   VARCHAR(100)  NULL,
  VoucherNuevo     VARCHAR(1000) NULL,
  ObservacionNueva VARCHAR(500)  NULL,
  QuedaEn          VARCHAR(10)   NULL,
  IdBanco          INT           NULL,
  Encontrados      INT           NULL,
  IdDeposito       INT           NULL,
  IdQuedaEn        INT           NULL,
  Registro         VARCHAR(100)  NULL,
  Crear            TINYINT       NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_deposito (Clave, Hallazgo, Accion, Ruc, Banco, Correlativo, FechaAnterior, MontoAnterior, FechaNueva, MontoNuevo,
   OperacionNueva, VoucherNuevo, ObservacionNueva, QuedaEn) VALUES
  ('D336', 'H-11', 'CORREGIR', '20570763564', 'BCP', 39, '2018-10-04', 5725.24, '2018-10-04', 5725.24,
   NULL, NULL, NULL, NULL),
  ('D337', 'H-11', 'CORREGIR', '20570763564', 'BCP', 41, '2018-10-04', 13690.24, '2018-10-04', 13690.24,
   NULL, NULL, NULL, NULL),
  ('D39', 'H-09', 'CORREGIR', '20477905731', 'BCP', 43, '2018-11-13', 4830.61, '2018-11-13', 4830.61,
   '056025', NULL, NULL, NULL),
  ('D40', 'H-07', 'CORREGIR', '20477905731', 'BCP', 44, '2028-11-15', 4830.61, '2018-11-15', 4830.61,
   '088904', NULL, NULL, NULL),
  ('D314', 'H-10', 'CORREGIR', '20602039448', 'BBVA', 76, '2019-10-10', 3811.00, '2019-10-10', 3811.95,
   '183', 'https://drive.google.com/file/d/1-FaQiBDMU7nDjbj-AH5LO8bobwkEmWyh/view?usp=drive_link',
   'Abono único para E001-76 (S/ 3,500.00) y E001-83 (S/ 311.95); figuraba como dos depósitos (S/ 3,811.00 y S/ 901.95).',
   NULL),
  ('D296', 'H-10', 'ELIMINAR', '20602039448', 'BBVA', 83, '2019-10-10', 901.95, NULL, NULL,
   NULL, NULL, NULL, 'D314'),
  ('D272', 'H-09', 'CORREGIR', '20601074240', 'BBVA', 216, '2022-12-09', 13360.14, '2022-12-09', 13360.14,
   '1186', NULL, NULL, NULL),
  ('D324', 'H-10', 'CORREGIR', '20601074240', 'BBVA', 216, '2022-12-09', 447.00, '2022-12-09', 447.36,
   '1188', 'https://drive.google.com/file/d/1P3fT27yzhtW9UFvdtmmPR3SPb51idES8/view?usp=drive_link', NULL, NULL),
  ('D274', 'H-10', 'CORREGIR', '20570763564', 'BBVA', 246, '2024-06-10', 2361.00, '2024-06-10', 2361.00,
   NULL, NULL, NULL, NULL),
  ('D203', 'H-09', 'CORREGIR', '20611950161', 'BBVA', 262, '2024-11-09', 2500.00, '2024-11-09', 2500.00,
   '1719', NULL, NULL, NULL),
  ('D204', 'H-09', 'CORREGIR', '20611950161', 'BBVA', 262, '2024-11-23', 4053.00, '2024-11-23', 4053.00,
   '1736', NULL, NULL, NULL),
  ('D160', 'H-34', 'CORREGIR', '20608898019', 'BBVA', 287, '2025-06-09', 2360.00, '2025-08-16', 2360.00,
   '2091', 'https://drive.google.com/file/d/1fydjzHMptyzaGNFBC_Z0MGmSpvQXhK5y/view?usp=drive_link', NULL, NULL),
  ('D161', 'H-09', 'CORREGIR', '20608898019', 'BBVA', 288, '2025-06-30', 10620.00, '2025-06-30', 10620.00,
   '2016', NULL, NULL, NULL),
  ('D169', 'H-09', 'CORREGIR', '20608898019', 'BBVA', 299, '2025-11-17', 36820.03, '2025-11-17', 36820.03,
   '2193', NULL, NULL, NULL),
  ('N299', 'H-38', 'CREAR', '20608898019', 'BBVA', 299, NULL, NULL, '2025-11-27', 5021.00,
   '2219', 'https://drive.google.com/file/d/1dKOabrSti7QrTL9Xlr1-vMrk_o0yfuLX/view?usp=drive_link',
   'Glosa del EECC: PAGO PARA DETRAC. El cliente pagó a GM la detracción de E001-299 y GM la depositó.', NULL),
  ('D170', 'H-09', 'CORREGIR', '20521694450', 'BBVA', 300, '2025-09-19', 15000.00, '2025-09-19', 15000.00,
   '2134', NULL, NULL, NULL),
  ('D171', 'H-09', 'CORREGIR', '20521694450', 'BBVA', 301, '2025-11-11', 18305.00, '2025-11-11', 18305.00,
   '2180', NULL, NULL, NULL),
  ('N324', 'H-38', 'CREAR', '20521694450', 'BBVA', 324, NULL, NULL, '2026-08-24', 44000.00,
   '2473', 'https://drive.google.com/file/d/12QRLPymH6MsX_gnk9GhueohcwvK3yHzj/view?usp=drive_link',
   'Glosa del EECC: DEP OB 009 N.53555297 DISP 02.', NULL),
  ('D182', 'H-09', 'CORREGIR', '20613101226', 'BBVA', 313, '2024-12-15', 8382.00, '2024-12-15', 8382.00,
   '1758', NULL, NULL, NULL),
  ('D183', 'H-09', 'CORREGIR', '20613101226', 'BBVA', 314, '2025-06-09', 10000.00, '2025-06-09', 10000.00,
   '1966', NULL, NULL, NULL),
  ('D208', 'H-10', 'CORREGIR', '20613101226', 'BBVA', 313, '2026-04-17', 321.00, '2026-04-17', 321.76,
   '2335', 'https://drive.google.com/file/d/1ltvhusds1hT6i1Pl19GaL663fYLARjny/view?usp=drive_link', NULL, NULL),
  ('D209', 'H-10', 'CORREGIR', '20613101226', 'BBVA', 314, '2026-04-17', 7407.00, '2026-04-17', 7407.52,
   '2336', 'https://drive.google.com/file/d/1ltvhusds1hT6i1Pl19GaL663fYLARjny/view?usp=drive_link', NULL, NULL);

-- Aplicaciones que cambian: monto anterior (NULL: nueva) y nuevo (NULL: se revierte).
DROP TEMPORARY TABLE IF EXISTS tmp_l15_aplicacion;
CREATE TEMPORARY TABLE tmp_l15_aplicacion (
  Clave         VARCHAR(10)   NOT NULL COMMENT 'Depósito (tmp_l15_deposito)',
  Correlativo   INT UNSIGNED  NOT NULL COMMENT 'Factura E001 del mismo cliente',
  Hallazgo      VARCHAR(10)   NOT NULL,
  MontoAnterior DECIMAL(18,2) NULL,
  MontoNuevo    DECIMAL(18,2) NULL,
  IdComprobante INT           NULL,
  IdDeposito    INT           NULL,
  IdPago        INT           NULL,
  MontoActual   DECIMAL(18,2) NULL,
  Registro      VARCHAR(100)  NULL COMMENT 'De la factura',
  Crear         TINYINT       NOT NULL DEFAULT 0,
  PRIMARY KEY (Clave, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_aplicacion (Clave, Correlativo, Hallazgo, MontoAnterior, MontoNuevo) VALUES
  ('D336', 39, 'H-11', 2862.97, 2862.63),
  ('D336', 40, 'H-11', 2862.27, 2862.61),
  ('D337', 41, 'H-11', 6845.54, 6845.12),
  ('D337', 42, 'H-11', 6844.70, 6845.12),
  ('D314', 76, 'H-10', 3811.00, 3500.00),
  ('D314', 83, 'H-10', NULL, 311.95),
  ('D296', 83, 'H-10', 901.95, NULL),
  ('D324', 216, 'H-10', 447.00, 447.36),
  ('D274', 245, 'H-10', NULL, 77.00),
  ('D274', 246, 'H-10', 2361.00, 2284.00),
  ('N299', 299, 'H-38', NULL, 5021.00),
  ('D171', 300, 'H-10', NULL, 652.00),
  ('D171', 301, 'H-10', 18305.00, 17653.00),
  ('D208', 313, 'H-10', 321.00, 321.76),
  ('D209', 314, 'H-10', 7407.00, 7407.52),
  ('N324', 324, 'H-38', NULL, 44000.00);

-- H-21: detracciones registradas, por su constancia: depositante y monto depositado anteriores y
-- nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_detraccion;
CREATE TEMPORARY TABLE tmp_l15_detraccion (
  Ruc                CHAR(11)      NOT NULL,
  Correlativo        INT UNSIGNED  NOT NULL,
  Hallazgo           VARCHAR(10)   NOT NULL,
  Constancia         VARCHAR(100)  NOT NULL,
  PorAnterior        VARCHAR(10)   NULL,
  PorNuevo           VARCHAR(10)   NOT NULL,
  DepositadoAnterior DECIMAL(18,2) NOT NULL,
  DepositadoNuevo    DECIMAL(18,2) NOT NULL,
  IdDetraccion       INT           NULL,
  Registro           VARCHAR(100)  NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_detraccion (Ruc, Correlativo, Hallazgo, Constancia, PorAnterior, PorNuevo, DepositadoAnterior, DepositadoNuevo) VALUES
  ('20506559201', 12, 'H-21', '1817C0402438897', 'CLIENTE', 'CLIENTE', 462.00, 461.64),
  ('20608898019', 299, 'H-21', '290448958', NULL, 'PROVEEDOR', 5021.00, 5021.00);

-- Saldo de cada factura del lote según la API: el del diagnóstico y el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_saldo;
CREATE TEMPORARY TABLE tmp_l15_saldo (
  Ruc           CHAR(11)      NOT NULL,
  Correlativo   INT UNSIGNED  NOT NULL,
  SaldoAnterior DECIMAL(18,2) NOT NULL,
  SaldoNuevo    DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_saldo (Ruc, Correlativo, SaldoAnterior, SaldoNuevo) VALUES
  ('20506559201', 12, -0.35, 0.01),
  ('20570763564', 39, -0.36, -0.02),
  ('20570763564', 40, 0.34, 0.00),
  ('20570763564', 41, -0.42, 0.00),
  ('20570763564', 42, 0.42, 0.00),
  ('20477905731', 43, 0.00, 0.00),
  ('20477905731', 44, 0.00, 0.00),
  ('20602039448', 76, -901.00, -590.00),
  ('20602039448', 83, -547.47, -0.47),
  ('20601074240', 216, 1.71, 1.35),
  ('20570763564', 245, 77.00, 0.00),
  ('20570763564', 246, -77.00, 0.00),
  ('20611950161', 262, 300.00, 300.00),
  ('20608898019', 287, 0.00, 0.00),
  ('20608898019', 288, 0.00, 0.00),
  ('20608898019', 299, 0.00, 0.00),
  ('20521694450', 300, 2653.00, 2001.00),
  ('20521694450', 301, -652.00, 0.00),
  ('20613101226', 313, 0.76, 0.00),
  ('20613101226', 314, 0.52, 0.00),
  ('20521694450', 324, 44000.00, 0.00);

-- ----------------------------------------------------------------------------- verificación

-- El archivo es coherente: cada depósito, aplicación, detracción y saldo es de una factura y un
-- cliente del lote, y cada depósito tiene los valores de su acción.
-- (Una tabla temporal no se lee dos veces en una sentencia: una comprobación por tabla.)
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_saldo s WHERE s.Ruc NOT IN (SELECT Ruc FROM tmp_l15_cliente)),
  'Lote 15A: una factura del archivo no es de un cliente del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15_saldo s
                                  WHERE s.Ruc = t.Ruc AND s.Correlativo = t.Correlativo)),
  'Lote 15A: un depósito del archivo no paga una factura del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_aplicacion a
                LEFT JOIN tmp_l15_deposito t ON t.Clave = a.Clave
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15_saldo s
                                  WHERE s.Ruc = t.Ruc AND s.Correlativo = a.Correlativo)),
  'Lote 15A: una aplicación del archivo no es de un depósito y una factura del mismo cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_detraccion d
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15_saldo s
                                  WHERE s.Ruc = d.Ruc AND s.Correlativo = d.Correlativo)),
  'Lote 15A: una detracción del archivo no es de una factura del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito
               WHERE NOT CASE Accion
                       WHEN 'CORREGIR' THEN FechaAnterior IS NOT NULL AND MontoAnterior IS NOT NULL
                                            AND FechaNueva IS NOT NULL AND MontoNuevo IS NOT NULL
                                            AND QuedaEn IS NULL
                       WHEN 'CREAR' THEN FechaAnterior IS NULL AND MontoAnterior IS NULL
                                         AND FechaNueva IS NOT NULL AND MontoNuevo IS NOT NULL
                                         AND OperacionNueva IS NOT NULL AND QuedaEn IS NULL
                       WHEN 'ELIMINAR' THEN FechaAnterior IS NOT NULL AND MontoAnterior IS NOT NULL
                                            AND FechaNueva IS NULL AND MontoNuevo IS NULL
                                            AND OperacionNueva IS NULL AND VoucherNuevo IS NULL
                                            AND ObservacionNueva IS NULL AND QuedaEn IS NOT NULL
                       ELSE FALSE
                     END),
  'Lote 15A: un depósito del archivo no tiene los valores de su acción.');

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_l15_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote040_clientes = (SELECT COUNT(*) FROM tmp_l15_cliente WHERE IdContratante IS NOT NULL);
SET @lote040_esperados = (SELECT COUNT(*) FROM tmp_l15_cliente);
SET @lote040_aplica = @lote040_clientes > 0;
-- Una segunda ejecución encuentra todo con los valores nuevos y no cambia nada.
SET @lote040_aplicada = EXISTS (SELECT 1 FROM sis_correccion_historica WHERE Migracion = '040');

CALL sis_exigir(
  @lote040_clientes IN (0, @lote040_esperados),
  'Lote 15A: falta alguno de los clientes del lote.');

-- 1. Cada factura del lote, por su número y su cliente, con lo que la API usa para su saldo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_factura;
CREATE TEMPORARY TABLE tmp_l15_factura (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)      NOT NULL,
  Correlativo   INT UNSIGNED  NOT NULL,
  IdContratante INT           NOT NULL,
  Registro      VARCHAR(100)  NOT NULL,
  SaldoAnterior DECIMAL(18,2) NOT NULL,
  SaldoNuevo    DECIMAL(18,2) NOT NULL,
  Moneda        CHAR(3)       NULL,
  Total         DECIMAL(18,2) NULL,
  Creditos      DECIMAL(18,2) NULL COMMENT 'NC aplicadas',
  Anulada       TINYINT       NULL,
  Pagado        DECIMAL(18,2) NULL,
  Ajustes       DECIMAL(18,2) NULL COMMENT 'Aprobados: faltantes menos excedentes',
  EstadoDet     VARCHAR(20)   NULL,
  MontoDet      DECIMAL(18,2) NULL,
  Depositada    DECIMAL(18,2) NULL COMMENT 'Lo que descuenta la API si la detracción es del cliente',
  DepositadoPor VARCHAR(10)   NULL COMMENT 'Solo de una detracción registrada',
  Descontada    DECIMAL(18,2) NULL,
  Saldo         DECIMAL(18,2) NULL,
  UNIQUE KEY uq_tmp_l15_factura (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_factura (IdComprobante, Ruc, Correlativo, IdContratante, Registro, SaldoAnterior, SaldoNuevo)
SELECT cp.IdComprobante, s.Ruc, s.Correlativo, k.IdContratante, CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       s.SaldoAnterior, s.SaldoNuevo
  FROM tmp_l15_saldo s
  JOIN tmp_l15_cliente k ON k.Ruc = s.Ruc
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = 'E001' AND cp.Correlativo = s.Correlativo
   AND cp.IdContratante = k.IdContratante;

SET @lote040_facturas = (SELECT COUNT(*) FROM tmp_l15_factura);
SET @lote040_esperadas = (SELECT COUNT(*) FROM tmp_l15_saldo);

CALL sis_exigir(
  NOT @lote040_aplica OR @lote040_facturas = @lote040_esperadas,
  'Lote 15A: una factura del lote no está registrada con su cliente.');

-- Saldo como la API (dominio/cobranza.py): neto = total - NC - detracción a cargo del cliente;
-- sin depositante, la detracción es del cliente salvo que lo cubierto esté más cerca del total.
UPDATE tmp_l15_factura f
  JOIN comprobantespago cp ON cp.IdComprobante = f.IdComprobante
  LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
   SET f.Moneda = cp.Moneda,
       f.Total = cp.Total,
       f.Creditos = (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                      WHERE x.IdComprobanteFactura = f.IdComprobante),
       f.Anulada = EXISTS (SELECT 1 FROM notacredito_referencia x
                             JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                            WHERE x.IdComprobanteFactura = f.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       f.Pagado = (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
                    WHERE pg.IdComprobante = f.IdComprobante),
       f.Ajustes = (SELECT COALESCE(SUM(IF(a.Naturaleza = 'FALTANTE', a.MontoRegularizado, -a.MontoRegularizado)), 0)
                      FROM regularizacionesfactura a
                     WHERE a.IdComprobante = f.IdComprobante AND a.Estado = 'APROBADA'),
       f.EstadoDet = d.Estado,
       f.MontoDet = d.MontoDetraccion,
       f.Depositada = IF(d.Estado = 'REGISTRADA', COALESCE(d.MontoDepositado, d.MontoDetraccion), d.MontoDetraccion),
       f.DepositadoPor = IF(d.Estado = 'REGISTRADA', d.DepositadoPor, NULL);

UPDATE tmp_l15_factura
   SET Descontada = CASE
         WHEN Anulada OR EstadoDet IS NULL OR EstadoDet = 'NO_APLICA' THEN 0
         WHEN DepositadoPor = 'PROVEEDOR' THEN 0
         WHEN DepositadoPor = 'CLIENTE' THEN Depositada
         WHEN Depositada <= 0 THEN 0
         WHEN 2 * (Pagado + Ajustes) > 2 * (Total - Creditos) - Depositada THEN 0
         ELSE Depositada
       END,
       Saldo = IF(Anulada, -(Pagado + Ajustes), Total - Creditos - Descontada - (Pagado + Ajustes));

-- En soles y, si la detracción está por depositar, con su monto (la API no lo estima).
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_factura
               WHERE Moneda <> 'PEN' OR (EstadoDet IN ('PENDIENTE', 'NO_UBICADA') AND MontoDet IS NULL)),
  'Lote 15A: una factura del lote no es en soles o no tiene el monto de su detracción.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_factura WHERE NOT (Saldo <=> SaldoAnterior OR Saldo <=> SaldoNuevo)),
  'Lote 15A: el saldo de una factura del lote no es el del diagnóstico.');

-- 2. Las cuentas de GM: el banco existe; una cuenta ya registrada coincide y no hay otra cuenta
--    de cobro en soles en su banco (la de cada depósito no es ambigua).
UPDATE tmp_l15_cuenta t
  JOIN bancos b ON b.descripcion = t.Banco
   SET t.IdBanco = b.IdBanco;

UPDATE tmp_l15_cuenta t
  JOIN tes_cuenta_empresa c ON c.IdBanco = t.IdBanco AND c.NumeroCuenta = t.NumeroCuenta
   SET t.IdCuenta = c.IdCuentaEmpresa;

CALL sis_exigir(
  NOT @lote040_aplica OR NOT EXISTS (SELECT 1 FROM tmp_l15_cuenta WHERE IdBanco IS NULL),
  'Lote 15A: falta el banco de una cuenta de GM.');

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_cuenta t
                   JOIN tes_cuenta_empresa c ON c.IdCuentaEmpresa = t.IdCuenta
                  WHERE c.Moneda <> t.Moneda OR c.TipoCuenta <> t.TipoCuenta OR NOT (c.CCI <=> t.CCI)
                     OR NOT c.Activa),
  'Lote 15A: una cuenta de GM ya registrada no coincide en moneda, tipo, CCI o estado.');

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_cuenta t
                   JOIN tes_cuenta_empresa c ON c.IdBanco = t.IdBanco AND c.Moneda = t.Moneda
                  WHERE t.TipoCuenta <> 'DETRACCIONES' AND c.TipoCuenta <> 'DETRACCIONES'
                    AND c.NumeroCuenta <> t.NumeroCuenta),
  'Lote 15A: hay otra cuenta de cobro en soles en el banco de una cuenta de GM.');

-- 3. Cada depósito, por su cliente, banco, fecha, monto y una factura que paga (los nuevos, por
--    su fecha, monto y operación si ya se crearon).
UPDATE tmp_l15_deposito t
  JOIN bancos b ON b.descripcion = t.Banco
   SET t.IdBanco = b.IdBanco;

UPDATE tmp_l15_deposito t
   SET t.Encontrados = (
         SELECT COUNT(DISTINCT d.IdDepositoBancario)
           FROM tmp_l15_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.IdBanco = t.IdBanco AND d.Estado = 'VIGENTE'
            AND IF(t.Accion = 'CREAR',
                   d.FechaAbono = t.FechaNueva AND d.MontoTotalDepositado = t.MontoNuevo
                   AND d.NumeroOperacion = t.OperacionNueva,
                   d.FechaAbono IN (t.FechaAnterior, t.FechaNueva)
                   AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo)));

UPDATE tmp_l15_deposito t
   SET t.IdDeposito = (
         SELECT MIN(d.IdDepositoBancario)
           FROM tmp_l15_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.IdBanco = t.IdBanco AND d.Estado = 'VIGENTE'
            AND IF(t.Accion = 'CREAR',
                   d.FechaAbono = t.FechaNueva AND d.MontoTotalDepositado = t.MontoNuevo
                   AND d.NumeroOperacion = t.OperacionNueva,
                   d.FechaAbono IN (t.FechaAnterior, t.FechaNueva)
                   AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo)));

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_deposito
                  WHERE (Accion = 'CORREGIR' AND NOT (Encontrados <=> 1))
                     OR (Accion = 'CREAR' AND Encontrados > 1)
                     OR (Accion = 'ELIMINAR' AND NOT (Encontrados = 1 OR (Encontrados = 0 AND @lote040_aplicada)))),
  'Lote 15A: un depósito no se encontró (o hay más de uno) por su cliente, banco, fecha, monto y factura.');

-- Del depósito que conserva un abono eliminado (una tabla temporal no se lee dos veces en una
-- sentencia).
DROP TEMPORARY TABLE IF EXISTS tmp_l15_deposito_id;
CREATE TEMPORARY TABLE tmp_l15_deposito_id (
  Clave      VARCHAR(10) NOT NULL PRIMARY KEY,
  IdDeposito INT         NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_deposito_id (Clave, IdDeposito)
SELECT Clave, IdDeposito FROM tmp_l15_deposito;

UPDATE tmp_l15_deposito t
  JOIN tmp_l15_deposito_id q ON q.Clave = t.QuedaEn
   SET t.IdQuedaEn = q.IdDeposito;

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_deposito WHERE Accion = 'ELIMINAR' AND IdQuedaEn IS NULL),
  'Lote 15A: falta el depósito que conserva un abono eliminado.');

-- Clave natural de cada depósito en la bitácora: su número y las facturas que paga.
UPDATE tmp_l15_deposito t
   SET t.Registro = CONCAT('deposito ', t.IdDeposito, ' (',
         (SELECT GROUP_CONCAT(CONCAT('01-', cp.Serie, '-', cp.Correlativo) ORDER BY cp.Serie, cp.Correlativo SEPARATOR ', ')
            FROM pagosfactura pg
            JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
           WHERE pg.IdDepositoBancario = t.IdDeposito), ')')
 WHERE t.IdDeposito IS NOT NULL;

-- Operación y observación anteriores vacías (o ya las nuevas); sin conciliar con un EECC
-- importado, y pagando solo facturas del lote.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE (t.OperacionNueva IS NOT NULL AND d.NumeroOperacion IS NOT NULL
                      AND d.NumeroOperacion <> t.OperacionNueva)
                  OR (t.ObservacionNueva IS NOT NULL AND d.Observacion IS NOT NULL
                      AND d.Observacion <> t.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 15A: un depósito ya tiene otro número de operación u otra observación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = t.IdDeposito),
  'Lote 15A: un depósito del lote está conciliado con un estado de cuenta importado.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
               WHERE pg.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15_factura)),
  'Lote 15A: un depósito del lote paga una factura que no es del lote.');

-- El enlace nuevo es el EECC del mes: ya lo tiene otro depósito del mismo banco y mes.
CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                  WHERE t.VoucherNuevo IS NOT NULL
                    AND NOT EXISTS (SELECT 1 FROM depositosbanco d
                                     WHERE d.HipervinculoVoucher = t.VoucherNuevo AND d.IdBanco = t.IdBanco
                                       AND DATE_FORMAT(d.FechaAbono, '%Y-%m') = DATE_FORMAT(t.FechaNueva, '%Y-%m'))),
  'Lote 15A: un enlace nuevo no es el del estado de cuenta del banco y mes de su depósito.');

-- El número de operación no lo tiene otro depósito vigente del mismo banco y fecha.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN depositosbanco d
                  ON d.IdBanco = t.IdBanco AND d.FechaAbono = t.FechaNueva AND d.OperacionVigente = t.OperacionNueva
               WHERE @lote040_aplica AND NOT (d.IdDepositoBancario <=> t.IdDeposito)),
  'Lote 15A: otro depósito del mismo banco y fecha ya tiene el número de operación.');

-- 4. Cada aplicación, con su monto anterior o ya el nuevo.
UPDATE tmp_l15_aplicacion a
  JOIN tmp_l15_deposito t ON t.Clave = a.Clave
  JOIN tmp_l15_factura f ON f.Ruc = t.Ruc AND f.Correlativo = a.Correlativo
   SET a.IdComprobante = f.IdComprobante,
       a.IdDeposito = t.IdDeposito,
       a.Registro = f.Registro;

UPDATE tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
   SET a.IdPago = pg.IdPagoFactura,
       a.MontoActual = pg.MontoAplicado;

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_aplicacion
                  WHERE IdComprobante IS NULL OR NOT (MontoActual <=> MontoAnterior OR MontoActual <=> MontoNuevo)),
  'Lote 15A: una aplicación de pago no tiene su monto anterior ni el nuevo.');

-- 5. Cada detracción, por su constancia, con el depositante y el monto depositado anteriores (o
--    ya los nuevos); el depositado solo cambia por los céntimos de la constancia.
UPDATE tmp_l15_detraccion t
  JOIN tmp_l15_factura f ON f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = f.IdComprobante
   SET t.IdDetraccion = d.IdDetraccion,
       t.Registro = f.Registro;

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_detraccion t
                   LEFT JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
                  WHERE d.IdDetraccion IS NULL OR d.Estado <> 'REGISTRADA' OR d.NumeroConstancia <> t.Constancia
                     OR NOT (d.DepositadoPor <=> t.PorAnterior OR d.DepositadoPor <=> t.PorNuevo)
                     OR NOT (d.MontoDepositado = t.DepositadoAnterior OR d.MontoDepositado = t.DepositadoNuevo)
                     OR ABS(t.DepositadoNuevo - d.MontoDetraccion) >= 1),
  'Lote 15A: una detracción no tiene su constancia, su depositante o su monto depositado anterior.');

-- Huella de lo que no es del lote: al final debe ser la misma. De cada comprobante (total, pagos,
-- NC, ajustes y detracción) y de cada depósito (todo salvo la cuenta, y sus aplicaciones).
DROP TEMPORARY TABLE IF EXISTS tmp_l15_huella_comprobante;
CREATE TEMPORARY TABLE tmp_l15_huella_comprobante (
  IdComprobante INT  NOT NULL PRIMARY KEY,
  Huella        TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_huella_comprobante (IdComprobante, Huella)
SELECT cp.IdComprobante,
       CONCAT_WS('|', cp.Total, cp.Moneda, COALESCE(cp.TipoCambio, ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.MontoAfectado) ORDER BY x.IdComprobanteNC)
                     FROM notacredito_referencia x WHERE x.IdComprobanteFactura = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', d.Estado, COALESCE(d.MontoDetraccion, ''), COALESCE(d.MontoDepositado, ''),
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.NumeroConstancia, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), ''))
  FROM comprobantespago cp
 WHERE cp.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15_factura);

DROP TEMPORARY TABLE IF EXISTS tmp_l15_huella_deposito;
CREATE TEMPORARY TABLE tmp_l15_huella_deposito (
  IdDeposito INT  NOT NULL PRIMARY KEY,
  Huella     TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15_huella_deposito (IdDeposito, Huella)
SELECT d.IdDepositoBancario,
       CONCAT_WS('|', d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.Moneda, COALESCE(d.TipoCambio, ''),
                 COALESCE(d.NumeroOperacion, ''), COALESCE(d.Canal, ''), COALESCE(d.DepositadoPor, ''),
                 COALESCE(d.HipervinculoVoucher, ''), COALESCE(d.Observacion, ''), d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), ''))
  FROM depositosbanco d
 WHERE d.IdDepositoBancario NOT IN (SELECT IdDeposito FROM tmp_l15_deposito WHERE IdDeposito IS NOT NULL);

-- ----------------------------------------------------------------------------- cambios

-- Cada valor que cambia (lo ya aplicado no se repite): la bitácora sale de aquí, y también la
-- auditoría de lo que se actualiza (un evento por registro, solo con los campos que cambian).
DROP TEMPORARY TABLE IF EXISTS tmp_l15_cambio;
CREATE TEMPORARY TABLE tmp_l15_cambio (
  Orden     INT           NOT NULL AUTO_INCREMENT PRIMARY KEY,
  Hallazgo  VARCHAR(10)   NOT NULL,
  Tabla     VARCHAR(64)   NOT NULL,
  Accion    VARCHAR(20)   NOT NULL COMMENT 'De la auditoría',
  Entidad   VARCHAR(50)   NOT NULL COMMENT 'De la auditoría',
  IdEntidad INT           NOT NULL,
  Registro  VARCHAR(100)  NOT NULL,
  Columna   VARCHAR(64)   NOT NULL,
  Clave     VARCHAR(64)   NOT NULL COMMENT 'Nombre del campo en la auditoría de la API',
  Numero    TINYINT       NOT NULL DEFAULT 0 COMMENT 'En la auditoría va como número',
  Anterior  VARCHAR(1000) NULL,
  Nuevo     VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Altas, bajas y aplicaciones, con el formato de la API.
DROP TEMPORARY TABLE IF EXISTS tmp_l15_evento;
CREATE TEMPORARY TABLE tmp_l15_evento (
  Orden     INT         NOT NULL AUTO_INCREMENT PRIMARY KEY,
  Accion    VARCHAR(20) NOT NULL,
  Entidad   VARCHAR(50) NOT NULL,
  IdEntidad INT         NOT NULL,
  Antes     JSON        NULL,
  Despues   JSON        NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------- 1. cuentas (H-09)

UPDATE tmp_l15_cuenta SET Crear = @lote040_aplica AND IdCuenta IS NULL;

INSERT INTO tes_cuenta_empresa (IdBanco, Moneda, TipoCuenta, NumeroCuenta, CCI, Descripcion, Activa)
SELECT IdBanco, Moneda, TipoCuenta, NumeroCuenta, CCI, Descripcion, 1
  FROM tmp_l15_cuenta
 WHERE Crear
 ORDER BY IdBanco;

UPDATE tmp_l15_cuenta t
  JOIN tes_cuenta_empresa c ON c.IdBanco = t.IdBanco AND c.NumeroCuenta = t.NumeroCuenta
   SET t.IdCuenta = c.IdCuentaEmpresa
 WHERE t.Crear;

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT 'H-09', 'tes_cuenta_empresa', 'CREAR', 'cuenta_empresa', t.IdCuenta,
       CONCAT('cuenta ', t.Banco, ' ', t.NumeroCuenta), x.Columna, x.Clave, NULL,
       CASE x.Columna
         WHEN 'TipoCuenta' THEN t.TipoCuenta
         WHEN 'Moneda' THEN t.Moneda
         WHEN 'NumeroCuenta' THEN t.NumeroCuenta
         ELSE t.CCI
       END
  FROM tmp_l15_cuenta t
  CROSS JOIN (SELECT 1 AS N, 'TipoCuenta' AS Columna, 'tipo_cuenta' AS Clave
              UNION ALL SELECT 2, 'Moneda', 'moneda'
              UNION ALL SELECT 3, 'NumeroCuenta', 'numero_cuenta'
              UNION ALL SELECT 4, 'CCI', 'cci') x
 WHERE t.Crear AND NOT (x.Columna = 'CCI' AND t.CCI IS NULL)
 ORDER BY t.IdCuenta, x.N;

-- Como la API al registrar una cuenta (los datos recibidos).
INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'CREAR', 'cuenta_empresa', IdCuenta, NULL,
       JSON_OBJECT('id_banco', IdBanco, 'moneda', Moneda, 'tipo_cuenta', TipoCuenta, 'numero_cuenta', NumeroCuenta,
                   'cci', CCI, 'descripcion', Descripcion)
  FROM tmp_l15_cuenta
 WHERE Crear
 ORDER BY IdCuenta;

-- ----------------------------------------------------------------------------- 2. cuenta de cada depósito (H-09)

-- Cada depósito vigente en soles del BBVA y del BCP sin cuenta queda con la de su banco (salvo el
-- que se elimina). El trigger exige que la cuenta sea del banco y la moneda del depósito.
INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Numero, Anterior, Nuevo)
SELECT 'H-09', 'depositosbanco', 'ACTUALIZAR', 'deposito', d.IdDepositoBancario,
       CONCAT('deposito ', d.IdDepositoBancario, ' (',
         COALESCE((SELECT GROUP_CONCAT(CONCAT('01-', cp.Serie, '-', cp.Correlativo)
                                       ORDER BY cp.Serie, cp.Correlativo SEPARATOR ', ')
                     FROM pagosfactura pg
                     JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
                    WHERE pg.IdDepositoBancario = d.IdDepositoBancario), 'sin aplicar'), ')'),
       'IdCuentaEmpresa', 'id_cuenta_empresa', 1, NULL, CAST(c.IdCuenta AS CHAR)
  FROM depositosbanco d
  JOIN tmp_l15_cuenta c ON c.IdBanco = d.IdBanco AND c.Moneda = d.Moneda AND c.TipoCuenta <> 'DETRACCIONES'
 WHERE @lote040_aplica AND d.IdCuentaEmpresa IS NULL AND d.Estado = 'VIGENTE'
   AND d.IdDepositoBancario NOT IN (SELECT IdDeposito FROM tmp_l15_deposito
                                     WHERE Accion = 'ELIMINAR' AND IdDeposito IS NOT NULL)
 ORDER BY d.IdDepositoBancario;

UPDATE depositosbanco d
  JOIN tmp_l15_cambio x
    ON x.Tabla = 'depositosbanco' AND x.Columna = 'IdCuentaEmpresa' AND x.IdEntidad = d.IdDepositoBancario
   SET d.IdCuentaEmpresa = CAST(x.Nuevo AS UNSIGNED);

-- ----------------------------------------------------------------------------- 3. depósitos que se corrigen (H-07, H-09, H-10, H-34)

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'depositosbanco', 'ACTUALIZAR', 'deposito', v.IdDeposito, v.Registro, v.Columna, v.Clave,
       v.Anterior, v.Nuevo
  FROM (SELECT t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave,
               IF(x.Columna IN ('NumeroOperacion', 'HipervinculoVoucher'), 'H-09', t.Hallazgo) AS Hallazgo,
               CASE x.Columna
                 WHEN 'FechaAbono' THEN DATE_FORMAT(d.FechaAbono, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 'NumeroOperacion' THEN d.NumeroOperacion
                 WHEN 'HipervinculoVoucher' THEN d.HipervinculoVoucher
                 ELSE d.Observacion
               END AS Anterior,
               CASE x.Columna
                 WHEN 'FechaAbono' THEN DATE_FORMAT(t.FechaNueva, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(t.MontoNuevo AS CHAR)
                 WHEN 'NumeroOperacion' THEN COALESCE(t.OperacionNueva, d.NumeroOperacion)
                 WHEN 'HipervinculoVoucher' THEN COALESCE(t.VoucherNuevo, d.HipervinculoVoucher)
                 ELSE COALESCE(t.ObservacionNueva, d.Observacion)
               END AS Nuevo
          FROM tmp_l15_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'FechaAbono' AS Columna, 'fecha_abono' AS Clave
                      UNION ALL SELECT 2, 'MontoTotalDepositado', 'monto_total'
                      UNION ALL SELECT 3, 'NumeroOperacion', 'numero_operacion'
                      UNION ALL SELECT 4, 'HipervinculoVoucher', 'hipervinculo_voucher'
                      UNION ALL SELECT 5, 'Observacion', 'observacion') x
         WHERE t.Accion = 'CORREGIR') v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDeposito, v.N;

-- ----------------------------------------------------------------------------- 4. aplicaciones que bajan o se revierten (H-10, H-11)

-- Primero lo que libera depósito (los triggers impiden aplicar más de lo depositado).
INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'ACTUALIZAR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave,
       CAST(IF(x.N = 1, pg.MontoAplicado, pg.MontoConsumidoDeposito) AS CHAR), CAST(a.MontoNuevo AS CHAR)
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'MontoAplicado' AS Columna, 'monto_aplicado' AS Clave
              UNION ALL SELECT 2, 'MontoConsumidoDeposito', 'monto_consumido') x
 WHERE a.MontoNuevo < pg.MontoAplicado
 ORDER BY a.IdPago, x.N;

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'REVERTIR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave,
       CAST(IF(x.N = 1, pg.IdDepositoBancario, pg.MontoAplicado) AS CHAR), NULL
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'IdDepositoBancario' AS Columna, 'id_deposito' AS Clave
              UNION ALL SELECT 2, 'MontoAplicado', 'monto_aplicado') x
 WHERE a.MontoNuevo IS NULL
 ORDER BY a.IdPago, x.N;

-- Como la API al revertir una aplicación: su foto y el motivo.
INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'REVERTIR', 'aplicacion_pago', a.IdPago,
       JSON_OBJECT('id_deposito', pg.IdDepositoBancario, 'id_comprobante', pg.IdComprobante,
                   'monto_aplicado', CAST(pg.MontoAplicado AS CHAR),
                   'monto_consumido', CAST(pg.MontoConsumidoDeposito AS CHAR),
                   'tipo_cambio_aplicado', CAST(pg.TipoCambioAplicado AS CHAR)),
       JSON_OBJECT('motivo', CONCAT('Migración 040 (H-10): el abono es el del depósito ', t.IdQuedaEn,
                                    '; el depósito ', t.IdDeposito, ' se elimina.'))
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  JOIN tmp_l15_deposito t ON t.Clave = a.Clave
 WHERE a.MontoNuevo IS NULL
 ORDER BY a.IdPago;

-- El trigger iguala el consumo del depósito al monto aplicado (misma moneda).
UPDATE pagosfactura pg
  JOIN tmp_l15_aplicacion a ON a.IdPago = pg.IdPagoFactura
   SET pg.MontoAplicado = a.MontoNuevo
 WHERE a.MontoNuevo < pg.MontoAplicado;

DELETE pg
  FROM pagosfactura pg
  JOIN tmp_l15_aplicacion a ON a.IdPago = pg.IdPagoFactura
 WHERE a.MontoNuevo IS NULL;

-- ----------------------------------------------------------------------------- 5. depósitos: corrección y alta (H-38)

-- El monto solo sube (ningún depósito queda por debajo de lo aplicado); el trigger valida la
-- fecha nueva (no futura).
UPDATE depositosbanco d
  JOIN tmp_l15_deposito t ON t.IdDeposito = d.IdDepositoBancario AND t.Accion = 'CORREGIR'
   SET d.FechaAbono = t.FechaNueva,
       d.MontoTotalDepositado = t.MontoNuevo,
       d.NumeroOperacion = COALESCE(t.OperacionNueva, d.NumeroOperacion),
       d.HipervinculoVoucher = COALESCE(t.VoucherNuevo, d.HipervinculoVoucher),
       d.Observacion = COALESCE(t.ObservacionNueva, d.Observacion);

-- Los nuevos, con la cuenta de su banco (sin canal ni depositante, como los históricos).
UPDATE tmp_l15_deposito t
   SET t.Crear = 1
 WHERE @lote040_aplica AND t.Accion = 'CREAR' AND t.IdDeposito IS NULL
   AND EXISTS (SELECT 1 FROM tmp_l15_factura f WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo);

INSERT INTO depositosbanco
  (IdBanco, IdCuentaEmpresa, FechaAbono, MontoTotalDepositado, Moneda, NumeroOperacion, HipervinculoVoucher,
   Observacion, Estado, RegistradoEn)
SELECT t.IdBanco, c.IdCuenta, t.FechaNueva, t.MontoNuevo, c.Moneda, t.OperacionNueva, t.VoucherNuevo,
       t.ObservacionNueva, 'VIGENTE', UTC_TIMESTAMP(6)
  FROM tmp_l15_deposito t
  JOIN tmp_l15_cuenta c ON c.IdBanco = t.IdBanco AND c.TipoCuenta <> 'DETRACCIONES'
 WHERE t.Crear
 ORDER BY t.FechaNueva, t.Clave;

UPDATE tmp_l15_deposito t
  JOIN depositosbanco d
    ON d.IdBanco = t.IdBanco AND d.FechaAbono = t.FechaNueva AND d.OperacionVigente = t.OperacionNueva
  JOIN tmp_l15_factura f ON f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo
   SET t.IdDeposito = d.IdDepositoBancario,
       t.Registro = CONCAT('deposito ', d.IdDepositoBancario, ' (', f.Registro, ')')
 WHERE t.Crear;

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'depositosbanco', 'CREAR', 'deposito', v.IdDeposito, v.Registro, v.Columna, v.Clave, NULL, v.Nuevo
  FROM (SELECT t.Hallazgo, t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave,
               CASE x.Columna
                 WHEN 'IdBanco' THEN CAST(d.IdBanco AS CHAR)
                 WHEN 'IdCuentaEmpresa' THEN CAST(d.IdCuentaEmpresa AS CHAR)
                 WHEN 'FechaAbono' THEN DATE_FORMAT(d.FechaAbono, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 'NumeroOperacion' THEN d.NumeroOperacion
                 WHEN 'HipervinculoVoucher' THEN d.HipervinculoVoucher
                 ELSE d.Observacion
               END AS Nuevo
          FROM tmp_l15_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'IdBanco' AS Columna, 'id_banco' AS Clave
                      UNION ALL SELECT 2, 'IdCuentaEmpresa', 'id_cuenta_empresa'
                      UNION ALL SELECT 3, 'FechaAbono', 'fecha_abono'
                      UNION ALL SELECT 4, 'MontoTotalDepositado', 'monto_total'
                      UNION ALL SELECT 5, 'NumeroOperacion', 'numero_operacion'
                      UNION ALL SELECT 6, 'HipervinculoVoucher', 'hipervinculo_voucher'
                      UNION ALL SELECT 7, 'Observacion', 'observacion') x
         WHERE t.Crear) v
 WHERE v.Nuevo IS NOT NULL
 ORDER BY v.IdDeposito, v.N;

-- Como la API al registrar un depósito: su foto.
INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'CREAR', 'deposito', d.IdDepositoBancario, NULL,
       JSON_OBJECT('id_cuenta_empresa', d.IdCuentaEmpresa, 'id_banco', d.IdBanco, 'moneda', d.Moneda,
                   'fecha_abono', DATE_FORMAT(d.FechaAbono, '%Y-%m-%d'),
                   'monto_total', CAST(d.MontoTotalDepositado AS CHAR), 'numero_operacion', d.NumeroOperacion,
                   'canal', d.Canal, 'depositado_por', d.DepositadoPor,
                   'hipervinculo_voucher', d.HipervinculoVoucher, 'tipo_cambio', CAST(d.TipoCambio AS CHAR),
                   'observacion', d.Observacion, 'estado', d.Estado)
  FROM tmp_l15_deposito t
  JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
 WHERE t.Crear
 ORDER BY d.IdDepositoBancario;

-- ----------------------------------------------------------------------------- 6. aplicaciones que suben o se crean (H-10, H-11, H-38)

UPDATE tmp_l15_aplicacion a
  JOIN tmp_l15_deposito t ON t.Clave = a.Clave
   SET a.IdDeposito = t.IdDeposito
 WHERE a.IdDeposito IS NULL;

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'ACTUALIZAR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave,
       CAST(IF(x.N = 1, pg.MontoAplicado, pg.MontoConsumidoDeposito) AS CHAR), CAST(a.MontoNuevo AS CHAR)
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'MontoAplicado' AS Columna, 'monto_aplicado' AS Clave
              UNION ALL SELECT 2, 'MontoConsumidoDeposito', 'monto_consumido') x
 WHERE a.MontoNuevo > pg.MontoAplicado
 ORDER BY a.IdPago, x.N;

UPDATE pagosfactura pg
  JOIN tmp_l15_aplicacion a ON a.IdPago = pg.IdPagoFactura
   SET pg.MontoAplicado = a.MontoNuevo
 WHERE a.MontoNuevo > pg.MontoAplicado;

-- Las nuevas: el trigger exige factura, depósito vigente y monto disponible.
UPDATE tmp_l15_aplicacion a
   SET a.Crear = 1
 WHERE @lote040_aplica AND a.IdPago IS NULL AND a.MontoAnterior IS NULL AND a.MontoNuevo IS NOT NULL
   AND a.IdDeposito IS NOT NULL AND a.IdComprobante IS NOT NULL;

INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado, AplicadoEn)
SELECT IdDeposito, IdComprobante, MontoNuevo, UTC_TIMESTAMP(6)
  FROM tmp_l15_aplicacion
 WHERE Crear
 ORDER BY IdDeposito, IdComprobante;

UPDATE tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
   SET a.IdPago = pg.IdPagoFactura
 WHERE a.Crear;

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'APLICAR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave, NULL,
       CAST(IF(x.N = 1, pg.IdDepositoBancario, pg.MontoAplicado) AS CHAR)
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'IdDepositoBancario' AS Columna, 'id_deposito' AS Clave
              UNION ALL SELECT 2, 'MontoAplicado', 'monto_aplicado') x
 WHERE a.Crear
 ORDER BY a.IdPago, x.N;

-- Como la API al aplicar un depósito: la foto de la aplicación.
INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'APLICAR', 'aplicacion_pago', pg.IdPagoFactura, NULL,
       JSON_OBJECT('id_deposito', pg.IdDepositoBancario, 'id_comprobante', pg.IdComprobante,
                   'monto_aplicado', CAST(pg.MontoAplicado AS CHAR),
                   'monto_consumido', CAST(pg.MontoConsumidoDeposito AS CHAR),
                   'tipo_cambio_aplicado', CAST(pg.TipoCambioAplicado AS CHAR))
  FROM tmp_l15_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
 WHERE a.Crear
 ORDER BY pg.IdPagoFactura;

-- ----------------------------------------------------------------------------- 7. depósito que se elimina (H-10)

-- Registro duplicado de un abono que conserva otro depósito: ya sin aplicaciones, se borra (no
-- se anula: no hubo tal operación en el banco). La bitácora guarda todos sus valores.
INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'depositosbanco', 'ELIMINAR', 'deposito', v.IdDeposito, v.Registro, v.Columna, v.Clave,
       v.Anterior, NULL
  FROM (SELECT t.Hallazgo, t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave,
               CASE x.Columna
                 WHEN 'IdBanco' THEN CAST(d.IdBanco AS CHAR)
                 WHEN 'IdCuentaEmpresa' THEN CAST(d.IdCuentaEmpresa AS CHAR)
                 WHEN 'FechaAbono' THEN DATE_FORMAT(d.FechaAbono, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 'Moneda' THEN d.Moneda
                 WHEN 'NumeroOperacion' THEN d.NumeroOperacion
                 WHEN 'Canal' THEN d.Canal
                 WHEN 'DepositadoPor' THEN d.DepositadoPor
                 WHEN 'HipervinculoVoucher' THEN d.HipervinculoVoucher
                 WHEN 'Observacion' THEN d.Observacion
                 ELSE d.Estado
               END AS Anterior
          FROM tmp_l15_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'IdBanco' AS Columna, 'id_banco' AS Clave
                      UNION ALL SELECT 2, 'IdCuentaEmpresa', 'id_cuenta_empresa'
                      UNION ALL SELECT 3, 'FechaAbono', 'fecha_abono'
                      UNION ALL SELECT 4, 'MontoTotalDepositado', 'monto_total'
                      UNION ALL SELECT 5, 'Moneda', 'moneda'
                      UNION ALL SELECT 6, 'NumeroOperacion', 'numero_operacion'
                      UNION ALL SELECT 7, 'Canal', 'canal'
                      UNION ALL SELECT 8, 'DepositadoPor', 'depositado_por'
                      UNION ALL SELECT 9, 'HipervinculoVoucher', 'hipervinculo_voucher'
                      UNION ALL SELECT 10, 'Observacion', 'observacion'
                      UNION ALL SELECT 11, 'Estado', 'estado') x
         WHERE t.Accion = 'ELIMINAR') v
 WHERE v.Anterior IS NOT NULL
 ORDER BY v.IdDeposito, v.N;

INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'ELIMINAR', 'deposito', d.IdDepositoBancario,
       JSON_OBJECT('id_cuenta_empresa', d.IdCuentaEmpresa, 'id_banco', d.IdBanco, 'moneda', d.Moneda,
                   'fecha_abono', DATE_FORMAT(d.FechaAbono, '%Y-%m-%d'),
                   'monto_total', CAST(d.MontoTotalDepositado AS CHAR), 'numero_operacion', d.NumeroOperacion,
                   'canal', d.Canal, 'depositado_por', d.DepositadoPor,
                   'hipervinculo_voucher', d.HipervinculoVoucher, 'tipo_cambio', CAST(d.TipoCambio AS CHAR),
                   'observacion', d.Observacion, 'estado', d.Estado),
       JSON_OBJECT('motivo', CONCAT('Migración 040 (H-10): registro duplicado del abono del ',
                                    DATE_FORMAT(d.FechaAbono, '%d/%m/%Y'), ', que es el del depósito ',
                                    t.IdQuedaEn, '.'))
  FROM tmp_l15_deposito t
  JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
 WHERE t.Accion = 'ELIMINAR'
 ORDER BY d.IdDepositoBancario;

DELETE d
  FROM depositosbanco d
  JOIN tmp_l15_deposito t ON t.IdDeposito = d.IdDepositoBancario
 WHERE t.Accion = 'ELIMINAR';

-- ----------------------------------------------------------------------------- 8. detracciones (H-21)

INSERT INTO tmp_l15_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'detracciones', 'ACTUALIZAR', 'detraccion', v.IdDetraccion, v.Registro, v.Columna, v.Clave,
       v.Anterior, v.Nuevo
  FROM (SELECT t.Hallazgo, t.IdDetraccion, t.Registro, x.N, x.Columna, x.Clave,
               IF(x.N = 1, d.DepositadoPor, CAST(d.MontoDepositado AS CHAR)) AS Anterior,
               IF(x.N = 1, t.PorNuevo, CAST(t.DepositadoNuevo AS CHAR)) AS Nuevo
          FROM tmp_l15_detraccion t
          JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
          CROSS JOIN (SELECT 1 AS N, 'DepositadoPor' AS Columna, 'depositado_por' AS Clave
                      UNION ALL SELECT 2, 'MontoDepositado', 'monto_depositado') x) v
 WHERE NOT (v.Anterior <=> v.Nuevo)
 ORDER BY v.IdDetraccion, v.N;

UPDATE detracciones d
  JOIN tmp_l15_detraccion t ON t.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = t.PorNuevo,
       d.MontoDepositado = t.DepositadoNuevo
 WHERE NOT (d.DepositadoPor <=> t.PorNuevo) OR d.MontoDepositado <> t.DepositadoNuevo;

-- ----------------------------------------------------------------------------- comprobación final

-- Los saldos nuevos, como los calcula la API.
UPDATE tmp_l15_factura f
  JOIN comprobantespago cp ON cp.IdComprobante = f.IdComprobante
  LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
   SET f.Moneda = cp.Moneda,
       f.Total = cp.Total,
       f.Creditos = (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                      WHERE x.IdComprobanteFactura = f.IdComprobante),
       f.Anulada = EXISTS (SELECT 1 FROM notacredito_referencia x
                             JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                            WHERE x.IdComprobanteFactura = f.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       f.Pagado = (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
                    WHERE pg.IdComprobante = f.IdComprobante),
       f.Ajustes = (SELECT COALESCE(SUM(IF(a.Naturaleza = 'FALTANTE', a.MontoRegularizado, -a.MontoRegularizado)), 0)
                      FROM regularizacionesfactura a
                     WHERE a.IdComprobante = f.IdComprobante AND a.Estado = 'APROBADA'),
       f.EstadoDet = d.Estado,
       f.MontoDet = d.MontoDetraccion,
       f.Depositada = IF(d.Estado = 'REGISTRADA', COALESCE(d.MontoDepositado, d.MontoDetraccion), d.MontoDetraccion),
       f.DepositadoPor = IF(d.Estado = 'REGISTRADA', d.DepositadoPor, NULL);

UPDATE tmp_l15_factura
   SET Descontada = CASE
         WHEN Anulada OR EstadoDet IS NULL OR EstadoDet = 'NO_APLICA' THEN 0
         WHEN DepositadoPor = 'PROVEEDOR' THEN 0
         WHEN DepositadoPor = 'CLIENTE' THEN Depositada
         WHEN Depositada <= 0 THEN 0
         WHEN 2 * (Pagado + Ajustes) > 2 * (Total - Creditos) - Depositada THEN 0
         ELSE Depositada
       END,
       Saldo = IF(Anulada, -(Pagado + Ajustes), Total - Creditos - Descontada - (Pagado + Ajustes));

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_factura WHERE NOT (Saldo <=> SaldoNuevo)),
  'Lote 15A: una factura del lote no quedó con su saldo nuevo.');

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                   LEFT JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
                  WHERE t.Accion <> 'ELIMINAR'
                    AND (d.IdDepositoBancario IS NULL OR d.FechaAbono <> t.FechaNueva
                         OR d.MontoTotalDepositado <> t.MontoNuevo OR d.IdCuentaEmpresa IS NULL
                         OR (t.OperacionNueva IS NOT NULL AND NOT (d.NumeroOperacion <=> t.OperacionNueva))
                         OR (t.VoucherNuevo IS NOT NULL AND NOT (d.HipervinculoVoucher <=> t.VoucherNuevo))
                         OR (t.ObservacionNueva IS NOT NULL
                             AND NOT (d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin)))),
  'Lote 15A: un depósito no quedó con su fecha, monto, operación, enlace, observación o cuenta.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE t.Accion = 'ELIMINAR'),
  'Lote 15A: no se eliminó un depósito duplicado.');

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_aplicacion a
                   LEFT JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
                  WHERE NOT (pg.MontoAplicado <=> a.MontoNuevo)),
  'Lote 15A: una aplicación de pago no quedó con su monto nuevo.');

-- Cada depósito del lote queda aplicado por completo y solo a facturas de su cliente.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE d.MontoTotalDepositado <> (SELECT COALESCE(SUM(pg.MontoConsumidoDeposito), 0)
                                                  FROM pagosfactura pg
                                                 WHERE pg.IdDepositoBancario = d.IdDepositoBancario)),
  'Lote 15A: un depósito del lote no quedó aplicado por completo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15_deposito t
                JOIN tmp_l15_cliente k ON k.Ruc = t.Ruc
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
                JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
               WHERE NOT (cp.IdContratante <=> k.IdContratante)),
  'Lote 15A: un depósito del lote paga una factura de otro cliente.');

CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15_detraccion t
                   JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
                  WHERE NOT (d.DepositadoPor <=> t.PorNuevo) OR d.MontoDepositado <> t.DepositadoNuevo),
  'Lote 15A: una detracción no quedó con su depositante o su monto depositado.');

-- Ningún depósito vigente en soles del BBVA ni del BCP queda sin cuenta de destino.
CALL sis_exigir(
  NOT @lote040_aplica
  OR NOT EXISTS (SELECT 1 FROM depositosbanco d
                   JOIN tmp_l15_cuenta c ON c.IdBanco = d.IdBanco AND c.Moneda = d.Moneda AND c.TipoCuenta <> 'DETRACCIONES'
                  WHERE d.Estado = 'VIGENTE' AND d.IdCuentaEmpresa IS NULL),
  'Lote 15A: un depósito en soles del BBVA o del BCP quedó sin cuenta de destino.');

-- Lo que no es del lote no cambia (salvo la cuenta de destino de los depósitos).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15_huella_comprobante h
      LEFT JOIN comprobantespago cp ON cp.IdComprobante = h.IdComprobante
     WHERE NOT (h.Huella <=> CONCAT_WS('|', cp.Total, cp.Moneda, COALESCE(cp.TipoCambio, ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.MontoAfectado) ORDER BY x.IdComprobanteNC)
                     FROM notacredito_referencia x WHERE x.IdComprobanteFactura = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', d.Estado, COALESCE(d.MontoDetraccion, ''), COALESCE(d.MontoDepositado, ''),
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.NumeroConstancia, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), '')))),
  'Lote 15A: cambió el total, un pago, una NC, un ajuste o la detracción de un comprobante ajeno al lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15_huella_deposito h
      LEFT JOIN depositosbanco d ON d.IdDepositoBancario = h.IdDeposito
     WHERE NOT (h.Huella <=> CONCAT_WS('|', d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.Moneda,
                 COALESCE(d.TipoCambio, ''), COALESCE(d.NumeroOperacion, ''), COALESCE(d.Canal, ''),
                 COALESCE(d.DepositadoPor, ''), COALESCE(d.HipervinculoVoucher, ''), COALESCE(d.Observacion, ''),
                 d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), '')))),
  'Lote 15A: cambió un depósito ajeno al lote o una de sus aplicaciones.');

-- ----------------------------------------------------------------------------- bitácora y auditoría

-- Solo si todo lo anterior se cumplió.

-- Mismo formato que la API al actualizar un depósito, una aplicación o una detracción: un evento
-- por registro, solo con los campos que cambian.
INSERT INTO tmp_l15_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'ACTUALIZAR', Entidad, IdEntidad,
       JSON_OBJECTAGG(Clave, IF(Numero, CAST(Anterior AS JSON), CAST(JSON_QUOTE(Anterior) AS JSON))),
       JSON_OBJECTAGG(Clave, IF(Numero, CAST(Nuevo AS JSON), CAST(JSON_QUOTE(Nuevo) AS JSON)))
  FROM tmp_l15_cambio
 WHERE Accion = 'ACTUALIZAR'
 GROUP BY Entidad, IdEntidad
 ORDER BY MIN(Orden);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '040', Hallazgo, Tabla, Registro, Columna, Anterior, Nuevo
  FROM tmp_l15_cambio
 ORDER BY Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_040', Accion, Entidad, CAST(IdEntidad AS CHAR), Antes, Despues, 'migracion-040'
  FROM tmp_l15_evento
 ORDER BY Orden;

DROP TEMPORARY TABLE tmp_l15_evento;
DROP TEMPORARY TABLE tmp_l15_cambio;
DROP TEMPORARY TABLE tmp_l15_huella_deposito;
DROP TEMPORARY TABLE tmp_l15_huella_comprobante;
DROP TEMPORARY TABLE tmp_l15_deposito_id;
DROP TEMPORARY TABLE tmp_l15_factura;
DROP TEMPORARY TABLE tmp_l15_saldo;
DROP TEMPORARY TABLE tmp_l15_detraccion;
DROP TEMPORARY TABLE tmp_l15_aplicacion;
DROP TEMPORARY TABLE tmp_l15_deposito;
DROP TEMPORARY TABLE tmp_l15_cuenta;
DROP TEMPORARY TABLE tmp_l15_cliente;

COMMIT;
