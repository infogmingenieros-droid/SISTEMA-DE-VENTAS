-- =============================================================================
-- 042_lote15c_vouchers_y_centimos.sql
-- -----------------------------------------------------------------------------
-- Objetivo : lote 15C, cierre de los datos de los depósitos que Eleazar verificó el 2026-12-22
--            en los estados de cuenta (EECC) del BCP y del BBVA de Google Drive.
--   1. H-10: 11 depósitos con los céntimos truncados (p. ej. S/ 1,192.00 es S/ 1,192.81). Sube el
--      monto del depósito y el de su única aplicación, y recibe su operación, canal y voucher.
--   2. H-09: operación, canal y enlace al voucher de otros 22 depósitos sin voucher (sin efecto en
--      los saldos). El #300 queda sin operación: el EECC no permite leerla con certeza (271604 o
--      271684). En los depósitos 196, 364 y 365 se quita de la observación la nota «Sin voucher»
--      de la migración 041.
--   Canal, con los valores del catálogo (chk_depositosbanco_canal): las transferencias del EECC
--   (TLC Telecrédito, BIE, BPI, TRANSF.BCO.CONTINENTAL) son TRANSFERENCIA; los depósitos en
--   efectivo en ventanilla (ENTR.EFEC., DEP PB 011, vouchers de ventanilla) son DEPOSITO_VENTANILLA.
--   EFECTIVO no se usa: exige saber quién depositó.
--   Voucher: el enlace de Drive al EECC del mes (o al archivo de vouchers de CARE del 05/08/2019),
--   con el mismo formato que los demás depósitos (…/view?usp=drive_link).
--   Saldos que cambian (S/ -5.08 en total): E001-14 (0.81 a 0.00), E001-20 (0.94 a 0.00), E001-60
--   (0.63 a 0.04), E001-65 (1.40 a 0.49), E001-70 (0.10 a 0.00), E001-84 (0.52 a 0.10), E001-86
--   (-0.02 a -0.20), E001-216 (1.35 a 1.00), E001-255 (0.37 a 0.00), E001-256 (0.40 a 0.00) y
--   E001-303 (0.01 a 0.00).
--   Sin cambios (lista de cierre, docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md): SIGT (ajuste 1,
--   depósitos 281 y 329, depositante de E001-34 y E001-48), CARE (depósitos 287, 311 y 312,
--   operación 313), los abonos «YCA» y las tolerancias que requieren un ajuste contable. El #317
--   ya tiene su enlace completo (EECC del BBVA de julio de 2019) y no cambia.
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 17 o ninguno); cada factura con su
-- cliente, en soles y con el saldo del diagnóstico (o ya el nuevo); cada depósito por su cliente,
-- banco, fecha, monto y una factura que paga, con la cuenta de su banco, sin conciliar con un EECC
-- importado y pagando solo facturas del lote; que la operación, el canal y el voucher anteriores
-- estén vacíos (o ya sean los nuevos) y la observación sea la anterior (o ya la nueva); que el
-- número de operación no lo tenga otro depósito del mismo banco y fecha, y que un depósito cuyo
-- monto sube tenga una sola aplicación, a su factura y por su monto. Al final exige los saldos
-- nuevos, cada depósito con sus valores y aplicado por completo, y que nada más cambie. Si algo no
-- coincide, se detiene sin cambios. Sin los clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_042», visible en la página de Auditoría), con el formato de la API:
-- ACTUALIZAR depósito y aplicación.
-- Fecha    : 2026-12-22
-- Reversión: según la bitácora (Migracion = '042'): en cada depósito, restaurar el monto, la
--            operación, el canal, el voucher y la observación; en cada aplicación, el monto.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Clientes del lote, por RUC.
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_cliente;
CREATE TEMPORARY TABLE tmp_l15c_cliente (
  Ruc           CHAR(11)     NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(100) NOT NULL COMMENT 'Solo para leer el archivo',
  IdContratante INT          NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_cliente (Ruc, Cliente) VALUES
  ('20101064191', 'CESEL S.A.'),
  ('20294921312', 'SIGT S.A. INGENIEROS CONSULTORES'),
  ('20425123115', 'OBRASCON HUARTE LAIN S.A.'),
  ('20477905731', 'NAYLAMP INGENIEROS S.A.C.'),
  ('20507667300', 'CROVISA S.A.C.'),
  ('20521694450', 'INGENIERIA SONDEOS Y EXPLORACIONES'),
  ('20543616967', 'FC INGENIERIA Y SERVICIOS AMBIENTALES'),
  ('20546233481', 'EPCM CONSULTING SAC'),
  ('20570763564', 'ECOCEL SOLUCIONES AMBIENTALES'),
  ('20574718326', 'CARE PERU'),
  ('20601074240', 'HARIUS CONSULTING ENGINEERS'),
  ('20602039448', 'CONSORCIO EPCM-GEOCONSULT'),
  ('20602039723', 'CONSORCIO GEOCONSULT-PM PERU'),
  ('20604407355', 'PERKGANA PERU'),
  ('20605135537', 'CONSORCIO PUENTES PIURA'),
  ('20610271571', 'ESPARTANAS EN LA INGENIERIA'),
  ('20611950161', 'CONSORCIO VIAL ENVIRONMENTAL');

-- Depósitos del lote. Clave: D y el número del depósito en el diagnóstico. Se identifican por su
-- cliente, banco, fecha, monto (anterior o nuevo) y una factura que pagan. El monto solo sube, y
-- solo en céntimos (H-10); operación y canal nuevos (NULL: sin cambio); voucher: el id del archivo
-- en Drive; observación anterior y nueva (nueva NULL: sin cambio). Todo lo demás es H-09.
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_deposito;
CREATE TEMPORARY TABLE tmp_l15c_deposito (
  Clave               VARCHAR(10)   NOT NULL PRIMARY KEY,
  Ruc                 CHAR(11)      NOT NULL,
  Correlativo         INT UNSIGNED  NOT NULL COMMENT 'Factura E001 que paga',
  Banco               VARCHAR(50)   NOT NULL,
  Fecha               DATE          NOT NULL,
  MontoAnterior       DECIMAL(18,2) NOT NULL,
  MontoNuevo          DECIMAL(18,2) NOT NULL,
  OperacionNueva      VARCHAR(100)  NULL,
  CanalNuevo          VARCHAR(20)   NULL,
  Archivo             VARCHAR(100)  NOT NULL COMMENT 'Solo para leer el archivo',
  IdArchivo           VARCHAR(100)  NOT NULL COMMENT 'Id del archivo en Google Drive',
  ObservacionAnterior VARCHAR(500)  NULL,
  ObservacionNueva    VARCHAR(500)  NULL,
  VoucherNuevo        VARCHAR(1000) NULL,
  IdBanco             INT           NULL,
  Encontrados         INT           NULL,
  IdDeposito          INT           NULL,
  Registro            VARCHAR(100)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_deposito (Clave, Ruc, Correlativo, Banco, Fecha, MontoAnterior, MontoNuevo, OperacionNueva,
   CanalNuevo, Archivo, IdArchivo, ObservacionAnterior, ObservacionNueva) VALUES
  ('D192', '20546233481', 20, 'BCP', '2018-05-09', 3000.00, 3000.00, '001963', 'TRANSFERENCIA',
   '05. EECC MAY.pdf', '1PV_BOrA3drW0DrqTjBdfXnehlhspirE7', NULL, NULL),
  ('D300', '20294921312', 34, 'BCP', '2018-08-10', 10000.00, 10000.00, NULL, 'DEPOSITO_VENTANILLA',
   '08. EECC AGO.pdf', '1iWWaNVGcs7-JpDs6LmBengefqz6ptV0x', NULL,
   'Glosa del EECC: ENTR.EFEC. (ventanilla). Número de operación ilegible en el EECC (271604 o 271684): no se registra.'),
  ('D299', '20294921312', 34, 'BCP', '2018-08-17', 5000.00, 5000.00, '728312', 'DEPOSITO_VENTANILLA',
   '08. EECC AGO.pdf', '1iWWaNVGcs7-JpDs6LmBengefqz6ptV0x', NULL, NULL),
  ('D304', '20294921312', 35, 'BBVA', '2018-08-24', 10000.00, 10000.00, '13', 'TRANSFERENCIA',
   '8.EECC BBVA AGO_apertura.pdf', '1nldFGxCLnuQ9bO3f1D4itGStHVZqLXjM', NULL, NULL),
  ('D302', '20294921312', 35, 'BBVA', '2018-10-01', 5000.00, 5000.00, '79', 'TRANSFERENCIA',
   '10.EECC BBVA OCT.pdf', '1vKY-Qtaq1RLSIHVAdyx81wRSpVvc-t9I', NULL, NULL),
  ('D306', '20294921312', 47, 'BBVA', '2019-01-08', 20000.00, 20000.00, '147', 'TRANSFERENCIA',
   '01.BBVA ENE19.pdf', '14Y5WWUtoxMdSUYlrxuA-5koLnTXTFB98', NULL, NULL),
  ('D191', '20602039723', 14, 'BCP', '2019-01-18', 1192.00, 1192.81, '000870', 'TRANSFERENCIA',
   '01.EECC BCP ENE19.pdf', '14NfbW-l36vpgri6EiBY7QUrSmmDutBdX', NULL, NULL),
  ('D307', '20602039723', 60, 'BBVA', '2019-01-23', 2265.00, 2265.59, '183', 'TRANSFERENCIA',
   '01.BBVA ENE19.pdf', '14Y5WWUtoxMdSUYlrxuA-5koLnTXTFB98', NULL, NULL),
  ('D309', '20101064191', 65, 'BCP', '2019-03-19', 26390.00, 26390.91, '009619', 'TRANSFERENCIA',
   '03.EECC_BCP_MAR19.pdf', '1JgWWQd_m0AZb7SpS-RxbQL_P6mTHuwQx', NULL, NULL),
  ('D194', '20477905731', 70, 'BCP', '2019-06-10', 7519.00, 7519.10, '063428', 'TRANSFERENCIA',
   '06.EECC.BCP_JUNIO19.pdf', '1wpXHddUK4-eDwB4x3vO90LgYLpqEKSx9', NULL, NULL),
  ('D313', '20602039448', 73, 'BBVA', '2019-06-14', 10700.00, 10700.00, '348', 'TRANSFERENCIA',
   '06. BBVA JUN19.pdf', '11d3zns5Rkn82e1MIIwlyp7qjm4eDniIg', NULL, NULL),
  ('D318', '20574718326', 77, 'BBVA', '2019-06-27', 2264.00, 2264.00, '371', 'DEPOSITO_VENTANILLA',
   'ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf', '11obam5a4itKG_1n3pxr7_QgiKyaJ2YWE', NULL, NULL),
  ('D364', '20507667300', 81, 'BBVA', '2019-07-05', 3577.69, 3577.69, '399', 'TRANSFERENCIA',
   '07. BBVA JUL19.pdf', '1daseDSTv0ccW08LspKGtUi2VocDCveIY',
   'Glosa del EECC: R20507667300CROVISA SAC (banca por internet). Sin voucher: no hay enlace al EECC del BBVA de julio de 2019.',
   'Glosa del EECC: R20507667300CROVISA SAC (banca por internet).'),
  ('D316', '20574718326', 77, 'BBVA', '2019-07-13', 10000.00, 10000.00, '413', 'DEPOSITO_VENTANILLA',
   'ENVIO_ROSSMARY_VOUCHERS_05.08.19.pdf', '11obam5a4itKG_1n3pxr7_QgiKyaJ2YWE', NULL, NULL),
  ('D193', '20546233481', 20, 'BBVA', '2019-08-01', 733.00, 733.94, '439', 'TRANSFERENCIA',
   '08.BBVA-AGO19.pdf', '1Zf5dgczvxtupagHdBOyhJD7_fJ2tUHGD', NULL, NULL),
  ('D320', '20101064191', 84, 'BCP', '2019-10-30', 19975.00, 19975.42, '035561', 'TRANSFERENCIA',
   '10.EECC BCP OCT19.pdf', '1VNzaopQQHnkOa7pNbmeRK3vb7SfBwxUZ', NULL, NULL),
  ('D321', '20101064191', 86, 'BCP', '2020-01-17', 18535.00, 18535.18, '094100', 'TRANSFERENCIA',
   '1.BCP_EECC_ENE20.pdf', '1-xuUUatuKBcLZ1XffS045JXD6QYEg5e3', NULL, NULL),
  ('D196', '20605135537', 116, 'BBVA', '2020-09-21', 13525.12, 13525.12, '815', 'DEPOSITO_VENTANILLA',
   '9.BBVA EECC SET.pdf', '11UxjgGkVv0lf6Wzr48NoyFCMqXFyFywJ',
   'Glosa del EECC: DEP PB 011 N.00000029 DISP 00. Sin voucher: no hay enlace al EECC del BBVA de setiembre de 2020.',
   'Glosa del EECC: DEP PB 011 N.00000029 DISP 00.'),
  ('D339', '20604407355', 145, 'BCP', '2020-12-14', 400.00, 400.00, '855611', 'TRANSFERENCIA',
   '12,BCP_EECC_DIC20.pdf', '1LIUTdFSnyhq-jKtjC5gkTtARlF_Spc71', NULL, NULL),
  ('D365', '20101064191', 144, 'BCP', '2021-03-29', 5000.00, 5000.00, '070010', 'TRANSFERENCIA',
   '03.EECC_BCP_MARZO.pdf', '1IXtHxMYFT5SNnbMjFcSNeCEul9lymwkK',
   'Glosa del EECC: CESEL S.A., referencia 1-00000144 (TNP0JD, 16:48). Sin voucher: no hay enlace al EECC del BCP de marzo de 2021.',
   'Glosa del EECC: CESEL S.A., referencia 1-00000144 (TNP0JD, 16:48), TLC.'),
  ('D198', '20543616967', 189, 'BBVA', '2022-02-14', 10529.38, 10529.38, '1061', 'TRANSFERENCIA',
   '2.BBVA_EECC_FEB22.pdf', '10Qjl6-MCkNyzxb9vKPyLjDEmvnUlblNJ', NULL, NULL),
  ('D8', '20425123115', 204, 'BCP', '2022-07-27', 96750.85, 96750.85, '132634', 'TRANSFERENCIA',
   '22.07.EECC_BCP_JULIO.pdf', '1vea6C-WvLWwUn9_V_RGaPVSrV8ec8f7t', NULL, NULL),
  ('D330', '20425123115', 213, 'BCP', '2022-11-10', 71256.49, 71256.49, '643714', 'TRANSFERENCIA',
   '22.11.EECC_BCP_NOV.pdf', '1l53deN79WHrYHwO_SX_hjpUFNFLK6FEl', NULL, NULL),
  ('D323', '20601074240', 216, 'BBVA', '2023-01-27', 529.00, 529.35, '1209', 'TRANSFERENCIA',
   '1.EECC_BBVA_ENE.pdf', '1M0s3scvEhFgLKDk1w6gdDLoaPiJw3ctJ', NULL, NULL),
  ('D200', '20570763564', 254, 'BCP', '2024-09-12', 60.00, 60.00, '850715', 'TRANSFERENCIA',
   '2024.09.EECC BCP.pdf', '1M8rFhH9a9FHKFbWBavnJPfQfnG2zukVn', NULL, NULL),
  ('D201', '20570763564', 255, 'BCP', '2024-09-23', 4646.00, 4646.37, '091489', 'TRANSFERENCIA',
   '2024.09.EECC BCP.pdf', '1M8rFhH9a9FHKFbWBavnJPfQfnG2zukVn', NULL, NULL),
  ('D202', '20610271571', 256, 'BCP', '2024-10-07', 588.00, 588.40, '833363', 'TRANSFERENCIA',
   '2024.10.EECC BCP.pdf', '1Yit2VjoChyNkXhVj3GSbTNAjn259DQjv', NULL, NULL),
  ('D203', '20611950161', 262, 'BBVA', '2024-11-09', 2500.00, 2500.00, '1719', 'TRANSFERENCIA',
   '11.2024.EECC BBVA.pdf', '159vzr2-x2FK5cF4QNPtm9PD8-OlRSf8j', NULL, NULL),
  ('D204', '20611950161', 262, 'BBVA', '2024-11-23', 4053.00, 4053.00, '1736', 'TRANSFERENCIA',
   '11.2024.EECC BBVA.pdf', '159vzr2-x2FK5cF4QNPtm9PD8-OlRSf8j', NULL, NULL),
  ('D205', '20570763564', 303, 'BCP', '2025-12-18', 5984.00, 5984.01, '137710', 'TRANSFERENCIA',
   '12.EECC BCP 2025 DIC.pdf', '10hhwDgu9ckjwP5z1d-08ftYDjBSt5fFK', NULL, NULL),
  ('D207', '20570763564', 310, 'BCP', '2026-04-24', 4506.00, 4506.00, '322801', 'TRANSFERENCIA',
   '04.BCP EECC ABR2626.pdf', '1ddK1Twsf3UccFnPR5FyDypLPZtpUu6Ci', NULL, NULL),
  ('D210', '20521694450', 317, 'BBVA', '2026-06-08', 23300.00, 23300.00, '2391', 'TRANSFERENCIA',
   '06.BBA EECC JUN26.pdf', '1iQMI6LRsuBn77FEnjXEwjeCgtOx4XPbE', NULL, NULL),
  ('D211', '20521694450', 322, 'BBVA', '2026-07-31', 22800.00, 22800.00, '2453', 'TRANSFERENCIA',
   '07. BBVA EECC JUL26.pdf', '1LxwuoBCi_JKjQ8e8HM84PRYm_k0FUg3L', NULL, NULL);

-- Saldo de cada factura que pagan los depósitos del lote, según la API: el del diagnóstico y el
-- nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_saldo;
CREATE TEMPORARY TABLE tmp_l15c_saldo (
  Ruc           CHAR(11)      NOT NULL,
  Correlativo   INT UNSIGNED  NOT NULL,
  SaldoAnterior DECIMAL(18,2) NOT NULL,
  SaldoNuevo    DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_saldo (Ruc, Correlativo, SaldoAnterior, SaldoNuevo) VALUES
  ('20602039723', 14, 0.81, 0.00),
  ('20546233481', 20, 0.94, 0.00),
  ('20294921312', 34, -831.94, -831.94),
  ('20294921312', 35, 0.00, 0.00),
  ('20294921312', 47, 0.00, 0.00),
  ('20602039723', 60, 0.63, 0.04),
  ('20101064191', 65, 1.40, 0.49),
  ('20477905731', 70, 0.10, 0.00),
  ('20602039448', 73, -0.01, -0.01),
  ('20574718326', 77, -9499.00, -9499.00),
  ('20507667300', 81, 0.00, 0.00),
  ('20101064191', 84, 0.52, 0.10),
  ('20101064191', 86, -0.02, -0.20),
  ('20605135537', 116, 10000.00, 10000.00),
  ('20101064191', 144, 10768.00, 10768.00),
  ('20604407355', 145, 0.00, 0.00),
  ('20543616967', 189, 0.00, 0.00),
  ('20425123115', 204, 0.00, 0.00),
  ('20425123115', 205, 0.00, 0.00),
  ('20425123115', 213, 0.00, 0.00),
  ('20601074240', 216, 1.35, 1.00),
  ('20570763564', 254, 0.00, 0.00),
  ('20570763564', 255, 0.37, 0.00),
  ('20610271571', 256, 0.40, 0.00),
  ('20611950161', 262, 300.00, 300.00),
  ('20570763564', 303, 0.01, 0.00),
  ('20570763564', 310, 0.00, 0.00),
  ('20521694450', 317, 0.00, 0.00),
  ('20521694450', 322, 0.00, 0.00);

-- ----------------------------------------------------------------------------- verificación

-- El archivo es coherente: cada depósito paga una factura del lote, su monto solo sube y solo en
-- céntimos, su canal es del catálogo y su voucher es un archivo de Drive.
-- (Una tabla temporal no se lee dos veces en una sentencia: una comprobación por tabla.)
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_saldo s WHERE s.Ruc NOT IN (SELECT Ruc FROM tmp_l15c_cliente)),
  'Lote 15C: una factura del archivo no es de un cliente del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15c_saldo s
                                  WHERE s.Ruc = t.Ruc AND s.Correlativo = t.Correlativo)),
  'Lote 15C: un depósito del archivo no paga una factura del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito
               WHERE MontoNuevo < MontoAnterior OR MontoNuevo - MontoAnterior >= 1
                  OR NOT (CanalNuevo IS NULL OR CanalNuevo IN ('TRANSFERENCIA', 'DEPOSITO_VENTANILLA', 'CHEQUE'))
                  OR NOT REGEXP_LIKE(IdArchivo, '^[A-Za-z0-9_-]{20,}$', 'c')),
  'Lote 15C: un depósito del archivo baja, sube más que céntimos, o su canal o voucher no son válidos.');

