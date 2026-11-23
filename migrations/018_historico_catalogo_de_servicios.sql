-- =============================================================================
-- 018_historico_catalogo_de_servicios.sql
--
-- Objetivo : Reclasificar el texto libre histórico de los conceptos
--            (comprobanteconceptos.ClasificacionServicio, 49 variantes) al catálogo de
--            servicios: línea de servicio y tipo de entregable (IdTipoEntregable).
--
--   Criterios (docs/migracion-historica.md, «Catálogo de servicios»):
--   - Errores de tipeo y variantes van a su forma correcta.
--   - Aclaraciones de Gerencia (2026-11-22): SCI/SPCI = sistema de protección contra
--     incendios; «LOCALIZACION SERV.» = locación de servicios; PTE.005, PTE.04 (monitoreo
--     ambiental) y PTE.001 (informe de campo) son códigos de propuesta digitados por error.
--   - Decisiones de Eleazar (2026-11-22): «PAC - EIA-SD», «PAC-EIA», «EIA-PAC» y «PAC-IGA»
--     a PAC / servicio PAC; «IGA-GESTION SOCIAL» a Social / gestión social; las 22
--     «PROPT.TECNICA» (proyectos 4, 7, 47, 57 y 58, sin otras facturas de las cuales tomar
--     la línea) a PAC / propuesta técnica.
--   - «VENTA ACTIVO» es la venta de un activo de la empresa: no es un servicio y no lleva
--     entregable (su tipo de operación es 0101, migración 016).
--   El texto original se conserva en la columna y cada asignación queda en
--   sis_correccion_historica.
--
-- Fecha    : 2026-11-22
-- Reversión: restaurar IdTipoEntregable desde sis_correccion_historica (Migracion = '018').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_mapa;
CREATE TEMPORARY TABLE tmp_mapa (
  Texto      VARCHAR(100) NOT NULL PRIMARY KEY,
  Linea      VARCHAR(20)  NULL,
  Entregable VARCHAR(30)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mapa (Texto, Linea, Entregable) VALUES
  ('AMBIENTAL-EXPEDI.INDIVIDUAL', 'AMBIENTAL',    'EXPEDIENTE_INDIVIDUAL'),
  ('AMBIENTAL-MONITOREO',         'AMBIENTAL',    'MONITOREO'),
  ('AMBIENTAL-PTE.005',           'AMBIENTAL',    'MONITOREO'),
  ('AMBIENTAL-PTE.04',            'AMBIENTAL',    'MONITOREO'),
  ('CONSERVACION VIAL',           'VIAL',         'CONSERVACION'),
  ('CONSERVACION-VIAL',           'VIAL',         'CONSERVACION'),
  ('CURSO',                       'CAPACITACION', 'CURSO'),
  ('EIA-MONITOREO AMBIENTAL',     'AMBIENTAL',    'MONITOREO'),
  ('EIA-PAC',                     'PAC',          'GENERAL'),
  ('EIA-PROPT.TECNICA',           'AMBIENTAL',    'PROPUESTA_TECNICA'),
  ('EIA-SD',                      'AMBIENTAL',    'EIA_SD'),
  ('EIV',                         'VIAL',         'EIV'),
  ('ESTUDIO INTERFERENCIA',       'VIAL',         'INTERFERENCIAS'),
  ('ESTUDIO SOCIAL',              'SOCIAL',       'ESTUDIO_SOCIAL'),
  ('EVALUACION-DISEÑO',           'VIAL',         'EVALUACION_DISENO'),
  ('EVAP',                        'AMBIENTAL',    'EVAP'),
  ('IGA',                         'AMBIENTAL',    'IGA'),
  ('IGA-GESTION SOCIAL',          'SOCIAL',       'GESTION_SOCIAL'),
  ('MONITOREO AMBIENTAL',         'AMBIENTAL',    'MONITOREO'),
  ('MONITOREO SOCIOAMBIENTAL',    'SOCIAL',       'MONITOREO'),
  ('PAC',                         'PAC',          'GENERAL'),
  ('PAC - EIA-SD',                'PAC',          'GENERAL'),
  ('PAC-EIA',                     'PAC',          'GENERAL'),
  ('PAC-ESTD.SOCIAL',             'PAC',          'ESTUDIO_SOCIAL'),
  ('PAC-EXPE.INDIVIDUAL',         'PAC',          'EXPEDIENTE_INDIVIDUAL'),
  ('PAC-EXPEDI.INDIVIDUAL',       'PAC',          'EXPEDIENTE_INDIVIDUAL'),
  ('PAC-IGA',                     'PAC',          'GENERAL'),
  ('PAC-INFO.CAMPO',              'PAC',          'INFORME_CAMPO'),
  ('PAC-LOCALIZACION SERV.',      'PAC',          'LOCACION_SERVICIOS'),
  ('PAC-PROP.TECNICA',            'PAC',          'PROPUESTA_TECNICA'),
  ('PAC-PROPT.TECNICA',           'PAC',          'PROPUESTA_TECNICA'),
  ('PAC-PTE.001',                 'PAC',          'INFORME_CAMPO'),
  ('PAC-SOCIO AMBIENTAL',         'PAC',          'SOCIOAMBIENTAL'),
  ('PAC-TRABAJO CAMP',            'PAC',          'TRABAJO_CAMPO'),
  ('PERMISOLOGIA',                'AMBIENTAL',    'PERMISOLOGIA'),
  ('PLAN DE CIERRE-EIA',          'AMBIENTAL',    'PLAN_CIERRE'),
  ('PROPT.TECNICA',               'PAC',          'PROPUESTA_TECNICA'),
  ('SST',                         'SST',          'GENERAL'),
  ('SST-EPP',                     'SST',          'EPP'),
  ('SST-HOMOLOGACIÓN',            'SST',          'HOMOLOGACION'),
  ('SST-IPERC',                   'SST',          'IPERC'),
  ('SST-MONITORE AMBIENTAL',      'SST',          'MONITOREO'),
  ('SST-MONITOREO',               'SST',          'MONITOREO'),
  ('SST-SCI',                     'SST',          'SPCI'),
  ('SST-SPCI',                    'SST',          'SPCI'),
  ('SUPERVISION',                 'SUPERVISION',  'GENERAL'),
  ('SUPERVISION AMBIENTAL',       'SUPERVISION',  'AMBIENTAL'),
  ('SUPERVISON TECNICA',          'SUPERVISION',  'TECNICA'),
  ('VENTA ACTIVO',                NULL,           NULL);

-- Todo destino del mapa existe en el catálogo (protege de errores de tipeo en el mapa).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM tmp_mapa m
      LEFT JOIN cat_linea_servicio l ON l.Codigo = m.Linea
      LEFT JOIN cat_tipo_entregable e
             ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = m.Entregable
     WHERE m.Linea IS NOT NULL AND e.IdTipoEntregable IS NULL),
  'Catálogo: el mapa apunta a un entregable que no existe.');

