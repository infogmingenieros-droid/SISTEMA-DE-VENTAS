-- =============================================================================
-- 023_historico_direcciones.sql
--
-- Objetivo : H-12. Direcciones de los clientes históricos.
--
--   1. Comprobantes sin dirección (31): el Excel de control trae la dirección con que se
--      emitieron solo en E001-101; esa dirección se registra para su cliente (o se reutiliza
--      si ya existe) y se enlaza al comprobante. En los otros 30 el Excel no la trae («-»).
--   2. Dirección principal de cada cliente que tiene direcciones y ninguna principal: la del
--      comprobante más reciente que la registra.
--   Los clientes sin ninguna dirección quedan en la hoja de revisión para que Ventas
--   complete su domicilio fiscal (consulta RUC de SUNAT).
--
-- Cada dirección, enlace y dirección principal quedan en sis_correccion_historica.
-- Fecha    : 2026-11-23
-- Reversión: según la bitácora (Migracion = '023').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_direccion_excel;
CREATE TEMPORARY TABLE tmp_direccion_excel (
  Tipo        CHAR(2)      NOT NULL,
  Correlativo INT          NOT NULL,
  Direccion   VARCHAR(300) NOT NULL,
  PRIMARY KEY (Tipo, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_direccion_excel (Tipo, Correlativo, Direccion) VALUES
  ('01', 101, 'AV. GUILLERMO DANSEY 660 PARALELA CDRA 4 AV. COLONIAL LIMA-LIMA-LIMA');

DROP TEMPORARY TABLE IF EXISTS tmp_comprobante;
CREATE TEMPORARY TABLE tmp_comprobante (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  IdContratante INT          NOT NULL,
  Registro      VARCHAR(100) NOT NULL,
  Direccion     VARCHAR(300) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_comprobante (IdComprobante, IdContratante, Registro, Direccion)
SELECT cp.IdComprobante, cp.IdContratante, CONCAT(x.Tipo, '-', cp.Serie, '-', cp.Correlativo), x.Direccion
  FROM tmp_direccion_excel x
  JOIN tiposcomprobante t ON t.CodigoSunat = x.Tipo
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = t.IdTipoComprobante AND cp.Serie = 'E001' AND cp.Correlativo = x.Correlativo
 WHERE cp.IdDireccion IS NULL;

-- Direcciones que el cliente aún no tiene.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT DISTINCT '023', 'H-12', 'contratantedirecciones', CONCAT('cliente ', c.NroDocumento), 'Direccion', NULL, t.Direccion
  FROM tmp_comprobante t
  JOIN contratantes c ON c.IdContratante = t.IdContratante
 WHERE NOT EXISTS (SELECT 1 FROM contratantedirecciones d
                    WHERE d.IdContratante = t.IdContratante AND d.Direccion = t.Direccion);

INSERT INTO contratantedirecciones (IdContratante, Direccion, EsPrincipal, Activa)
SELECT DISTINCT t.IdContratante, t.Direccion, 0, 1
  FROM tmp_comprobante t
 WHERE NOT EXISTS (SELECT 1 FROM contratantedirecciones d
                    WHERE d.IdContratante = t.IdContratante AND d.Direccion = t.Direccion);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '023', 'H-12', 'comprobantespago', Registro, 'IdDireccion', NULL, Direccion FROM tmp_comprobante;

UPDATE comprobantespago cp
  JOIN tmp_comprobante t ON t.IdComprobante = cp.IdComprobante
  JOIN contratantedirecciones d ON d.IdContratante = t.IdContratante AND d.Direccion = t.Direccion
   SET cp.IdDireccion = d.IdDireccion;

-- Dirección principal: la del comprobante más reciente que registra dirección.
DROP TEMPORARY TABLE IF EXISTS tmp_principal;
CREATE TEMPORARY TABLE tmp_principal (
  IdDireccion INT          NOT NULL PRIMARY KEY,
  Registro    VARCHAR(100) NOT NULL,
  Direccion   VARCHAR(300) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_principal (IdDireccion, Registro, Direccion)
SELECT x.IdDireccion, CONCAT('cliente ', c.NroDocumento), d.Direccion
  FROM (
    SELECT cp.IdContratante,
           cp.IdDireccion,
           ROW_NUMBER() OVER (
             PARTITION BY cp.IdContratante
             ORDER BY cp.FechaEmision DESC, cp.IdComprobante DESC
           ) AS Orden
      FROM comprobantespago cp
     WHERE cp.IdDireccion IS NOT NULL
  ) x
  JOIN contratantes c ON c.IdContratante = x.IdContratante
  JOIN contratantedirecciones d ON d.IdDireccion = x.IdDireccion
 WHERE x.Orden = 1
   AND d.Activa = 1
   AND NOT EXISTS (SELECT 1 FROM contratantedirecciones p
                    WHERE p.IdContratante = x.IdContratante AND p.EsPrincipal = 1);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '023', 'H-12', 'contratantedirecciones', Registro, 'EsPrincipal', '0', Direccion FROM tmp_principal;

UPDATE contratantedirecciones d
  JOIN tmp_principal p ON p.IdDireccion = d.IdDireccion
   SET d.EsPrincipal = 1;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM contratantes c
     WHERE EXISTS (SELECT 1 FROM contratantedirecciones d WHERE d.IdContratante = c.IdContratante)
       AND EXISTS (SELECT 1 FROM comprobantespago cp
                    WHERE cp.IdContratante = c.IdContratante AND cp.IdDireccion IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM contratantedirecciones d
                        WHERE d.IdContratante = c.IdContratante AND d.EsPrincipal = 1)),
  'H-12: quedan clientes con direcciones sin dirección principal.');

DROP TEMPORARY TABLE tmp_principal;
DROP TEMPORARY TABLE tmp_comprobante;
DROP TEMPORARY TABLE tmp_direccion_excel;

COMMIT;
