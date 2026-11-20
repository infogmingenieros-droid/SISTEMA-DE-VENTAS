-- =============================================================================
-- 006_tasas_y_parametros.sql
--
-- Objetivo : Tasas tributarias por vigencia y parámetros del negocio editables, para
--            que ninguna tasa ni umbral quede fijo en el código.
--            - par_tasa: IGV y detracción (SPOT) con fecha de inicio y fin; los rangos
--              de un mismo tributo y código no pueden superponerse.
--            - par_parametro: valores del negocio (umbral de detracción, tolerancias
--              de ajuste de saldo aprobadas el 2026-11-19).
--            - detracciones.CodigoBienServicio: código SUNAT (anexo de servicios) de la
--              detracción; junto con PorcentajeDetraccion conserva la tasa aplicada.
-- Fuentes  : IGV 18 % (16 % IGV + 2 % IPM) desde 2011-03-01.
--            Detracción 022 "Otros servicios empresariales" (incluye ingeniería y
--            consultoría técnica) y 037 "Demás servicios gravados con el IGV":
--            10 % del 2015-01-01 al 2018-03-31 (R.S. 203-2014/SUNAT) y
--            12 % desde 2018-04-01 (R.S. 071-2018/SUNAT).
-- Uso      : la tasa aplicable es la vigente en la fecha de emisión del comprobante; el
--            comprobante guarda la tasa usada (TasaIGV, PorcentajeDetraccion) para que
--            un cambio futuro no altere documentos ya emitidos.
-- Fecha    : 2026-11-20
-- Reversión: borrar triggers y procedimiento, la columna de detracciones y ambas tablas.
-- =============================================================================

CREATE TABLE par_tasa (
  IdTasa       SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  Tributo      VARCHAR(12)  NOT NULL COMMENT 'IGV o DETRACCION',
  Codigo       VARCHAR(4)   NOT NULL COMMENT 'IGV: código de tributo SUNAT 1000. DETRACCION: código del bien o servicio',
  Descripcion  VARCHAR(150) NOT NULL,
  Porcentaje   DECIMAL(5,2) NOT NULL,
  VigenteDesde DATE         NOT NULL,
  VigenteHasta DATE         NULL COMMENT 'NULL = vigente',
  BaseLegal    VARCHAR(150) NULL,
  CreadoEn     DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdTasa),
  UNIQUE KEY uq_par_tasa_inicio (Tributo, Codigo, VigenteDesde),
  CONSTRAINT ck_par_tasa_tributo CHECK (Tributo IN ('IGV', 'DETRACCION')),
  CONSTRAINT ck_par_tasa_codigo CHECK (REGEXP_LIKE(Codigo, '^[0-9]{3,4}$')),
  CONSTRAINT ck_par_tasa_porcentaje CHECK (Porcentaje > 0 AND Porcentaje <= 100),
  CONSTRAINT ck_par_tasa_vigencia CHECK (VigenteHasta IS NULL OR VigenteHasta >= VigenteDesde)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Tasas tributarias por periodo de vigencia';

