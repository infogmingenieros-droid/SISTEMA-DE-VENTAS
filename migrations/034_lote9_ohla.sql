-- =============================================================================
-- 034_lote9_ohla.sql
--
-- Objetivo : lote 9, carpeta CONTRATOS/OHLA (vacía: no hay contrato firmado):
--            OBRASCON HUARTE LAIN S.A.SUC.DEL PERU (RUC 20425123115), con los datos que
--            Eleazar verificó el 2026-12-07 en los PDF de SUNAT de sus 11 facturas y 3 NC,
--            sus 9 constancias SPOT y los estados de cuenta del BCP (cta. 191-2408553-0-17).
--            Diagnóstico previo: docs/db/verificacion_lote9_ohla.sql (solo lectura).
--
--   1. H-12: la dirección del cliente queda como en los PDF («URB. MIRAFLORES», con espacio).
--   2. Proyecto (H-13), con el mismo ID: «PLAN DE CIERRE INSTACIONES AUXILIARES RV4» pasa a su
--      nombre oficial, con ámbito en los departamentos de la Red Vial N° 4 (Áncash, La
--      Libertad y Lima, como el proyecto 43). Sigue en AMBIENTAL y sin contrato.
--   3. Catálogo: nuevo tipo de entregable AMBIENTAL / «Levantamiento topográfico». Pasan a él
--      E001-205, E001-208 (estaba en PAC / Propuesta técnica), E001-213, E001-226 (por su
--      parte de mayor importe) y la NC E001-57, que sigue a su factura. El plan de cierre y su
--      acompañamiento siguen en «Plan de cierre».
--   4. H-30: la NC E001-51 se emitió el 23/02/2022 (decía 22/02/2022).
--   5. H-18: E001-192 es al contado; las otras 10 facturas, al crédito con la cuota de su PDF.
--      La cuota original de E001-226 (S/ 26,443.00, su valor de venta) la corrige la NC tipo
--      13 E001-57, que registra la vigente: S/ 27,458.74 al 18/07/2023.
--   6. H-31: observación «CREDITO A 7 DIAS» de E001-193, E001-194 y E001-200.
--   7. H-21: las 9 detracciones registradas las depositó el cliente, con el código de su
--      constancia (022; 037 en E001-215) y su número de operación.
--   8. Depósitos: H-09, número de operación y canal (Telecrédito) de los 8 abonos; H-34
--      (nuevo), fecha del estado de cuenta en 2 de ellos; el voucher equivocado del abono de
--      E001-204 y E001-205 (el estado de cuenta de febrero de 2023) se quita.
--   Sin cambios: montos, pagos y aplicaciones, constancias, el saldo de E001-200 (H-28), la
--   cuenta de destino y ningún ID. No se crea ningún contrato.
--
-- Antes de cambiar nada verifica el cliente por RUC y su facturado neto; su dirección; el
-- proyecto por su cliente y su nombre (actual u oficial), su línea, sin otros clientes, sin
-- otra ubicación ni contratos; que el cliente y el proyecto solo tengan los comprobantes del
-- lote, sin contrato y con su dirección; el entregable de cada línea (el anterior o el nuevo);
-- las notas de crédito y las facturas que modifican; la fecha de emisión, la condición de
-- pago, las cuotas y la observación (vacías o ya las nuevas); las detracciones y los
-- depósitos con su valor anterior (o el nuevo). Si algo no coincide, se detiene sin cambios.
-- Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_034», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '034'): restaurar la dirección, el nombre del
--            proyecto, los entregables, la fecha de la NC, la condición de pago, las
--            observaciones, las detracciones y los depósitos; borrar las cuotas, las
--            ubicaciones y el tipo de entregable nuevo (después de devolver sus líneas).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_oh_cliente;
CREATE TEMPORARY TABLE tmp_oh_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente (no cambia)'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_cliente (Ruc, Neto) VALUES
  ('20425123115', 369970.12);

