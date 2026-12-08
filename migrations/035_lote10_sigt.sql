-- =============================================================================
-- 035_lote10_sigt.sql
--
-- Objetivo : lote 10, carpeta CONTRATOS/SIGT: SIGT S.A. INGENIEROS CONSULTORES (RUC
--            20294921312), con los datos que Eleazar verificó el 2026-12-08 en el contrato
--            firmado, la Liquidación N° 001, los PDF de SUNAT de sus 9 facturas y 3 NC y sus
--            6 constancias SPOT.
--            Diagnóstico previo: docs/db/verificacion_lote10_sigt.sql (solo lectura).
--
--   1. Proyecto (H-13), con el mismo ID: «CORREDOR VIAL APURIMAC CUSCO T 1-2» pasa a su
--      nombre oficial, con ámbito en Apurímac ('03', a nivel departamento como el tramo 3
--      del lote 2: los tramos 1 y 2 van de Progreso al puente Ichuray). Sigue en PAC.
--   2. Contrato (H-14): el de locación de servicios del 24/05/2018, sin número (no lo
--      consigna), sin fechas de inicio ni de fin, por S/ 358,731.35 con IGV: el monto que
--      imprime la Liquidación N° 001 (420,247.85 − 61,516.49 del componente social, con el
--      IGV redondeado). Se vinculan sus 9 facturas, también las 3 anuladas; las NC no. Queda
--      facturado S/ 358,172.44 y por facturar S/ 558.91 (gastos y pagos de la liquidación).
--   3. H-29: las 9 facturas tenían el mismo texto genérico del Excel; quedan con el literal
--      de su PDF, tal como se emitió (con los «?» del propio PDF de E001-30, «APURIMACCUSCO»
--      en E001-35 y «CUSCO,MONITOREO» en E001-150).
--   4. H-21, en parte: las 6 detracciones registradas reciben el código 022 y una observación
--      (el número de operación de E001-147 y E001-150; el importe exacto de la constancia de
--      E001-34 y E001-35, que se depositaron con céntimos). Quién depositó queda vacío y los
--      montos no cambian: completarlos movería el saldo de la API (el cruce con la
--      liquidación global queda para el lote de pagos).
--   Sin cambios: el cliente, su dirección, las NC, los entregables (PAC / Servicio PAC), la
--   condición de pago, las cuotas y la observación de los comprobantes (ningún PDF las
--   consigna), los montos, los pagos, los depósitos, los ajustes, los saldos y ningún ID.
--
-- Antes de cambiar nada verifica el cliente por RUC, su facturado neto, sus pagos y sus
-- ajustes; el proyecto por su cliente y su nombre (actual u oficial), su línea, sin otros
-- clientes, sin otra ubicación ni otros contratos; que el cliente y el proyecto solo tengan
-- los comprobantes del lote, con su entregable y sin otro contrato; las notas de crédito y
-- las facturas que modifican; el contrato (si ya existe, con sus datos) y lo que deja por
-- facturar; las descripciones y las detracciones con su valor anterior (o el nuevo). Si algo
-- no coincide, se detiene sin cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_035», visible en la página de Auditoría).
-- Fecha    : 2026-12-08
-- Reversión: según la bitácora (Migracion = '035'): restaurar el nombre del proyecto, las
--            descripciones y las detracciones; borrar la ubicación y el contrato
--            (desvinculando antes sus facturas).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_sg_cliente;
CREATE TEMPORARY TABLE tmp_sg_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente (no cambia)'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_cliente (Ruc, Neto) VALUES
  ('20294921312', 358172.44);