CREATE TABLE par_parametro (
  Codigo         VARCHAR(50)   NOT NULL,
  Valor          DECIMAL(18,4) NOT NULL,
  Moneda         CHAR(3)       NULL COMMENT 'Moneda del valor, si es un importe',
  Descripcion    VARCHAR(255)  NOT NULL,
  ActualizadoEn  DATETIME(6)   NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  ActualizadoPor INT UNSIGNED  NULL,
  PRIMARY KEY (Codigo),
  KEY ix_par_parametro_moneda (Moneda),
  KEY ix_par_parametro_actualizado_por (ActualizadoPor),
  CONSTRAINT fk_par_parametro_moneda FOREIGN KEY (Moneda) REFERENCES monedas (CodigoMoneda),
  CONSTRAINT fk_par_parametro_actualizado_por FOREIGN KEY (ActualizadoPor)
    REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_par_parametro_codigo CHECK (REGEXP_LIKE(Codigo, '^[A-Z][A-Z0-9_]{2,49}$', 'c')),
  CONSTRAINT ck_par_parametro_valor CHECK (Valor >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Parámetros del negocio editables por el Administrador (cambios auditados)';

ALTER TABLE detracciones
  ADD COLUMN CodigoBienServicio CHAR(3) NULL
    COMMENT 'Código SUNAT del bien o servicio sujeto a detracción (p. ej. 022). NULL solo en histórico'
    AFTER PorcentajeDetraccion,
  ADD CONSTRAINT chk_detraccion_codigo_bien_servicio
    CHECK (CodigoBienServicio IS NULL OR REGEXP_LIKE(CodigoBienServicio, '^[0-9]{3}$'));

-- -----------------------------------------------------------------------------
-- Los periodos de un mismo tributo y código no se superponen.
-- -----------------------------------------------------------------------------
DELIMITER ;;

CREATE PROCEDURE sp_validar_vigencia_tasa(
  IN pId SMALLINT UNSIGNED, IN pTributo VARCHAR(12), IN pCodigo VARCHAR(4),
  IN pDesde DATE, IN pHasta DATE)
BEGIN
  IF EXISTS (
       SELECT 1 FROM par_tasa t
       WHERE t.Tributo = pTributo AND t.Codigo = pCodigo
         AND (pId IS NULL OR t.IdTasa <> pId)
         AND t.VigenteDesde <= COALESCE(pHasta, '9999-12-31')
         AND COALESCE(t.VigenteHasta, '9999-12-31') >= pDesde) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El periodo de vigencia se superpone con otra tasa del mismo tributo y código.';
  END IF;
END;;

CREATE TRIGGER trg_par_tasa_bi_vigencia BEFORE INSERT ON par_tasa
FOR EACH ROW
BEGIN
  CALL sp_validar_vigencia_tasa(NULL, NEW.Tributo, NEW.Codigo, NEW.VigenteDesde, NEW.VigenteHasta);
END;;

CREATE TRIGGER trg_par_tasa_bu_vigencia BEFORE UPDATE ON par_tasa
FOR EACH ROW
BEGIN
  CALL sp_validar_vigencia_tasa(OLD.IdTasa, NEW.Tributo, NEW.Codigo, NEW.VigenteDesde, NEW.VigenteHasta);
END;;

DELIMITER ;

-- -----------------------------------------------------------------------------
-- Semillas
-- -----------------------------------------------------------------------------
INSERT INTO par_tasa (Tributo, Codigo, Descripcion, Porcentaje, VigenteDesde, VigenteHasta, BaseLegal) VALUES
  ('IGV',        '1000', 'IGV (16 %) + Impuesto de Promoción Municipal (2 %)', 18.00, '2011-03-01', NULL,         'Ley 29666'),
  ('DETRACCION', '022',  'Otros servicios empresariales',                       10.00, '2015-01-01', '2018-03-31', 'R.S. 203-2014/SUNAT'),
  ('DETRACCION', '022',  'Otros servicios empresariales',                       12.00, '2018-04-01', NULL,         'R.S. 071-2018/SUNAT'),
  ('DETRACCION', '037',  'Demás servicios gravados con el IGV',                 10.00, '2015-01-01', '2018-03-31', 'R.S. 203-2014/SUNAT'),
  ('DETRACCION', '037',  'Demás servicios gravados con el IGV',                 12.00, '2018-04-01', NULL,         'R.S. 071-2018/SUNAT');

INSERT INTO par_parametro (Codigo, Valor, Moneda, Descripcion) VALUES
  ('DETRACCION_MONTO_MINIMO',     700.0000, 'PEN', 'Importe total de la operación desde el cual corresponde detracción (más de S/ 700).'),
  ('TOLERANCIA_CONTABILIDAD_PEN',   5.0000, 'PEN', 'Diferencia de saldo en soles que Contabilidad puede aprobar como ajuste; montos mayores los aprueba Gerencia.'),
  ('TOLERANCIA_CONTABILIDAD_USD',   2.0000, 'USD', 'Diferencia de saldo en dólares que Contabilidad puede aprobar como ajuste; montos mayores los aprueba Gerencia.');