UPDATE tmp_l15c_deposito
   SET VoucherNuevo = CONCAT('https://drive.google.com/file/d/', IdArchivo, '/view?usp=drive_link');

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_l15c_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote042_clientes = (SELECT COUNT(*) FROM tmp_l15c_cliente WHERE IdContratante IS NOT NULL);
SET @lote042_esperados = (SELECT COUNT(*) FROM tmp_l15c_cliente);
SET @lote042_aplica = @lote042_clientes > 0;

CALL sis_exigir(
  @lote042_clientes IN (0, @lote042_esperados),
  'Lote 15C: falta alguno de los clientes del lote.');

-- 1. Cada factura del lote, por su número y su cliente, con lo que la API usa para su saldo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_factura;
CREATE TEMPORARY TABLE tmp_l15c_factura (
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
  UNIQUE KEY uq_tmp_l15c_factura (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_factura (IdComprobante, Ruc, Correlativo, IdContratante, Registro, SaldoAnterior, SaldoNuevo)
SELECT cp.IdComprobante, s.Ruc, s.Correlativo, k.IdContratante, CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       s.SaldoAnterior, s.SaldoNuevo
  FROM tmp_l15c_saldo s
  JOIN tmp_l15c_cliente k ON k.Ruc = s.Ruc
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = 'E001' AND cp.Correlativo = s.Correlativo
   AND cp.IdContratante = k.IdContratante;

SET @lote042_facturas = (SELECT COUNT(*) FROM tmp_l15c_factura);
SET @lote042_esperadas = (SELECT COUNT(*) FROM tmp_l15c_saldo);

CALL sis_exigir(
  NOT @lote042_aplica OR @lote042_facturas = @lote042_esperadas,
  'Lote 15C: una factura del lote no está registrada con su cliente.');

-- Saldo como la API (dominio/cobranza.py): neto = total - NC - detracción a cargo del cliente;
-- sin depositante, la detracción es del cliente salvo que lo cubierto esté más cerca del total.
UPDATE tmp_l15c_factura f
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

UPDATE tmp_l15c_factura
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
  NOT EXISTS (SELECT 1 FROM tmp_l15c_factura
               WHERE Moneda <> 'PEN' OR (EstadoDet IN ('PENDIENTE', 'NO_UBICADA') AND MontoDet IS NULL)),
  'Lote 15C: una factura del lote no es en soles o no tiene el monto de su detracción.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_factura WHERE NOT (Saldo <=> SaldoAnterior OR Saldo <=> SaldoNuevo)),
  'Lote 15C: el saldo de una factura del lote no es el del diagnóstico.');

-- 2. Cada depósito, por su cliente, banco, fecha, monto y una factura que paga.
UPDATE tmp_l15c_deposito t
  JOIN bancos b ON b.descripcion = t.Banco
   SET t.IdBanco = b.IdBanco;

UPDATE tmp_l15c_deposito t
   SET t.Encontrados = (
         SELECT COUNT(DISTINCT d.IdDepositoBancario)
           FROM tmp_l15c_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.Estado = 'VIGENTE'
            AND d.IdBanco = t.IdBanco AND d.FechaAbono = t.Fecha
            AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo));