-- Dirección del cliente: el texto actual y el de los PDF de SUNAT.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_direccion;
CREATE TEMPORARY TABLE tmp_oh_direccion (
  DireccionAnterior VARCHAR(500) NOT NULL,
  DireccionNueva    VARCHAR(500) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_direccion (DireccionAnterior, DireccionNueva) VALUES
  ('AV. 28 DE JULIO 150 URB.MIRAFLORES DPTO. 7MO LIMA-LIMA-MIRAFLORES', 'AV. 28 DE JULIO 150 URB. MIRAFLORES DPTO. 7MO LIMA-LIMA-MIRAFLORES');

DROP TEMPORARY TABLE IF EXISTS tmp_oh_proyecto;
CREATE TEMPORARY TABLE tmp_oh_proyecto (
  NombreActual  VARCHAR(500)  NOT NULL,
  NombreOficial VARCHAR(500)  NOT NULL,
  Linea         VARCHAR(20)   NOT NULL COMMENT 'No cambia: se verifica',
  Neto          DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto esperado del servicio'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_proyecto (NombreActual, NombreOficial, Linea, Neto) VALUES
  ('PLAN DE CIERRE INSTACIONES AUXILIARES RV4', 'Plan de Cierre de Instalaciones Auxiliares, Acompañamiento y Levantamiento Topográfico - Red Vial N° 4 (Pativilca - Puerto Salaverry)', 'AMBIENTAL', 369970.12);

-- Red Vial N° 4 (Pativilca - Puerto Salaverry): Áncash, La Libertad y Lima.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_ubicacion;
CREATE TEMPORARY TABLE tmp_oh_ubicacion (
  CodigoUbigeo VARCHAR(6) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_ubicacion (CodigoUbigeo) VALUES
  ('02'),
  ('13'),
  ('15');

-- Tipo de entregable nuevo del catálogo (se crea si no existe).
DROP TEMPORARY TABLE IF EXISTS tmp_oh_entregable;
CREATE TEMPORARY TABLE tmp_oh_entregable (
  Linea  VARCHAR(20)  NOT NULL,
  Codigo VARCHAR(30)  NOT NULL,
  Nombre VARCHAR(150) NOT NULL,
  PRIMARY KEY (Linea, Codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_entregable (Linea, Codigo, Nombre) VALUES
  ('AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO', 'Levantamiento topográfico');

-- Todos los comprobantes del cliente y del proyecto, con el entregable de todas sus líneas:
-- el anterior y el nuevo (iguales si no cambia).
DROP TEMPORARY TABLE IF EXISTS tmp_oh_comprobante;
CREATE TEMPORARY TABLE tmp_oh_comprobante (
  CodigoSunat        CHAR(2)     NOT NULL,
  Serie              CHAR(4)     NOT NULL,
  Correlativo        INT         NOT NULL,
  LineaAnterior      VARCHAR(20) NOT NULL,
  EntregableAnterior VARCHAR(30) NOT NULL,
  Linea              VARCHAR(20) NOT NULL,
  Entregable         VARCHAR(30) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_comprobante (CodigoSunat, Serie, Correlativo, LineaAnterior, EntregableAnterior, Linea, Entregable) VALUES
  ('01', 'E001', 192, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 193, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 194, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 198, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 200, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 204, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 205, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('01', 'E001', 208, 'PAC', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('01', 'E001', 213, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('01', 'E001', 215, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('01', 'E001', 226, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('07', 'E001', 51, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('07', 'E001', 52, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'PLAN_CIERRE'),
  ('07', 'E001', 57, 'AMBIENTAL', 'PLAN_CIERRE', 'AMBIENTAL', 'LEVANTAMIENTO_TOPOGRAFICO');

-- Notas de crédito del lote y la factura que modifica cada una (no cambian: se verifican).
DROP TEMPORARY TABLE IF EXISTS tmp_oh_nota;
CREATE TEMPORARY TABLE tmp_oh_nota (
  Serie              CHAR(4)       NOT NULL,
  Correlativo        INT           NOT NULL,
  SerieFactura       CHAR(4)       NOT NULL,
  CorrelativoFactura INT           NOT NULL,
  CodigoTipoNota     CHAR(2)       NOT NULL,
  MontoAfectado      DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_nota (Serie, Correlativo, SerieFactura, CorrelativoFactura, CodigoTipoNota, MontoAfectado) VALUES
  ('E001', 51, 'E001', 192, '01', 43837.47),
  ('E001', 52, 'E001', 193, '01', 43837.47),
  ('E001', 57, 'E001', 226, '13', 0.00);

-- Fecha de emisión según el PDF de SUNAT.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_fecha;
CREATE TEMPORARY TABLE tmp_oh_fecha (
  CodigoSunat   CHAR(2) NOT NULL,
  Serie         CHAR(4) NOT NULL,
  Correlativo   INT     NOT NULL,
  FechaAnterior DATE    NOT NULL,
  FechaNueva    DATE    NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_fecha (CodigoSunat, Serie, Correlativo, FechaAnterior, FechaNueva) VALUES
  ('07', 'E001', 51, '2022-02-22', '2022-02-23');

DROP TEMPORARY TABLE IF EXISTS tmp_oh_condicion;
CREATE TEMPORARY TABLE tmp_oh_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 192, 'CONTADO'),
  ('E001', 193, 'CREDITO'),
  ('E001', 194, 'CREDITO'),
  ('E001', 198, 'CREDITO'),
  ('E001', 200, 'CREDITO'),
  ('E001', 204, 'CREDITO'),
  ('E001', 205, 'CREDITO'),
  ('E001', 208, 'CREDITO'),
  ('E001', 213, 'CREDITO'),
  ('E001', 215, 'CREDITO'),
  ('E001', 226, 'CREDITO');

-- Cuotas de los PDF de SUNAT, de facturas y de notas tipo 13. El cronograma vigente de una
-- factura (el de su última NC tipo 13, si la tiene) suma su total menos la detracción.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_cuota;
CREATE TEMPORARY TABLE tmp_oh_cuota (
  CodigoSunat      CHAR(2)          NOT NULL,
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_cuota (CodigoSunat, Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('01', 'E001', 193, 1, '2022-03-04', 43837.47),
  ('01', 'E001', 194, 1, '2022-03-04', 38577.47),
  ('01', 'E001', 198, 1, '2022-04-20', 9644.37),
  ('01', 'E001', 200, 1, '2022-06-02', 25494.36),
  ('01', 'E001', 204, 1, '2022-07-08', 25494.36),
  ('01', 'E001', 205, 1, '2022-07-27', 71256.49),
  ('01', 'E001', 208, 1, '2022-09-15', 17814.37),
  ('01', 'E001', 213, 1, '2022-11-15', 71256.49),
  ('01', 'E001', 215, 1, '2023-01-03', 38577.47),
  ('01', 'E001', 226, 1, '2023-07-18', 26443.00),
  ('07', 'E001', 57, 1, '2023-07-18', 27458.74);

-- Observación del PDF de SUNAT.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_observacion;
CREATE TEMPORARY TABLE tmp_oh_observacion (
  CodigoSunat CHAR(2)      NOT NULL,
  Serie       CHAR(4)      NOT NULL,
  Correlativo INT          NOT NULL,
  Observacion VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 193, 'CREDITO A 7 DIAS'),
  ('01', 'E001', 194, 'CREDITO A 7 DIAS'),
  ('01', 'E001', 200, 'CREDITO A 7 DIAS');

-- Detracciones registradas según su constancia SPOT: la constancia, el cálculo, la fecha y
-- el monto depositado no cambian (se verifican); quién depositó, el código y el número de
-- operación se completan. E001-204 y E001-205 se pagaron en la misma operación.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_detraccion;
CREATE TEMPORARY TABLE tmp_oh_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  Porcentaje      DECIMAL(5,2)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  DepositadoPor   VARCHAR(10)   NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 194, '160966208', 12.00, 5260.00, '2022-02-28', 5260.00, 'CLIENTE', '022', 'Operación 1576400492'),
  ('E001', 198, '165941062', 12.00, 1315.00, '2022-04-28', 1315.00, 'CLIENTE', '022', 'Operación 1602231351'),
  ('E001', 200, '170466289', 12.00, 3477.00, '2022-06-16', 3477.00, 'CLIENTE', '022', 'Operación 1625062592'),
  ('E001', 204, '173761462', 12.00, 3477.00, '2022-07-27', 3477.00, 'CLIENTE', '022', 'Operación 1647255570'),
  ('E001', 205, '173761463', 12.00, 9717.00, '2022-07-27', 9717.00, 'CLIENTE', '022', 'Operación 1647255570'),
  ('E001', 208, '179498900', 12.00, 2429.00, '2022-09-29', 2429.00, 'CLIENTE', '022', 'Operación 1680372940'),
  ('E001', 213, '184268859', 12.00, 9717.00, '2022-11-18', 9717.00, 'CLIENTE', '022', 'Operación 1707207165'),
  ('E001', 215, '189381631', 12.00, 5260.00, '2023-01-06', 5260.00, 'CLIENTE', '037', 'Operación 1728189604'),
  ('E001', 226, '205941012', 12.00, 3744.00, '2023-07-21', 3744.00, 'CLIENTE', '022', 'Operación 1825418181');

-- Depósitos según los estados de cuenta: el abono vigente aplicado a cada factura en ese
-- banco y fecha (la anterior o la del estado de cuenta), con su monto y su aplicación (no
-- cambian), recibe la fecha, el número de operación y el canal del estado de cuenta. Si
-- VoucherAnterior tiene valor, ese voucher se quita. Un abono que paga dos facturas figura
-- una vez por factura, con los mismos datos del abono.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_deposito;
CREATE TEMPORARY TABLE tmp_oh_deposito (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Banco           VARCHAR(50)   NOT NULL,
  FechaAnterior   DATE          NOT NULL,
  FechaAbono      DATE          NOT NULL,
  MontoDeposito   DECIMAL(18,2) NOT NULL,
  MontoAplicado   DECIMAL(18,2) NOT NULL,
  OperacionNueva  VARCHAR(100)  NOT NULL,
  CanalNuevo      VARCHAR(20)   NOT NULL,
  VoucherAnterior VARCHAR(1000) NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_deposito (Serie, Correlativo, Banco, FechaAnterior, FechaAbono, MontoDeposito, MontoAplicado, OperacionNueva, CanalNuevo, VoucherAnterior) VALUES
  ('E001', 194, 'BCP', '2022-02-25', '2022-02-25', 38577.47, 38577.47, '308432', 'TRANSFERENCIA', NULL),
  ('E001', 198, 'BCP', '2022-05-15', '2022-05-17', 9644.37, 9644.37, '613878', 'TRANSFERENCIA', NULL),
  ('E001', 200, 'BCP', '2022-06-14', '2022-06-14', 24441.36, 24441.36, '858772', 'TRANSFERENCIA', NULL),
  ('E001', 204, 'BCP', '2023-02-06', '2022-07-27', 96750.85, 25494.36, '132634', 'TRANSFERENCIA', 'https://drive.google.com/file/d/1IbIY0fDFam2oFRkz0xGueWBthM6DJ1Hn/view?usp=drive_link'),
  ('E001', 205, 'BCP', '2023-02-06', '2022-07-27', 96750.85, 71256.49, '132634', 'TRANSFERENCIA', 'https://drive.google.com/file/d/1IbIY0fDFam2oFRkz0xGueWBthM6DJ1Hn/view?usp=drive_link'),
  ('E001', 208, 'BCP', '2022-10-17', '2022-10-17', 17814.37, 17814.37, '117617', 'TRANSFERENCIA', NULL),
  ('E001', 213, 'BCP', '2022-11-10', '2022-11-10', 71256.49, 71256.49, '643714', 'TRANSFERENCIA', NULL),
  ('E001', 215, 'BCP', '2023-02-21', '2023-02-21', 38577.47, 38577.47, '279776', 'TRANSFERENCIA', NULL),
  ('E001', 226, 'BCP', '2023-08-18', '2023-08-18', 27458.74, 27458.74, '536445', 'TRANSFERENCIA', NULL);

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote034_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_oh_cliente t ON t.Ruc = c.NroDocumento);
SET @lote034_aplica = @lote034_cliente IS NOT NULL;
SET @lote034_neto_cliente = (SELECT Neto FROM tmp_oh_cliente);

-- 0. Control: el facturado neto de todo el cliente.
CALL sis_exigir(
  NOT @lote034_aplica
  OR @lote034_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote034_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote034_cliente),
  'Lote 9: el facturado neto del cliente no coincide con el del diagnóstico.');

-- Control de los pagos del cliente: no deben cambiar.
SET @lote034_pagos = (
  SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                '|', COALESCE(SUM(d.MontoTotalDepositado), 0))
    FROM pagosfactura pg
    JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
    JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
   WHERE cp.IdContratante = @lote034_cliente);

-- 1. Dirección del cliente: con el texto anterior o, si ya se aplicó, el nuevo; principal y
--    activa.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_direccion_resuelta;
CREATE TEMPORARY TABLE tmp_oh_direccion_resuelta (
  IdDireccion INT          NOT NULL PRIMARY KEY,
  Registro    VARCHAR(100) NOT NULL,
  Actual      VARCHAR(500) NOT NULL,
  Nueva       VARCHAR(500) NOT NULL,
  EsPrincipal TINYINT      NOT NULL,
  Activa      TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_direccion_resuelta (IdDireccion, Registro, Actual, Nueva, EsPrincipal, Activa)
SELECT d.IdDireccion, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'), d.Direccion,
       t.DireccionNueva, d.EsPrincipal, d.Activa
  FROM contratantedirecciones d
  JOIN tmp_oh_direccion t
    ON d.Direccion = t.DireccionAnterior COLLATE utf8mb4_bin OR d.Direccion = t.DireccionNueva COLLATE utf8mb4_bin
 WHERE d.IdContratante = @lote034_cliente;

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = 1 FROM tmp_oh_direccion_resuelta),
  'Lote 9: la dirección del cliente no se encontró (texto anterior o nuevo) o es ambigua.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_direccion_resuelta WHERE EsPrincipal <> 1 OR Activa <> 1),
  'Lote 9: la dirección del lote no es la principal activa del cliente.');

-- 2. Proyecto del lote: por su cliente y su nombre actual o, si ya se aplicó, el oficial; con
--    su línea, sin otros clientes, sin otra ubicación y sin contratos.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_oh_proyecto_resuelto (
  IdProyecto      INT               NOT NULL PRIMARY KEY,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_proyecto_resuelto (IdProyecto, NombreOficial, LineaActual, IdLineaServicio, Neto)
SELECT p.IdProyecto, t.NombreOficial, p.IdLineaServicio, l.IdLineaServicio, t.Neto
  FROM tmp_oh_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote034_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = 1 FROM tmp_oh_proyecto_resuelto),
  'Lote 9: el proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_proyecto_resuelto
               WHERE IdLineaServicio IS NULL OR NOT (LineaActual <=> IdLineaServicio)),
  'Lote 9: el proyecto no tiene la línea de servicio indicada.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote034_cliente),
  'Lote 9: el proyecto está vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_oh_ubicacion u WHERE u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 9: el proyecto ya tiene otra ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos c JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = c.IdProyecto),
  'Lote 9: el proyecto tiene contratos (el lote no registra ninguno).');

SET @lote034_proyecto = (SELECT IdProyecto FROM tmp_oh_proyecto_resuelto);

-- 3. Tipo de entregable nuevo (solo si el cliente existe): su línea existe; si ya existe, está
--    activo y con su nombre.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_oh_entregable_resuelto (
  Clave            VARCHAR(60)       NOT NULL PRIMARY KEY,
  IdLineaServicio  SMALLINT UNSIGNED NULL,
  Codigo           VARCHAR(30)       NOT NULL,
  Nombre           VARCHAR(150)      NOT NULL,
  IdTipoEntregable SMALLINT UNSIGNED NULL,
  NombreActual     VARCHAR(150)      NULL,
  Activo           TINYINT           NULL,
  Nuevo            TINYINT UNSIGNED  NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_entregable_resuelto
  (Clave, IdLineaServicio, Codigo, Nombre, IdTipoEntregable, NombreActual, Activo, Nuevo)
SELECT CONCAT(t.Linea, '/', t.Codigo), l.IdLineaServicio, t.Codigo, t.Nombre, e.IdTipoEntregable, e.Nombre,
       e.Activo, e.IdTipoEntregable IS NULL
  FROM tmp_oh_entregable t
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Codigo
 WHERE @lote034_aplica;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_entregable_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 9: la línea del tipo de entregable nuevo no existe en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_entregable_resuelto
               WHERE IdTipoEntregable IS NOT NULL AND (Activo <> 1 OR NombreActual <> Nombre COLLATE utf8mb4_bin)),
  'Lote 9: el tipo de entregable nuevo ya existe con otro nombre o inactivo.');

-- 4. Comprobantes del lote: existen, son del cliente, están en el proyecto, sin contrato y
--    con la dirección del lote; el cliente y el proyecto no tienen otros; cada línea tiene el
--    entregable anterior o, si ya se aplicó, el nuevo. Sin el cliente no se resuelve ninguno
--    (los mismos números pueden ser de otro cliente en otra base).
DROP TEMPORARY TABLE IF EXISTS tmp_oh_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_oh_comprobante_resuelto (
  IdComprobante  INT               NOT NULL PRIMARY KEY,
  CodigoSunat    CHAR(2)           NOT NULL,
  Serie          CHAR(4)           NOT NULL,
  Correlativo    INT               NOT NULL,
  Registro       VARCHAR(100)      NOT NULL,
  IdContratante  INT               NOT NULL,
  IdProyecto     INT               NULL,
  IdDireccion    INT               NULL,
  FechaEmision   DATE              NOT NULL,
  Total          DECIMAL(18,2)     NOT NULL,
  IdAnterior     SMALLINT UNSIGNED NULL,
  IdNuevo        SMALLINT UNSIGNED NULL,
  PorCrear       TINYINT UNSIGNED  NOT NULL DEFAULT 0,
  CodigoAnterior VARCHAR(60)       NOT NULL,
  CodigoNuevo    VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, IdContratante, IdProyecto, IdDireccion,
   FechaEmision, Total, IdAnterior, IdNuevo, PorCrear, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), cp.IdContratante, cp.IdProyecto,
       cp.IdDireccion, cp.FechaEmision, cp.Total, ea.IdTipoEntregable, en.IdTipoEntregable,
       en.IdTipoEntregable IS NULL
         AND EXISTS (SELECT 1 FROM tmp_oh_entregable x WHERE x.Linea = t.Linea AND x.Codigo = t.Entregable),
       CONCAT(t.LineaAnterior, '/', t.EntregableAnterior), CONCAT(t.Linea, '/', t.Entregable)
  FROM tmp_oh_comprobante t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.EntregableAnterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Entregable
 WHERE @lote034_aplica;

SET @lote034_comprobantes = (SELECT COUNT(*) FROM tmp_oh_comprobante);

CALL sis_exigir(
  NOT @lote034_aplica
  OR (SELECT COUNT(*) = @lote034_comprobantes FROM tmp_oh_comprobante_resuelto),
  'Lote 9: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_comprobante_resuelto WHERE IdContratante <> @lote034_cliente),
  'Lote 9: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_comprobante_resuelto WHERE NOT (IdProyecto <=> @lote034_proyecto)),
  'Lote 9: algún comprobante del lote no está en el proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdContratante = @lote034_cliente OR cp.IdProyecto = @lote034_proyecto)
       AND NOT EXISTS (SELECT 1 FROM tmp_oh_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 9: el cliente o el proyecto tienen comprobantes que no figuran en el lote.');

-- Ninguno tiene contrato: están en el proyecto, que no tiene contratos, y la base exige que
-- el contrato de un comprobante sea de su mismo proyecto.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_comprobante_resuelto c
     WHERE NOT (c.IdDireccion <=> (SELECT d.IdDireccion FROM tmp_oh_direccion_resuelta d))),
  'Lote 9: un comprobante del lote no tiene la dirección del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_comprobante_resuelto
               WHERE IdAnterior IS NULL OR (IdNuevo IS NULL AND PorCrear = 0)),
  'Lote 9: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT COALESCE(cc.IdTipoEntregable = c.IdAnterior OR cc.IdTipoEntregable = c.IdNuevo, FALSE))),
  'Lote 9: una línea de un comprobante del lote no tiene el entregable anterior ni el nuevo.');

-- 5. Notas de crédito: cada una modifica solo su factura, con su tipo y su importe; las
--    facturas del lote no tienen otras.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_nota_resuelta;
CREATE TEMPORARY TABLE tmp_oh_nota_resuelta (
  IdNC      INT NOT NULL PRIMARY KEY,
  IdFactura INT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_nota_resuelta (IdNC, IdFactura)
SELECT nc.IdComprobante, f.IdComprobante
  FROM tmp_oh_nota t
  JOIN comprobantespago nc ON nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
  JOIN tiposcomprobante tn ON tn.IdTipoComprobante = nc.IdTipoComprobante AND tn.CodigoSunat = '07'
  JOIN comprobantespago f ON f.Serie = t.SerieFactura AND f.Correlativo = t.CorrelativoFactura
  JOIN tiposcomprobante tf ON tf.IdTipoComprobante = f.IdTipoComprobante AND tf.CodigoSunat = '01'
  JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante AND n.CodigoTipoNota = t.CodigoTipoNota
  JOIN notacredito_referencia x
    ON x.IdComprobanteNC = nc.IdComprobante AND x.IdComprobanteFactura = f.IdComprobante
   AND x.MontoAfectado = t.MontoAfectado
 WHERE nc.IdContratante = @lote034_cliente;

SET @lote034_notas = (SELECT COUNT(*) FROM tmp_oh_nota);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_notas FROM tmp_oh_nota_resuelta),
  'Lote 9: una nota de crédito del lote no modifica su factura con el tipo y el importe esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_oh_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)
     WHERE NOT EXISTS (SELECT 1 FROM tmp_oh_nota_resuelta n
                        WHERE n.IdNC = x.IdComprobanteNC AND n.IdFactura = x.IdComprobanteFactura)),
  'Lote 9: hay notas de crédito sobre las facturas del lote que no figuran en el lote.');

-- 6. Fecha de emisión: la anterior o, si ya se aplicó, la nueva. Una NC no queda antes que
--    las facturas que modifica.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_fecha_resuelta;
CREATE TEMPORARY TABLE tmp_oh_fecha_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Actual        DATE         NOT NULL,
  Anterior      DATE         NOT NULL,
  Nueva         DATE         NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_fecha_resuelta (IdComprobante, Registro, Actual, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, c.FechaEmision, t.FechaAnterior, t.FechaNueva
  FROM tmp_oh_fecha t
  JOIN tmp_oh_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote034_fechas = (SELECT COUNT(*) FROM tmp_oh_fecha);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_fechas FROM tmp_oh_fecha_resuelta),
  'Lote 9: algún comprobante con fecha por corregir no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_fecha_resuelta WHERE Actual <> Anterior AND Actual <> Nueva),
  'Lote 9: un comprobante no tiene la fecha de emisión anterior ni la nueva.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_fecha_resuelta r
      JOIN notacredito_referencia x ON x.IdComprobanteNC = r.IdComprobante
      JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
     WHERE r.Nueva < f.FechaEmision),
  'Lote 9: la fecha nueva de una nota de crédito es anterior a la de su factura.');

-- 7. Condición de pago: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_oh_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, cp.CondicionPago, t.Condicion
  FROM tmp_oh_condicion t
  JOIN tmp_oh_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote034_condiciones = (SELECT COUNT(*) FROM tmp_oh_condicion);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_condiciones FROM tmp_oh_condicion_resuelta),
  'Lote 9: alguna factura con condición de pago no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 9: una factura del lote ya tiene otra condición de pago.');

-- 8. Cuotas: el comprobante no tiene ninguna o ya tiene exactamente las del lote. Las de una
--    NC solo si es tipo 13. El cronograma vigente (el de la NC tipo 13 de la factura, si lo
--    tiene) suma el total menos la detracción, y la factura queda al crédito.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_oh_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT c.IdComprobante, c.Registro, t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_oh_cuota t
  JOIN tmp_oh_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote034_cuotas = (SELECT COUNT(*) FROM tmp_oh_cuota);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_cuotas FROM tmp_oh_cuota_resuelta),
  'Lote 9: algún comprobante con cuotas no figura en el lote.');

