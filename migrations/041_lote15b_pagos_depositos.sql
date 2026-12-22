-- =============================================================================
-- 041_lote15b_pagos_depositos.sql
-- -----------------------------------------------------------------------------
-- Objetivo : lote 15B, las correcciones objetivas de depósitos, pagos y detracciones que Eleazar
--            verificó el 2026-12-22 con los estados de cuenta (EECC) del BCP y del BBVA.
--            Diagnóstico previo: docs/db/verificacion_lote15b.sql (solo lectura).
--   1. H-38: dos abonos de los EECC que faltaban. CROVISA, S/ 3,577.69 el 05/07/2019 en el BBVA
--      (operación 399, transferencia por banca por internet, «R20507667300CROVISA SAC»), que paga
--      E001-81 (adelanto anterior a la emisión, H-08). CESEL, S/ 5,000.00 el 29/03/2021 en el BCP
--      (operación 070010, «CESEL S.A.», referencia 1-00000144), a cuenta de E001-144.
--   2. H-09: el número de operación del abono de E001-80 (CROVISA, 453; conserva su fecha) y de
--      los de CARE (BBVA 316, 368, 371, 385 y 413; BCP 0738422).
--   3. H-39: tres abonos de CARE para E001-77 (27/06, 01/07 y 13/07/2019) figuraban en el BCP y
--      están en el EECC del BBVA: pasan al BBVA y a su cuenta.
--   4. H-10: céntimos truncados. PUENTES PIURA: S/ 13,525.00 es S/ 13,525.12 (operación 815,
--      «DEP PB 011 N.00000029 DISP 00»), aplicado a E001-116.
--   5. H-21: la detracción de E001-77 (constancia 181970802606157) la depositó el cliente.
--   6. H-10: la detracción no ubicada de E001-76 (EPCM-GEOCONSULT) se calculó sobre el total antes
--      de la NC E001-14: es S/ 3,000.00 (12 % de S/ 25,000.00), no S/ 3,590.00.
--   Saldos que cambian (S/ -11,587.81 en total): E001-81 (3,577.69 a 0.00), E001-144 (15,768.00
--   a 10,768.00), E001-116 (10,000.12 a 10,000.00), E001-77 (-5,899.00 a -9,499.00) y E001-76
--   (-590.00 a 0.00).
--   Sin cambios (lista de cierre, docs/PENDIENTES_GERENCIA_Y_CONTABILIDAD.md): SIGT (ajuste 1,
--   depósitos 281 y 329, depositante de E001-34 y E001-48), los abonos «YCA», los demás depósitos
--   de CARE, la NC E001-67 y E001-320 (H-27), y las decisiones de Gerencia y Contabilidad.
--   Sin voucher: no hay enlace registrado al EECC del BBVA de julio de 2019 ni de setiembre de
--   2020, ni al del BCP de marzo de 2021; los depósitos nuevos y el de E001-116 quedan sin enlace.
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 5 o ninguno); cada factura con su
-- cliente, en soles y con el saldo del diagnóstico (o ya el nuevo); las cuentas de cobro de GM
-- del BBVA y del BCP; cada depósito por su cliente, banco, fecha, monto y una factura que paga
-- (con los valores anteriores o ya los nuevos), sin conciliar con un EECC importado y pagando solo
-- facturas del lote; que un depósito nuevo no exista ya con otra factura; cada aplicación y cada
-- detracción con su valor anterior (o ya el nuevo), y que el número de operación no lo tenga otro
-- depósito del mismo banco y fecha. Al final exige los saldos nuevos, cada depósito del lote
-- aplicado por completo y a su cliente, con la cuenta de su banco, y que nada más cambie. Si algo
-- no coincide, se detiene sin cambios. Sin los clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_041», visible en la página de Auditoría), con el formato de la API: CREAR
-- depósito, APLICAR aplicación y ACTUALIZAR depósito, aplicación y detracción.
-- Fecha    : 2026-12-22
-- Reversión: según la bitácora (Migracion = '041'): en cada depósito, restaurar el banco, la
--            cuenta, el monto, la operación y la observación; en cada aplicación, el monto;
--            borrar las aplicaciones y los depósitos creados (ValorAnterior NULL), y restaurar el
--            depositante, el monto y la observación de las detracciones.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Clientes del lote, por RUC.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_cliente;
CREATE TEMPORARY TABLE tmp_l15b_cliente (
  Ruc           CHAR(11)     NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(100) NOT NULL COMMENT 'Solo para leer el archivo',
  IdContratante INT          NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_cliente (Ruc, Cliente) VALUES
  ('20101064191', 'CESEL S.A.'),
  ('20507667300', 'CROVISA S.A.C.'),
  ('20574718326', 'CARE PERU'),
  ('20602039448', 'CONSORCIO EPCM-GEOCONSULT'),
  ('20605135537', 'CONSORCIO PUENTES PIURA');

-- Cuentas de cobro en soles de GM (migración 040): la de cada depósito del lote es la de su banco.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_cuenta;
CREATE TEMPORARY TABLE tmp_l15b_cuenta (
  Banco        VARCHAR(50)  NOT NULL PRIMARY KEY,
  NumeroCuenta VARCHAR(30)  NOT NULL,
  IdBanco      INT          NULL,
  IdCuenta     INT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_cuenta (Banco, NumeroCuenta) VALUES
  ('BBVA', '0011-0108-0100040023-82'),
  ('BCP', '191-2408553-0-17');

-- Depósitos del lote. Clave: D y el número del depósito en el diagnóstico, o N y la factura si es
-- nuevo. Se identifican por su cliente, banco, fecha, monto y una factura que pagan.
-- CORREGIR: banco, fecha y monto anteriores y nuevos (iguales si no cambian; el monto solo sube);
-- operación y observación nuevas (NULL: sin cambio). CREAR: sin valores anteriores, con canal. El
-- hallazgo es el del banco, el monto, la observación o el alta; la operación es siempre H-09, y la
-- cuenta sigue al banco (H-09 si el banco no cambia).
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_deposito;
CREATE TEMPORARY TABLE tmp_l15b_deposito (
  Clave            VARCHAR(10)   NOT NULL PRIMARY KEY,
  Hallazgo         VARCHAR(10)   NOT NULL,
  Accion           VARCHAR(10)   NOT NULL,
  Ruc              CHAR(11)      NOT NULL,
  Correlativo      INT UNSIGNED  NOT NULL COMMENT 'Factura E001 que paga',
  BancoAnterior    VARCHAR(50)   NULL,
  FechaAnterior    DATE          NULL,
  MontoAnterior    DECIMAL(18,2) NULL,
  BancoNuevo       VARCHAR(50)   NOT NULL,
  FechaNueva       DATE          NOT NULL,
  MontoNuevo       DECIMAL(18,2) NOT NULL,
  OperacionNueva   VARCHAR(100)  NULL,
  CanalNuevo       VARCHAR(30)   NULL,
  ObservacionNueva VARCHAR(500)  NULL,
  IdBancoAnterior  INT           NULL,
  IdBancoNuevo     INT           NULL,
  IdCuenta         INT UNSIGNED  NULL COMMENT 'De su banco nuevo',
  Encontrados      INT           NULL,
  IdDeposito       INT           NULL,
  Registro         VARCHAR(100)  NULL,
  Crear            TINYINT       NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_deposito (Clave, Hallazgo, Accion, Ruc, Correlativo, BancoAnterior, FechaAnterior, MontoAnterior,
   BancoNuevo, FechaNueva, MontoNuevo, OperacionNueva, CanalNuevo, ObservacionNueva) VALUES
  ('N81', 'H-38', 'CREAR', '20507667300', 81, NULL, NULL, NULL, 'BBVA', '2019-07-05', 3577.69,
   '399', 'TRANSFERENCIA', 'Glosa del EECC: R20507667300CROVISA SAC (banca por internet). Sin voucher: no hay enlace al EECC del BBVA de julio de 2019.'),
  ('D52', 'H-09', 'CORREGIR', '20507667300', 80, 'BBVA', '2019-08-15', 3577.69, 'BBVA', '2019-08-15', 3577.69,
   '453', NULL, NULL),
  ('N144', 'H-38', 'CREAR', '20101064191', 144, NULL, NULL, NULL, 'BCP', '2021-03-29', 5000.00,
   '070010', NULL, 'Glosa del EECC: CESEL S.A., referencia 1-00000144 (TNP0JD, 16:48). Sin voucher: no hay enlace al EECC del BCP de marzo de 2021.'),
  ('D196', 'H-10', 'CORREGIR', '20605135537', 116, 'BBVA', '2020-09-21', 13525.00, 'BBVA', '2020-09-21', 13525.12,
   '815', NULL, 'Glosa del EECC: DEP PB 011 N.00000029 DISP 00. Sin voucher: no hay enlace al EECC del BBVA de setiembre de 2020.'),
  ('D310', 'H-09', 'CORREGIR', '20574718326', 67, 'BBVA', '2019-05-21', 1800.00, 'BBVA', '2019-05-21', 1800.00,
   '316', NULL, NULL),
  ('D292', 'H-09', 'CORREGIR', '20574718326', 77, 'BCP', '2019-06-20', 10000.00, 'BCP', '2019-06-20', 10000.00,
   '0738422', NULL, NULL),
  ('D319', 'H-09', 'CORREGIR', '20574718326', 77, 'BBVA', '2019-06-26', 3635.00, 'BBVA', '2019-06-26', 3635.00,
   '368', NULL, NULL),
  ('D318', 'H-39', 'CORREGIR', '20574718326', 77, 'BCP', '2019-06-27', 2264.00, 'BBVA', '2019-06-27', 2264.00,
   '371', NULL, NULL),
  ('D317', 'H-39', 'CORREGIR', '20574718326', 77, 'BCP', '2019-07-01', 10000.00, 'BBVA', '2019-07-01', 10000.00,
   '385', NULL, NULL),
  ('D316', 'H-39', 'CORREGIR', '20574718326', 77, 'BCP', '2019-07-13', 10000.00, 'BBVA', '2019-07-13', 10000.00,
   '413', NULL, NULL);

-- Aplicaciones que cambian: monto anterior (NULL: nueva) y nuevo (solo suben).
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_aplicacion;
CREATE TEMPORARY TABLE tmp_l15b_aplicacion (
  Clave         VARCHAR(10)   NOT NULL COMMENT 'Depósito (tmp_l15b_deposito)',
  Correlativo   INT UNSIGNED  NOT NULL COMMENT 'Factura E001 del mismo cliente',
  Hallazgo      VARCHAR(10)   NOT NULL,
  MontoAnterior DECIMAL(18,2) NULL,
  MontoNuevo    DECIMAL(18,2) NOT NULL,
  IdComprobante INT           NULL,
  IdDeposito    INT           NULL,
  IdPago        INT           NULL,
  MontoActual   DECIMAL(18,2) NULL,
  Registro      VARCHAR(100)  NULL COMMENT 'De la factura',
  Crear         TINYINT       NOT NULL DEFAULT 0,
  PRIMARY KEY (Clave, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_aplicacion (Clave, Correlativo, Hallazgo, MontoAnterior, MontoNuevo) VALUES
  ('N81', 81, 'H-38', NULL, 3577.69),
  ('N144', 144, 'H-38', NULL, 5000.00),
  ('D196', 116, 'H-10', 13525.00, 13525.12);

-- Detracciones: estado y constancia (NULL si no está ubicada) para identificarlas; depositante,
-- monto y observación anteriores y nuevos (observación nueva NULL: sin cambio). El monto solo
-- cambia si no está registrada, y el nuevo es el de la tasa sobre el total menos las NC.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_detraccion;
CREATE TEMPORARY TABLE tmp_l15b_detraccion (
  Ruc                 CHAR(11)      NOT NULL,
  Correlativo         INT UNSIGNED  NOT NULL,
  Hallazgo            VARCHAR(10)   NOT NULL,
  Estado              VARCHAR(20)   NOT NULL,
  Constancia          VARCHAR(100)  NULL,
  PorAnterior         VARCHAR(10)   NULL,
  PorNuevo            VARCHAR(10)   NULL,
  MontoAnterior       DECIMAL(18,2) NOT NULL,
  MontoNuevo          DECIMAL(18,2) NOT NULL,
  ObservacionAnterior VARCHAR(500)  NULL,
  ObservacionNueva    VARCHAR(500)  NULL,
  IdDetraccion        INT           NULL,
  Registro            VARCHAR(100)  NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_detraccion (Ruc, Correlativo, Hallazgo, Estado, Constancia, PorAnterior, PorNuevo, MontoAnterior, MontoNuevo,
   ObservacionAnterior, ObservacionNueva) VALUES
  ('20574718326', 77, 'H-21', 'REGISTRADA', '181970802606157', NULL, 'CLIENTE', 3600.00, 3600.00, NULL, NULL),
  ('20602039448', 76, 'H-10', 'NO_UBICADA', NULL, NULL, NULL, 3590.00, 3000.00,
   'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece',
   'Monto recalculado sobre el total menos la NC E001-14 (12 % de S/ 25,000.00). Constancia no ubicada según el Excel; pendiente del extracto histórico de la cuenta de detracciones del BN.');

-- Saldo de cada factura del lote según la API: el del diagnóstico y el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_saldo;
CREATE TEMPORARY TABLE tmp_l15b_saldo (
  Ruc           CHAR(11)      NOT NULL,
  Correlativo   INT UNSIGNED  NOT NULL,
  SaldoAnterior DECIMAL(18,2) NOT NULL,
  SaldoNuevo    DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_saldo (Ruc, Correlativo, SaldoAnterior, SaldoNuevo) VALUES
  ('20574718326', 67, 800.00, 800.00),
  ('20602039448', 76, -590.00, 0.00),
  ('20574718326', 77, -5899.00, -9499.00),
  ('20507667300', 80, 0.00, 0.00),
  ('20507667300', 81, 3577.69, 0.00),
  ('20605135537', 116, 10000.12, 10000.00),
  ('20101064191', 144, 15768.00, 10768.00);

-- ----------------------------------------------------------------------------- verificación

-- El archivo es coherente: cada depósito, aplicación, detracción y saldo es de una factura y un
-- cliente del lote, y cada depósito tiene los valores de su acción.
-- (Una tabla temporal no se lee dos veces en una sentencia: una comprobación por tabla.)
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_saldo s WHERE s.Ruc NOT IN (SELECT Ruc FROM tmp_l15b_cliente)),
  'Lote 15B: una factura del archivo no es de un cliente del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15b_saldo s
                                  WHERE s.Ruc = t.Ruc AND s.Correlativo = t.Correlativo)),
  'Lote 15B: un depósito del archivo no paga una factura del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_aplicacion a
                LEFT JOIN tmp_l15b_deposito t ON t.Clave = a.Clave
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15b_saldo s
                                  WHERE s.Ruc = t.Ruc AND s.Correlativo = a.Correlativo)
                  OR a.MontoNuevo < a.MontoAnterior),
  'Lote 15B: una aplicación del archivo no es de un depósito y una factura del cliente, o baja.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_detraccion d
               WHERE NOT EXISTS (SELECT 1 FROM tmp_l15b_saldo s
                                  WHERE s.Ruc = d.Ruc AND s.Correlativo = d.Correlativo)
                  OR (d.Estado = 'REGISTRADA' AND (d.Constancia IS NULL OR d.MontoNuevo <> d.MontoAnterior))
                  OR (d.Estado <> 'REGISTRADA' AND (d.Constancia IS NOT NULL OR d.PorNuevo IS NOT NULL))),
  'Lote 15B: una detracción del archivo no es de una factura del lote o no tiene los valores de su estado.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito
               WHERE NOT CASE Accion
                       WHEN 'CORREGIR' THEN BancoAnterior IS NOT NULL AND FechaAnterior IS NOT NULL
                                            AND MontoAnterior IS NOT NULL AND MontoNuevo >= MontoAnterior
                                            AND CanalNuevo IS NULL
                       WHEN 'CREAR' THEN BancoAnterior IS NULL AND FechaAnterior IS NULL AND MontoAnterior IS NULL
                                         AND OperacionNueva IS NOT NULL
                       ELSE FALSE
                     END),
  'Lote 15B: un depósito del archivo no tiene los valores de su acción.');

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_l15b_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote041_clientes = (SELECT COUNT(*) FROM tmp_l15b_cliente WHERE IdContratante IS NOT NULL);
SET @lote041_esperados = (SELECT COUNT(*) FROM tmp_l15b_cliente);
SET @lote041_aplica = @lote041_clientes > 0;