UPDATE tmp_l15c_deposito t
   SET t.IdDeposito = (
         SELECT MIN(d.IdDepositoBancario)
           FROM tmp_l15c_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.Estado = 'VIGENTE'
            AND d.IdBanco = t.IdBanco AND d.FechaAbono = t.Fecha
            AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo));

CALL sis_exigir(
  NOT @lote042_aplica OR NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito WHERE IdBanco IS NULL OR NOT (Encontrados <=> 1)),
  'Lote 15C: un depósito no se encontró (o hay más de uno) por su cliente, banco, fecha, monto y factura.');

-- Clave natural de cada depósito en la bitácora: su número y las facturas que paga.
UPDATE tmp_l15c_deposito t
   SET t.Registro = CONCAT('deposito ', t.IdDeposito, ' (',
         (SELECT GROUP_CONCAT(CONCAT('01-', cp.Serie, '-', cp.Correlativo) ORDER BY cp.Serie, cp.Correlativo SEPARATOR ', ')
            FROM pagosfactura pg
            JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
           WHERE pg.IdDepositoBancario = t.IdDeposito), ')')
 WHERE t.IdDeposito IS NOT NULL;

-- Con la cuenta de cobro de su banco (migración 040).
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
                LEFT JOIN tes_cuenta_empresa c ON c.IdCuentaEmpresa = d.IdCuentaEmpresa
               WHERE c.IdCuentaEmpresa IS NULL OR c.IdBanco <> d.IdBanco OR c.TipoCuenta = 'DETRACCIONES'),
  'Lote 15C: un depósito del lote no tiene la cuenta de cobro de su banco.');

