-- =============================================================================
-- 025_lote1_proyectos_y_contratos.sql
--
-- Objetivo : H-13 y H-14, lote 1 (Naylamp Ingenieros, Ecocel y los consorcios Hidro
--            Naylamp, Peruano Puentes Piura y Peruano Puentes Ancash): datos oficiales de
--            10 proyectos tomados de los contratos firmados (revisados por Eleazar el
--            2026-12-04).
--
--   1. Proyectos (se actualizan en su lugar, sin IDs nuevos): nombre oficial, línea de
--      servicio y ámbito (ubigeo INEI). Solo se agregan ubicaciones; no se quita ninguna.
--   2. Contratos: la tabla estaba vacía, así que se crean los 10 contratos PRINCIPALES y la
--      ADENDA de 11 Puentes (S/ 71,517.69, facturas E001-224 y E001-227). Montos con IGV.
--      Un contrato que ya exista no se modifica (se reutiliza).
--      Yura - Patahuasi registra el monto literal del contrato (S/ 21,717.08, «incluido
--      IGV»), aunque se facturó S/ 21,717.08 más IGV: queda explicado en su observación.
--   3. Facturas: cada factura del lote queda vinculada a su contrato (IdContratoProyecto,
--      sin cambiar sus IDs). Las notas de crédito no se vinculan (la base solo admite
--      facturas en un contrato): llegan al contrato por la factura que modifican.
--   4. 11 Puentes y Puente Coishco: sus líneas pasan de «Propuesta técnica» a «Servicio
--      PAC» (sus contratos son estudios PACRI). Piura - Guayaquil y Puentes Norte conservan
--      «Propuesta técnica».
--   Fuera de esta migración: la NC E001-16 (tipo 03, S/ 0.00 según su PDF) se corrige desde
--   la web con «Corregir el registro».
--
-- Antes de cambiar nada verifica cada cliente por RUC, cada proyecto por su nombre actual
-- (o el oficial, si ya se aplicó) y cada factura por serie y número, su cliente y su
-- proyecto: si algo no coincide, se detiene sin cambios. Sin ningún cliente del lote (p. ej.
-- una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_025», visible en la página de Auditoría).
-- Fecha    : 2026-12-04
-- Reversión: según la bitácora (Migracion = '025'): restaurar nombres, líneas y
--            entregables, desvincular las facturas, borrar las ubicaciones agregadas y los
--            contratos creados (primero la adenda).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_lote_proyecto;
CREATE TEMPORARY TABLE tmp_lote_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)         NOT NULL,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NULL COMMENT 'Código de la línea de servicio; NULL = no cambia'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_proyecto (Caso, Ruc, NombreActual, NombreOficial, Linea) VALUES
  (1, '20477905731', 'AREQUIPA-YURA TRAMO III', 'Mejoramiento a Nivel de Autopista y/o Par Vial Sector 3 Arequipa - Yura (Componente Predial / PACRI)', 'PAC'),
  (2, '20477905731', 'YURA-PATAHUASI TRAMO IV', 'Mejoramiento a Nivel de Autopista y/o Par Vial Sector 4 Yura - Patahuasi (PACRI)', 'PAC'),
  (3, '20477905731', 'AUTOPISTA PUNO JULIACA', 'Estudio Definitivo de la Variante de Ingeniería de la Segunda Calzada de la Autopista Puno - Juliaca, Avance del PACRI', 'PAC'),
  (4, '20477905731', 'AUTOPISTA QAPAQ NAM', 'Estudio Definitivo de la Variante del Qapaq Ñam Autopista Puno - Juliaca, Componente PACRI', 'PAC'),
  (5, '20477905731', 'PIURA - GUAYAQUIL (06 OBRAS - 14 PUENTES)', 'Rehabilitación del Eje Vial N.º 1 Piura - Guayaquil (06 Obras - 14 Puentes)', NULL),
  (6, '20477905731', 'PUENTES NORTE 02 OBRAS - 12 PUENTES', 'Construcción de Puentes por Reemplazo en la Zona Norte del País (02 Obras - 12 Puentes)', NULL),
  (7, '20570763564', 'MONITOREO PTE. FORTALEZA', 'Monitoreo Ambiental: Reposición Puentes Fortaleza, Sechín, Huambacho, Virú y Construcción y Rehabilitación de 8 Puentes Red Vial 4', NULL),
  (8, '20603334231', 'VIA DE EVITAMIENTO JUANJUI', 'Reformulación del Estudio de Preinversión a Nivel de Perfil: Construcción de la Vía de Evitamiento de la Ciudad de Juanjuí (Afectaciones Prediales)', 'PAC'),
  (9, '20605135537', '11 PUENTES', 'Construcción de 11 Puentes de Carretera en la Red Vial Nacional, Ruta PE-1NR, Tramo Tambogrande - Morropón - Chulucanas, Departamento Piura (Estudio PACRI Definitivo)', 'PAC'),
  (10, '20607626384', 'PUENTE COISHCO', 'Construcción de Puentes por Reemplazo en Áncash - Puente Coishco (Componente Predial)', 'PAC');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_ubicacion;