CALL sis_exigir(
  @lote041_clientes IN (0, @lote041_esperados),
  'Lote 15B: falta alguno de los clientes del lote.');

-- 1. Cada factura del lote, por su número y su cliente, con lo que la API usa para su saldo.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_factura;
CREATE TEMPORARY TABLE tmp_l15b_factura (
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
  UNIQUE KEY uq_tmp_l15b_factura (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_factura (IdComprobante, Ruc, Correlativo, IdContratante, Registro, SaldoAnterior, SaldoNuevo)
SELECT cp.IdComprobante, s.Ruc, s.Correlativo, k.IdContratante, CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       s.SaldoAnterior, s.SaldoNuevo
  FROM tmp_l15b_saldo s
  JOIN tmp_l15b_cliente k ON k.Ruc = s.Ruc
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = 'E001' AND cp.Correlativo = s.Correlativo
   AND cp.IdContratante = k.IdContratante;

SET @lote041_facturas = (SELECT COUNT(*) FROM tmp_l15b_factura);
SET @lote041_esperadas = (SELECT COUNT(*) FROM tmp_l15b_saldo);

CALL sis_exigir(
  NOT @lote041_aplica OR @lote041_facturas = @lote041_esperadas,
  'Lote 15B: una factura del lote no está registrada con su cliente.');

-- Saldo como la API (dominio/cobranza.py): neto = total - NC - detracción a cargo del cliente;
-- sin depositante, la detracción es del cliente salvo que lo cubierto esté más cerca del total.
UPDATE tmp_l15b_factura f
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

UPDATE tmp_l15b_factura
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
  NOT EXISTS (SELECT 1 FROM tmp_l15b_factura
               WHERE Moneda <> 'PEN' OR (EstadoDet IN ('PENDIENTE', 'NO_UBICADA') AND MontoDet IS NULL)),
  'Lote 15B: una factura del lote no es en soles o no tiene el monto de su detracción.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_factura WHERE NOT (Saldo <=> SaldoAnterior OR Saldo <=> SaldoNuevo)),
  'Lote 15B: el saldo de una factura del lote no es el del diagnóstico.');

-- 2. Las cuentas de cobro de GM: registradas, en soles, corrientes, activas y únicas en su banco.
UPDATE tmp_l15b_cuenta t
  JOIN bancos b ON b.descripcion = t.Banco
   SET t.IdBanco = b.IdBanco;

UPDATE tmp_l15b_cuenta t
  JOIN tes_cuenta_empresa c ON c.IdBanco = t.IdBanco AND c.NumeroCuenta = t.NumeroCuenta
   SET t.IdCuenta = c.IdCuentaEmpresa
 WHERE c.Moneda = 'PEN' AND c.TipoCuenta = 'CORRIENTE' AND c.Activa;

CALL sis_exigir(
  NOT @lote041_aplica OR NOT EXISTS (SELECT 1 FROM tmp_l15b_cuenta WHERE IdCuenta IS NULL),
  'Lote 15B: falta una cuenta corriente en soles de GM (BBVA o BCP), o no está activa.');

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_cuenta t
                   JOIN tes_cuenta_empresa c ON c.IdBanco = t.IdBanco AND c.Moneda = 'PEN'
                  WHERE c.TipoCuenta <> 'DETRACCIONES' AND c.IdCuentaEmpresa <> t.IdCuenta),
  'Lote 15B: hay otra cuenta de cobro en soles en el banco de una cuenta de GM.');