-- Operación, canal y voucher anteriores vacíos (o ya los nuevos); observación anterior (o ya la
-- nueva).
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE (t.OperacionNueva IS NOT NULL AND d.NumeroOperacion IS NOT NULL
                      AND d.NumeroOperacion <> t.OperacionNueva)
                  OR (t.CanalNuevo IS NOT NULL AND d.Canal IS NOT NULL AND d.Canal <> t.CanalNuevo)
                  OR (d.HipervinculoVoucher IS NOT NULL
                      AND d.HipervinculoVoucher <> t.VoucherNuevo COLLATE utf8mb4_bin)),
  'Lote 15C: un depósito ya tiene otro número de operación, otro canal u otro voucher.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE t.ObservacionNueva IS NOT NULL
                 AND NOT (d.Observacion <=> t.ObservacionAnterior COLLATE utf8mb4_bin
                          OR d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 15C: un depósito no tiene su observación anterior.');

-- Sin conciliar con un EECC importado, y pagando solo facturas del lote.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = t.IdDeposito),
  'Lote 15C: un depósito del lote está conciliado con un estado de cuenta importado.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
               WHERE pg.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15c_factura)),
  'Lote 15C: un depósito del lote paga una factura que no es del lote.');

-- El número de operación no lo tiene otro depósito vigente del mismo banco y fecha.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN depositosbanco d
                  ON d.IdBanco = t.IdBanco AND d.FechaAbono = t.Fecha AND d.OperacionVigente = t.OperacionNueva
               WHERE @lote042_aplica AND d.IdDepositoBancario <> t.IdDeposito),
  'Lote 15C: otro depósito del mismo banco y fecha ya tiene el número de operación.');