DROP TEMPORARY TABLE IF EXISTS tmp_oh_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_oh_cuota_comprobante (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  IdFactura     INT           NULL COMMENT 'La propia factura, o la que modifica la NC',
  EsNota        TINYINT       NOT NULL,
  Cuotas        INT           NOT NULL,
  Suma          DECIMAL(18,2) NOT NULL,
  Existentes    INT           NOT NULL DEFAULT 0,
  Vigente       TINYINT       NOT NULL DEFAULT 1
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_cuota_comprobante (IdComprobante, Registro, IdFactura, EsNota, Cuotas, Suma)
SELECT r.IdComprobante, MIN(r.Registro), COALESCE(MIN(n.IdFactura), IF(MIN(c.CodigoSunat) = '01', r.IdComprobante, NULL)),
       MIN(c.CodigoSunat) = '07', COUNT(*), SUM(r.Monto)
  FROM tmp_oh_cuota_resuelta r
  JOIN tmp_oh_comprobante_resuelto c ON c.IdComprobante = r.IdComprobante
  LEFT JOIN tmp_oh_nota_resuelta n ON n.IdNC = r.IdComprobante
 GROUP BY r.IdComprobante;

UPDATE tmp_oh_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante),
       k.Vigente = NOT EXISTS (SELECT 1 FROM tmp_oh_nota_resuelta n
                                 JOIN tmp_oh_cuota_resuelta r ON r.IdComprobante = n.IdNC
                                WHERE k.EsNota = 0 AND n.IdFactura = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_cuota_comprobante k
      LEFT JOIN notascredito n ON n.IdComprobanteNC = k.IdComprobante
     WHERE k.EsNota = 1 AND (k.IdFactura IS NULL OR NOT (n.CodigoTipoNota <=> '13'))),
  'Lote 9: solo una nota de crédito tipo 13 del lote registra cuotas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_oh_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_oh_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 9: un comprobante del lote ya tiene otras cuotas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_cuota_comprobante k
      JOIN comprobantespago f ON f.IdComprobante = k.IdFactura
      LEFT JOIN detracciones d ON d.IdComprobante = k.IdFactura
     WHERE k.Vigente = 1 AND k.Suma <> f.Total - COALESCE(d.MontoDetraccion, 0)),
  'Lote 9: el cronograma vigente de una factura no suma el total menos la detracción.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_cuota_comprobante k
     WHERE NOT EXISTS (SELECT 1 FROM tmp_oh_condicion_resuelta c
                        WHERE c.IdComprobante = k.IdFactura AND c.Nueva = 'CREDITO')),
  'Lote 9: una factura con cuotas no queda al crédito.');