-- 3. Cada depósito, por su cliente, banco, fecha, monto y una factura que paga (los nuevos, por
--    su banco, fecha, monto y operación si ya se crearon).
UPDATE tmp_l15b_deposito t
  JOIN tmp_l15b_cuenta c ON c.Banco = t.BancoNuevo
   SET t.IdBancoNuevo = c.IdBanco,
       t.IdCuenta = c.IdCuenta;

UPDATE tmp_l15b_deposito t
  JOIN bancos b ON b.descripcion = t.BancoAnterior
   SET t.IdBancoAnterior = b.IdBanco;

UPDATE tmp_l15b_deposito t
   SET t.Encontrados = (
         SELECT COUNT(DISTINCT d.IdDepositoBancario)
           FROM tmp_l15b_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.Estado = 'VIGENTE'
            AND IF(t.Accion = 'CREAR',
                   d.IdBanco = t.IdBancoNuevo AND d.FechaAbono = t.FechaNueva
                   AND d.MontoTotalDepositado = t.MontoNuevo AND d.NumeroOperacion = t.OperacionNueva,
                   d.IdBanco IN (t.IdBancoAnterior, t.IdBancoNuevo) AND d.FechaAbono IN (t.FechaAnterior, t.FechaNueva)
                   AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo)));

UPDATE tmp_l15b_deposito t
   SET t.IdDeposito = (
         SELECT MIN(d.IdDepositoBancario)
           FROM tmp_l15b_factura f
           JOIN pagosfactura pg ON pg.IdComprobante = f.IdComprobante
           JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
          WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo AND d.Estado = 'VIGENTE'
            AND IF(t.Accion = 'CREAR',
                   d.IdBanco = t.IdBancoNuevo AND d.FechaAbono = t.FechaNueva
                   AND d.MontoTotalDepositado = t.MontoNuevo AND d.NumeroOperacion = t.OperacionNueva,
                   d.IdBanco IN (t.IdBancoAnterior, t.IdBancoNuevo) AND d.FechaAbono IN (t.FechaAnterior, t.FechaNueva)
                   AND d.MontoTotalDepositado IN (t.MontoAnterior, t.MontoNuevo)));

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito
                  WHERE IdBancoNuevo IS NULL
                     OR (Accion = 'CORREGIR' AND (IdBancoAnterior IS NULL OR NOT (Encontrados <=> 1)))
                     OR (Accion = 'CREAR' AND Encontrados > 1)),
  'Lote 15B: un depósito no se encontró (o hay más de uno) por su cliente, banco, fecha, monto y factura.');

