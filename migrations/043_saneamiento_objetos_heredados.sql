-- =============================================================================
-- 043_saneamiento_objetos_heredados.sql
-- -----------------------------------------------------------------------------
-- Objetivo : saneamiento final del esquema de ventas antes del despliegue. Solo estructura:
--            no cambia ningún dato.
--   1. Retira los 13 procedimientos heredados del flujo de ventas anterior que siguen en la
--      base: contratos de proyectos (alta, edición y listado, versiones 1 y 2), proyectos por
--      cliente y objetos de estudio. Los de contratos escribían en `contratosdeproyectos` sin
--      pasar por la API (sin validación de servicio ni auditoría) y los de proyectos leían la
--      columna `proyectos.Servicio`, que se retira en el punto 4. Ningún modelo, servicio,
--      trigger ni prueba los invoca. Gerencia confirmó (migración 002) que nadie usa el flujo
--      de ventas anterior. No se tocan los procedimientos de los catálogos compartidos
--      (`ListaDepartamentosUbigeo`, `ListaProvinciaUbigeo`, `ListaDistritoUbigeo`,
--      `listar_bancos`) ni los de otros sistemas de GM.
--   2. Trigger `trg_proyecto_ubicacion_bu_validar`: espejo en UPDATE de la validación del
--      ámbito contra el ubigeo del INEI (migración 009), que solo existía en INSERT.
--   3. Retira 9 índices de una sola columna que repiten el prefijo de otro índice de la misma
--      tabla (el que queda sigue sirviendo a su llave foránea):
--        detracciones.IdComprobante              = uq_detracciones_comprobante
--        pagosfactura.IdDepositoBancario         ⊂ uq_pagosfactura_deposito_comprobante
--        contratantedirecciones.IdContratante    ⊂ uq_contratantedirecciones_contratante_iddireccion
--        proyectoxcontratante.IdContratante      ⊂ uq_proyectoxcontratante_contratante_proyecto
--        contratosdeproyectos.IdContratante1     ⊂ idx_contrato_empresa_proyecto
--        contratosdeproyectos.IdContratoPadre    ⊂ idx_contrato_padre_empresa_proyecto
--        depositosbanco.IdBanco                  ⊂ idx_depositosbanco_banco_fecha
--        comprobanteconceptos.idx_concepto_comprobante    ⊂ uq_comprobante_orden
--        comprobantesrelacionados.idx_comprobante_rel_origen ⊂ uq_comprobantes_relacionados
--      Se conservan los índices compuestos `idx_contrato_empresa_proyecto` e
--      `idx_depositosbanco_banco_fecha` aunque sean prefijo de un índice único: sostienen la
--      llave foránea con independencia de la regla de unicidad, que podría cambiar.
--   4. Retira la columna muerta `proyectos.Servicio` (texto libre de 5000 caracteres, vacío en
--      todos los proyectos; la línea de servicio vive en `IdLineaServicio` desde la 009).
--      Salvaguarda: si en la base de destino tuviera algún texto, la migración se detiene
--      antes de retirarla.
--
-- No elimina tablas: las de otros sistemas de GM y las heredadas sin uso se conservan para que
-- la migración también pueda aplicarse sobre la base compartida.
-- Fecha    : 2026-12-24
-- Reversión: las definiciones de los procedimientos están en docs/db/esquema.sql (línea base:
--            volver a ejecutar sus bloques CREATE PROCEDURE); DROP TRIGGER
--            trg_proyecto_ubicacion_bu_validar; los índices, con ALTER TABLE ... ADD INDEX de la
--            misma columna; la columna, con ALTER TABLE proyectos ADD COLUMN Servicio
--            VARCHAR(5000) NULL (sin datos que restaurar).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Procedimientos heredados de ventas
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS insertar_contratoxproyectos;
DROP PROCEDURE IF EXISTS insertar_contratoxproyectos_v2;
DROP PROCEDURE IF EXISTS actualizar_contratoxproyectos;
DROP PROCEDURE IF EXISTS actualizar_contratoxproyectos_v2;
DROP PROCEDURE IF EXISTS listar_contratosdeproyectos;
DROP PROCEDURE IF EXISTS listar_contratosdeproyectos_v2;
DROP PROCEDURE IF EXISTS listar_proyectoxcontratante;
DROP PROCEDURE IF EXISTS obtener_proyectosxcontratante;
DROP PROCEDURE IF EXISTS insertar_proyectoxobjetoestudio;
DROP PROCEDURE IF EXISTS actualizar_proyectoxobjetoestudio;
DROP PROCEDURE IF EXISTS listar_objetoestudio;
DROP PROCEDURE IF EXISTS listar_objetoestudiosxproyecto;
DROP PROCEDURE IF EXISTS obtener_cantidadobjetoestudioxproyecto;

-- -----------------------------------------------------------------------------
-- 2. Ámbito del proyecto: la misma validación al modificar que al insertar
-- -----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_proyecto_ubicacion_bu_validar;

DELIMITER ;;
CREATE TRIGGER trg_proyecto_ubicacion_bu_validar BEFORE UPDATE ON proyecto_ubicacion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ubigeo u WHERE u.idubigeo LIKE CONCAT(NEW.CodigoUbigeo, '%')) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El código de ubigeo no existe en el catálogo del INEI.';
  END IF;
END;;
DELIMITER ;

-- -----------------------------------------------------------------------------
-- 3. Índices redundantes
-- -----------------------------------------------------------------------------
ALTER TABLE detracciones DROP INDEX IdComprobante;
ALTER TABLE pagosfactura DROP INDEX IdDepositoBancario;
ALTER TABLE contratantedirecciones DROP INDEX IdContratante;
ALTER TABLE proyectoxcontratante DROP INDEX IdContratante;
ALTER TABLE contratosdeproyectos DROP INDEX IdContratante1, DROP INDEX IdContratoPadre;
ALTER TABLE depositosbanco DROP INDEX IdBanco;
ALTER TABLE comprobanteconceptos DROP INDEX idx_concepto_comprobante;
ALTER TABLE comprobantesrelacionados DROP INDEX idx_comprobante_rel_origen;

-- -----------------------------------------------------------------------------
-- 4. Columna muerta proyectos.Servicio
-- -----------------------------------------------------------------------------
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos WHERE NULLIF(TRIM(Servicio), '') IS NOT NULL),
  'proyectos.Servicio tiene texto: revisar antes de retirarla.');

ALTER TABLE proyectos DROP COLUMN Servicio;