-- 3. La aplicación de cada depósito cuyo monto sube: la única, a su factura y por el monto
--    anterior del depósito (o ya el nuevo).
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_aplicacion;
CREATE TEMPORARY TABLE tmp_l15c_aplicacion (
  Clave         VARCHAR(10)   NOT NULL PRIMARY KEY COMMENT 'Depósito (tmp_l15c_deposito)',
  IdDeposito    INT           NULL,
  IdComprobante INT           NULL,
  MontoAnterior DECIMAL(18,2) NOT NULL,
  MontoNuevo    DECIMAL(18,2) NOT NULL,
  Aplicaciones  INT           NULL COMMENT 'Del depósito',
  IdPago        INT           NULL,
  MontoActual   DECIMAL(18,2) NULL,
  Registro      VARCHAR(100)  NULL COMMENT 'De la factura'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_aplicacion (Clave, IdDeposito, IdComprobante, MontoAnterior, MontoNuevo, Registro)
SELECT t.Clave, t.IdDeposito, f.IdComprobante, t.MontoAnterior, t.MontoNuevo, f.Registro
  FROM tmp_l15c_deposito t
  LEFT JOIN tmp_l15c_factura f ON f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo
 WHERE t.MontoNuevo <> t.MontoAnterior
 ORDER BY t.Clave;

UPDATE tmp_l15c_aplicacion a
   SET a.Aplicaciones = (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdDepositoBancario = a.IdDeposito);

UPDATE tmp_l15c_aplicacion a
  JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
   SET a.IdPago = pg.IdPagoFactura,
       a.MontoActual = pg.MontoAplicado;

CALL sis_exigir(
  NOT @lote042_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15c_aplicacion
                  WHERE NOT (Aplicaciones <=> 1) OR IdPago IS NULL
                     OR NOT (MontoActual <=> MontoAnterior OR MontoActual <=> MontoNuevo)),
  'Lote 15C: un depósito cuyo monto sube no tiene una sola aplicación, a su factura y por su monto.');