-- Clave natural de cada depósito en la bitácora: su número y las facturas que paga.
UPDATE tmp_l15b_deposito t
   SET t.Registro = CONCAT('deposito ', t.IdDeposito, ' (',
         (SELECT GROUP_CONCAT(CONCAT('01-', cp.Serie, '-', cp.Correlativo) ORDER BY cp.Serie, cp.Correlativo SEPARATOR ', ')
            FROM pagosfactura pg
            JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
           WHERE pg.IdDepositoBancario = t.IdDeposito), ')')
 WHERE t.IdDeposito IS NOT NULL;

-- Operación y observación anteriores vacías (o ya las nuevas); sin conciliar con un EECC
-- importado, y pagando solo facturas del lote.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE (t.OperacionNueva IS NOT NULL AND d.NumeroOperacion IS NOT NULL
                      AND d.NumeroOperacion <> t.OperacionNueva)
                  OR (t.ObservacionNueva IS NOT NULL AND d.Observacion IS NOT NULL
                      AND d.Observacion <> t.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 15B: un depósito ya tiene otro número de operación u otra observación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = t.IdDeposito),
  'Lote 15B: un depósito del lote está conciliado con un estado de cuenta importado.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
               WHERE pg.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15b_factura)),
  'Lote 15B: un depósito del lote paga una factura que no es del lote.');

-- Un depósito nuevo no está ya registrado con otra factura (mismo banco, fecha y monto).
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN depositosbanco d
                  ON d.IdBanco = t.IdBancoNuevo AND d.FechaAbono = t.FechaNueva
                 AND d.MontoTotalDepositado = t.MontoNuevo AND d.Estado = 'VIGENTE'
               WHERE @lote041_aplica AND t.Accion = 'CREAR' AND NOT (d.IdDepositoBancario <=> t.IdDeposito)),
  'Lote 15B: ya hay otro depósito vigente del mismo banco, fecha y monto que un depósito nuevo.');

