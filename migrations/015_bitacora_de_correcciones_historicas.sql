-- =============================================================================
-- 015_bitacora_de_correcciones_historicas.sql
--
-- Objetivo : Base de la migración histórica (Fase 9).
--
--   sis_correccion_historica
--   - Bitácora inmutable de cada valor histórico que corrige una migración: la tabla, el
--     registro (por su clave natural, p. ej. 01-E001-44 para la factura E001-44), la
--     columna, el valor anterior y el nuevo, la migración y el hallazgo de
--     docs/migracion-historica.md que la motiva.
--   - Permite auditar y, si hiciera falta, revertir cualquier corrección.
--
--   sis_exigir(cumple, mensaje)
--   - Verificación que usan las migraciones de datos: si la condición no se cumple, la
--     migración falla con el mensaje en lugar de dejar datos a medio corregir.
--
-- Fecha    : 2026-11-22
-- Reversión: DROP PROCEDURE sis_exigir; DROP TABLE sis_correccion_historica (con sus triggers).
-- =============================================================================

CREATE TABLE sis_correccion_historica (
  IdCorreccion   BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  Migracion      CHAR(3)          NOT NULL COMMENT 'Versión de la migración que aplicó el cambio',
  Hallazgo       VARCHAR(10)      NOT NULL COMMENT 'H-NN de docs/migracion-historica.md, o CATALOGO',
  Tabla          VARCHAR(64)      NOT NULL,
  Registro       VARCHAR(100)     NOT NULL COMMENT 'Clave natural: tipo-serie-número (#línea), proyecto N',
  Columna        VARCHAR(64)      NOT NULL,
  ValorAnterior  VARCHAR(1000)    NULL,
  ValorNuevo     VARCHAR(1000)    NULL,
  AplicadoEn     DATETIME(6)      NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdCorreccion),
  KEY ix_sis_correccion_historica_registro (Tabla, Registro),
  KEY ix_sis_correccion_historica_hallazgo (Hallazgo, Migracion)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Bitácora inmutable de las correcciones de datos históricos (Fase 9)';

DELIMITER ;;

CREATE TRIGGER trg_sis_correccion_historica_bu BEFORE UPDATE ON sis_correccion_historica
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'La bitácora de correcciones históricas es inmutable.';
END;;

CREATE TRIGGER trg_sis_correccion_historica_bd BEFORE DELETE ON sis_correccion_historica
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'La bitácora de correcciones históricas es inmutable.';
END;;

CREATE PROCEDURE sis_exigir(IN pCumple BOOLEAN, IN pMensaje VARCHAR(255))
BEGIN
  IF pCumple IS NULL OR NOT pCumple THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = pMensaje;
  END IF;
END;;

DELIMITER ;