-- Huella de lo que no es del lote: al final debe ser la misma. De cada comprobante (total, pagos,
-- NC, ajustes y detracción) y de cada depósito (todo, y sus aplicaciones).
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_huella_comprobante;
CREATE TEMPORARY TABLE tmp_l15c_huella_comprobante (
  IdComprobante INT  NOT NULL PRIMARY KEY,
  Huella        TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_huella_comprobante (IdComprobante, Huella)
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
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.NumeroConstancia, ''),
                                    COALESCE(d.Observacion, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), ''))
  FROM comprobantespago cp
 WHERE cp.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15c_factura);

DROP TEMPORARY TABLE IF EXISTS tmp_l15c_huella_deposito;
CREATE TEMPORARY TABLE tmp_l15c_huella_deposito (
  IdDeposito INT  NOT NULL PRIMARY KEY,
  Huella     TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15c_huella_deposito (IdDeposito, Huella)
SELECT d.IdDepositoBancario,
       CONCAT_WS('|', d.IdBanco, COALESCE(d.IdCuentaEmpresa, ''), d.FechaAbono, d.MontoTotalDepositado, d.Moneda,
                 COALESCE(d.TipoCambio, ''), COALESCE(d.NumeroOperacion, ''), COALESCE(d.Canal, ''),
                 COALESCE(d.DepositadoPor, ''), COALESCE(d.HipervinculoVoucher, ''), COALESCE(d.Observacion, ''),
                 d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), ''))
  FROM depositosbanco d
 WHERE d.IdDepositoBancario NOT IN (SELECT IdDeposito FROM tmp_l15c_deposito WHERE IdDeposito IS NOT NULL);