-- El número de operación no lo tiene otro depósito vigente del mismo banco y fecha.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN depositosbanco d
                  ON d.IdBanco = t.IdBancoNuevo AND d.FechaAbono = t.FechaNueva
                 AND d.OperacionVigente = t.OperacionNueva
               WHERE @lote041_aplica AND NOT (d.IdDepositoBancario <=> t.IdDeposito)),
  'Lote 15B: otro depósito del mismo banco y fecha ya tiene el número de operación.');

-- 4. Cada aplicación, con su monto anterior o ya el nuevo.
UPDATE tmp_l15b_aplicacion a
  JOIN tmp_l15b_deposito t ON t.Clave = a.Clave
  JOIN tmp_l15b_factura f ON f.Ruc = t.Ruc AND f.Correlativo = a.Correlativo
   SET a.IdComprobante = f.IdComprobante,
       a.IdDeposito = t.IdDeposito,
       a.Registro = f.Registro;

UPDATE tmp_l15b_aplicacion a
  JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
   SET a.IdPago = pg.IdPagoFactura,
       a.MontoActual = pg.MontoAplicado;

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_aplicacion
                  WHERE IdComprobante IS NULL OR NOT (MontoActual <=> MontoAnterior OR MontoActual <=> MontoNuevo)),
  'Lote 15B: una aplicación de pago no tiene su monto anterior ni el nuevo.');

-- 5. Cada detracción, por su estado y su constancia, con el depositante, el monto y la
--    observación anteriores (o ya los nuevos); el monto nuevo es el de su tasa sobre el total
--    menos las NC.
UPDATE tmp_l15b_detraccion t
  JOIN tmp_l15b_factura f ON f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = f.IdComprobante
   SET t.IdDetraccion = d.IdDetraccion,
       t.Registro = f.Registro;

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_detraccion t
                   LEFT JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
                  WHERE d.IdDetraccion IS NULL OR d.Estado <> t.Estado
                     OR NOT (d.NumeroConstancia <=> t.Constancia)
                     OR NOT (d.DepositadoPor <=> t.PorAnterior OR d.DepositadoPor <=> t.PorNuevo)
                     OR NOT (d.MontoDetraccion = t.MontoAnterior OR d.MontoDetraccion = t.MontoNuevo)
                     OR (t.ObservacionNueva IS NOT NULL
                         AND NOT (d.Observacion <=> t.ObservacionAnterior COLLATE utf8mb4_bin
                                  OR d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin))),
  'Lote 15B: una detracción no tiene su estado, constancia, depositante, monto u observación anterior.');

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_detraccion t
                   JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
                   JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante
                  WHERE t.MontoNuevo <> t.MontoAnterior
                    AND t.MontoNuevo <> ROUND((cp.Total - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                                                             FROM notacredito_referencia x
                                                            WHERE x.IdComprobanteFactura = cp.IdComprobante))
                                              * d.PorcentajeDetraccion / 100, 0)),
  'Lote 15B: el monto nuevo de una detracción no es el de su tasa sobre el total menos las NC.');

-- Huella de lo que no es del lote: al final debe ser la misma. De cada comprobante (total, pagos,
-- NC, ajustes y detracción) y de cada depósito (todo, y sus aplicaciones).
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_huella_comprobante;
CREATE TEMPORARY TABLE tmp_l15b_huella_comprobante (
  IdComprobante INT  NOT NULL PRIMARY KEY,
  Huella        TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_huella_comprobante (IdComprobante, Huella)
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
 WHERE cp.IdComprobante NOT IN (SELECT IdComprobante FROM tmp_l15b_factura);

DROP TEMPORARY TABLE IF EXISTS tmp_l15b_huella_deposito;
CREATE TEMPORARY TABLE tmp_l15b_huella_deposito (
  IdDeposito INT  NOT NULL PRIMARY KEY,
  Huella     TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l15b_huella_deposito (IdDeposito, Huella)
SELECT d.IdDepositoBancario,
       CONCAT_WS('|', d.IdBanco, COALESCE(d.IdCuentaEmpresa, ''), d.FechaAbono, d.MontoTotalDepositado, d.Moneda,
                 COALESCE(d.TipoCambio, ''), COALESCE(d.NumeroOperacion, ''), COALESCE(d.Canal, ''),
                 COALESCE(d.DepositadoPor, ''), COALESCE(d.HipervinculoVoucher, ''), COALESCE(d.Observacion, ''),
                 d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), ''))
  FROM depositosbanco d
 WHERE d.IdDepositoBancario NOT IN (SELECT IdDeposito FROM tmp_l15b_deposito WHERE IdDeposito IS NOT NULL);

-- ----------------------------------------------------------------------------- cambios

