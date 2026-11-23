-- =============================================================================
-- 019_historico_lineas_de_proyectos.sql
--
-- Objetivo : H-13. Asignar la línea de servicio de los proyectos históricos a partir de lo
--            que se les facturó (conceptos ya clasificados en la migración 018).
--
--   - La línea es la de mayor importe facturado en el proyecto.
--   - En empate gana la de menor código del catálogo (caso único: proyecto 38, PAC y
--     Social por S/ 17,000 cada una; Eleazar decidió PAC el 2026-11-22).
--   - Los proyectos que ya tienen línea no se tocan. Un proyecto cuyas facturas no tienen
--     conceptos clasificados (p. ej., solo venta de activo) queda sin línea.
--   El ámbito geográfico (ubigeo) no se puede deducir de los datos: lo completa Ventas.
--
-- Cada asignación queda en sis_correccion_historica.
-- Fecha    : 2026-11-22
-- Reversión: restaurar IdLineaServicio desde sis_correccion_historica (Migracion = '019').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_linea;
CREATE TEMPORARY TABLE tmp_linea (
  IdProyecto      INT          NOT NULL PRIMARY KEY,
  IdLineaServicio INT          NOT NULL,
  Linea           VARCHAR(20)  NOT NULL
) ENGINE=InnoDB;

INSERT INTO tmp_linea (IdProyecto, IdLineaServicio, Linea)
SELECT x.IdProyecto, x.IdLineaServicio, l.Codigo
  FROM (
    SELECT cp.IdProyecto,
           e.IdLineaServicio,
           ROW_NUMBER() OVER (
             PARTITION BY cp.IdProyecto
             ORDER BY SUM(cc.Importe) DESC, e.IdLineaServicio
           ) AS Orden
      FROM comprobanteconceptos cc
      JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
      JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
      JOIN proyectos p ON p.IdProyecto = cp.IdProyecto
     WHERE p.IdLineaServicio IS NULL
     GROUP BY cp.IdProyecto, e.IdLineaServicio
  ) x
  JOIN cat_linea_servicio l ON l.IdLineaServicio = x.IdLineaServicio
 WHERE x.Orden = 1;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '019', 'H-13', 'proyectos', CONCAT('proyecto ', IdProyecto), 'IdLineaServicio', NULL, Linea
  FROM tmp_linea;

UPDATE proyectos p
  JOIN tmp_linea t ON t.IdProyecto = p.IdProyecto
   SET p.IdLineaServicio = t.IdLineaServicio;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM proyectos p
      JOIN comprobantespago cp ON cp.IdProyecto = p.IdProyecto
      JOIN comprobanteconceptos cc ON cc.IdComprobante = cp.IdComprobante
     WHERE p.IdLineaServicio IS NULL AND cc.IdTipoEntregable IS NOT NULL),
  'H-13: quedan proyectos con servicios clasificados y sin línea de servicio.');

DROP TEMPORARY TABLE tmp_linea;

COMMIT;