CREATE TEMPORARY TABLE tmp_lote_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '040128'),
  (2, '040128'), (2, '04'),
  (3, '2101'), (3, '2111'),
  (4, '2101'), (4, '2111'),
  (5, '20'),
  (7, '15'), (7, '02'), (7, '13'),
  (8, '220601'),
  (9, '200114'), (9, '200401'), (9, '200405'),
  (10, '021803');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_contrato;
CREATE TEMPORARY TABLE tmp_lote_contrato (
  Caso             TINYINT UNSIGNED NOT NULL,
  Tipo             VARCHAR(20)      NOT NULL COMMENT 'PRINCIPAL o ADENDA (del principal del caso)',
  Numero           VARCHAR(150)     NULL,
  Objeto           VARCHAR(2000)    NULL,
  FechaSuscripcion DATE             NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NULL,
  VariacionImporte DECIMAL(18,2)    NULL,
  Observacion      VARCHAR(500)     NULL,
  PRIMARY KEY (Caso, Tipo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_contrato (Caso, Tipo, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Observacion) VALUES
  (1, 'PRINCIPAL', NULL, 'Elaboración de la Evaluación Ambiental Preliminar y PACRI - Estudio de Pre Inversión a nivel de Factibilidad para el Proyecto Mejoramiento a Nivel de Autopista y/o Par Vial: Arequipa - Yura', '2017-05-25', '2017-05-25', '2017-09-21', 49770.25, NULL, 'Suscrito bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).'),
  (2, 'PRINCIPAL', NULL, 'Elaboración del PACRI del Componente de Impacto Ambiental del Estudio de Preinversión a Nivel de Factibilidad del Proyecto: Mejoramiento a Nivel de Autopista y/o Par Vial Sector 4 Yura - Patahuasi', '2017-05-25', '2017-05-25', '2017-09-21', 21717.08, NULL, 'El contrato firmado consigna S/ 21,717.08 incluido IGV. En ejecución se facturó S/ 21,717.08 más IGV (total facturado S/ 25,626.16).'),
  (3, 'PRINCIPAL', NULL, 'Elaboración del Estudio Definitivo de la Variante de Ingeniería de la Segunda Calzada de la Autopista Puno - Juliaca, Avance del PACRI', '2017-08-14', '2017-08-14', '2017-12-30', 39424.41, NULL, 'Monto pactado: S/ 33,410.52 más IGV. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C.'),
  (4, 'PRINCIPAL', NULL, 'Elaboración del Estudio Definitivo de la Variante del Qapaq Ñam Autopista Puno - Juliaca, Componente PACRI', '2018-01-17', '2018-01-17', '2018-02-28', 46506.30, NULL, 'Monto pactado: S/ 39,412.12 más IGV. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C. (mismo RUC 20555841095).'),
  (5, 'PRINCIPAL', NULL, 'Propuesta Técnica Económica del Proyecto Rehabilitación del Eje Vial N.º 1 Piura - Guayaquil (06 Obras - 14 Puentes)', '2018-04-24', '2018-04-24', NULL, 13724.01, NULL, 'Monto pactado: S/ 11,630.52 más IGV.'),
  (6, 'PRINCIPAL', NULL, 'Propuesta Técnica Económica del Proyecto Construcción de Puentes por Reemplazo en la Zona Norte del País (02 Obras - 12 Puentes)', '2018-04-24', '2018-04-24', NULL, 13724.01, NULL, 'Monto pactado: S/ 11,630.52 más IGV.'),
  (7, 'PRINCIPAL', 'ECO-GG-CPS-18002', NULL, '2018-05-09', NULL, NULL, 31114.16, NULL, NULL),
  (8, 'PRINCIPAL', NULL, 'Servicios de consultoría en afectaciones prediales para el Servicio de Reformulación del Estudio de Preinversión a Nivel de Perfil: Construcción de la Vía de Evitamiento de la Ciudad de Juanjuí', '2018-09-21', NULL, NULL, 24035.47, NULL, 'Plazo de ejecución: 135 días calendario. Monto pactado: S/ 20,369.04 más IGV. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C. (mismo RUC 20555841095).'),
  (9, 'PRINCIPAL', NULL, 'Elaboración del Estudio del Plan de Afectaciones y Compensaciones Prediales, a nivel definitivo, para el Proyecto: Construcción de 11 Puentes de Carretera en la Red Vial Nacional, Ruta PE-1NR en el Tramo Tambogrande - Morropón - Chulucanas, Departamento Piura', '2020-02-27', NULL, NULL, 133665.64, NULL, 'Monto pactado: S/ 113,275.97 más IGV.'),
  (9, 'ADENDA', NULL, NULL, NULL, NULL, NULL, NULL, 71517.69, 'Adenda por S/ 71,517.69 (incluye IGV), respaldada por las facturas E001-224 y E001-227.'),
  (10, 'PRINCIPAL', NULL, 'Estudio del Plan de Afectaciones y Compensaciones Prediales y Trabajo de Campo para el Estudio Definitivo del Proyecto: Construcción de Puentes por Reemplazo en Áncash (Puente Coishco)', '2021-10-25', '2021-10-25', NULL, 72909.84, NULL, 'En el PDF del contrato aparece un error tipográfico en el RUC del contratante (se consignó el de Puentes Piura), pero la facturación corresponde al RUC correcto 20607626384.');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_factura;
CREATE TEMPORARY TABLE tmp_lote_factura (
  Caso        TINYINT UNSIGNED NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Contrato    VARCHAR(20)      NOT NULL COMMENT 'PRINCIPAL o ADENDA del caso',
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_factura (Caso, Serie, Correlativo, Contrato) VALUES
  (1, 'E001', 1, 'PRINCIPAL'), (1, 'E001', 7, 'PRINCIPAL'), (1, 'E001', 70, 'PRINCIPAL'), (1, 'E001', 240, 'PRINCIPAL'),
  (2, 'E001', 2, 'PRINCIPAL'), (2, 'E001', 8, 'PRINCIPAL'), (2, 'E001', 24, 'PRINCIPAL'), (2, 'E001', 68, 'PRINCIPAL'),
  (3, 'E001', 9, 'PRINCIPAL'), (3, 'E001', 10, 'PRINCIPAL'), (3, 'E001', 11, 'PRINCIPAL'), (3, 'E001', 22, 'PRINCIPAL'),
  (4, 'E001', 18, 'PRINCIPAL'), (4, 'E001', 27, 'PRINCIPAL'), (4, 'E001', 32, 'PRINCIPAL'), (4, 'E001', 36, 'PRINCIPAL'),
  (5, 'E001', 25, 'PRINCIPAL'), (5, 'E001', 43, 'PRINCIPAL'), (5, 'E001', 45, 'PRINCIPAL'),
  (6, 'E001', 26, 'PRINCIPAL'), (6, 'E001', 44, 'PRINCIPAL'), (6, 'E001', 46, 'PRINCIPAL'),
  (7, 'E001', 29, 'PRINCIPAL'), (7, 'E001', 41, 'PRINCIPAL'), (7, 'E001', 42, 'PRINCIPAL'),
  (8, 'E001', 38, 'PRINCIPAL'), (8, 'E001', 75, 'PRINCIPAL'), (8, 'E001', 85, 'PRINCIPAL'), (8, 'E001', 87, 'PRINCIPAL'), (8, 'E001', 88, 'PRINCIPAL'),
  (9, 'E001', 93, 'PRINCIPAL'), (9, 'E001', 116, 'PRINCIPAL'), (9, 'E001', 142, 'PRINCIPAL'), (9, 'E001', 182, 'PRINCIPAL'), (9, 'E001', 183, 'PRINCIPAL'), (9, 'E001', 184, 'PRINCIPAL'), (9, 'E001', 206, 'PRINCIPAL'),
  (9, 'E001', 224, 'ADENDA'), (9, 'E001', 227, 'ADENDA'),
  (10, 'E001', 185, 'PRINCIPAL'), (10, 'E001', 190, 'PRINCIPAL'), (10, 'E001', 191, 'PRINCIPAL'), (10, 'E001', 197, 'PRINCIPAL'), (10, 'E001', 202, 'PRINCIPAL'), (10, 'E001', 249, 'PRINCIPAL');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_entregable;
CREATE TEMPORARY TABLE tmp_lote_entregable (
  Caso     TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Linea    VARCHAR(20)      NOT NULL,
  Anterior VARCHAR(30)      NOT NULL,
  Nuevo    VARCHAR(30)      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_entregable (Caso, Linea, Anterior, Nuevo) VALUES
  (9, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL'),
  (10, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL');

-- ----------------------------------------------------------------------------- verificación

-- Sin ningún cliente del lote (base nueva) la migración no hace nada; con alguno, exige todos.
SET @lote025_rucs = (SELECT COUNT(DISTINCT Ruc) FROM tmp_lote_proyecto);
SET @lote025_rucs_hallados = (
  SELECT COUNT(DISTINCT t.Ruc) FROM tmp_lote_proyecto t JOIN contratantes c ON c.NroDocumento = t.Ruc);
SET @lote025_aplica = @lote025_rucs_hallados > 0;
SET @lote025_casos = (SELECT COUNT(*) FROM tmp_lote_proyecto);
SET @lote025_facturas = (SELECT COUNT(*) FROM tmp_lote_factura);

CALL sis_exigir(
  @lote025_rucs_hallados IN (0, @lote025_rucs),
  'Lote 1: falta en la base alguno de los clientes del lote (RUC).');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_resuelto;
CREATE TEMPORARY TABLE tmp_lote_resuelto (
  Caso            TINYINT UNSIGNED NOT NULL,
  IdContratante   INT              NOT NULL,
  IdProyecto      INT              NOT NULL,
  NombreOficial   VARCHAR(500)     NOT NULL,
  LineaCodigo     VARCHAR(20)      NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_resuelto (Caso, IdContratante, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio)
SELECT t.Caso, c.IdContratante, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio
  FROM tmp_lote_proyecto t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
  JOIN proyectoxcontratante x ON x.IdContratante = c.IdContratante
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

CALL sis_exigir(
  NOT @lote025_aplica
  OR (SELECT COUNT(*) = @lote025_casos AND COUNT(DISTINCT Caso) = @lote025_casos
           AND COUNT(DISTINCT IdProyecto) = @lote025_casos
        FROM tmp_lote_resuelto),
  'Lote 1: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_lote_resuelto WHERE LineaCodigo IS NOT NULL AND IdLineaServicio IS NULL),
  'Lote 1: una línea de servicio indicada no existe en el catálogo.');

DROP TEMPORARY TABLE IF EXISTS tmp_lote_factura_resuelta;
CREATE TEMPORARY TABLE tmp_lote_factura_resuelta (
  IdComprobante     INT              NOT NULL PRIMARY KEY,
  Caso              TINYINT UNSIGNED NOT NULL,
  Registro          VARCHAR(100)     NOT NULL,
  Contrato          VARCHAR(20)      NOT NULL,
  IdProyecto        INT              NULL,
  IdContratante     INT              NOT NULL,
  ProyectoEsperado  INT              NOT NULL,
  ClienteEsperado   INT              NOT NULL,
  ContratoAnterior  INT              NULL,
  ContratoNuevo     INT              NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_factura_resuelta
  (IdComprobante, Caso, Registro, Contrato, IdProyecto, IdContratante, ProyectoEsperado, ClienteEsperado, ContratoAnterior)
SELECT cp.IdComprobante, f.Caso, CONCAT('01-', cp.Serie, '-', cp.Correlativo), f.Contrato,
       cp.IdProyecto, cp.IdContratante, r.IdProyecto, r.IdContratante, cp.IdContratoProyecto
  FROM tmp_lote_factura f
  JOIN tmp_lote_resuelto r ON r.Caso = f.Caso
  JOIN tiposcomprobante t ON t.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = t.IdTipoComprobante AND cp.Serie = f.Serie AND cp.Correlativo = f.Correlativo;

CALL sis_exigir(
  NOT @lote025_aplica OR (SELECT COUNT(*) = @lote025_facturas FROM tmp_lote_factura_resuelta),
  'Lote 1: alguna factura del lote no existe (serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_lote_factura_resuelta
               WHERE NOT (IdProyecto <=> ProyectoEsperado) OR IdContratante <> ClienteEsperado),
  'Lote 1: alguna factura del lote es de otro cliente o de otro proyecto.');

-- Toda factura de un proyecto del lote figura en el lote (ninguna queda sin contrato).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM comprobantespago cp
      JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
      JOIN tmp_lote_resuelto r ON r.IdProyecto = cp.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_lote_factura f
                        WHERE f.Serie = cp.Serie AND f.Correlativo = cp.Correlativo)),
  'Lote 1: un proyecto del lote tiene facturas que no figuran en el lote.');

-- Si ya hay contratos, cada proyecto tiene a lo sumo un principal (el que se reutiliza).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM contratosdeproyectos k
      JOIN tmp_lote_resuelto r ON r.IdProyecto = k.IdProyecto AND r.IdContratante = k.IdContratante1
     WHERE k.TipoContrato = 'PRINCIPAL'
     GROUP BY k.IdProyecto
    HAVING COUNT(*) > 1),
  'Lote 1: un proyecto del lote ya tiene más de un contrato principal.');

-- ----------------------------------------------------------------------------- 1. proyectos

DROP TEMPORARY TABLE IF EXISTS tmp_lote_auditoria;
CREATE TEMPORARY TABLE tmp_lote_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_lote_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_lote_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio',
       la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_lote_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE r.IdLineaServicio IS NOT NULL AND NOT (p.IdLineaServicio <=> r.IdLineaServicio);

UPDATE proyectos p
  JOIN tmp_lote_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = COALESCE(r.IdLineaServicio, p.IdLineaServicio);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_lote_ubicacion u
  JOIN tmp_lote_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_lote_ubicacion u
  JOIN tmp_lote_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_lote_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_025', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreAntes), JSON_OBJECT()),
         IF(NOT (LineaAntes <=> LineaDespues), JSON_OBJECT('id_linea_servicio', LineaAntes), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesAntes = '', '[]',
              CONCAT('["', REPLACE(UbicacionesAntes, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreDespues), JSON_OBJECT()),
         IF(NOT (LineaAntes <=> LineaDespues), JSON_OBJECT('id_linea_servicio', LineaDespues), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesDespues = '', '[]',
              CONCAT('["', REPLACE(UbicacionesDespues, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       'migracion-025'
  FROM tmp_lote_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues;

-- ----------------------------------------------------------------------------- 2. contratos

DROP TEMPORARY TABLE IF EXISTS tmp_lote_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_lote_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL,
  Tipo          VARCHAR(20)      NOT NULL,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (Caso, Tipo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_contrato_resuelto (Caso, Tipo, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, k.Tipo, r.IdProyecto, r.IdContratante,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = r.IdContratante
           AND c.TipoContrato = 'PRINCIPAL')
  FROM tmp_lote_contrato k
  JOIN tmp_lote_resuelto r ON r.Caso = k.Caso
 WHERE k.Tipo = 'PRINCIPAL';

UPDATE tmp_lote_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, 'PRINCIPAL', NULL, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal, NULL, 'PEN', k.Observacion, 'A'
  FROM tmp_lote_contrato_resuelto x
  JOIN tmp_lote_contrato k ON k.Caso = x.Caso AND k.Tipo = x.Tipo
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_lote_contrato_resuelto x
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante1 = x.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL')
 WHERE x.Nuevo = 1;

-- Adendas: dependen del principal del caso; se reutiliza una adenda con la misma variación.
DROP TEMPORARY TABLE IF EXISTS tmp_lote_principal;
CREATE TEMPORARY TABLE tmp_lote_principal (
  Caso       TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdContrato INT              NOT NULL
) ENGINE=InnoDB;

INSERT INTO tmp_lote_principal (Caso, IdContrato)
SELECT Caso, IdContrato FROM tmp_lote_contrato_resuelto WHERE Tipo = 'PRINCIPAL';

INSERT INTO tmp_lote_contrato_resuelto (Caso, Tipo, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, k.Tipo, r.IdProyecto, r.IdContratante,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdContratoPadre = pr.IdContrato AND c.TipoContrato = k.Tipo
           AND c.VariacionImporte <=> k.VariacionImporte)
  FROM tmp_lote_contrato k
  JOIN tmp_lote_resuelto r ON r.Caso = k.Caso
  JOIN tmp_lote_principal pr ON pr.Caso = k.Caso
 WHERE k.Tipo <> 'PRINCIPAL';

UPDATE tmp_lote_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, x.Tipo, pr.IdContrato, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, NULL, k.VariacionImporte, 'PEN', k.Observacion, 'A'
  FROM tmp_lote_contrato_resuelto x
  JOIN tmp_lote_contrato k ON k.Caso = x.Caso AND k.Tipo = x.Tipo
  JOIN tmp_lote_principal pr ON pr.Caso = x.Caso
 WHERE x.Nuevo = 1 AND x.Tipo <> 'PRINCIPAL'
 ORDER BY x.Caso;

UPDATE tmp_lote_contrato_resuelto x
  JOIN tmp_lote_principal pr ON pr.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdContratoPadre = pr.IdContrato AND c.TipoContrato = x.Tipo)
 WHERE x.Nuevo = 1 AND x.Tipo <> 'PRINCIPAL';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       IF(c.TipoContrato = 'PRINCIPAL', 'ImporteTotal', 'VariacionImporte'),
       NULL, CAST(COALESCE(c.ImporteTotal, c.VariacionImporte) AS CHAR)
  FROM tmp_lote_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_025', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
       JSON_OBJECT(
         'id_proyecto', c.IdProyecto,
         'id_cliente', c.IdContratante1,
         'tipo_contrato', c.TipoContrato,
         'id_contrato_padre', c.IdContratoPadre,
         'numero_documento', c.NroDocumentoProyecto,
         'objeto', c.ObjetoContrato,
         'fecha_suscripcion', DATE_FORMAT(c.FechaSuscripcion, '%Y-%m-%d'),
         'fecha_inicio', DATE_FORMAT(c.FechaInicio, '%Y-%m-%d'),
         'fecha_fin', DATE_FORMAT(c.FechaFin, '%Y-%m-%d'),
         'importe_total', CAST(c.ImporteTotal AS CHAR),
         'variacion_importe', CAST(c.VariacionImporte AS CHAR),
         'moneda', c.Moneda,
         'nombre_consorcio', c.NombreConsorcio,
         'porcentaje_participacion', CAST(c.PorcentajeParticipacion AS CHAR),
         'observacion', c.Observacion,
         'estado', c.Estado),
       'migracion-025'
  FROM tmp_lote_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- ----------------------------------------------------------------------------- 3. facturas

UPDATE tmp_lote_factura_resuelta f
  JOIN tmp_lote_contrato_resuelto x ON x.Caso = f.Caso AND x.Tipo = f.Contrato
   SET f.ContratoNuevo = x.IdContrato;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_lote_factura_resuelta WHERE ContratoNuevo IS NULL),
  'Lote 1: una factura del lote no tiene su contrato.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_lote_factura_resuelta
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_025', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato_proyecto', ContratoAnterior),
       JSON_OBJECT('id_contrato_proyecto', ContratoNuevo),
       'migracion-025'
  FROM tmp_lote_factura_resuelta
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_lote_factura_resuelta f ON f.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = f.ContratoNuevo
 WHERE NOT (cp.IdContratoProyecto <=> f.ContratoNuevo);

-- ----------------------------------------------------------------------------- 4. entregables

DROP TEMPORARY TABLE IF EXISTS tmp_lote_linea;
CREATE TEMPORARY TABLE tmp_lote_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(30)       NOT NULL,
  CodigoNuevo           VARCHAR(30)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_lote_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, cp.IdComprobante,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo, ' #', cc.OrdenDetalle),
       cc.OrdenDetalle, ea.IdTipoEntregable, en.IdTipoEntregable, ea.Codigo, en.Codigo
  FROM tmp_lote_entregable e
  JOIN tmp_lote_resuelto r ON r.Caso = e.Caso
  JOIN cat_linea_servicio l ON l.Codigo = e.Linea
  JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = l.IdLineaServicio AND ea.Codigo = e.Anterior
  JOIN cat_tipo_entregable en ON en.IdLineaServicio = l.IdLineaServicio AND en.Codigo = e.Nuevo
  JOIN comprobantespago cp ON cp.IdProyecto = r.IdProyecto
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  JOIN comprobanteconceptos cc
    ON cc.IdComprobante = cp.IdComprobante AND cc.IdTipoEntregable = ea.IdTipoEntregable;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '025', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_lote_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_025', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-025'
  FROM tmp_lote_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_lote_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_lote_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR (r.IdLineaServicio IS NOT NULL AND NOT (p.IdLineaServicio <=> r.IdLineaServicio))),
  'Lote 1: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_lote_ubicacion u JOIN tmp_lote_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 1: falta una ubicación de un proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_lote_factura_resuelta f ON f.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdContratoProyecto <=> f.ContratoNuevo)),
  'Lote 1: una factura no quedó vinculada a su contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_lote_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE cc.IdTipoEntregable <> x.IdNuevo),
  'Lote 1: una línea no quedó con su tipo de entregable.');

DROP TEMPORARY TABLE tmp_lote_linea;
DROP TEMPORARY TABLE tmp_lote_principal;
DROP TEMPORARY TABLE tmp_lote_contrato_resuelto;
DROP TEMPORARY TABLE tmp_lote_auditoria;
DROP TEMPORARY TABLE tmp_lote_factura_resuelta;
DROP TEMPORARY TABLE tmp_lote_resuelto;
DROP TEMPORARY TABLE tmp_lote_entregable;
DROP TEMPORARY TABLE tmp_lote_factura;
DROP TEMPORARY TABLE tmp_lote_contrato;
DROP TEMPORARY TABLE tmp_lote_ubicacion;
DROP TEMPORARY TABLE tmp_lote_proyecto;

COMMIT;
