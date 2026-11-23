-- =============================================================================
-- 016_historico_comprobantes.sql
--
-- Objetivo : Correcciones exactas de los comprobantes históricos (Fase 9, entrega 1).
--
--   H-15  Emisor: GM INGENIEROS Y CONSULTORES S.A.C. (RUC 20555841095) en los comprobantes
--         sin emisor. Es el único emisor registrado y toda la serie E001 es suya.
--   H-03  Tipo de operación SUNAT (catálogo 51) de las facturas:
--         - 1001 (sujeta a detracción) si la detracción aplica (REGISTRADA, PENDIENTE o
--           NO_UBICADA);
--         - 0101 (venta interna) si no aplica (NO_APLICA) o si la factura, sin fila de
--           detracción, no supera S/ 700.
--         Las facturas de más de S/ 700 sin fila de detracción (H-02) quedan para la
--         entrega 2, que registra su detracción desde el Excel. Las notas de crédito no
--         llevan tipo de operación (igual que en la emisión).
--   H-17  Unidad de medida SUNAT (catálogo 03): ZZ (servicio) en lugar de UNIDAD, y NIU
--         (bien) en la venta de activo.
--
-- Cada valor cambiado queda en sis_correccion_historica. Una transacción: si una
-- verificación falla, no se aplica nada.
-- Fecha    : 2026-11-22
-- Reversión: restaurar ValorAnterior desde sis_correccion_historica (Migracion = '016').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_correccion;
CREATE TEMPORARY TABLE tmp_correccion (
  Id       INT           NOT NULL PRIMARY KEY,
  Registro VARCHAR(100)  NOT NULL,
  Antes    VARCHAR(1000) NULL,
  Despues  VARCHAR(1000) NULL
) ENGINE=InnoDB;

-- -----------------------------------------------------------------------------
-- H-15 Emisor
-- -----------------------------------------------------------------------------
INSERT INTO tmp_correccion (Id, Registro, Antes, Despues)
SELECT cp.IdComprobante, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), NULL, e.IdEmpresaEmisora
  FROM comprobantespago cp
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  JOIN empresaemisora e ON e.RUC = '20555841095'
 WHERE cp.IdEmpresaEmisora IS NULL
   AND cp.Serie = 'E001';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '016', 'H-15', 'comprobantespago', Registro, 'IdEmpresaEmisora', Antes, Despues FROM tmp_correccion;

UPDATE comprobantespago cp
  JOIN tmp_correccion c ON c.Id = cp.IdComprobante
   SET cp.IdEmpresaEmisora = c.Despues;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago WHERE IdEmpresaEmisora IS NULL),
  'H-15: quedan comprobantes sin emisor.');

-- -----------------------------------------------------------------------------
-- H-03 Tipo de operación de las facturas
-- -----------------------------------------------------------------------------
DELETE FROM tmp_correccion;

INSERT INTO tmp_correccion (Id, Registro, Antes, Despues)
SELECT cp.IdComprobante,
       CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       NULL,
       CASE WHEN d.Estado IN ('REGISTRADA', 'PENDIENTE', 'NO_UBICADA') THEN '1001' ELSE '0101' END
  FROM comprobantespago cp
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
  LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
 WHERE cp.TipoOperacion IS NULL
   AND (d.IdDetraccion IS NOT NULL
        OR IF(cp.Moneda = 'PEN', cp.Total, ROUND(cp.Total * cp.TipoCambio, 2)) <= 700);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '016', 'H-03', 'comprobantespago', Registro, 'TipoOperacion', Antes, Despues FROM tmp_correccion;

UPDATE comprobantespago cp
  JOIN tmp_correccion c ON c.Id = cp.IdComprobante
   SET cp.TipoOperacion = c.Despues;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM comprobantespago cp
      JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
      JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
     WHERE cp.TipoOperacion IS NULL),
  'H-03: quedan facturas con detracción registrada sin tipo de operación.');

-- -----------------------------------------------------------------------------
-- H-17 Unidad de medida de los conceptos
-- -----------------------------------------------------------------------------
DELETE FROM tmp_correccion;

INSERT INTO tmp_correccion (Id, Registro, Antes, Despues)
SELECT cc.IdComprobanteConcepto,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo, '#', cc.OrdenDetalle),
       cc.UnidadMedida,
       IF(cc.ClasificacionServicio = 'VENTA ACTIVO', 'NIU', 'ZZ')
  FROM comprobanteconceptos cc
  JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
 WHERE cc.UnidadMedida = 'UNIDAD';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '016', 'H-17', 'comprobanteconceptos', Registro, 'UnidadMedida', Antes, Despues FROM tmp_correccion;

UPDATE comprobanteconceptos cc
  JOIN tmp_correccion c ON c.Id = cc.IdComprobanteConcepto
   SET cc.UnidadMedida = c.Despues;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos WHERE UnidadMedida = 'UNIDAD'),
  'H-17: quedan conceptos con la unidad UNIDAD.');

DROP TEMPORARY TABLE tmp_correccion;

COMMIT;
