-- =============================================================================
-- 007_series_y_correlativos.sql
--
-- Objetivo : Numeración de comprobantes sin duplicados ni saltos.
--            - fac_serie: series autorizadas por tipo de comprobante y su último
--              correlativo emitido. Al emitir, la API bloquea la fila (SELECT ... FOR
--              UPDATE), toma el siguiente número y lo confirma en la misma transacción:
--              dos emisiones simultáneas nunca obtienen el mismo número.
--            - comprobantespago.Correlativo pasa de texto a número: con texto, "324" y
--              "0324" podían coexistir. La unicidad (tipo, serie, correlativo) ahora es
--              numérica, y la serie debe estar registrada en fac_serie.
--            - Triggers: un número nuevo no puede saltarse el siguiente (sí se admite
--              registrar un número faltante del pasado), el último correlativo se
--              mantiene al día, y la numeración de un comprobante ya registrado no
--              puede modificarse.
-- Histórico: los 402 correlativos actuales son numéricos sin ceros a la izquierda
--            (verificado). E001 continúa desde 324 (facturas) y 78 (notas de crédito).
-- Fecha    : 2026-11-20
-- Reversión: borrar triggers y FK fk_comprobante_serie; MODIFY Correlativo VARCHAR(20),
--            MODIFY Serie VARCHAR(10); DROP TABLE fac_serie.
-- =============================================================================

ALTER TABLE comprobantespago
  MODIFY COLUMN Serie VARCHAR(4) NOT NULL,
  MODIFY COLUMN Correlativo INT UNSIGNED NOT NULL,
  ADD CONSTRAINT chk_comprobante_correlativo CHECK (Correlativo BETWEEN 1 AND 99999999),
  ADD CONSTRAINT chk_comprobante_serie CHECK (REGEXP_LIKE(Serie, '^[A-Z0-9]{4}$', 'c'));

CREATE TABLE fac_serie (
  IdSerie           SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  IdTipoComprobante INT          NOT NULL,
  Serie             VARCHAR(4)   NOT NULL,
  UltimoCorrelativo INT UNSIGNED NOT NULL DEFAULT 0,
  Activa            TINYINT(1)   NOT NULL DEFAULT 1 COMMENT 'Solo las series activas emiten comprobantes nuevos',
  CreadoEn          DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdSerie),
  UNIQUE KEY uq_fac_serie_tipo_serie (IdTipoComprobante, Serie),
  CONSTRAINT fk_fac_serie_tipo FOREIGN KEY (IdTipoComprobante)
    REFERENCES tiposcomprobante (IdTipoComprobante),
  CONSTRAINT ck_fac_serie_serie CHECK (REGEXP_LIKE(Serie, '^[A-Z0-9]{4}$', 'c')),
  CONSTRAINT ck_fac_serie_ultimo CHECK (UltimoCorrelativo <= 99999999),
  CONSTRAINT ck_fac_serie_activa CHECK (Activa IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Series de comprobantes y último correlativo emitido';

-- Serie E001 para facturas y notas de crédito, continuando desde el último número usado.
INSERT INTO fac_serie (IdTipoComprobante, Serie, UltimoCorrelativo)
SELECT tc.IdTipoComprobante, 'E001',
       COALESCE((SELECT MAX(cp.Correlativo) FROM comprobantespago cp
                 WHERE cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = 'E001'), 0)
FROM tiposcomprobante tc
WHERE tc.CodigoSunat IN ('01', '07');

-- Cualquier otra serie ya usada en el histórico queda registrada (inactiva para emitir).
INSERT INTO fac_serie (IdTipoComprobante, Serie, UltimoCorrelativo, Activa)
SELECT cp.IdTipoComprobante, cp.Serie, MAX(cp.Correlativo), 0
FROM comprobantespago cp
WHERE NOT EXISTS (SELECT 1 FROM fac_serie s
                  WHERE s.IdTipoComprobante = cp.IdTipoComprobante AND s.Serie = cp.Serie)
GROUP BY cp.IdTipoComprobante, cp.Serie;

ALTER TABLE comprobantespago
  ADD CONSTRAINT fk_comprobante_serie FOREIGN KEY (IdTipoComprobante, Serie)
    REFERENCES fac_serie (IdTipoComprobante, Serie);

DELIMITER ;;

CREATE TRIGGER trg_comprobantespago_bi_numeracion BEFORE INSERT ON comprobantespago
FOR EACH ROW
BEGIN
  DECLARE vUltimo INT UNSIGNED;
  SELECT s.UltimoCorrelativo INTO vUltimo
    FROM fac_serie s
   WHERE s.IdTipoComprobante = NEW.IdTipoComprobante AND s.Serie = NEW.Serie
   FOR UPDATE;
  IF vUltimo IS NOT NULL AND NEW.Correlativo > vUltimo + 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El correlativo salta números: debe ser el siguiente de la serie.';
  END IF;
END;;

CREATE TRIGGER trg_comprobantespago_ai_numeracion AFTER INSERT ON comprobantespago
FOR EACH ROW
BEGIN
  UPDATE fac_serie
     SET UltimoCorrelativo = GREATEST(UltimoCorrelativo, NEW.Correlativo)
   WHERE IdTipoComprobante = NEW.IdTipoComprobante AND Serie = NEW.Serie;
END;;

CREATE TRIGGER trg_comprobantespago_bu_numeracion BEFORE UPDATE ON comprobantespago
FOR EACH ROW
BEGIN
  IF NEW.IdTipoComprobante <> OLD.IdTipoComprobante
     OR NEW.Serie <> OLD.Serie
     OR NEW.Correlativo <> OLD.Correlativo THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La numeración de un comprobante registrado no se puede modificar.';
  END IF;
END;;

DELIMITER ;
