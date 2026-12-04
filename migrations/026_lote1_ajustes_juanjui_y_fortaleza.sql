-- =============================================================================
-- 026_lote1_ajustes_juanjui_y_fortaleza.sql
--
-- Objetivo : cierre del lote 1 (H-14 y catálogo), con los datos literales de los contratos
--            firmados que verificó Eleazar el 2026-12-04:
--
--   1. Vía de Evitamiento de Juanjuí (Naylamp-Ecocel): sus 6 líneas (5 facturas y la NC
--      E001-15) pasan de «Propuesta técnica» a «Servicio PAC»: la Cláusula Segunda de su
--      contrato es una consultoría en afectaciones prediales, no una propuesta técnica.
--   2. Monitoreo Ambiental del Puente Fortaleza (Ecocel): el número exacto del contrato es
--      ECO-GG-CPS-18-002 (la 025 registró ECO-GG-CPS-18002), con el objeto literal de su
--      Cláusula Segunda y el plazo y la razón social anterior en la observación.
--   Sin cambios: Puentes Norte (02 Obras - 12 Puentes) sigue sin ubigeo: su contrato solo dice
--   «Zona Norte del País»; se cargará desde la web cuando se confirmen los departamentos.
--
-- Antes de cambiar nada verifica cada cliente por RUC, cada proyecto por su nombre oficial y el
-- contrato por su número (el anterior o el nuevo, si ya se aplicó); no sobrescribe un objeto ni
-- una observación registrados desde la web. Si algo no coincide, se detiene sin cambios. Sin
-- ningún cliente del lote (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_026», visible en la página de Auditoría).
-- Fecha    : 2026-12-04
-- Reversión: según la bitácora (Migracion = '026'): restaurar el número, el objeto y la
--            observación del contrato y el tipo de entregable de cada línea.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_contrato;
CREATE TEMPORARY TABLE tmp_ajuste_contrato (
  Caso           TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Ruc            CHAR(11)         NOT NULL,
  Proyecto       VARCHAR(500)     NOT NULL COMMENT 'Nombre oficial del proyecto (migración 025)',
  NumeroAnterior VARCHAR(150)     NULL,
  Numero         VARCHAR(150)     NULL,
  Objeto         VARCHAR(2000)    NULL,
  Observacion    VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ajuste_contrato (Caso, Ruc, Proyecto, NumeroAnterior, Numero, Objeto, Observacion) VALUES
  (1, '20570763564', 'Monitoreo Ambiental: Reposición Puentes Fortaleza, Sechín, Huambacho, Virú y Construcción y Rehabilitación de 8 Puentes Red Vial 4', 'ECO-GG-CPS-18002', 'ECO-GG-CPS-18-002', 'Servicio de Monitoreo Ambiental para el proyecto ''Reposición de Puentes Fortaleza, Sechin, Huambacho y Virú, Red Vial N° 4: Pativilca Trujillo'' y ''Construcción y Rehabilitación de ocho (08) Puentes del Proyecto de Rehabilitación de la Calzada Actual de la Red Vial N° 4''', 'Plazo: 40 días calendario desde la suscripción. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C.');

DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_entregable;
CREATE TEMPORARY TABLE tmp_ajuste_entregable (
  Caso     TINYINT UNSIGNED  NOT NULL PRIMARY KEY,
  Ruc      CHAR(11)          NOT NULL,
  Proyecto VARCHAR(500)      NOT NULL COMMENT 'Nombre oficial del proyecto (migración 025)',
  Linea    VARCHAR(20)       NOT NULL,
  Anterior VARCHAR(30)       NOT NULL,
  Nuevo    VARCHAR(30)       NOT NULL,
  Lineas   SMALLINT UNSIGNED NOT NULL COMMENT 'Líneas del proyecto con el entregable anterior o el nuevo'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ajuste_entregable (Caso, Ruc, Proyecto, Linea, Anterior, Nuevo, Lineas) VALUES
  (1, '20603334231', 'Reformulación del Estudio de Preinversión a Nivel de Perfil: Construcción de la Vía de Evitamiento de la Ciudad de Juanjuí (Afectaciones Prediales)', 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 6);

-- ----------------------------------------------------------------------------- verificación

-- Sin ningún cliente del ajuste (base nueva) la migración no hace nada; con alguno, exige todos.
DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_ruc;
CREATE TEMPORARY TABLE tmp_ajuste_ruc (
  Ruc CHAR(11) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT IGNORE INTO tmp_ajuste_ruc (Ruc) SELECT Ruc FROM tmp_ajuste_contrato;
INSERT IGNORE INTO tmp_ajuste_ruc (Ruc) SELECT Ruc FROM tmp_ajuste_entregable;

SET @lote026_rucs = (SELECT COUNT(*) FROM tmp_ajuste_ruc);
SET @lote026_rucs_hallados = (
  SELECT COUNT(*) FROM tmp_ajuste_ruc t WHERE EXISTS (SELECT 1 FROM contratantes c WHERE c.NroDocumento = t.Ruc));
SET @lote026_aplica = @lote026_rucs_hallados > 0;
SET @lote026_contratos = (SELECT COUNT(*) FROM tmp_ajuste_contrato);
SET @lote026_proyectos = (SELECT COUNT(*) FROM tmp_ajuste_entregable);

CALL sis_exigir(
  @lote026_rucs_hallados IN (0, @lote026_rucs),
  'Ajuste del lote 1: falta en la base alguno de los clientes (RUC).');

-- 1. Contratos: el principal del proyecto, con el número anterior o el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_ajuste_contrato_resuelto (
  IdContrato         INT           NOT NULL PRIMARY KEY,
  Caso               TINYINT UNSIGNED NOT NULL,
  IdProyecto         INT           NOT NULL,
  NumeroAntes        VARCHAR(150)  NULL,
  ObjetoAntes        VARCHAR(2000) NULL,
  ObservacionAntes   VARCHAR(500)  NULL,
  Numero             VARCHAR(150)  NULL,
  Objeto             VARCHAR(2000) NULL,
  Observacion        VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ajuste_contrato_resuelto
  (IdContrato, Caso, IdProyecto, NumeroAntes, ObjetoAntes, ObservacionAntes, Numero, Objeto, Observacion)
SELECT k.IdContratoProyecto, t.Caso, p.IdProyecto, k.NroDocumentoProyecto, k.ObjetoContrato, k.Observacion,
       t.Numero, t.Objeto, t.Observacion
  FROM tmp_ajuste_contrato t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
  JOIN proyectoxcontratante x ON x.IdContratante = c.IdContratante
  JOIN proyectos p ON p.IdProyecto = x.IdProyecto AND TRIM(p.Nombre) = t.Proyecto
  JOIN contratosdeproyectos k
    ON k.IdProyecto = p.IdProyecto AND k.IdContratante1 = c.IdContratante AND k.TipoContrato = 'PRINCIPAL'
   AND (k.NroDocumentoProyecto <=> t.NumeroAnterior OR k.NroDocumentoProyecto <=> t.Numero);

CALL sis_exigir(
  NOT @lote026_aplica
  OR (SELECT COUNT(*) = @lote026_contratos AND COUNT(DISTINCT Caso) = @lote026_contratos
        FROM tmp_ajuste_contrato_resuelto),
  'Ajuste del lote 1: algún contrato no se encontró (cliente, proyecto y número) o es ambiguo.');

-- No sobrescribe lo registrado desde la web: el objeto y la observación están vacíos o ya son los nuevos.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ajuste_contrato_resuelto
               WHERE (ObjetoAntes IS NOT NULL AND NOT (ObjetoAntes <=> Objeto COLLATE utf8mb4_bin))
                  OR (ObservacionAntes IS NOT NULL AND NOT (ObservacionAntes <=> Observacion COLLATE utf8mb4_bin))),
  'Ajuste del lote 1: el contrato ya tiene otro objeto u otra observación (registrados desde la web).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k
                JOIN tmp_ajuste_contrato_resuelto r
                  ON k.NroDocumentoProyecto = r.Numero AND k.IdContratoProyecto <> r.IdContrato),
  'Ajuste del lote 1: el número nuevo del contrato ya lo usa otro contrato.');

-- 2. Entregables: el proyecto, sus tipos de entregable y cuántas líneas tiene con ellos.
DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_proyecto;
CREATE TEMPORARY TABLE tmp_ajuste_proyecto (
  Caso           TINYINT UNSIGNED  NOT NULL PRIMARY KEY,
  IdProyecto     INT               NOT NULL,
  IdAnterior     SMALLINT UNSIGNED NULL,
  IdNuevo        SMALLINT UNSIGNED NULL,
  CodigoAnterior VARCHAR(30)       NOT NULL,
  CodigoNuevo    VARCHAR(30)       NOT NULL,
  Lineas         SMALLINT UNSIGNED NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ajuste_proyecto (Caso, IdProyecto, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo, Lineas)
SELECT t.Caso, p.IdProyecto, ea.IdTipoEntregable, en.IdTipoEntregable, t.Anterior, t.Nuevo, t.Lineas
  FROM tmp_ajuste_entregable t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
  JOIN proyectoxcontratante x ON x.IdContratante = c.IdContratante
  JOIN proyectos p ON p.IdProyecto = x.IdProyecto AND TRIM(p.Nombre) = t.Proyecto
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = l.IdLineaServicio AND ea.Codigo = t.Anterior
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = l.IdLineaServicio AND en.Codigo = t.Nuevo;

CALL sis_exigir(
  NOT @lote026_aplica
  OR (SELECT COUNT(*) = @lote026_proyectos AND COUNT(DISTINCT IdProyecto) = @lote026_proyectos
        FROM tmp_ajuste_proyecto),
  'Ajuste del lote 1: algún proyecto no se encontró (cliente y nombre oficial) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ajuste_proyecto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Ajuste del lote 1: un tipo de entregable indicado no existe en el catálogo de la línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ajuste_proyecto p
     WHERE p.Lineas <> (SELECT COUNT(*)
                          FROM comprobanteconceptos cc
                          JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
                         WHERE cp.IdProyecto = p.IdProyecto
                           AND cc.IdTipoEntregable IN (p.IdAnterior, p.IdNuevo))),
  'Ajuste del lote 1: el proyecto no tiene el número de líneas esperado.');

-- ----------------------------------------------------------------------------- 1. contrato

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '026', 'H-14', 'contratosdeproyectos', CONCAT('proyecto ', IdProyecto, ' PRINCIPAL ', IdContrato),
       'NroDocumentoProyecto', NumeroAntes, Numero
  FROM tmp_ajuste_contrato_resuelto
 WHERE NOT (NumeroAntes <=> Numero COLLATE utf8mb4_bin);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '026', 'H-14', 'contratosdeproyectos', CONCAT('proyecto ', IdProyecto, ' PRINCIPAL ', IdContrato),
       'ObjetoContrato', ObjetoAntes, Objeto
  FROM tmp_ajuste_contrato_resuelto
 WHERE NOT (ObjetoAntes <=> Objeto COLLATE utf8mb4_bin);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '026', 'H-14', 'contratosdeproyectos', CONCAT('proyecto ', IdProyecto, ' PRINCIPAL ', IdContrato),
       'Observacion', ObservacionAntes, Observacion
  FROM tmp_ajuste_contrato_resuelto
 WHERE NOT (ObservacionAntes <=> Observacion COLLATE utf8mb4_bin);

-- Mismo formato que la API al editar un contrato: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_026', 'ACTUALIZAR', 'contrato', CAST(IdContrato AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (NumeroAntes <=> Numero COLLATE utf8mb4_bin), JSON_OBJECT('numero_documento', NumeroAntes), JSON_OBJECT()),
         IF(NOT (ObjetoAntes <=> Objeto COLLATE utf8mb4_bin), JSON_OBJECT('objeto', ObjetoAntes), JSON_OBJECT()),
         IF(NOT (ObservacionAntes <=> Observacion COLLATE utf8mb4_bin), JSON_OBJECT('observacion', ObservacionAntes), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (NumeroAntes <=> Numero COLLATE utf8mb4_bin), JSON_OBJECT('numero_documento', Numero), JSON_OBJECT()),
         IF(NOT (ObjetoAntes <=> Objeto COLLATE utf8mb4_bin), JSON_OBJECT('objeto', Objeto), JSON_OBJECT()),
         IF(NOT (ObservacionAntes <=> Observacion COLLATE utf8mb4_bin), JSON_OBJECT('observacion', Observacion), JSON_OBJECT())),
       'migracion-026'
  FROM tmp_ajuste_contrato_resuelto
 WHERE NOT (NumeroAntes <=> Numero COLLATE utf8mb4_bin)
    OR NOT (ObjetoAntes <=> Objeto COLLATE utf8mb4_bin)
    OR NOT (ObservacionAntes <=> Observacion COLLATE utf8mb4_bin)
 ORDER BY IdContrato;