DROP TEMPORARY TABLE IF EXISTS tmp_sg_proyecto;
CREATE TEMPORARY TABLE tmp_sg_proyecto (
  NombreActual  VARCHAR(500)  NOT NULL,
  NombreOficial VARCHAR(500)  NOT NULL,
  Linea         VARCHAR(20)   NOT NULL COMMENT 'No cambia: se verifica',
  Neto          DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto esperado del servicio'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_proyecto (NombreActual, NombreOficial, Linea, Neto) VALUES
  ('CORREDOR VIAL APURIMAC CUSCO T 1-2', 'Estudios del Componente de Afectaciones Prediales, Monitoreo Ambiental y Biológico - Corredor Vial Apurímac - Cusco (Tramo 1: Progreso - Dv. Pamputa y Tramo 2: Dv. Pamputa - Puente Ichuray)', 'PAC', 358172.44);

-- Tramos 1 y 2 (Progreso - Dv. Pamputa - Puente Ichuray): Apurímac.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_ubicacion;
CREATE TEMPORARY TABLE tmp_sg_ubicacion (
  CodigoUbigeo VARCHAR(6) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_ubicacion (CodigoUbigeo) VALUES
  ('03');

-- Contrato principal (sin número): importe con IGV de la liquidación y lo que deja por
-- facturar frente a sus facturas.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_contrato;
CREATE TEMPORARY TABLE tmp_sg_contrato (
  Numero           VARCHAR(150)  NULL,
  Objeto           VARCHAR(2000) NOT NULL,
  FechaSuscripcion DATE          NOT NULL,
  FechaInicio      DATE          NULL,
  FechaFin         DATE          NULL,
  ImporteTotal     DECIMAL(18,2) NOT NULL,
  PorFacturar      DECIMAL(18,2) NOT NULL COMMENT 'Control: importe menos el facturado neto de sus facturas',
  Observacion      VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_contrato (Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, PorFacturar, Observacion) VALUES
  (NULL, 'Estudios del Componente Socio Ambiental, Componente de Afectaciones Prediales, Monitoreo Ambiental y Monitoreo Biológico para los Estudios Definitivos y EIA-sd del Proyecto Corredor Vial Apurímac - Cusco (Tramos 1 al 6; ejecutado en Tramos 1 y 2)', '2018-05-24', NULL, NULL, 358731.35, 558.91, 'Contrato de Locación de Servicios sin número suscrito el 24/05/2018 (razón social anterior Geogismap Proyectos S.A.C., RUC 20555841095). Cláusula Tercera remite a Propuesta Técnico-Económica; según Liquidación N° 001 (30/11/2020 / archivo 06/01/2021), el monto inicial T1+T2 fue S/ 420,247.85 inc. IGV, menos deducción Componente Social S/ 61,516.49 = S/ 358,731.35 inc. IGV por redondeo de IGV (S/ 558.91 cubiertos en gastos/pagos de liquidación).');

-- Todos los comprobantes del cliente y del proyecto, con el entregable de sus líneas (no
-- cambia: se verifica) y si se vinculan al contrato (las facturas, también las anuladas).
DROP TEMPORARY TABLE IF EXISTS tmp_sg_comprobante;
CREATE TEMPORARY TABLE tmp_sg_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Linea       VARCHAR(20)      NOT NULL,
  Entregable  VARCHAR(30)      NOT NULL,
  Vincular    TINYINT UNSIGNED NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_comprobante (CodigoSunat, Serie, Correlativo, Linea, Entregable, Vincular) VALUES
  ('01', 'E001', 30, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 31, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 33, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 34, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 35, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 47, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 48, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 147, 'PAC', 'GENERAL', 1),
  ('01', 'E001', 150, 'PAC', 'GENERAL', 1),
  ('07', 'E001', 3, 'PAC', 'GENERAL', 0),
  ('07', 'E001', 4, 'PAC', 'GENERAL', 0),
  ('07', 'E001', 5, 'PAC', 'GENERAL', 0);

-- Notas de crédito (no cambian: se verifican) y la factura que anula cada una.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_nota;
CREATE TEMPORARY TABLE tmp_sg_nota (
  Serie              CHAR(4)       NOT NULL,
  Correlativo        INT           NOT NULL,
  SerieFactura       CHAR(4)       NOT NULL,
  CorrelativoFactura INT           NOT NULL,
  CodigoTipoNota     CHAR(2)       NOT NULL,
  MontoAfectado      DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_nota (Serie, Correlativo, SerieFactura, CorrelativoFactura, CodigoTipoNota, MontoAfectado) VALUES
  ('E001', 3, 'E001', 30, '01', 42024.78),
  ('E001', 4, 'E001', 31, '01', 84049.57),
  ('E001', 5, 'E001', 33, '01', 14920.03);

-- Descripción literal del PDF de SUNAT (H-29), con la anterior exacta (la misma en las 9:
-- el texto genérico del Excel).
DROP TEMPORARY TABLE IF EXISTS tmp_sg_descripcion;
CREATE TEMPORARY TABLE tmp_sg_descripcion (
  CodigoSunat CHAR(2)           NOT NULL,
  Serie       CHAR(4)           NOT NULL,
  Correlativo INT               NOT NULL,
  Orden       SMALLINT UNSIGNED NOT NULL,
  Anterior    VARCHAR(2000)     NOT NULL,
  Nueva       VARCHAR(2000)     NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 30, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APUR?MAC- CUSCO ? MONITOREO Y EVALUACI?N BIOL?GICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2'),
  ('01', 'E001', 31, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 20% POR ENTREGA DEL BORRADOR DEL INFORME FINAL DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 33, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 34, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 35, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 20% POR ENTREGA DEL BORRADOR DEL INFORME FINAL DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMACCUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 47, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 20% POR ENTREGA DEL BIF, TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 48, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO DEL 50% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'),
  ('01', 'E001', 147, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'PAGO POR APROBACION DE LOS SERVICIOS DE ESTUDIOS EN EL PROYECTO CORREDOR VIAL APURIMAC-CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES - TRAMO 1 Y 2 - A CUENTA 50%'),
  ('01', 'E001', 150, 1, 'PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO ? MONITOREO Y EVALUACION BIOLOGICA,MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2', 'SERVICIO DE ESTUDIOS EN EL PROYECTO CORREDOR VIAL APURIMAC-CUSCO,MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES TRAMO 1 Y 2- APROBACION FINAL');

-- Detracciones registradas según su constancia SPOT: la constancia, el cálculo, la fecha, el
-- monto depositado y quién depositó (vacío) no cambian (se verifican); el código (022, «Otros
-- servicios empresariales») y la observación se completan.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_detraccion;
CREATE TEMPORARY TABLE tmp_sg_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  Porcentaje      DECIMAL(5,2)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, Codigo, Observacion) VALUES
  ('E001', 34, '181871901937700', 12.00, 4305.00, '2018-07-19', 4305.00, '022', 'Constancia SPOT por S/ 4,304.78; pendiente de ajustar con el lote de pagos'),
  ('E001', 35, '181871901936521', 12.00, 8610.00, '2018-07-19', 8610.00, '022', 'Constancia SPOT por S/ 8,609.55; pendiente de ajustar con el lote de pagos'),
  ('E001', 47, '181910302236018', 12.00, 7740.00, '2019-01-03', 7740.00, '022', NULL),
  ('E001', 48, '181910302239825', 12.00, 12000.00, '2019-01-03', 12000.00, '022', NULL),
  ('E001', 147, '132663774', 12.00, 5163.00, '2021-02-02', 5163.00, '022', 'Operación 1473293132'),
  ('E001', 150, '137796588', 12.00, 5163.00, '2021-04-20', 5163.00, '022', 'Operación 1488492868');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote035_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_sg_cliente t ON t.Ruc = c.NroDocumento);
SET @lote035_aplica = @lote035_cliente IS NOT NULL;
SET @lote035_neto_cliente = (SELECT Neto FROM tmp_sg_cliente);

-- 0. Control: el facturado neto de todo el cliente.
CALL sis_exigir(
  NOT @lote035_aplica
  OR @lote035_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote035_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote035_cliente),
  'Lote 10: el facturado neto del cliente no coincide con el del diagnóstico.');

-- Control de lo que determina el saldo y no debe cambiar: los pagos y depósitos del cliente
-- y sus ajustes.
SET @lote035_pagos = (
  SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                '|', COALESCE(SUM(d.MontoTotalDepositado), 0), '|', COALESCE(SUM(d.Estado = 'VIGENTE'), 0))
    FROM pagosfactura pg
    JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
    JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
   WHERE cp.IdContratante = @lote035_cliente);

SET @lote035_ajustes = (
  SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(a.MontoRegularizado), 0), '|',
                COALESCE(GROUP_CONCAT(CONCAT(a.IdRegularizacion, ':', a.Estado, ':', a.Naturaleza)
                                      ORDER BY a.IdRegularizacion), ''))
    FROM regularizacionesfactura a
    JOIN comprobantespago cp ON cp.IdComprobante = a.IdComprobante
   WHERE cp.IdContratante = @lote035_cliente);

