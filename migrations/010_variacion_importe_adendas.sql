-- =============================================================================
-- 010_variacion_importe_adendas.sql
--
-- Objetivo : Registrar el efecto económico de cada adenda o modificatoria como una
--            VARIACIÓN con signo sobre el contrato principal (definido con Gerencia,
--            2026-11-22):
--              - positiva: prestación adicional (sube el monto);
--              - negativa: reducción (baja el monto);
--              - NULL: la adenda modifica cláusulas sin cambiar el monto.
--            Monto vigente del contrato = ImporteTotal del principal + suma de las
--            variaciones de sus adendas y modificatorias activas (lo calcula la API).
--            Así el resultado no depende del orden de registro y sigue la terminología
--            de la normativa de contrataciones del Estado (adicionales y reducciones).
--            `ImporteTotal` queda solo para el contrato principal.
-- Histórico: la tabla de contratos está vacía en desarrollo. Si en el entorno de destino
--            hubiera adendas con ImporteTotal, la migración se detiene: no se puede
--            saber si ese importe era un total o una variación.
-- Fecha    : 2026-11-23
-- Reversión: ALTER TABLE contratosdeproyectos DROP CHECK chk_contrato_importe_segun_tipo,
--            DROP CHECK chk_contrato_variacion_segun_tipo, DROP COLUMN VariacionImporte;
-- =============================================================================

DROP PROCEDURE IF EXISTS mig010_verificar_adendas;

DELIMITER ;;
CREATE PROCEDURE mig010_verificar_adendas()
BEGIN
  IF EXISTS (SELECT 1 FROM contratosdeproyectos
             WHERE TipoContrato <> 'PRINCIPAL' AND ImporteTotal IS NOT NULL) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Hay adendas con ImporteTotal: definir si es total o variación antes de migrar.';
  END IF;
END;;
DELIMITER ;

CALL mig010_verificar_adendas();
DROP PROCEDURE mig010_verificar_adendas;

ALTER TABLE contratosdeproyectos
  ADD COLUMN VariacionImporte DECIMAL(18,2) NULL
    COMMENT 'Solo adendas y modificatorias: aumento (+) o reducción (-) del monto; NULL si no lo cambia'
    AFTER ImporteTotal,
  MODIFY COLUMN ImporteTotal DECIMAL(18,2) NULL
    COMMENT 'Monto contractual original. Solo en el contrato principal',
  ADD CONSTRAINT chk_contrato_importe_segun_tipo
    CHECK (TipoContrato = 'PRINCIPAL' OR ImporteTotal IS NULL),
  ADD CONSTRAINT chk_contrato_variacion_segun_tipo
    CHECK (TipoContrato <> 'PRINCIPAL' OR VariacionImporte IS NULL);