-- 9. Observación: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_oh_observacion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Actual        VARCHAR(500) NULL,
  Nueva         VARCHAR(500) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_observacion_resuelta (IdComprobante, Registro, Actual, Nueva)
SELECT c.IdComprobante, c.Registro, cp.Observacion, t.Observacion
  FROM tmp_oh_observacion t
  JOIN tmp_oh_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote034_observaciones = (SELECT COUNT(*) FROM tmp_oh_observacion);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_observaciones FROM tmp_oh_observacion_resuelta),
  'Lote 9: algún comprobante con observación no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_observacion_resuelta
               WHERE NOT (COALESCE(TRIM(Actual), '') = '' OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 9: un comprobante del lote ya tiene otra observación.');

-- 10. Detracciones: registradas con la constancia, el cálculo, la fecha y el monto depositado
--     de su constancia; quién depositó, el código y la observación están vacíos o ya son los
--     nuevos. Las facturas sin constancia (anuladas) tienen la detracción como no aplica.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_oh_detraccion_resuelta (
  IdDetraccion       INT           NOT NULL PRIMARY KEY,
  IdComprobante      INT           NOT NULL,
  Registro           VARCHAR(100)  NOT NULL,
  Estado             VARCHAR(20)   NOT NULL,
  Constancia         VARCHAR(100)  NULL,
  Porcentaje         DECIMAL(5,2)  NULL,
  MontoDetraccion    DECIMAL(18,2) NULL,
  FechaDetraccion    DATE          NULL,
  MontoDepositado    DECIMAL(18,2) NULL,
  PorActual          VARCHAR(10)   NULL,
  CodigoActual       CHAR(3)       NULL,
  ObservacionActual  VARCHAR(500)  NULL,
  ConstanciaEsperada VARCHAR(100)  NOT NULL,
  PorcentajeEsperado DECIMAL(5,2)  NOT NULL,
  MontoEsperado      DECIMAL(18,2) NOT NULL,
  FechaEsperada      DATE          NOT NULL,
  DepositadoEsperado DECIMAL(18,2) NOT NULL,
  PorNuevo           VARCHAR(10)   NOT NULL,
  CodigoNuevo        CHAR(3)       NOT NULL,
  ObservacionNueva   VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_detraccion_resuelta
  (IdDetraccion, IdComprobante, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion,
   MontoDepositado, PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado,
   MontoEsperado, FechaEsperada, DepositadoEsperado, PorNuevo, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, c.IdComprobante, c.Registro, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.MontoDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio,
       d.Observacion, t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado,
       t.DepositadoPor, t.Codigo, t.Observacion
  FROM tmp_oh_detraccion t
  JOIN tmp_oh_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote034_detracciones = (SELECT COUNT(*) FROM tmp_oh_detraccion);

CALL sis_exigir(
  NOT @lote034_aplica OR (SELECT COUNT(*) = @lote034_detracciones FROM tmp_oh_detraccion_resuelta),
  'Lote 9: alguna detracción del lote no existe o no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 9: una detracción no tiene la constancia, el cálculo, el depósito, el depositante o la observación esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_comprobante_resuelto c
      LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
     WHERE c.CodigoSunat = '01'
       AND NOT EXISTS (SELECT 1 FROM tmp_oh_detraccion_resuelta r WHERE r.IdComprobante = c.IdComprobante)
       AND NOT (d.Estado <=> 'NO_APLICA')),
  'Lote 9: una factura del lote sin constancia no tiene la detracción como no aplica.');

-- 11. Depósitos: el único abono vigente aplicado a cada factura en ese banco y fecha (la
--     anterior o la nueva), con su monto y su aplicación; todas sus aplicaciones están en el
--     lote con los mismos datos del abono; sin operación ni canal o ya con los nuevos; el
--     voucher por quitar es el esperado; la operación queda libre y la fecha nueva no es
--     anterior a la emisión de sus facturas.
DROP TEMPORARY TABLE IF EXISTS tmp_oh_aplicacion_resuelta;
CREATE TEMPORARY TABLE tmp_oh_aplicacion_resuelta (
  IdPago          INT           NOT NULL PRIMARY KEY,
  IdDeposito      INT           NOT NULL,
  IdComprobante   INT           NOT NULL,
  Registro        VARCHAR(100)  NOT NULL,
  FechaEmision    DATE          NOT NULL,
  AplicadoActual  DECIMAL(18,2) NOT NULL,
  ConsumidoActual DECIMAL(18,2) NULL,
  MontoAplicado   DECIMAL(18,2) NOT NULL,
  Datos           VARCHAR(1500) NOT NULL COMMENT 'Datos del abono según el lote (iguales en sus facturas)',
  FechaAnterior   DATE          NOT NULL,
  FechaNueva      DATE          NOT NULL,
  MontoDeposito   DECIMAL(18,2) NOT NULL,
  OperacionNueva  VARCHAR(100)  NOT NULL,
  CanalNuevo      VARCHAR(20)   NOT NULL,
  VoucherAnterior VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_aplicacion_resuelta
  (IdPago, IdDeposito, IdComprobante, Registro, FechaEmision, AplicadoActual, ConsumidoActual, MontoAplicado,
   Datos, FechaAnterior, FechaNueva, MontoDeposito, OperacionNueva, CanalNuevo, VoucherAnterior)
SELECT pg.IdPagoFactura, d.IdDepositoBancario, c.IdComprobante, c.Registro, c.FechaEmision, pg.MontoAplicado,
       pg.MontoConsumidoDeposito, t.MontoAplicado,
       CONCAT_WS('|', t.Banco, t.FechaAnterior, t.FechaAbono, t.MontoDeposito, t.OperacionNueva, t.CanalNuevo,
                 COALESCE(t.VoucherAnterior, '')),
       t.FechaAnterior, t.FechaAbono, t.MontoDeposito, t.OperacionNueva, t.CanalNuevo, t.VoucherAnterior
  FROM tmp_oh_deposito t
  JOIN tmp_oh_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN pagosfactura pg ON pg.IdComprobante = c.IdComprobante
  JOIN depositosbanco d
    ON d.IdDepositoBancario = pg.IdDepositoBancario AND d.Estado = 'VIGENTE'
   AND d.FechaAbono IN (t.FechaAnterior, t.FechaAbono)
  JOIN bancos b ON b.IdBanco = d.IdBanco AND b.descripcion = t.Banco;

SET @lote034_depositos = (SELECT COUNT(*) FROM tmp_oh_deposito);

CALL sis_exigir(
  NOT @lote034_aplica
  OR (SELECT COUNT(*) = @lote034_depositos AND COUNT(DISTINCT IdComprobante) = @lote034_depositos
        FROM tmp_oh_aplicacion_resuelta),
  'Lote 9: algún depósito del lote no se encontró (factura, banco y fecha) o es ambiguo.');

DROP TEMPORARY TABLE IF EXISTS tmp_oh_deposito_resuelto;
CREATE TEMPORARY TABLE tmp_oh_deposito_resuelto (
  IdDeposito      INT           NOT NULL PRIMARY KEY,
  IdBanco         INT           NOT NULL,
  Registro        VARCHAR(200)  NOT NULL,
  FechaActual     DATE          NOT NULL,
  FechaNueva      DATE          NOT NULL,
  MontoActual     DECIMAL(18,2) NOT NULL,
  MontoDeposito   DECIMAL(18,2) NOT NULL,
  OperacionActual VARCHAR(100)  NULL,
  CanalActual     VARCHAR(20)   NULL,
  VoucherActual   VARCHAR(1000) NULL,
  OperacionNueva  VARCHAR(100)  NOT NULL,
  CanalNuevo      VARCHAR(20)   NOT NULL,
  VoucherAnterior VARCHAR(1000) NULL,
  Variantes       INT           NOT NULL,
  Filas           INT           NOT NULL,
  Aplicaciones    INT           NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_deposito_resuelto
  (IdDeposito, IdBanco, Registro, FechaActual, FechaNueva, MontoActual, MontoDeposito, OperacionActual, CanalActual,
   VoucherActual, OperacionNueva, CanalNuevo, VoucherAnterior, Variantes, Filas, Aplicaciones)
SELECT d.IdDepositoBancario, d.IdBanco,
       CONCAT('deposito ', d.IdDepositoBancario, ' (', GROUP_CONCAT(a.Registro ORDER BY a.IdComprobante SEPARATOR ', '), ')'),
       d.FechaAbono, MIN(a.FechaNueva), d.MontoTotalDepositado, MIN(a.MontoDeposito), d.NumeroOperacion, d.Canal,
       d.HipervinculoVoucher, MIN(a.OperacionNueva), MIN(a.CanalNuevo), MIN(a.VoucherAnterior),
       COUNT(DISTINCT a.Datos), COUNT(*),
       (SELECT COUNT(*) FROM pagosfactura p2 WHERE p2.IdDepositoBancario = d.IdDepositoBancario)
  FROM tmp_oh_aplicacion_resuelta a
  JOIN depositosbanco d ON d.IdDepositoBancario = a.IdDeposito
 GROUP BY d.IdDepositoBancario;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_deposito_resuelto WHERE Variantes <> 1 OR Filas <> Aplicaciones),
  'Lote 9: un depósito tiene aplicaciones fuera del lote o datos distintos en sus facturas.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_deposito_resuelto WHERE MontoActual <> MontoDeposito)
  AND NOT EXISTS (SELECT 1 FROM tmp_oh_aplicacion_resuelta
                   WHERE AplicadoActual <> MontoAplicado OR NOT (ConsumidoActual <=> MontoAplicado)),
  'Lote 9: un depósito del lote no tiene el monto o la aplicación esperados.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_deposito_resuelto
               WHERE NOT (OperacionActual IS NULL OR OperacionActual = OperacionNueva)
                  OR NOT (CanalActual IS NULL OR CanalActual = CanalNuevo)),
  'Lote 9: un depósito del lote ya tiene otra operación u otro canal.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_deposito_resuelto
               WHERE VoucherAnterior IS NOT NULL
                 AND NOT (VoucherActual IS NULL OR VoucherActual = VoucherAnterior COLLATE utf8mb4_bin)),
  'Lote 9: el voucher por quitar de un depósito no es el esperado.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_deposito_resuelto r
      JOIN depositosbanco d
        ON d.IdBanco = r.IdBanco AND d.FechaAbono = r.FechaNueva AND d.OperacionVigente = r.OperacionNueva
     WHERE d.IdDepositoBancario <> r.IdDeposito),
  'Lote 9: el número de operación ya lo usa otro depósito vigente del mismo banco y fecha.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_deposito_resuelto r
      JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = r.IdDeposito
     WHERE m.Monto <> r.MontoDeposito OR m.FechaOperacion <> r.FechaNueva),
  'Lote 9: un depósito del lote está conciliado con otro abono del estado de cuenta.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_aplicacion_resuelta WHERE FechaNueva < FechaEmision),
  'Lote 9: la fecha nueva de un depósito es anterior a la emisión de una de sus facturas.');