-- 1. Proyecto del lote: por su cliente y su nombre actual o, si ya se aplicó, el oficial; con
--    su línea, sin otros clientes y sin otra ubicación.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_sg_proyecto_resuelto (
  IdProyecto      INT               NOT NULL PRIMARY KEY,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_proyecto_resuelto (IdProyecto, NombreOficial, LineaActual, IdLineaServicio, Neto)
SELECT p.IdProyecto, t.NombreOficial, p.IdLineaServicio, l.IdLineaServicio, t.Neto
  FROM tmp_sg_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote035_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

CALL sis_exigir(
  NOT @lote035_aplica OR (SELECT COUNT(*) = 1 FROM tmp_sg_proyecto_resuelto),
  'Lote 10: el proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_proyecto_resuelto
               WHERE IdLineaServicio IS NULL OR NOT (LineaActual <=> IdLineaServicio)),
  'Lote 10: el proyecto no tiene la línea de servicio indicada.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote035_cliente),
  'Lote 10: el proyecto está vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_sg_ubicacion u WHERE u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 10: el proyecto ya tiene otra ubicación.');

SET @lote035_proyecto = (SELECT IdProyecto FROM tmp_sg_proyecto_resuelto);

-- 2. Contrato: si ya existe (el principal del proyecto y del cliente, sin número), con el
--    mismo objeto, fechas, monto y observación; el proyecto no tiene otros contratos.
SET @lote035_contrato = (
  SELECT MIN(c.IdContratoProyecto)
    FROM contratosdeproyectos c
    JOIN tmp_sg_contrato g ON c.NroDocumentoProyecto <=> g.Numero COLLATE utf8mb4_bin
   WHERE c.IdProyecto = @lote035_proyecto AND c.IdContratante1 = @lote035_cliente
     AND c.TipoContrato = 'PRINCIPAL');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos c
               WHERE c.IdProyecto = @lote035_proyecto AND NOT (c.IdContratoProyecto <=> @lote035_contrato)),
  'Lote 10: el proyecto ya tiene contratos o adendas distintos al del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_sg_contrato g
     WHERE c.IdContratoProyecto = @lote035_contrato
       AND (NOT (c.ImporteTotal <=> g.ImporteTotal) OR NOT (c.FechaSuscripcion <=> g.FechaSuscripcion)
            OR NOT (c.FechaInicio <=> g.FechaInicio) OR NOT (c.FechaFin <=> g.FechaFin)
            OR NOT (c.ObjetoContrato <=> g.Objeto COLLATE utf8mb4_bin)
            OR NOT (c.Observacion <=> g.Observacion COLLATE utf8mb4_bin)
            OR c.VariacionImporte IS NOT NULL OR c.IdContratoPadre IS NOT NULL
            OR c.Estado <> 'A' OR c.Moneda <> 'PEN')),
  'Lote 10: el contrato del lote ya existe con otros datos, otra moneda o inactivo.');