UPDATE contratosdeproyectos k
  JOIN tmp_ajuste_contrato_resuelto r ON r.IdContrato = k.IdContratoProyecto
   SET k.NroDocumentoProyecto = r.Numero,
       k.ObjetoContrato = r.Objeto,
       k.Observacion = r.Observacion;

-- ----------------------------------------------------------------------------- 2. entregables

DROP TEMPORARY TABLE IF EXISTS tmp_ajuste_linea;
CREATE TEMPORARY TABLE tmp_ajuste_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(30)       NOT NULL,
  CodigoNuevo           VARCHAR(30)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ajuste_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, cp.IdComprobante,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo, ' #', cc.OrdenDetalle),
       cc.OrdenDetalle, p.IdAnterior, p.IdNuevo, p.CodigoAnterior, p.CodigoNuevo
  FROM tmp_ajuste_proyecto p
  JOIN comprobantespago cp ON cp.IdProyecto = p.IdProyecto
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  JOIN comprobanteconceptos cc
    ON cc.IdComprobante = cp.IdComprobante AND cc.IdTipoEntregable = p.IdAnterior;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '026', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_ajuste_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_026', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-026'
  FROM tmp_ajuste_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_ajuste_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k
                JOIN tmp_ajuste_contrato_resuelto r ON r.IdContrato = k.IdContratoProyecto
               WHERE NOT (k.NroDocumentoProyecto <=> r.Numero COLLATE utf8mb4_bin)
                  OR NOT (k.ObjetoContrato <=> r.Objeto COLLATE utf8mb4_bin)
                  OR NOT (k.Observacion <=> r.Observacion COLLATE utf8mb4_bin)),
  'Ajuste del lote 1: el contrato no quedó con su número, objeto y observación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
                JOIN tmp_ajuste_proyecto p ON p.IdProyecto = cp.IdProyecto
               WHERE cc.IdTipoEntregable = p.IdAnterior),
  'Ajuste del lote 1: una línea del proyecto conserva el entregable anterior.');

DROP TEMPORARY TABLE tmp_ajuste_linea;
DROP TEMPORARY TABLE tmp_ajuste_proyecto;
DROP TEMPORARY TABLE tmp_ajuste_contrato_resuelto;
DROP TEMPORARY TABLE tmp_ajuste_ruc;
DROP TEMPORARY TABLE tmp_ajuste_entregable;
DROP TEMPORARY TABLE tmp_ajuste_contrato;

COMMIT;