-- ----------------------------------------------------------------------------- 1. dirección (H-12)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-12', 'contratantedirecciones', Registro, 'Direccion', Actual, Nueva
  FROM tmp_oh_direccion_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('direccion', Actual), JSON_OBJECT('direccion', Nueva), 'migracion-034'
  FROM tmp_oh_direccion_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_oh_direccion_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Direccion = r.Nueva
 WHERE d.Direccion <> r.Nueva COLLATE utf8mb4_bin;

-- ----------------------------------------------------------------------------- 2. proyecto (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_oh_auditoria;
CREATE TEMPORARY TABLE tmp_oh_auditoria (
  IdProyecto         INT           NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)  NOT NULL,
  NombreDespues      VARCHAR(500)  NULL,
  UbicacionesAntes   VARCHAR(1000) NOT NULL,
  UbicacionesDespues VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_auditoria (IdProyecto, NombreAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

UPDATE proyectos p
  JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_oh_ubicacion u
  JOIN tmp_oh_proyecto_resuelto r
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_oh_ubicacion u
  JOIN tmp_oh_proyecto_resuelto r
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY u.CodigoUbigeo;

UPDATE tmp_oh_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreAntes), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesAntes = '', '[]',
              CONCAT('["', REPLACE(UbicacionesAntes, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreDespues), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesDespues = '', '[]',
              CONCAT('["', REPLACE(UbicacionesDespues, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       'migracion-034'
  FROM tmp_oh_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 3. catálogo

INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo)
SELECT IdLineaServicio, Codigo, Nombre, 1
  FROM tmp_oh_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_oh_entregable_resuelto r
  JOIN cat_tipo_entregable e ON e.IdLineaServicio = r.IdLineaServicio AND e.Codigo = r.Codigo
   SET r.IdTipoEntregable = e.IdTipoEntregable
 WHERE r.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_entregable_resuelto WHERE IdTipoEntregable IS NULL),
  'Lote 9: no se pudo crear el tipo de entregable nuevo.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'CATALOGO', 'cat_tipo_entregable', Clave, 'Nombre', NULL, Nombre
  FROM tmp_oh_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

-- Mismo contenido que registra la API al crear un tipo de entregable.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'CREAR', 'tipo_entregable', CAST(IdTipoEntregable AS CHAR), NULL,
       JSON_OBJECT('id_linea_servicio', IdLineaServicio, 'codigo', Codigo, 'nombre', Nombre),
       'migracion-034'
  FROM tmp_oh_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_oh_comprobante_resuelto c
  JOIN tmp_oh_entregable_resuelto r ON r.Clave = c.CodigoNuevo
   SET c.IdNuevo = r.IdTipoEntregable
 WHERE c.IdNuevo IS NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_comprobante_resuelto WHERE IdNuevo IS NULL),
  'Lote 9: un comprobante del lote quedó sin su tipo de entregable nuevo.');