-- 3. Comprobantes del lote: existen, son del cliente, están en el proyecto; el cliente y el
--    proyecto no tienen otros; cada línea tiene su entregable; sin contrato o ya con el del
--    lote (las NC, sin contrato). Sin el cliente no se resuelve ninguno (los mismos números
--    pueden ser de otro cliente en otra base).
DROP TEMPORARY TABLE IF EXISTS tmp_sg_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_sg_comprobante_resuelto (
  IdComprobante    INT               NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)           NOT NULL,
  Serie            CHAR(4)           NOT NULL,
  Correlativo      INT               NOT NULL,
  Registro         VARCHAR(100)      NOT NULL,
  IdContratante    INT               NOT NULL,
  IdProyecto       INT               NULL,
  IdDireccion      INT               NULL,
  Total            DECIMAL(18,2)     NOT NULL,
  ContratoAnterior INT               NULL,
  ContratoNuevo    INT               NULL,
  Vincular         TINYINT UNSIGNED  NOT NULL,
  IdEntregable     SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, IdContratante, IdProyecto, IdDireccion, Total,
   ContratoAnterior, Vincular, IdEntregable)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), cp.IdContratante, cp.IdProyecto,
       cp.IdDireccion, cp.Total, cp.IdContratoProyecto, t.Vincular, e.IdTipoEntregable
  FROM tmp_sg_comprobante t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Entregable
 WHERE @lote035_aplica;