-- Cada valor que cambia (lo ya aplicado no se repite): la bitácora sale de aquí, y también la
-- auditoría de lo que se actualiza (un evento por registro, solo con los campos que cambian).
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_cambio;
CREATE TEMPORARY TABLE tmp_l15b_cambio (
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

-- Altas y aplicaciones, con el formato de la API.
DROP TEMPORARY TABLE IF EXISTS tmp_l15b_evento;
CREATE TEMPORARY TABLE tmp_l15b_evento (
  Orden     INT         NOT NULL AUTO_INCREMENT PRIMARY KEY,
  Accion    VARCHAR(20) NOT NULL,
  Entidad   VARCHAR(50) NOT NULL,
  IdEntidad INT         NOT NULL,
  Antes     JSON        NULL,
  Despues   JSON        NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------- 1. depósitos que se corrigen (H-09, H-10, H-39)

INSERT INTO tmp_l15b_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Numero, Anterior, Nuevo)
SELECT v.Hallazgo, 'depositosbanco', 'ACTUALIZAR', 'deposito', v.IdDeposito, v.Registro, v.Columna, v.Clave,
       v.Numero, v.Anterior, v.Nuevo
  FROM (SELECT t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave, x.Numero,
               CASE
                 WHEN x.Columna = 'NumeroOperacion' THEN 'H-09'
                 WHEN x.Columna = 'IdCuentaEmpresa' AND d.IdBanco = t.IdBancoNuevo THEN 'H-09'
                 ELSE t.Hallazgo
               END AS Hallazgo,
               CASE x.Columna
                 WHEN 'IdBanco' THEN CAST(d.IdBanco AS CHAR)
                 WHEN 'IdCuentaEmpresa' THEN CAST(d.IdCuentaEmpresa AS CHAR)
                 WHEN 'FechaAbono' THEN DATE_FORMAT(d.FechaAbono, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 'NumeroOperacion' THEN d.NumeroOperacion
                 ELSE d.Observacion
               END AS Anterior,
               CASE x.Columna
                 WHEN 'IdBanco' THEN CAST(t.IdBancoNuevo AS CHAR)
                 WHEN 'IdCuentaEmpresa' THEN CAST(t.IdCuenta AS CHAR)
                 WHEN 'FechaAbono' THEN DATE_FORMAT(t.FechaNueva, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(t.MontoNuevo AS CHAR)
                 WHEN 'NumeroOperacion' THEN COALESCE(t.OperacionNueva, d.NumeroOperacion)
                 ELSE COALESCE(t.ObservacionNueva, d.Observacion)
               END AS Nuevo
          FROM tmp_l15b_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'IdBanco' AS Columna, 'id_banco' AS Clave, 1 AS Numero
                      UNION ALL SELECT 2, 'IdCuentaEmpresa', 'id_cuenta_empresa', 1
                      UNION ALL SELECT 3, 'FechaAbono', 'fecha_abono', 0
                      UNION ALL SELECT 4, 'MontoTotalDepositado', 'monto_total', 0
                      UNION ALL SELECT 5, 'NumeroOperacion', 'numero_operacion', 0
                      UNION ALL SELECT 6, 'Observacion', 'observacion', 0) x
         WHERE t.Accion = 'CORREGIR') v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDeposito, v.N;

-- El monto solo sube (ningún depósito queda por debajo de lo aplicado); el banco y su cuenta
-- cambian juntos (el trigger exige que la cuenta sea del banco y la moneda del depósito).
UPDATE depositosbanco d
  JOIN tmp_l15b_deposito t ON t.IdDeposito = d.IdDepositoBancario AND t.Accion = 'CORREGIR'
   SET d.IdBanco = t.IdBancoNuevo,
       d.IdCuentaEmpresa = t.IdCuenta,
       d.FechaAbono = t.FechaNueva,
       d.MontoTotalDepositado = t.MontoNuevo,
       d.NumeroOperacion = COALESCE(t.OperacionNueva, d.NumeroOperacion),
       d.Observacion = COALESCE(t.ObservacionNueva, d.Observacion);

-- ----------------------------------------------------------------------------- 2. depósitos nuevos (H-38)

-- Con la cuenta de su banco y su canal (sin depositante, como los históricos).
UPDATE tmp_l15b_deposito t
   SET t.Crear = 1
 WHERE @lote041_aplica AND t.Accion = 'CREAR' AND t.IdDeposito IS NULL
   AND EXISTS (SELECT 1 FROM tmp_l15b_factura f WHERE f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo);

INSERT INTO depositosbanco
  (IdBanco, IdCuentaEmpresa, FechaAbono, MontoTotalDepositado, Moneda, NumeroOperacion, Canal, Observacion,
   Estado, RegistradoEn)
SELECT t.IdBancoNuevo, t.IdCuenta, t.FechaNueva, t.MontoNuevo, 'PEN', t.OperacionNueva, t.CanalNuevo,
       t.ObservacionNueva, 'VIGENTE', UTC_TIMESTAMP(6)
  FROM tmp_l15b_deposito t
 WHERE t.Crear
 ORDER BY t.FechaNueva, t.Clave;

UPDATE tmp_l15b_deposito t
  JOIN depositosbanco d
    ON d.IdBanco = t.IdBancoNuevo AND d.FechaAbono = t.FechaNueva AND d.OperacionVigente = t.OperacionNueva
  JOIN tmp_l15b_factura f ON f.Ruc = t.Ruc AND f.Correlativo = t.Correlativo
   SET t.IdDeposito = d.IdDepositoBancario,
       t.Registro = CONCAT('deposito ', d.IdDepositoBancario, ' (', f.Registro, ')')
 WHERE t.Crear;

INSERT INTO tmp_l15b_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'depositosbanco', 'CREAR', 'deposito', v.IdDeposito, v.Registro, v.Columna, v.Clave, NULL, v.Nuevo
  FROM (SELECT t.Hallazgo, t.IdDeposito, t.Registro, x.N, x.Columna, x.Clave,
               CASE x.Columna
                 WHEN 'IdBanco' THEN CAST(d.IdBanco AS CHAR)
                 WHEN 'IdCuentaEmpresa' THEN CAST(d.IdCuentaEmpresa AS CHAR)
                 WHEN 'FechaAbono' THEN DATE_FORMAT(d.FechaAbono, '%Y-%m-%d')
                 WHEN 'MontoTotalDepositado' THEN CAST(d.MontoTotalDepositado AS CHAR)
                 WHEN 'NumeroOperacion' THEN d.NumeroOperacion
                 WHEN 'Canal' THEN d.Canal
                 ELSE d.Observacion
               END AS Nuevo
          FROM tmp_l15b_deposito t
          JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
          CROSS JOIN (SELECT 1 AS N, 'IdBanco' AS Columna, 'id_banco' AS Clave
                      UNION ALL SELECT 2, 'IdCuentaEmpresa', 'id_cuenta_empresa'
                      UNION ALL SELECT 3, 'FechaAbono', 'fecha_abono'
                      UNION ALL SELECT 4, 'MontoTotalDepositado', 'monto_total'
                      UNION ALL SELECT 5, 'NumeroOperacion', 'numero_operacion'
                      UNION ALL SELECT 6, 'Canal', 'canal'
                      UNION ALL SELECT 7, 'Observacion', 'observacion') x
         WHERE t.Crear) v
 WHERE v.Nuevo IS NOT NULL
 ORDER BY v.IdDeposito, v.N;

-- Como la API al registrar un depósito: su foto.
INSERT INTO tmp_l15b_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'CREAR', 'deposito', d.IdDepositoBancario, NULL,
       JSON_OBJECT('id_cuenta_empresa', d.IdCuentaEmpresa, 'id_banco', d.IdBanco, 'moneda', d.Moneda,
                   'fecha_abono', DATE_FORMAT(d.FechaAbono, '%Y-%m-%d'),
                   'monto_total', CAST(d.MontoTotalDepositado AS CHAR), 'numero_operacion', d.NumeroOperacion,
                   'canal', d.Canal, 'depositado_por', d.DepositadoPor,
                   'hipervinculo_voucher', d.HipervinculoVoucher, 'tipo_cambio', CAST(d.TipoCambio AS CHAR),
                   'observacion', d.Observacion, 'estado', d.Estado)
  FROM tmp_l15b_deposito t
  JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
 WHERE t.Crear
 ORDER BY d.IdDepositoBancario;

-- ----------------------------------------------------------------------------- 3. aplicaciones que suben o se crean (H-10, H-38)

UPDATE tmp_l15b_aplicacion a
  JOIN tmp_l15b_deposito t ON t.Clave = a.Clave
   SET a.IdDeposito = t.IdDeposito
 WHERE a.IdDeposito IS NULL;

INSERT INTO tmp_l15b_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'ACTUALIZAR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave,
       CAST(IF(x.N = 1, pg.MontoAplicado, pg.MontoConsumidoDeposito) AS CHAR), CAST(a.MontoNuevo AS CHAR)
  FROM tmp_l15b_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'MontoAplicado' AS Columna, 'monto_aplicado' AS Clave
              UNION ALL SELECT 2, 'MontoConsumidoDeposito', 'monto_consumido') x
 WHERE a.MontoNuevo > pg.MontoAplicado
 ORDER BY a.IdPago, x.N;

-- El trigger iguala el consumo del depósito al monto aplicado (misma moneda).
UPDATE pagosfactura pg
  JOIN tmp_l15b_aplicacion a ON a.IdPago = pg.IdPagoFactura
   SET pg.MontoAplicado = a.MontoNuevo
 WHERE a.MontoNuevo > pg.MontoAplicado;

-- Las nuevas: el trigger exige factura, depósito vigente y monto disponible.
UPDATE tmp_l15b_aplicacion a
   SET a.Crear = 1
 WHERE @lote041_aplica AND a.IdPago IS NULL AND a.MontoAnterior IS NULL
   AND a.IdDeposito IS NOT NULL AND a.IdComprobante IS NOT NULL;

INSERT INTO pagosfactura (IdDepositoBancario, IdComprobante, MontoAplicado, AplicadoEn)
SELECT IdDeposito, IdComprobante, MontoNuevo, UTC_TIMESTAMP(6)
  FROM tmp_l15b_aplicacion
 WHERE Crear
 ORDER BY IdDeposito, IdComprobante;

UPDATE tmp_l15b_aplicacion a
  JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
   SET a.IdPago = pg.IdPagoFactura
 WHERE a.Crear;

INSERT INTO tmp_l15b_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT a.Hallazgo, 'pagosfactura', 'APLICAR', 'aplicacion_pago', a.IdPago,
       CONCAT('aplicacion ', a.IdPago, ' (', a.Registro, ')'), x.Columna, x.Clave, NULL,
       CAST(IF(x.N = 1, pg.IdDepositoBancario, pg.MontoAplicado) AS CHAR)
  FROM tmp_l15b_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
  CROSS JOIN (SELECT 1 AS N, 'IdDepositoBancario' AS Columna, 'id_deposito' AS Clave
              UNION ALL SELECT 2, 'MontoAplicado', 'monto_aplicado') x
 WHERE a.Crear
 ORDER BY a.IdPago, x.N;

-- Como la API al aplicar un depósito: la foto de la aplicación.
INSERT INTO tmp_l15b_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'APLICAR', 'aplicacion_pago', pg.IdPagoFactura, NULL,
       JSON_OBJECT('id_deposito', pg.IdDepositoBancario, 'id_comprobante', pg.IdComprobante,
                   'monto_aplicado', CAST(pg.MontoAplicado AS CHAR),
                   'monto_consumido', CAST(pg.MontoConsumidoDeposito AS CHAR),
                   'tipo_cambio_aplicado', CAST(pg.TipoCambioAplicado AS CHAR))
  FROM tmp_l15b_aplicacion a
  JOIN pagosfactura pg ON pg.IdPagoFactura = a.IdPago
 WHERE a.Crear
 ORDER BY pg.IdPagoFactura;

-- ----------------------------------------------------------------------------- 4. detracciones (H-10, H-21)

INSERT INTO tmp_l15b_cambio (Hallazgo, Tabla, Accion, Entidad, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT v.Hallazgo, 'detracciones', 'ACTUALIZAR', 'detraccion', v.IdDetraccion, v.Registro, v.Columna, v.Clave,
       v.Anterior, v.Nuevo
  FROM (SELECT t.Hallazgo, t.IdDetraccion, t.Registro, x.N, x.Columna, x.Clave,
               CASE x.N
                 WHEN 1 THEN d.DepositadoPor
                 WHEN 2 THEN CAST(d.MontoDetraccion AS CHAR)
                 ELSE d.Observacion
               END AS Anterior,
               CASE x.N
                 WHEN 1 THEN t.PorNuevo
                 WHEN 2 THEN CAST(t.MontoNuevo AS CHAR)
                 ELSE COALESCE(t.ObservacionNueva, d.Observacion)
               END AS Nuevo
          FROM tmp_l15b_detraccion t
          JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
          CROSS JOIN (SELECT 1 AS N, 'DepositadoPor' AS Columna, 'depositado_por' AS Clave
                      UNION ALL SELECT 2, 'MontoDetraccion', 'monto_detraccion'
                      UNION ALL SELECT 3, 'Observacion', 'observacion') x) v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDetraccion, v.N;

UPDATE detracciones d
  JOIN tmp_l15b_detraccion t ON t.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = t.PorNuevo,
       d.MontoDetraccion = t.MontoNuevo,
       d.Observacion = COALESCE(t.ObservacionNueva, d.Observacion)
 WHERE NOT (d.DepositadoPor <=> t.PorNuevo) OR d.MontoDetraccion <> t.MontoNuevo
    OR (t.ObservacionNueva IS NOT NULL AND NOT (d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin));

-- ----------------------------------------------------------------------------- comprobación final

-- Los saldos nuevos, como los calcula la API.
UPDATE tmp_l15b_factura f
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

UPDATE tmp_l15b_factura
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
  NOT EXISTS (SELECT 1 FROM tmp_l15b_factura WHERE NOT (Saldo <=> SaldoNuevo)),
  'Lote 15B: una factura del lote no quedó con su saldo nuevo.');

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                   LEFT JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
                  WHERE d.IdDepositoBancario IS NULL OR d.IdBanco <> t.IdBancoNuevo
                     OR NOT (d.IdCuentaEmpresa <=> t.IdCuenta) OR d.FechaAbono <> t.FechaNueva
                     OR d.MontoTotalDepositado <> t.MontoNuevo
                     OR (t.OperacionNueva IS NOT NULL AND NOT (d.NumeroOperacion <=> t.OperacionNueva))
                     OR (t.CanalNuevo IS NOT NULL AND NOT (d.Canal <=> t.CanalNuevo))
                     OR (t.ObservacionNueva IS NOT NULL
                         AND NOT (d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin))),
  'Lote 15B: un depósito no quedó con su banco, cuenta, fecha, monto, operación, canal u observación.');

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_aplicacion a
                   LEFT JOIN pagosfactura pg ON pg.IdDepositoBancario = a.IdDeposito AND pg.IdComprobante = a.IdComprobante
                  WHERE NOT (pg.MontoAplicado <=> a.MontoNuevo)),
  'Lote 15B: una aplicación de pago no quedó con su monto nuevo.');