-- ----------------------------------------------------------------------------- 4. entregables (catálogo)

DROP TEMPORARY TABLE IF EXISTS tmp_oh_linea;
CREATE TEMPORARY TABLE tmp_oh_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_oh_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdAnterior, c.IdNuevo, c.CodigoAnterior, c.CodigoNuevo
  FROM tmp_oh_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdAnterior
 WHERE c.IdAnterior <> c.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_oh_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-034'
  FROM tmp_oh_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_oh_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 5. fecha de emisión (H-30)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-30', 'comprobantespago', Registro, 'FechaEmision',
       DATE_FORMAT(Actual, '%Y-%m-%d'), DATE_FORMAT(Nueva, '%Y-%m-%d')
  FROM tmp_oh_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Actual, '%Y-%m-%d')),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Nueva, '%Y-%m-%d')),
       'migracion-034'
  FROM tmp_oh_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_oh_fecha_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.FechaEmision = r.Nueva
 WHERE cp.FechaEmision <> r.Nueva;

-- ----------------------------------------------------------------------------- 6. condición y cuotas (H-18)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_oh_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-034'
  FROM tmp_oh_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_oh_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_oh_cuota_resuelta r
  JOIN tmp_oh_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-034'
  FROM tmp_oh_cuota_resuelta r
  JOIN tmp_oh_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito (o NC tipo 13) y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_oh_cuota_resuelta r
  JOIN tmp_oh_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 7. observaciones (H-31)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-31', 'comprobantespago', Registro, 'Observacion', Actual, Nueva
  FROM tmp_oh_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Actual), JSON_OBJECT('observacion', Nueva), 'migracion-034'
  FROM tmp_oh_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_oh_observacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.Observacion = r.Nueva
 WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 8. detracciones (H-21)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_oh_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_oh_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_oh_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorActual), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoActual), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorNuevo), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoNuevo), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionNueva), JSON_OBJECT())),
       'migracion-034'
  FROM tmp_oh_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE detracciones d
  JOIN tmp_oh_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 9. depósitos (H-34 y H-09)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-34', 'depositosbanco', Registro, 'FechaAbono',
       DATE_FORMAT(FechaActual, '%Y-%m-%d'), DATE_FORMAT(FechaNueva, '%Y-%m-%d')
  FROM tmp_oh_deposito_resuelto
 WHERE FechaActual <> FechaNueva
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-09', 'depositosbanco', Registro, 'NumeroOperacion', OperacionActual, OperacionNueva
  FROM tmp_oh_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva)
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-09', 'depositosbanco', Registro, 'Canal', CanalActual, CanalNuevo
  FROM tmp_oh_deposito_resuelto
 WHERE NOT (CanalActual <=> CanalNuevo)
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '034', 'H-09', 'depositosbanco', Registro, 'HipervinculoVoucher', VoucherActual, NULL
  FROM tmp_oh_deposito_resuelto
 WHERE VoucherAnterior IS NOT NULL AND VoucherActual IS NOT NULL
 ORDER BY IdDeposito;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_034', 'ACTUALIZAR', 'deposito', CAST(IdDeposito AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(FechaActual <> FechaNueva, JSON_OBJECT('fecha_abono', DATE_FORMAT(FechaActual, '%Y-%m-%d')), JSON_OBJECT()),
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionActual), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalActual), JSON_OBJECT()),
         IF(VoucherAnterior IS NOT NULL AND VoucherActual IS NOT NULL,
            JSON_OBJECT('hipervinculo_voucher', VoucherActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(FechaActual <> FechaNueva, JSON_OBJECT('fecha_abono', DATE_FORMAT(FechaNueva, '%Y-%m-%d')), JSON_OBJECT()),
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionNueva), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalNuevo), JSON_OBJECT()),
         IF(VoucherAnterior IS NOT NULL AND VoucherActual IS NOT NULL,
            JSON_OBJECT('hipervinculo_voucher', NULL), JSON_OBJECT())),
       'migracion-034'
  FROM tmp_oh_deposito_resuelto
 WHERE FechaActual <> FechaNueva
    OR NOT (OperacionActual <=> OperacionNueva)
    OR NOT (CanalActual <=> CanalNuevo)
    OR (VoucherAnterior IS NOT NULL AND VoucherActual IS NOT NULL)
 ORDER BY IdDeposito;