SET @lote035_comprobantes = (SELECT COUNT(*) FROM tmp_sg_comprobante);

CALL sis_exigir(
  NOT @lote035_aplica
  OR (SELECT COUNT(*) = @lote035_comprobantes FROM tmp_sg_comprobante_resuelto),
  'Lote 10: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_comprobante_resuelto WHERE IdContratante <> @lote035_cliente),
  'Lote 10: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_comprobante_resuelto WHERE NOT (IdProyecto <=> @lote035_proyecto)),
  'Lote 10: algún comprobante del lote no está en el proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdContratante = @lote035_cliente OR cp.IdProyecto = @lote035_proyecto)
       AND NOT EXISTS (SELECT 1 FROM tmp_sg_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 10: el cliente o el proyecto tienen comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_comprobante WHERE Vincular = 1 AND CodigoSunat <> '01'),
  'Lote 10: solo las facturas se vinculan al contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_comprobante_resuelto WHERE IdEntregable IS NULL),
  'Lote 10: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdEntregable))),
  'Lote 10: una línea de un comprobante del lote no tiene el entregable indicado.');

-- Una factura del lote solo puede estar sin contrato o ya en el del lote; una NC, sin
-- contrato.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND (c.Vincular = 0 OR NOT (c.ContratoAnterior <=> @lote035_contrato))),
  'Lote 10: un comprobante del lote ya está vinculado a otro contrato.');

-- 4. Notas de crédito: cada una modifica solo su factura, con su tipo y su importe; las
--    facturas del lote no tienen otras.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_nota_resuelta;
CREATE TEMPORARY TABLE tmp_sg_nota_resuelta (
  IdNC      INT NOT NULL PRIMARY KEY,
  IdFactura INT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_nota_resuelta (IdNC, IdFactura)
SELECT nc.IdComprobante, f.IdComprobante
  FROM tmp_sg_nota t
  JOIN comprobantespago nc ON nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
  JOIN tiposcomprobante tn ON tn.IdTipoComprobante = nc.IdTipoComprobante AND tn.CodigoSunat = '07'
  JOIN comprobantespago f ON f.Serie = t.SerieFactura AND f.Correlativo = t.CorrelativoFactura
  JOIN tiposcomprobante tf ON tf.IdTipoComprobante = f.IdTipoComprobante AND tf.CodigoSunat = '01'
  JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante AND n.CodigoTipoNota = t.CodigoTipoNota
  JOIN notacredito_referencia x
    ON x.IdComprobanteNC = nc.IdComprobante AND x.IdComprobanteFactura = f.IdComprobante
   AND x.MontoAfectado = t.MontoAfectado
 WHERE nc.IdContratante = @lote035_cliente AND f.IdContratante = @lote035_cliente;

SET @lote035_notas = (SELECT COUNT(*) FROM tmp_sg_nota);

CALL sis_exigir(
  NOT @lote035_aplica OR (SELECT COUNT(*) = @lote035_notas FROM tmp_sg_nota_resuelta),
  'Lote 10: una nota de crédito del lote no modifica su factura con el tipo y el importe esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_sg_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)
     WHERE NOT EXISTS (SELECT 1 FROM tmp_sg_nota_resuelta n
                        WHERE n.IdNC = x.IdComprobanteNC AND n.IdFactura = x.IdComprobanteFactura)),
  'Lote 10: hay notas de crédito sobre las facturas del lote que no figuran en el lote.');