-- Cada depósito del lote queda aplicado por completo y solo a facturas de su cliente.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN depositosbanco d ON d.IdDepositoBancario = t.IdDeposito
               WHERE d.MontoTotalDepositado <> (SELECT COALESCE(SUM(pg.MontoConsumidoDeposito), 0)
                                                  FROM pagosfactura pg
                                                 WHERE pg.IdDepositoBancario = d.IdDepositoBancario)),
  'Lote 15B: un depósito del lote no quedó aplicado por completo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l15b_deposito t
                JOIN tmp_l15b_cliente k ON k.Ruc = t.Ruc
                JOIN pagosfactura pg ON pg.IdDepositoBancario = t.IdDeposito
                JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
               WHERE NOT (cp.IdContratante <=> k.IdContratante)),
  'Lote 15B: un depósito del lote paga una factura de otro cliente.');

CALL sis_exigir(
  NOT @lote041_aplica
  OR NOT EXISTS (SELECT 1 FROM tmp_l15b_detraccion t
                   JOIN detracciones d ON d.IdDetraccion = t.IdDetraccion
                  WHERE NOT (d.DepositadoPor <=> t.PorNuevo) OR d.MontoDetraccion <> t.MontoNuevo
                     OR (t.ObservacionNueva IS NOT NULL
                         AND NOT (d.Observacion <=> t.ObservacionNueva COLLATE utf8mb4_bin))),
  'Lote 15B: una detracción no quedó con su depositante, monto u observación.');