-- ----------------------------------------------------------------------------- cambios

-- Cada valor que cambia (lo ya aplicado no se repite): la bitácora sale de aquí, y también la
-- auditoría (un evento por registro, solo con los campos que cambian).
DROP TEMPORARY TABLE IF EXISTS tmp_l15c_cambio;
CREATE TEMPORARY TABLE tmp_l15c_cambio (
  Orden     INT           NOT NULL AUTO_INCREMENT PRIMARY KEY,
  Hallazgo  VARCHAR(10)   NOT NULL,
  Tabla     VARCHAR(64)   NOT NULL,
  Entidad   VARCHAR(50)   NOT NULL COMMENT 'De la auditoría',
  IdEntidad INT           NOT NULL,
  Registro  VARCHAR(100)  NOT NULL,
  Columna   VARCHAR(64)   NOT NULL,
  Clave     VARCHAR(64)   NOT NULL COMMENT 'Nombre del campo en la auditoría de la API',
  Anterior  VARCHAR(1000) NULL,
  Nuevo     VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------- 1. depósitos (H-09, H-10)

INSERT INTO tmp_l15c_cambio (Hallazgo, Tabla, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT IF(v.Columna = 'MontoTotalDepositado', 'H-10', 'H-09'), 'depositosbanco', 'deposito', v.IdDeposito,
       v.Registro, v.Columna, v.Clave, v.Anterior, v.Nuevo
  FROM (SELECT t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave,
               CASE x.N
                 WHEN 1 THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 2 THEN d.NumeroOperacion
                 WHEN 3 THEN d.Canal
                 WHEN 4 THEN d.HipervinculoVoucher
                 ELSE d.Observacion
               END AS Anterior,
               CASE x.N
                 WHEN 1 THEN CAST(t.MontoNuevo AS CHAR)
                 WHEN 2 THEN COALESCE(t.OperacionNueva, d.NumeroOperacion)
                 WHEN 3 THEN COALESCE(t.CanalNuevo, d.Canal)
                 WHEN 4 THEN t.VoucherNuevo
                 ELSE COALESCE(t.ObservacionNueva, d.Observacion)
               END AS Nuevo
          FROM tmp_l15c_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'MontoTotalDepositado' AS Columna, 'monto_total' AS Clave
                      UNION ALL SELECT 2, 'NumeroOperacion', 'numero_operacion'
                      UNION ALL SELECT 3, 'Canal', 'canal'
                      UNION ALL SELECT 4, 'HipervinculoVoucher', 'hipervinculo_voucher'
                      UNION ALL SELECT 5, 'Observacion', 'observacion') x) v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDeposito, v.N;

-- El monto solo sube: ningún depósito queda por debajo de lo aplicado.
UPDATE depositosbanco d
  JOIN tmp_l15c_deposito t ON t.IdDeposito = d.IdDepositoBancario
   SET d.MontoTotalDepositado = t.MontoNuevo,
       d.NumeroOperacion = COALESCE(t.OperacionNueva, d.NumeroOperacion),
       d.Canal = COALESCE(t.CanalNuevo, d.Canal),
       d.HipervinculoVoucher = t.VoucherNuevo,
       d.Observacion = COALESCE(t.ObservacionNueva, d.Observacion);

-- ----------------------------------------------------------------------------- 2. aplicaciones que suben (H-10)

INSERT INTO tmp_l15c_cambio (Hallazgo, Tabla, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT 'H-10', 'pagosfactura', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave,
       CAST(IF(x.N = 1, pg.MontoAplicado, pg.MontoConsumidoDeposito) AS CHAR), CAST(a.MontoNuevo AS CHAR)
  FROM tmp_l15c_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'MontoAplicado' AS Columna, 'monto_aplicado' AS Clave
              UNION ALL SELECT 2, 'MontoConsumidoDeposito', 'monto_consumido') x
 WHERE a.MontoNuevo > pg.MontoAplicado
 ORDER BY a.IdPago, x.N;

-- El trigger iguala el consumo del depósito al monto aplicado (misma moneda).
UPDATE pagosfactura pg
  JOIN tmp_l15c_aplicacion a ON a.IdPago = pg.IdPagoFactura
   SET pg.MontoAplicado = a.MontoNuevo
 WHERE a.MontoNuevo > pg.MontoAplicado;

-- ----------------------------------------------------------------------------- comprobación final

-- Los saldos nuevos, como los calcula la API.
UPDATE tmp_l15c_factura f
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

UPDATE tmp_l15c_factura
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
  NOT EXISTS (SELECT 1 FROM tmp_l15c_factura WHERE NOT (Saldo <=> SaldoNuevo)),
  'Lote 15C: una factura del lote no quedó con su saldo nuevo.');