-- Lo que el contrato deja por facturar: su importe menos sus facturas y las NC que las
-- modifican (como la API). El facturado neto del servicio es el de sus documentos.
SET @lote035_facturado_contrato = (
  SELECT COALESCE(SUM(c.Total), 0) FROM tmp_sg_comprobante_resuelto c WHERE c.Vincular = 1);
SET @lote035_facturado_contrato = @lote035_facturado_contrato - (
  SELECT COALESCE(SUM(x.MontoAfectado), 0)
    FROM notacredito_referencia x
    JOIN tmp_sg_comprobante_resuelto c ON c.IdComprobante = x.IdComprobanteFactura AND c.Vincular = 1);

CALL sis_exigir(
  NOT @lote035_aplica
  OR (SELECT g.ImporteTotal - @lote035_facturado_contrato = g.PorFacturar FROM tmp_sg_contrato g),
  'Lote 10: las facturas del contrato no dejan por facturar lo esperado.');

CALL sis_exigir(
  NOT @lote035_aplica
  OR (SELECT r.Neto = @lote035_facturado_contrato FROM tmp_sg_proyecto_resuelto r),
  'Lote 10: el facturado neto del servicio no coincide con el de sus documentos.');

-- 5. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_sg_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_sg_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_sg_descripcion t
  JOIN tmp_sg_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote035_descripciones = (SELECT COUNT(*) FROM tmp_sg_descripcion);

CALL sis_exigir(
  NOT @lote035_aplica OR (SELECT COUNT(*) = @lote035_descripciones FROM tmp_sg_descripcion_resuelta),
  'Lote 10: alguna línea con descripción no existe o su comprobante no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 10: una línea del lote no tiene la descripción anterior ni la nueva.');

-- 6. Detracciones: registradas con la constancia, el cálculo, la fecha y el monto depositado
--    de su constancia, sin depositante; el código y la observación están vacíos o ya son los
--    nuevos. Las facturas sin constancia (anuladas) tienen la detracción como no aplica.
DROP TEMPORARY TABLE IF EXISTS tmp_sg_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_sg_detraccion_resuelta (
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
  CodigoNuevo        CHAR(3)       NOT NULL,
  ObservacionNueva   VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_detraccion_resuelta
  (IdDetraccion, IdComprobante, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion,
   MontoDepositado, PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado,
   MontoEsperado, FechaEsperada, DepositadoEsperado, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, c.IdComprobante, c.Registro, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.MontoDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio,
       d.Observacion, t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado,
       t.Codigo, t.Observacion
  FROM tmp_sg_detraccion t
  JOIN tmp_sg_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote035_detracciones = (SELECT COUNT(*) FROM tmp_sg_detraccion);

CALL sis_exigir(
  NOT @lote035_aplica OR (SELECT COUNT(*) = @lote035_detracciones FROM tmp_sg_detraccion_resuelta),
  'Lote 10: alguna detracción del lote no existe o no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)),
  'Lote 10: una detracción no tiene la constancia, el cálculo o el depósito esperados.');

-- Quién depositó no se completa: si ya tuviera valor, la API ya no decidiría por cercanía y
-- el saldo del diagnóstico no sería el mismo.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_detraccion_resuelta WHERE PorActual IS NOT NULL),
  'Lote 10: una detracción del lote ya tiene depositante (el lote lo deja vacío).');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_detraccion_resuelta
     WHERE NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 10: una detracción ya tiene otro código o la observación esperada no coincide.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_comprobante_resuelto c
      LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
     WHERE c.CodigoSunat = '01'
       AND NOT EXISTS (SELECT 1 FROM tmp_sg_detraccion_resuelta r WHERE r.IdComprobante = c.IdComprobante)
       AND NOT (d.Estado <=> 'NO_APLICA')),
  'Lote 10: una factura del lote sin constancia no tiene la detracción como no aplica.');