-- Lo que no es del lote no cambia.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15b_huella_comprobante h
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
  'Lote 15B: cambió el total, un pago, una NC, un ajuste o la detracción de un comprobante ajeno al lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l15b_huella_deposito h
      LEFT JOIN depositosbanco d ON d.IdDepositoBancario = h.IdDeposito
     WHERE NOT (h.Huella <=> CONCAT_WS('|', d.IdBanco, COALESCE(d.IdCuentaEmpresa, ''), d.FechaAbono,
                 d.MontoTotalDepositado, d.Moneda, COALESCE(d.TipoCambio, ''), COALESCE(d.NumeroOperacion, ''),
                 COALESCE(d.Canal, ''), COALESCE(d.DepositadoPor, ''), COALESCE(d.HipervinculoVoucher, ''),
                 COALESCE(d.Observacion, ''), d.Estado,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdComprobante, pg.MontoAplicado)
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg WHERE pg.IdDepositoBancario = d.IdDepositoBancario), '')))),
  'Lote 15B: cambió un depósito ajeno al lote o una de sus aplicaciones.');

-- ----------------------------------------------------------------------------- bitácora y auditoría

-- Solo si todo lo anterior se cumplió.

-- Mismo formato que la API al actualizar un depósito, una aplicación o una detracción: un evento
-- por registro, solo con los campos que cambian.
INSERT INTO tmp_l15b_evento (Accion, Entidad, IdEntidad, Antes, Despues)
SELECT 'ACTUALIZAR', Entidad, IdEntidad,
       JSON_OBJECTAGG(Clave, IF(Numero, CAST(Anterior AS JSON), CAST(JSON_QUOTE(Anterior) AS JSON))),
       JSON_OBJECTAGG(Clave, IF(Numero, CAST(Nuevo AS JSON), CAST(JSON_QUOTE(Nuevo) AS JSON)))
  FROM tmp_l15b_cambio
 WHERE Accion = 'ACTUALIZAR'
 GROUP BY Entidad, IdEntidad
 ORDER BY MIN(Orden);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '041', Hallazgo, Tabla, Registro, Columna, Anterior, Nuevo
  FROM tmp_l15b_cambio
 ORDER BY Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_041', Accion, Entidad, CAST(IdEntidad AS CHAR), Antes, Despues, 'migracion-041'
  FROM tmp_l15b_evento
 ORDER BY Orden;

DROP TEMPORARY TABLE tmp_l15b_evento;
DROP TEMPORARY TABLE tmp_l15b_cambio;
DROP TEMPORARY TABLE tmp_l15b_huella_deposito;
DROP TEMPORARY TABLE tmp_l15b_huella_comprobante;
DROP TEMPORARY TABLE tmp_l15b_factura;
DROP TEMPORARY TABLE tmp_l15b_saldo;
DROP TEMPORARY TABLE tmp_l15b_detraccion;
DROP TEMPORARY TABLE tmp_l15b_aplicacion;
DROP TEMPORARY TABLE tmp_l15b_deposito;
DROP TEMPORARY TABLE tmp_l15b_cuenta;
DROP TEMPORARY TABLE tmp_l15b_cliente;

COMMIT;