UPDATE depositosbanco d
  JOIN tmp_oh_deposito_resuelto r ON r.IdDeposito = d.IdDepositoBancario
   SET d.FechaAbono = r.FechaNueva,
       d.NumeroOperacion = r.OperacionNueva,
       d.Canal = r.CanalNuevo,
       d.HipervinculoVoucher = IF(r.VoucherAnterior IS NULL, d.HipervinculoVoucher, NULL)
 WHERE d.FechaAbono <> r.FechaNueva
    OR NOT (d.NumeroOperacion <=> r.OperacionNueva)
    OR NOT (d.Canal <=> r.CanalNuevo)
    OR (r.VoucherAnterior IS NOT NULL AND d.HipervinculoVoucher IS NOT NULL);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratantedirecciones d JOIN tmp_oh_direccion_resuelta r ON r.IdDireccion = d.IdDireccion
               WHERE d.Direccion <> r.Nueva COLLATE utf8mb4_bin OR d.EsPrincipal <> 1 OR d.Activa <> 1),
  'Lote 9: la dirección no quedó como en los PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 9: el proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                             FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo) FROM tmp_oh_ubicacion u))),
  'Lote 9: el proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote034_cliente),
  'Lote 9: el proyecto quedó vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos c JOIN tmp_oh_proyecto_resuelto r ON r.IdProyecto = c.IdProyecto),
  'Lote 9: el proyecto quedó con contratos.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_oh_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> @lote034_cliente OR NOT (cp.IdProyecto <=> @lote034_proyecto)
                  OR cp.IdContratoProyecto IS NOT NULL OR NOT (cp.IdDireccion <=> c.IdDireccion)
                  OR cp.Total <> c.Total),
  'Lote 9: un comprobante no quedó con su cliente, su proyecto, su dirección o su total.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_oh_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdNuevo)),
  'Lote 9: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_oh_fecha_resuelta r ON r.IdComprobante = cp.IdComprobante
               WHERE cp.FechaEmision <> r.Nueva),
  'Lote 9: un comprobante no quedó con la fecha de emisión de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_oh_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 9: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_cuota_comprobante k
               WHERE k.Cuotas <> (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante))
  AND NOT EXISTS (SELECT 1 FROM tmp_oh_cuota_resuelta r
                   WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                                      WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                                        AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 9: un comprobante no quedó con las cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_oh_observacion_resuelta r ON r.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 9: un comprobante no quedó con la observación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_oh_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado)
                  OR NOT (d.DepositadoPor <=> r.PorNuevo) OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 9: una detracción no quedó con los datos de su constancia.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_oh_deposito_resuelto r
                JOIN depositosbanco d ON d.IdDepositoBancario = r.IdDeposito
               WHERE d.MontoTotalDepositado <> r.MontoDeposito OR d.FechaAbono <> r.FechaNueva
                  OR NOT (d.NumeroOperacion <=> r.OperacionNueva) OR NOT (d.Canal <=> r.CanalNuevo)
                  OR d.IdBanco <> r.IdBanco OR d.Estado <> 'VIGENTE'
                  OR (r.VoucherAnterior IS NOT NULL AND d.HipervinculoVoucher IS NOT NULL)),
  'Lote 9: un depósito no quedó con la fecha, la operación y el canal del estado de cuenta.');