-- ----------------------------------------------------------------------------- 1. proyecto (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_sg_auditoria;
CREATE TEMPORARY TABLE tmp_sg_auditoria (
  IdProyecto         INT           NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)  NOT NULL,
  NombreDespues      VARCHAR(500)  NULL,
  UbicacionesAntes   VARCHAR(1000) NOT NULL,
  UbicacionesDespues VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_sg_auditoria (IdProyecto, NombreAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

UPDATE proyectos p
  JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_sg_ubicacion u
  JOIN tmp_sg_proyecto_resuelto r
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_sg_ubicacion u
  JOIN tmp_sg_proyecto_resuelto r
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY u.CodigoUbigeo;

UPDATE tmp_sg_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_035', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-035'
  FROM tmp_sg_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. contrato (H-14)

SET @lote035_contrato_nuevo = @lote035_aplica AND @lote035_contrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT @lote035_proyecto, @lote035_cliente, 'PRINCIPAL', NULL, g.Numero, g.Objeto,
       g.FechaSuscripcion, g.FechaInicio, g.FechaFin, g.ImporteTotal, NULL, 'PEN', g.Observacion, 'A'
  FROM tmp_sg_contrato g
 WHERE @lote035_contrato_nuevo;

SET @lote035_contrato = (
  SELECT MIN(c.IdContratoProyecto)
    FROM contratosdeproyectos c
    JOIN tmp_sg_contrato g ON c.NroDocumentoProyecto <=> g.Numero COLLATE utf8mb4_bin
   WHERE c.IdProyecto = @lote035_proyecto AND c.IdContratante1 = @lote035_cliente
     AND c.TipoContrato = 'PRINCIPAL');

CALL sis_exigir(
  NOT @lote035_aplica OR @lote035_contrato IS NOT NULL,
  'Lote 10: no se pudo crear el contrato del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM contratosdeproyectos c
 WHERE @lote035_contrato_nuevo AND c.IdContratoProyecto = @lote035_contrato;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_035', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
       JSON_OBJECT(
         'id_proyecto', c.IdProyecto,
         'id_cliente', c.IdContratante1,
         'tipo_contrato', c.TipoContrato,
         'id_contrato_padre', c.IdContratoPadre,
         'numero_documento', c.NroDocumentoProyecto,
         'objeto', c.ObjetoContrato,
         'fecha_suscripcion', DATE_FORMAT(c.FechaSuscripcion, '%Y-%m-%d'),
         'fecha_inicio', DATE_FORMAT(c.FechaInicio, '%Y-%m-%d'),
         'fecha_fin', DATE_FORMAT(c.FechaFin, '%Y-%m-%d'),
         'importe_total', CAST(c.ImporteTotal AS CHAR),
         'variacion_importe', CAST(c.VariacionImporte AS CHAR),
         'moneda', c.Moneda,
         'nombre_consorcio', c.NombreConsorcio,
         'porcentaje_participacion', CAST(c.PorcentajeParticipacion AS CHAR),
         'observacion', c.Observacion,
         'estado', c.Estado),
       'migracion-035'
  FROM contratosdeproyectos c
 WHERE @lote035_contrato_nuevo AND c.IdContratoProyecto = @lote035_contrato;

-- Las facturas pasan al contrato; las NC siguen sin contrato.
UPDATE tmp_sg_comprobante_resuelto
   SET ContratoNuevo = IF(Vincular = 1, @lote035_contrato, NULL);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_sg_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_035', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-035'
  FROM tmp_sg_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_sg_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 3. descripciones (H-29)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_sg_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_035', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-035'
  FROM tmp_sg_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_sg_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 4. detracciones (H-21)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_sg_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '035', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_sg_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_035', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoActual), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoNuevo), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionNueva), JSON_OBJECT())),
       'migracion-035'
  FROM tmp_sg_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE detracciones d
  JOIN tmp_sg_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_sg_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 10: el proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_sg_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                             FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo) FROM tmp_sg_ubicacion u))),
  'Lote 10: el proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
               WHERE x.IdProyecto = @lote035_proyecto AND x.IdContratante <> @lote035_cliente),
  'Lote 10: el proyecto quedó vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos c
               WHERE c.IdProyecto = @lote035_proyecto AND NOT (c.IdContratoProyecto <=> @lote035_contrato)),
  'Lote 10: el proyecto quedó con otros contratos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_sg_contrato g
     WHERE c.IdContratoProyecto = @lote035_contrato
       AND (NOT (c.ImporteTotal <=> g.ImporteTotal) OR NOT (c.FechaSuscripcion <=> g.FechaSuscripcion)
            OR NOT (c.NroDocumentoProyecto <=> g.Numero) OR NOT (c.ObjetoContrato <=> g.Objeto COLLATE utf8mb4_bin)
            OR NOT (c.Observacion <=> g.Observacion COLLATE utf8mb4_bin) OR c.TipoContrato <> 'PRINCIPAL'
            OR c.IdContratante1 <> @lote035_cliente OR c.Estado <> 'A' OR c.Moneda <> 'PEN')),
  'Lote 10: el contrato no quedó con los datos del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_sg_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> @lote035_cliente OR NOT (cp.IdProyecto <=> @lote035_proyecto)
                  OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo) OR NOT (cp.IdDireccion <=> c.IdDireccion)
                  OR cp.Total <> c.Total),
  'Lote 10: un comprobante no quedó con su cliente, su proyecto, su contrato, su dirección o su total.');

