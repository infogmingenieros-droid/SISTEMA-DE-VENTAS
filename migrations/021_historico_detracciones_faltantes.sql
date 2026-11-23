-- =============================================================================
-- 021_historico_detracciones_faltantes.sql
--
-- Objetivo : H-02. Registrar la detracción de las 39 facturas de más de S/ 700 que no tienen
--            fila de detracción, según el Excel de control de facturación:
--
--   - 37 facturas anuladas (el Excel las marca ANULADO): la detracción no aplica.
--   - E001-212: el cliente pagó el neto y el Excel enlaza la constancia, pero sin número
--     ni fecha. Queda PENDIENTE con su enlace, para registrar la constancia desde el
--     documento o el extracto del Banco de la Nación.
--   - E001-220 (anulada): el Excel enlaza un documento de detracción con monto 0. Queda
--     NO_APLICA (que no admite enlace) con el enlace en la observación, para revisarlo.
--   - E001-288: el cliente pagó el total y el Excel indica autodetracción pendiente. Queda
--     PENDIENTE (S/ 1,274, 12 %): la debe depositar GM.
--   Las 39 se emitieron como operaciones sujetas a detracción (servicios de más de S/ 700):
--   tipo de operación 1001 (H-03).
--
-- Cada fila nueva y cada tipo de operación quedan en sis_correccion_historica.
-- Fecha    : 2026-11-23
-- Reversión: borrar las detracciones registradas en la bitácora (Migracion = '021') y
--            devolver TipoOperacion a NULL.
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_especial;
CREATE TEMPORARY TABLE tmp_especial (
  Correlativo INT           NOT NULL PRIMARY KEY,
  Estado      VARCHAR(12)   NOT NULL,
  Porcentaje  DECIMAL(5,2)  NULL,
  Monto       DECIMAL(18,2) NULL,
  Enlace      VARCHAR(1000) NULL,
  Observacion VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_especial (Correlativo, Estado, Porcentaje, Monto, Enlace, Observacion) VALUES
  (212, 'PENDIENTE', 12.00, 1444.00, 'https://drive.google.com/file/d/1VQT4v6KAuYpcKpSpKM4IMWM69MVFUovr/view?usp=drive_link',
   'El Excel enlaza la constancia, sin número ni fecha: registrarla desde el documento o el extracto del Banco de la Nación.'),
  (220, 'NO_APLICA', NULL, NULL, NULL,
   'Factura anulada. El Excel enlaza un documento de detracción con monto 0, revisar: https://drive.google.com/file/d/1Lrq1tvN9MyW9TTuJVT9-KY9bXQxF5Dzs/view?usp=drive_link'),
  (288, 'PENDIENTE', 12.00, 1274.00, NULL,
   'Autodetracción pendiente de GM según el Excel: el cliente pagó el total.');

DROP TEMPORARY TABLE IF EXISTS tmp_nueva;
CREATE TEMPORARY TABLE tmp_nueva (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Estado        VARCHAR(12)   NOT NULL,
  Codigo        CHAR(3)       NULL,
  Porcentaje    DECIMAL(5,2)  NULL,
  Monto         DECIMAL(18,2) NULL,
  Enlace        VARCHAR(1000) NULL,
  Observacion   VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_nueva
SELECT cp.IdComprobante,
       CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       COALESCE(e.Estado, 'NO_APLICA'),
       IF(COALESCE(e.Estado, 'NO_APLICA') = 'NO_APLICA', NULL, '022'),
       e.Porcentaje,
       e.Monto,
       e.Enlace,
       COALESCE(e.Observacion, 'Factura anulada: la detracción no aplica (migración histórica, H-02).')
  FROM comprobantespago cp
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
  LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
  LEFT JOIN tmp_especial e ON e.Correlativo = cp.Correlativo
 WHERE d.IdDetraccion IS NULL
   AND cp.Serie = 'E001'
   AND IF(cp.Moneda = 'PEN', cp.Total, ROUND(cp.Total * cp.TipoCambio, 2)) > 700
   AND (e.Correlativo IS NOT NULL
        OR EXISTS (SELECT 1
                     FROM notacredito_referencia r
                     JOIN notascredito n ON n.IdComprobanteNC = r.IdComprobanteNC
                    WHERE r.IdComprobanteFactura = cp.IdComprobante
                      AND n.TipoAfectacion = 'ANULACION'));

INSERT INTO detracciones
  (IdComprobante, MontoDetraccion, PorcentajeDetraccion, CodigoBienServicio,
   HipervinculoDetraccion, Estado, Observacion)
SELECT IdComprobante, Monto, Porcentaje, Codigo, Enlace, Estado, Observacion FROM tmp_nueva;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '021', 'H-02', 'detracciones', Registro, 'Estado', NULL, Estado FROM tmp_nueva;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '021', 'H-03', 'comprobantespago', n.Registro, 'TipoOperacion', NULL, '1001'
  FROM tmp_nueva n
  JOIN comprobantespago cp ON cp.IdComprobante = n.IdComprobante
 WHERE cp.TipoOperacion IS NULL;

UPDATE comprobantespago cp
  JOIN tmp_nueva n ON n.IdComprobante = cp.IdComprobante
   SET cp.TipoOperacion = '1001'
 WHERE cp.TipoOperacion IS NULL;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM comprobantespago cp
      JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
      LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
     WHERE d.IdDetraccion IS NULL
       AND IF(cp.Moneda = 'PEN', cp.Total, ROUND(cp.Total * cp.TipoCambio, 2)) > 700),
  'H-02: quedan facturas de más de S/ 700 sin detracción.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM comprobantespago cp
      JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
     WHERE cp.TipoOperacion IS NULL),
  'H-03: quedan facturas sin tipo de operación.');

DROP TEMPORARY TABLE tmp_nueva;
DROP TEMPORARY TABLE tmp_especial;

COMMIT;