-- Todo texto histórico sin entregable está en el mapa.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM comprobanteconceptos cc
     WHERE cc.IdTipoEntregable IS NULL
       AND cc.ClasificacionServicio IS NOT NULL
       AND cc.ClasificacionServicio NOT IN (SELECT Texto FROM tmp_mapa)),
  'Catálogo: hay un texto histórico sin reclasificación definida.');

DROP TEMPORARY TABLE IF EXISTS tmp_concepto;
CREATE TEMPORARY TABLE tmp_concepto (
  IdConcepto       INT          NOT NULL PRIMARY KEY,
  Registro         VARCHAR(100) NOT NULL,
  Texto            VARCHAR(100) NOT NULL,
  IdTipoEntregable INT          NOT NULL,
  Destino          VARCHAR(60)  NOT NULL
) ENGINE=InnoDB;

INSERT INTO tmp_concepto
SELECT cc.IdComprobanteConcepto,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo, '#', cc.OrdenDetalle),
       cc.ClasificacionServicio,
       e.IdTipoEntregable,
       CONCAT(l.Codigo, '/', e.Codigo)
  FROM comprobanteconceptos cc
  JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  JOIN tmp_mapa m ON m.Texto = cc.ClasificacionServicio
  JOIN cat_linea_servicio l ON l.Codigo = m.Linea
  JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = m.Entregable
 WHERE cc.IdTipoEntregable IS NULL;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '018', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', Texto, Destino
  FROM tmp_concepto;

UPDATE comprobanteconceptos cc
  JOIN tmp_concepto c ON c.IdConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = c.IdTipoEntregable;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobanteconceptos
     WHERE IdTipoEntregable IS NULL AND ClasificacionServicio <> 'VENTA ACTIVO'),
  'Catálogo: quedan conceptos de servicios sin entregable.');

DROP TEMPORARY TABLE tmp_concepto;
DROP TEMPORARY TABLE tmp_mapa;

COMMIT;