-- El contrato deja por facturar lo esperado, con las mismas cuentas de la API.
CALL sis_exigir(
  NOT @lote035_aplica
  OR (SELECT g.ImporteTotal - g.PorFacturar FROM tmp_sg_contrato g)
     = (SELECT COALESCE(SUM(cp.Total), 0) FROM comprobantespago cp WHERE cp.IdContratoProyecto = @lote035_contrato)
       - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
            FROM notacredito_referencia x
            JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
           WHERE f.IdContratoProyecto = @lote035_contrato),
  'Lote 10: el contrato no quedó con lo que deja por facturar.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_sg_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdEntregable)),
  'Lote 10: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN tmp_sg_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 10: una línea no quedó con la descripción de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_sg_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado) OR d.DepositadoPor IS NOT NULL
                  OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 10: una detracción no quedó con los datos de su constancia.');

-- Lo que determina el saldo no cambió: pagos, depósitos y ajustes; el facturado neto del
-- proyecto es el de sus documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT @lote035_aplica
  OR @lote035_pagos =
     (SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                    '|', COALESCE(SUM(d.MontoTotalDepositado), 0), '|', COALESCE(SUM(d.Estado = 'VIGENTE'), 0))
        FROM pagosfactura pg
        JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
        JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
       WHERE cp.IdContratante = @lote035_cliente),
  'Lote 10: los pagos o los depósitos del cliente cambiaron.');

CALL sis_exigir(
  NOT @lote035_aplica
  OR @lote035_ajustes =
     (SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(a.MontoRegularizado), 0), '|',
                    COALESCE(GROUP_CONCAT(CONCAT(a.IdRegularizacion, ':', a.Estado, ':', a.Naturaleza)
                                          ORDER BY a.IdRegularizacion), ''))
        FROM regularizacionesfactura a
        JOIN comprobantespago cp ON cp.IdComprobante = a.IdComprobante
       WHERE cp.IdContratante = @lote035_cliente),
  'Lote 10: los ajustes del cliente cambiaron.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_sg_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 10: el facturado neto del proyecto no es el de sus documentos.');

CALL sis_exigir(
  NOT @lote035_aplica
  OR @lote035_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote035_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote035_cliente),
  'Lote 10: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_sg_auditoria;
DROP TEMPORARY TABLE tmp_sg_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_sg_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_sg_nota_resuelta;
DROP TEMPORARY TABLE tmp_sg_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_sg_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_sg_detraccion;
DROP TEMPORARY TABLE tmp_sg_descripcion;
DROP TEMPORARY TABLE tmp_sg_nota;
DROP TEMPORARY TABLE tmp_sg_comprobante;
DROP TEMPORARY TABLE tmp_sg_contrato;
DROP TEMPORARY TABLE tmp_sg_ubicacion;
DROP TEMPORARY TABLE tmp_sg_proyecto;
DROP TEMPORARY TABLE tmp_sg_cliente;

COMMIT;