-- Los pagos y las aplicaciones no cambian; el facturado neto del proyecto es el de sus
-- documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT @lote034_aplica
  OR @lote034_pagos =
     (SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                    '|', COALESCE(SUM(d.MontoTotalDepositado), 0))
        FROM pagosfactura pg
        JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
        JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
       WHERE cp.IdContratante = @lote034_cliente),
  'Lote 9: los pagos o los depósitos del cliente cambiaron.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_oh_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 9: el facturado neto del proyecto no es el de sus documentos.');

CALL sis_exigir(
  NOT @lote034_aplica
  OR @lote034_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote034_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote034_cliente),
  'Lote 9: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_oh_linea;
DROP TEMPORARY TABLE tmp_oh_auditoria;
DROP TEMPORARY TABLE tmp_oh_deposito_resuelto;
DROP TEMPORARY TABLE tmp_oh_aplicacion_resuelta;
DROP TEMPORARY TABLE tmp_oh_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_oh_observacion_resuelta;
DROP TEMPORARY TABLE tmp_oh_cuota_comprobante;
DROP TEMPORARY TABLE tmp_oh_cuota_resuelta;
DROP TEMPORARY TABLE tmp_oh_condicion_resuelta;
DROP TEMPORARY TABLE tmp_oh_fecha_resuelta;
DROP TEMPORARY TABLE tmp_oh_nota_resuelta;
DROP TEMPORARY TABLE tmp_oh_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_oh_entregable_resuelto;
DROP TEMPORARY TABLE tmp_oh_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_oh_direccion_resuelta;
DROP TEMPORARY TABLE tmp_oh_deposito;
DROP TEMPORARY TABLE tmp_oh_detraccion;
DROP TEMPORARY TABLE tmp_oh_observacion;
DROP TEMPORARY TABLE tmp_oh_cuota;
DROP TEMPORARY TABLE tmp_oh_condicion;
DROP TEMPORARY TABLE tmp_oh_fecha;
DROP TEMPORARY TABLE tmp_oh_nota;
DROP TEMPORARY TABLE tmp_oh_comprobante;
DROP TEMPORARY TABLE tmp_oh_entregable;
DROP TEMPORARY TABLE tmp_oh_ubicacion;
DROP TEMPORARY TABLE tmp_oh_proyecto;
DROP TEMPORARY TABLE tmp_oh_direccion;
DROP TEMPORARY TABLE tmp_oh_cliente;

COMMIT;
