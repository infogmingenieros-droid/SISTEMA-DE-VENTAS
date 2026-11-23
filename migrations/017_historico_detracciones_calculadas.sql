-- =============================================================================
-- 017_historico_detracciones_calculadas.sql
--
-- Objetivo : H-23 (y H-22 en parte). Completar el cálculo de las detracciones históricas
--            por depositar (PENDIENTE o NO_UBICADA) que no tienen porcentaje o monto.
--
--   - Código del bien o servicio: el registrado o, si falta, 022 (otros servicios
--     empresariales), igual que la API al registrar una constancia.
--   - Porcentaje: el vigente en la fecha de emisión según par_tasa (10 % hasta el
--     31/03/2018 y 12 % desde el 01/04/2018).
--   - Monto: el registrado o, si falta, el total en soles por el porcentaje, redondeado a
--     soles enteros (regla aprobada por Contabilidad).
--   Verificado en desarrollo: los 9 montos ya registrados coinciden con este cálculo.
--   Las detracciones REGISTRADAS no se tocan: su monto es el de la constancia.
--
-- Cada valor cambiado queda en sis_correccion_historica.
-- Fecha    : 2026-11-22
-- Reversión: restaurar ValorAnterior desde sis_correccion_historica (Migracion = '017').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_detraccion;
CREATE TEMPORARY TABLE tmp_detraccion (
  IdDetraccion      INT           NOT NULL PRIMARY KEY,
  Registro          VARCHAR(100)  NOT NULL,
  CodigoAntes       CHAR(3)       NULL,
  CodigoDespues     CHAR(3)       NOT NULL,
  PorcentajeAntes   DECIMAL(5,2)  NULL,
  PorcentajeDespues DECIMAL(5,2)  NULL,
  MontoAntes        DECIMAL(18,2) NULL,
  MontoDespues      DECIMAL(18,2) NULL
) ENGINE=InnoDB;

INSERT INTO tmp_detraccion
SELECT d.IdDetraccion,
       CONCAT('01-', cp.Serie, '-', cp.Correlativo),
       d.CodigoBienServicio,
       COALESCE(d.CodigoBienServicio, '022'),
       d.PorcentajeDetraccion,
       COALESCE(d.PorcentajeDetraccion, t.Porcentaje),
       d.MontoDetraccion,
       COALESCE(
         d.MontoDetraccion,
         ROUND(IF(cp.Moneda = 'PEN', cp.Total, ROUND(cp.Total * cp.TipoCambio, 2))
               * COALESCE(d.PorcentajeDetraccion, t.Porcentaje) / 100, 0))
  FROM detracciones d
  JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante
  LEFT JOIN par_tasa t
         ON t.Tributo = 'DETRACCION'
        AND t.Codigo = COALESCE(d.CodigoBienServicio, '022')
        AND cp.FechaEmision >= t.VigenteDesde
        AND (t.VigenteHasta IS NULL OR cp.FechaEmision <= t.VigenteHasta)
 WHERE d.Estado IN ('PENDIENTE', 'NO_UBICADA')
   AND (d.MontoDetraccion IS NULL OR d.PorcentajeDetraccion IS NULL);

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_detraccion WHERE PorcentajeDespues IS NULL OR MontoDespues IS NULL),
  'H-23: hay detracciones sin tasa vigente en su fecha de emisión.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '017', 'H-23', 'detracciones', Registro, 'CodigoBienServicio', CodigoAntes, CodigoDespues
  FROM tmp_detraccion WHERE NOT (CodigoAntes <=> CodigoDespues);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '017', 'H-23', 'detracciones', Registro, 'PorcentajeDetraccion', PorcentajeAntes, PorcentajeDespues
  FROM tmp_detraccion WHERE NOT (PorcentajeAntes <=> PorcentajeDespues);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '017', 'H-23', 'detracciones', Registro, 'MontoDetraccion', MontoAntes, MontoDespues
  FROM tmp_detraccion WHERE NOT (MontoAntes <=> MontoDespues);

UPDATE detracciones d
  JOIN tmp_detraccion c ON c.IdDetraccion = d.IdDetraccion
   SET d.CodigoBienServicio = c.CodigoDespues,
       d.PorcentajeDetraccion = c.PorcentajeDespues,
       d.MontoDetraccion = c.MontoDespues;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM detracciones
     WHERE Estado IN ('PENDIENTE', 'NO_UBICADA')
       AND (MontoDetraccion IS NULL OR PorcentajeDetraccion IS NULL)),
  'H-23: quedan detracciones por depositar sin calcular.');

DROP TEMPORARY TABLE tmp_detraccion;

COMMIT;