CALL sis_exigir(
  NOT @lote042_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                   LEFT JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
                  WHERE d.IdDepositoBancario IS NULL OR d.MontoTotalDepositado <> t.MontoNuevo
                     OR (t.OperacionNueva IS NOT NULL AND NOT (d.NumeroOperacion <=> t.OperacionNueva))
                     OR (t.CanalNuevo IS NOT NULL AND NOT (d.Canal <=> t.CanalNuevo))
                     OR NOT (d.HipervinculoVoucher <=> t.VoucherNuevo COLLATE utf8mb4_bin)
                     OR (t.ObservacionNueva IS NOT NULL
                         AND NOT (d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin))),
  'Lote 15C: un depósito no quedó con su monto, operación, canal, voucher u observación.');

CALL sis_exigir(
  NOT @lote042_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15c_aplicacion a
                   LEFT JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
                  WHERE NOT (pg.MontoAplicado <=> a.MontoNuevo) OR NOT (pg.MontoConsumidoDeposito <=> a.MontoNuevo)),
  'Lote 15C: una aplicación de pago no quedó con su monto nuevo.');

-- Cada depósito del lote queda aplicado por completo y solo a facturas de su cliente.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE d.MontoTotalDepositado <> (SELECT COALESCE(SUM(pg.MontoConsumidoDeposito), 0)
                                                  FROM pagosfactura pg
                                                 WHERE pg.IdDepositoBancario = d.IdDepositoBancario)),
  'Lote 15C: un depósito del lote no quedó aplicado por completo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15c_deposito t
                JOIN tmp_l15c_cliente k ON k.Ruc = t.Ruc
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
                JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
               WHERE NOT (cp.IdContratante <=> k.IdContratante)),
  'Lote 15C: un depósito del lote paga una factura de otro cliente.');

-- Lo que no es del lote no cambia.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15c_huella_comprobante h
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
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.NumeroConstancia, ''),
                                    COALESCE(d.Observacion, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), '')))),
  'Lote 15C: cambió el total, un pago, una NC, un ajuste o la detracción de un comprobante ajeno al lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15c_huella_deposito h
      LEFT JOIN depositosbanco d ON d.IdDepositoBancario = h.IdDeposito
     WHERE NOT (h.Huella <=> CONCAT_WS('|', d.IdBanco, COALESCE(d.IdCuentaEmpresa, ''), d.FechaAbono,
                 d.MontoTotalDepositado, d.Moneda, COALESCE(d.TipoCambio, ''), COALESCE(d.NumeroOperacion, ''),
                 COALESCE(d.Canal, ''), COALESCE(d.DepositadoPor, ''), COALESCE(d.HipervinculoVoucher, ''),
                 COALESCE(d.Observacion, ''), d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), '')))),
  'Lote 15C: cambió un depósito ajeno al lote o una de sus aplicaciones.');

-- ----------------------------------------------------------------------------- bitácora y auditoría

-- Solo si todo lo anterior se cumplió. Mismo formato que la API al actualizar un depósito o una
-- aplicación: un evento por registro, solo con los campos que cambian.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '042', Hallazgo, Tabla, Registro, Columna, Anterior, Nuevo
  FROM tmp_l15c_cambio
 ORDER BY Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_042', 'ACTUALIZAR', Entidad, CAST(IdEntidad AS CHAR),
       JSON_OBJECTAGG(Clave, Anterior), JSON_OBJECTAGG(Clave, Nuevo), 'migracion-042'
  FROM tmp_l15c_cambio
 GROUP BY Entidad, IdEntidad
 ORDER BY MIN(Orden);

DROP TEMPORARY TABLE tmp_l15c_cambio;
DROP TEMPORARY TABLE tmp_l15c_huella_deposito;
DROP TEMPORARY TABLE tmp_l15c_huella_comprobante;
DROP TEMPORARY TABLE tmp_l15c_aplicacion;
DROP TEMPORARY TABLE tmp_l15c_factura;
DROP TEMPORARY TABLE tmp_l15c_saldo;
DROP TEMPORARY TABLE tmp_l15c_deposito;
DROP TEMPORARY TABLE tmp_l15c_cliente;

COMMIT;
