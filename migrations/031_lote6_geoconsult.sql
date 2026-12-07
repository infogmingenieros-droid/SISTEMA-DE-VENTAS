-- =============================================================================
-- 031_lote6_geoconsult.sql
--
-- Objetivo : lote 6, grupo GEOCONSULT, con los datos que Eleazar verificó el 2026-12-07 en
--            los PDF de SUNAT, la orden de servicio firmada, las constancias SPOT y el estado
--            de cuenta del BBVA de octubre de 2019. Diagnóstico previo:
--            docs/db/verificacion_lote6_geoconsult.sql (solo lectura).
--
--   Caso 1: CONSORCIO GEOCONSULT - PM PERU (RUC 20602039723), Huancayo - Izcuchaca.
--   Caso 2: CONSORCIO EPCM - GEOCONSULT (RUC 20602039448), Evitamiento de Huancayo.
--   GEOMETRICA INGENIERIA DE PROYECTOS (RUC 20563186314) no forma parte del lote.
--
--   1. Proyectos (H-13), sin IDs nuevos: nombre oficial y ámbito (provincia de Huancayo y
--      distrito de Izcuchaca; provincia de Huancayo). La línea ya es PAC.
--   2. H-32 (nuevo): E001-49 y su NC E001-6 (anulación por error de razón social) estaban a
--      nombre del consorcio EPCM - GEOCONSULT, pero su PDF es de EPCM CONSULTING SAC (RUC
--      20546233481), con la dirección de esa empresa: pasan a EPCM CONSULTING y a su
--      dirección. La dirección de EPCM CONSULTING registrada en el consorcio (solo la usaban
--      esos dos documentos) se desactiva.
--   3. Contrato (H-14): la orden de servicio S/N del caso 1 (S/ 14,959.06 con IGV), sin
--      número, con sus 4 facturas (también E001-59, anulada por la NC E001-8, como en los
--      lotes 1 a 4). El caso 2 no tiene contrato.
--   4. Catálogo: los 15 comprobantes del caso 2 pasan de «Propuesta técnica» a «Trabajo de
--      campo» o «Servicio PAC» según su PDF; cada NC y cada anulada siguen a su factura. Los
--      del caso 1 ya son «Servicio PAC» (se verifican).
--   5. H-18: E001-207 es al contado (sin cuotas); las demás siguen sin condición de pago.
--   6. H-31: E001-83 registra la observación de su PDF.
--   7. H-21: las 5 detracciones registradas indican quién depositó (E001-176 es
--      autodetracción de GM) y su código; las de E001-176 y E001-207, el número de operación
--      de la constancia.
--   Sin cambios: pagos, depósitos, constancias y montos (el céntimo de E001-73 viene del IGV
--   calculado, H-27); las detracciones no ubicadas (la base de la de E001-76 queda para el
--   lote de pagos, H-10) y el proyecto vial de EPCM CONSULTING.
--
-- Antes de cambiar nada verifica cada cliente por RUC y su facturado neto total; cada
-- proyecto por su cliente y su nombre actual (o el oficial, si ya se aplicó); cada
-- comprobante por tipo, serie y número, su cliente (el anterior o el nuevo, si se
-- reasigna), su proyecto, su contrato y su entregable, y que ningún comprobante de los
-- proyectos del lote ni de los 2 consorcios quede fuera; las direcciones; el contrato; la
-- condición de pago, la observación y las detracciones con su valor anterior (o el nuevo); y
-- el facturado neto de cada servicio. Si algo no coincide, se detiene sin cambios. Sin los
-- clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_031», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '031'): restaurar nombres, cliente y dirección de
--            los comprobantes reasignados, la dirección desactivada, entregables, condición de
--            pago, observaciones y detracciones; borrar las ubicaciones y el contrato
--            (desvinculando antes sus facturas).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Clientes del lote. TodoEnLote = 1: todos sus comprobantes deben figurar en el lote.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_cliente;
CREATE TEMPORARY TABLE tmp_geo_cliente (
  Clave         VARCHAR(10)      NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)         NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Control: facturado neto de todo el cliente (no cambia)',
  TodoEnLote    TINYINT UNSIGNED NOT NULL,
  IdContratante INT              NULL,
  UNIQUE KEY uq_tmp_geo_cliente_ruc (Ruc)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_cliente (Clave, Ruc, Neto, TodoEnLote) VALUES
  ('PM', '20602039723', 13463.16, 1),
  ('EV', '20602039448', 89940.70, 1),
  ('EPCM', '20546233481', 10828.45, 0);

DROP TEMPORARY TABLE IF EXISTS tmp_geo_proyecto;
CREATE TEMPORARY TABLE tmp_geo_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(10)      NOT NULL COMMENT 'Clave del cliente del servicio',
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado: facturas menos lo que afectan sus NC'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_proyecto (Caso, Cliente, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'PM', 'HYO-IZCUCHACA', 'Elaboración del Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil: Carretera Longitudinal de la Sierra, Tramo IV (Proyecto GE-006-17 Huancayo - Izcuchaca)', 'PAC', 13463.16),
  (2, 'EV', 'EV. HUANCAYO', 'Estudio Definitivo para la Construcción y Mejoramiento de la Vía de Evitamiento de Huancayo (Componente de Afectaciones Prediales y Trabajo de Campo)', 'PAC', 89940.70);

-- Provincia de Huancayo (1201) y distrito de Izcuchaca (090108, Huancavelica).
DROP TEMPORARY TABLE IF EXISTS tmp_geo_ubicacion;
CREATE TEMPORARY TABLE tmp_geo_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '1201'), (1, '090108'),
  (2, '1201');

-- Todos los comprobantes de los proyectos del lote: su caso, su cliente final, si se vinculan
-- al contrato principal y el entregable de todas sus líneas (de Anterior a Nuevo).
DROP TEMPORARY TABLE IF EXISTS tmp_geo_comprobante;
CREATE TEMPORARY TABLE tmp_geo_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Cliente     VARCHAR(10)      NOT NULL COMMENT 'Clave del cliente final del comprobante',
  Contrato    VARCHAR(20)      NULL COMMENT 'PRINCIPAL: la factura se vincula al contrato principal del caso',
  Linea       VARCHAR(20)      NOT NULL,
  Anterior    VARCHAR(30)      NOT NULL,
  Nuevo       VARCHAR(30)      NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_comprobante (CodigoSunat, Serie, Correlativo, Caso, Cliente, Contrato, Linea, Anterior, Nuevo) VALUES
  ('01', 'E001', 13, 1, 'PM', 'PRINCIPAL', 'PAC', 'GENERAL', 'GENERAL'),
  ('01', 'E001', 14, 1, 'PM', 'PRINCIPAL', 'PAC', 'GENERAL', 'GENERAL'),
  ('01', 'E001', 59, 1, 'PM', 'PRINCIPAL', 'PAC', 'GENERAL', 'GENERAL'),
  ('01', 'E001', 60, 1, 'PM', 'PRINCIPAL', 'PAC', 'GENERAL', 'GENERAL'),
  ('07', 'E001', 8, 1, 'PM', NULL, 'PAC', 'GENERAL', 'GENERAL'),
  ('01', 'E001', 37, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL'),
  ('01', 'E001', 49, 2, 'EPCM', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('07', 'E001', 6, 2, 'EPCM', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 50, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 72, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 73, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 76, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('07', 'E001', 14, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 83, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 90, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 91, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'TRABAJO_CAMPO'),
  ('01', 'E001', 175, 2, 'EPCM', NULL, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL'),
  ('07', 'E001', 46, 2, 'EPCM', NULL, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL'),
  ('01', 'E001', 176, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL'),
  ('01', 'E001', 207, 2, 'EV', NULL, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL');

-- Comprobantes que cambian de cliente (H-32): del cliente y la dirección anteriores al
-- cliente final del comprobante (tmp_geo_comprobante) y su dirección, ambas por su texto.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_reasignacion;
CREATE TEMPORARY TABLE tmp_geo_reasignacion (
  CodigoSunat       CHAR(2)      NOT NULL,
  Serie             CHAR(4)      NOT NULL,
  Correlativo       INT          NOT NULL,
  ClienteAnterior   VARCHAR(10)  NOT NULL,
  DireccionAnterior VARCHAR(500) NOT NULL,
  DireccionNueva    VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_reasignacion (CodigoSunat, Serie, Correlativo, ClienteAnterior, DireccionAnterior, DireccionNueva) VALUES
  ('01', 'E001', 49, 'EV', 'CAL. JOSE GONZALES 668 LIMA-LIMA-MIRAFLORES', 'CAL. JOSE GONZALES 668 LIMA-LIMA-MIRAFLORES'),
  ('07', 'E001', 6, 'EV', 'CAL. JOSE GONZALES 668 LIMA-LIMA-MIRAFLORES', 'CAL. JOSE GONZALES 668 LIMA-LIMA-MIRAFLORES');

-- Dirección de otra empresa registrada en un cliente del lote: se desactiva.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_direccion;
CREATE TEMPORARY TABLE tmp_geo_direccion (
  Cliente   VARCHAR(10)  NOT NULL,
  Direccion VARCHAR(500) NOT NULL,
  PRIMARY KEY (Cliente, Direccion)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_direccion (Cliente, Direccion) VALUES
  ('EV', 'CAL. JOSE GONZALES 668 LIMA-LIMA-MIRAFLORES');

-- Contrato principal (orden de servicio S/N firmada), sin adendas ni número.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_contrato;
CREATE TEMPORARY TABLE tmp_geo_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Numero           VARCHAR(150)     NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  Observacion      VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_contrato (Caso, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Observacion) VALUES
  (1, NULL, 'Elaboración del Estudio de Afectaciones Prediales - Proyecto GE_006_17 Perfil Huancayo - Izcuchaca (Estudio de Preinversión a Nivel de Perfil, Carretera Longitudinal de la Sierra, Tramo IV)', '2017-11-22', NULL, NULL, 14959.06, 'Orden de Servicio S/N (formato FOR-020 v03, proyecto GE_006_17) emitida el 23/10/2017 y firmada el 22/11/2017. Forma de pago: 30% firma, 20% informe de avance, 40% informe componente, 10% aprobación del estudio. Suscrita bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).');

DROP TEMPORARY TABLE IF EXISTS tmp_geo_condicion;
CREATE TEMPORARY TABLE tmp_geo_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 207, 'CONTADO');

-- Observación impresa en el PDF de SUNAT (literal). El comprobante no tiene ninguna.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_observacion;
CREATE TEMPORARY TABLE tmp_geo_observacion (
  CodigoSunat CHAR(2)       NOT NULL,
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Observacion VARCHAR(1000) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 83, 'COMPENSA CALCULO ERROR EN NC E001-14');

-- Detracciones registradas según su constancia SPOT: la constancia, el cálculo, la fecha y
-- el monto depositado no cambian (se verifican); quién depositó, el código y la observación
-- (NULL: sin observación) se completan.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_detraccion;
CREATE TEMPORARY TABLE tmp_geo_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  Porcentaje      DECIMAL(5,2)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  DepositadoPor   VARCHAR(10)   NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 13, '1817B2702168045', 10.00, 449.00, '2017-11-27', 449.00, 'CLIENTE', '022', NULL),
  ('E001', 14, '1817C1502184495', 10.00, 299.00, '2017-12-15', 299.00, 'CLIENTE', '022', NULL),
  ('E001', 60, '181970201703221', 12.00, 718.00, '2019-07-02', 718.00, 'CLIENTE', '022', NULL),
  ('E001', 176, '140137822', 12.00, 273.00, '2021-05-27', 273.00, 'PROVEEDOR', '022', 'Autodetracción depositada por GM; operación 1500086326'),
  ('E001', 207, '174760152', 12.00, 840.00, '2022-08-04', 840.00, 'CLIENTE', '022', 'Operación 1650358619');

-- ----------------------------------------------------------------------------- verificación

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_geo_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote031_clientes = (SELECT COUNT(*) FROM tmp_geo_cliente WHERE IdContratante IS NOT NULL);
SET @lote031_esperados = (SELECT COUNT(*) FROM tmp_geo_cliente);
SET @lote031_aplica = @lote031_clientes > 0;

CALL sis_exigir(
  @lote031_clientes IN (0, @lote031_esperados),
  'Lote 6: falta alguno de los clientes del lote.');

-- 0. Control: el facturado neto de todo cada cliente.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdContratante = k.IdContratante)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = k.IdContratante)),
  'Lote 6: el facturado neto de un cliente no coincide con el del diagnóstico.');

-- 1. Proyectos del lote: por su cliente y su nombre actual o, si ya se aplicó, el oficial.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_geo_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio, t.Neto
  FROM tmp_geo_proyecto t
  JOIN tmp_geo_cliente k ON k.Clave = t.Cliente
  JOIN proyectoxcontratante x ON x.IdContratante = k.IdContratante
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote031_casos = (SELECT COUNT(*) FROM tmp_geo_proyecto);

CALL sis_exigir(
  NOT @lote031_aplica
  OR (SELECT COUNT(*) = @lote031_casos AND COUNT(DISTINCT Caso) = @lote031_casos
           AND COUNT(DISTINCT IdProyecto) = @lote031_casos
        FROM tmp_geo_proyecto_resuelto),
  'Lote 6: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_proyecto_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 6: una línea de servicio indicada no existe en el catálogo.');

-- 2. Comprobantes del lote: existen, son de su cliente (o del anterior, si se reasignan),
--    están en el proyecto de su caso y sus líneas tienen el entregable anterior (o el nuevo).
DROP TEMPORARY TABLE IF EXISTS tmp_geo_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_geo_comprobante_resuelto (
  IdComprobante    INT               NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)           NOT NULL,
  Serie            CHAR(4)           NOT NULL,
  Correlativo      INT               NOT NULL,
  Registro         VARCHAR(100)      NOT NULL,
  Caso             TINYINT UNSIGNED  NOT NULL,
  Contrato         VARCHAR(20)       NULL,
  IdContratante    INT               NOT NULL,
  ClienteFinal     INT               NULL,
  IdProyecto       INT               NULL,
  ProyectoCaso     INT               NOT NULL,
  ContratoAnterior INT               NULL,
  ContratoNuevo    INT               NULL,
  IdAnterior       SMALLINT UNSIGNED NULL,
  IdNuevo          SMALLINT UNSIGNED NULL,
  CodigoAnterior   VARCHAR(60)       NOT NULL,
  CodigoNuevo      VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, Caso, Contrato, IdContratante, ClienteFinal,
   IdProyecto, ProyectoCaso, ContratoAnterior, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, t.CodigoSunat, t.Serie, t.Correlativo, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       t.Caso, t.Contrato, cp.IdContratante, k.IdContratante, cp.IdProyecto, r.IdProyecto, cp.IdContratoProyecto,
       ea.IdTipoEntregable, en.IdTipoEntregable, CONCAT(t.Linea, '/', t.Anterior), CONCAT(t.Linea, '/', t.Nuevo)
  FROM tmp_geo_comprobante t
  JOIN tmp_geo_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tmp_geo_cliente k ON k.Clave = t.Cliente
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = l.IdLineaServicio AND ea.Codigo = t.Anterior
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = l.IdLineaServicio AND en.Codigo = t.Nuevo;

SET @lote031_comprobantes = (SELECT COUNT(*) FROM tmp_geo_comprobante);

CALL sis_exigir(
  NOT @lote031_aplica
  OR (SELECT COUNT(*) = @lote031_comprobantes FROM tmp_geo_comprobante_resuelto),
  'Lote 6: algún comprobante del lote no existe (tipo, serie y número).');

-- Comprobantes por reasignar: su cliente y su dirección son los anteriores o ya los nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_reasignacion_resuelta;
CREATE TEMPORARY TABLE tmp_geo_reasignacion_resuelta (
  IdComprobante     INT          NOT NULL PRIMARY KEY,
  Registro          VARCHAR(100) NOT NULL,
  IdProyecto        INT          NULL,
  ClienteActual     INT          NOT NULL,
  DireccionActual   INT          NULL,
  ClienteAnterior   INT          NULL,
  DireccionAnterior INT          NULL,
  ClienteNuevo      INT          NULL,
  DireccionNueva    INT          NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_reasignacion_resuelta
  (IdComprobante, Registro, IdProyecto, ClienteActual, DireccionActual, ClienteAnterior, DireccionAnterior,
   ClienteNuevo, DireccionNueva)
SELECT c.IdComprobante, c.Registro, cp.IdProyecto, cp.IdContratante, cp.IdDireccion, k.IdContratante,
       (SELECT d.IdDireccion FROM contratantedirecciones d
         WHERE d.IdContratante = k.IdContratante AND d.Direccion = a.DireccionAnterior COLLATE utf8mb4_bin),
       c.ClienteFinal,
       (SELECT d.IdDireccion FROM contratantedirecciones d
         WHERE d.IdContratante = c.ClienteFinal AND d.Direccion = a.DireccionNueva COLLATE utf8mb4_bin
           AND d.Activa = 1)
  FROM tmp_geo_reasignacion a
  JOIN tmp_geo_cliente k ON k.Clave = a.ClienteAnterior
  JOIN tmp_geo_comprobante_resuelto c
    ON c.CodigoSunat = a.CodigoSunat AND c.Serie = a.Serie AND c.Correlativo = a.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote031_reasignaciones = (SELECT COUNT(*) FROM tmp_geo_reasignacion);

CALL sis_exigir(
  NOT @lote031_aplica
  OR (SELECT COUNT(*) = @lote031_reasignaciones FROM tmp_geo_reasignacion_resuelta),
  'Lote 6: algún comprobante por reasignar no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_reasignacion_resuelta
     WHERE DireccionAnterior IS NULL OR DireccionNueva IS NULL OR ClienteAnterior <=> ClienteNuevo),
  'Lote 6: falta la dirección anterior o la nueva de un comprobante por reasignar, o su cliente no cambia.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_reasignacion_resuelta
     WHERE NOT ((ClienteActual = ClienteAnterior AND DireccionActual <=> DireccionAnterior)
                OR (ClienteActual = ClienteNuevo AND DireccionActual <=> DireccionNueva))),
  'Lote 6: un comprobante por reasignar no tiene el cliente y la dirección anteriores ni los nuevos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_reasignacion_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
                        WHERE x.IdContratante = r.ClienteNuevo AND x.IdProyecto <=> r.IdProyecto)),
  'Lote 6: el cliente nuevo de un comprobante por reasignar no está vinculado a su proyecto.');

-- Lo mismo que exige la API para corregir un registro, y además sin contrato ni adquirente
-- copiado: nada de lo que cuelga del comprobante depende de su cliente.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_reasignacion_resuelta r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
     WHERE cp.IdContratoProyecto IS NOT NULL
        OR cp.ClienteNumeroDocumento IS NOT NULL OR cp.ClienteRazonSocial IS NOT NULL
        OR EXISTS (SELECT 1 FROM pagosfactura p WHERE p.IdComprobante = r.IdComprobante)
        OR EXISTS (SELECT 1 FROM regularizacionesfactura g WHERE g.IdComprobante = r.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = r.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobantesrelacionados x
                    WHERE r.IdComprobante IN (x.IdComprobanteOrigen, x.IdComprobanteRelacionado))
        OR EXISTS (SELECT 1 FROM fac_borrador b
                    WHERE r.IdComprobante IN (b.IdComprobante, b.IdComprobanteCorregido))),
  'Lote 6: un comprobante por reasignar tiene contrato, adquirente copiado, pagos, ajustes, cuotas, relaciones o borradores.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_comprobante_resuelto c
     WHERE NOT (c.IdContratante <=> c.ClienteFinal)
       AND NOT EXISTS (SELECT 1 FROM tmp_geo_reasignacion_resuelta r WHERE r.IdComprobante = c.IdComprobante)),
  'Lote 6: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante_resuelto WHERE NOT (IdProyecto <=> ProyectoCaso)),
  'Lote 6: algún comprobante del lote no está en el proyecto de su caso.');

-- Todo comprobante de los proyectos del lote y de los consorcios figura en el lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto IN (SELECT IdProyecto FROM tmp_geo_proyecto_resuelto)
       AND NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 6: un proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
      JOIN tmp_geo_cliente k ON k.IdContratante = cp.IdContratante AND k.TodoEnLote = 1
     WHERE NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 6: un consorcio del lote tiene comprobantes que no figuran en el lote.');

-- Cada nota de crédito del lote y la factura que modifica son del mismo cliente y proyecto.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_geo_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)
      JOIN comprobantespago n ON n.IdComprobante = x.IdComprobanteNC
      JOIN comprobantespago fa ON fa.IdComprobante = x.IdComprobanteFactura
     WHERE n.IdContratante <> fa.IdContratante OR NOT (n.IdProyecto <=> fa.IdProyecto)),
  'Lote 6: una nota de crédito del lote y su factura son de distinto cliente o proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante WHERE Contrato IS NOT NULL AND (Contrato <> 'PRINCIPAL' OR CodigoSunat <> '01')),
  'Lote 6: solo una factura se vincula, y solo al contrato principal.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante_resuelto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Lote 6: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdAnterior OR cc.IdTipoEntregable <=> c.IdNuevo))),
  'Lote 6: una línea de un comprobante del lote tiene otro entregable.');

-- 3. Dirección por desactivar: existe, no es la principal y, fuera de los comprobantes por
--    reasignar, ningún comprobante ni borrador la usa.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_direccion_resuelta;
CREATE TEMPORARY TABLE tmp_geo_direccion_resuelta (
  IdDireccion   INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  IdContratante INT          NOT NULL,
  Activa        TINYINT      NOT NULL,
  EsPrincipal   TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_direccion_resuelta (IdDireccion, Registro, IdContratante, Activa, EsPrincipal)
SELECT d.IdDireccion, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'), d.IdContratante,
       d.Activa, d.EsPrincipal
  FROM tmp_geo_direccion t
  JOIN tmp_geo_cliente k ON k.Clave = t.Cliente
  JOIN contratantedirecciones d ON d.IdContratante = k.IdContratante AND d.Direccion = t.Direccion COLLATE utf8mb4_bin;

SET @lote031_direcciones = (SELECT COUNT(*) FROM tmp_geo_direccion);

CALL sis_exigir(
  NOT @lote031_aplica OR (SELECT COUNT(*) = @lote031_direcciones FROM tmp_geo_direccion_resuelta),
  'Lote 6: alguna dirección por desactivar no existe.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_direccion_resuelta WHERE EsPrincipal <> 0),
  'Lote 6: una dirección por desactivar es la principal de su cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_direccion_resuelta d
      JOIN comprobantespago cp ON cp.IdContratante = d.IdContratante AND cp.IdDireccion = d.IdDireccion
     WHERE NOT EXISTS (SELECT 1 FROM tmp_geo_reasignacion_resuelta r WHERE r.IdComprobante = cp.IdComprobante)),
  'Lote 6: una dirección por desactivar la usan comprobantes que no se reasignan.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_direccion_resuelta d
      JOIN fac_borrador b ON b.IdContratante = d.IdContratante AND b.IdDireccion = d.IdDireccion),
  'Lote 6: una dirección por desactivar la usa un borrador.');

-- 4. Contrato: si ya existe (principal de su proyecto y su cliente con el mismo número, o
--    ambos sin número), con el mismo monto y fecha de suscripción; su proyecto no tiene
--    otros contratos.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_geo_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_contrato_resuelto (Caso, IdProyecto, IdContratante, IdContrato)
SELECT g.Caso, r.IdProyecto, k.IdContratante,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = k.IdContratante
           AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto <=> g.Numero COLLATE utf8mb4_bin)
  FROM tmp_geo_contrato g
  JOIN tmp_geo_proyecto_resuelto r ON r.Caso = g.Caso
  JOIN tmp_geo_proyecto p ON p.Caso = g.Caso
  JOIN tmp_geo_cliente k ON k.Clave = p.Cliente;

SET @lote031_contratos = (SELECT COUNT(*) FROM tmp_geo_contrato);

CALL sis_exigir(
  NOT @lote031_aplica OR (SELECT COUNT(*) = @lote031_contratos FROM tmp_geo_contrato_resuelto),
  'Lote 6: el contrato no corresponde a ningún proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_geo_contrato_resuelto x ON x.IdProyecto = c.IdProyecto
     WHERE NOT (c.IdContratoProyecto <=> x.IdContrato)),
  'Lote 6: el proyecto del contrato ya tiene contratos o adendas distintos al del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_geo_contrato g ON g.Caso = x.Caso
     WHERE NOT (c.ImporteTotal <=> g.ImporteTotal) OR NOT (c.FechaSuscripcion <=> g.FechaSuscripcion)
        OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 6: el contrato del lote ya existe con otro monto, otra fecha, otra moneda o inactivo.');

-- Un comprobante del lote solo puede estar sin contrato o ya en el principal de su caso.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.Contrato <=> 'PRINCIPAL'
                AND c.ContratoAnterior <=> (SELECT x.IdContrato FROM tmp_geo_contrato_resuelto x
                                             WHERE x.Caso = c.Caso))),
  'Lote 6: un comprobante del lote ya está vinculado a otro contrato.');

-- 5. Condición de pago: vacía o ya la nueva; una factura al contado no tiene cuotas.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_geo_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, cp.CondicionPago, t.Condicion
  FROM tmp_geo_condicion t
  JOIN tmp_geo_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote031_condiciones = (SELECT COUNT(*) FROM tmp_geo_condicion);

CALL sis_exigir(
  NOT @lote031_aplica OR (SELECT COUNT(*) = @lote031_condiciones FROM tmp_geo_condicion_resuelta),
  'Lote 6: alguna factura con condición de pago no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 6: una factura del lote ya tiene otra condición de pago.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_condicion_resuelta c
     WHERE c.Nueva = 'CONTADO'
       AND EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)),
  'Lote 6: una factura al contado tiene cuotas.');

-- 6. Observación del comprobante: vacía o ya la del PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_geo_observacion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Anterior      VARCHAR(1000) NULL,
  Nueva         VARCHAR(1000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_observacion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, cp.Observacion, t.Observacion
  FROM tmp_geo_observacion t
  JOIN tmp_geo_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote031_observaciones = (SELECT COUNT(*) FROM tmp_geo_observacion);

CALL sis_exigir(
  NOT @lote031_aplica OR (SELECT COUNT(*) = @lote031_observaciones FROM tmp_geo_observacion_resuelta),
  'Lote 6: algún comprobante con observación no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_observacion_resuelta
               WHERE NOT (Anterior IS NULL OR Anterior = Nueva COLLATE utf8mb4_bin)),
  'Lote 6: un comprobante del lote ya tiene otra observación.');

-- 7. Detracciones: registradas con la constancia, el cálculo, la fecha y el monto depositado
--    de su constancia; quién depositó, el código y la observación están vacíos o ya son los
--    nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_geo_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_geo_detraccion_resuelta (
  IdDetraccion       INT           NOT NULL PRIMARY KEY,
  Registro           VARCHAR(100)  NOT NULL,
  Estado             VARCHAR(20)   NOT NULL,
  Constancia         VARCHAR(100)  NULL,
  Porcentaje         DECIMAL(5,2)  NULL,
  MontoDetraccion    DECIMAL(18,2) NULL,
  FechaDetraccion    DATE          NULL,
  MontoDepositado    DECIMAL(18,2) NULL,
  PorActual          VARCHAR(10)   NULL,
  CodigoActual       CHAR(3)       NULL,
  ObservacionActual  VARCHAR(500)  NULL,
  ConstanciaEsperada VARCHAR(100)  NOT NULL,
  PorcentajeEsperado DECIMAL(5,2)  NOT NULL,
  MontoEsperado      DECIMAL(18,2) NOT NULL,
  FechaEsperada      DATE          NOT NULL,
  DepositadoEsperado DECIMAL(18,2) NOT NULL,
  PorNuevo           VARCHAR(10)   NOT NULL,
  CodigoNuevo        CHAR(3)       NOT NULL,
  ObservacionNueva   VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion, MontoDepositado,
   PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado, MontoEsperado,
   FechaEsperada, DepositadoEsperado, PorNuevo, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, c.Registro, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion, d.MontoDetraccion,
       d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio, d.Observacion,
       t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado, t.DepositadoPor,
       t.Codigo, t.Observacion
  FROM tmp_geo_detraccion t
  JOIN tmp_geo_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote031_detracciones = (SELECT COUNT(*) FROM tmp_geo_detraccion);

CALL sis_exigir(
  NOT @lote031_aplica OR (SELECT COUNT(*) = @lote031_detracciones FROM tmp_geo_detraccion_resuelta),
  'Lote 6: alguna detracción del lote no existe o su factura no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 6: una detracción no tiene la constancia, el cálculo, el depósito, el depositante o la observación esperados.');

-- 8. Los montos no cambian: el facturado neto de cada servicio ya debe ser el de sus documentos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 6: el facturado neto de un servicio no coincide con el de sus documentos.');

-- ----------------------------------------------------------------------------- 1. proyectos

DROP TEMPORARY TABLE IF EXISTS tmp_geo_auditoria;
CREATE TEMPORARY TABLE tmp_geo_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_geo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_geo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_geo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_geo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_geo_ubicacion u
  JOIN tmp_geo_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_geo_ubicacion u
  JOIN tmp_geo_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_geo_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-031'
  FROM tmp_geo_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. cliente (H-32)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-32', 'comprobantespago', Registro, 'IdContratante',
       CAST(ClienteActual AS CHAR), CAST(ClienteNuevo AS CHAR)
  FROM tmp_geo_reasignacion_resuelta
 WHERE ClienteActual <> ClienteNuevo
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-32', 'comprobantespago', Registro, 'IdDireccion',
       CAST(DireccionActual AS CHAR), CAST(DireccionNueva AS CHAR)
  FROM tmp_geo_reasignacion_resuelta
 WHERE NOT (DireccionActual <=> DireccionNueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(ClienteActual <> ClienteNuevo, JSON_OBJECT('id_cliente', ClienteActual), JSON_OBJECT()),
         IF(NOT (DireccionActual <=> DireccionNueva), JSON_OBJECT('id_direccion', DireccionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(ClienteActual <> ClienteNuevo, JSON_OBJECT('id_cliente', ClienteNuevo), JSON_OBJECT()),
         IF(NOT (DireccionActual <=> DireccionNueva), JSON_OBJECT('id_direccion', DireccionNueva), JSON_OBJECT())),
       'migracion-031'
  FROM tmp_geo_reasignacion_resuelta
 WHERE ClienteActual <> ClienteNuevo OR NOT (DireccionActual <=> DireccionNueva)
 ORDER BY IdComprobante;

-- Cliente y dirección a la vez: las claves foráneas exigen la dirección del mismo cliente y
-- su vínculo con el proyecto.
UPDATE comprobantespago cp
  JOIN tmp_geo_reasignacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.IdContratante = r.ClienteNuevo,
       cp.IdDireccion = r.DireccionNueva
 WHERE cp.IdContratante <> r.ClienteNuevo OR NOT (cp.IdDireccion <=> r.DireccionNueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-32', 'contratantedirecciones', Registro, 'Activa', '1', '0'
  FROM tmp_geo_direccion_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('activa', TRUE), JSON_OBJECT('activa', FALSE), 'migracion-031'
  FROM tmp_geo_direccion_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_geo_direccion_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Activa = 0
 WHERE d.Activa <> 0;

-- ----------------------------------------------------------------------------- 3. contrato

UPDATE tmp_geo_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, 'PRINCIPAL', NULL, g.Numero, g.Objeto,
       g.FechaSuscripcion, g.FechaInicio, g.FechaFin, g.ImporteTotal, NULL, 'PEN', g.Observacion, 'A'
  FROM tmp_geo_contrato_resuelto x
  JOIN tmp_geo_contrato g ON g.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_geo_contrato_resuelto x
  JOIN tmp_geo_contrato g ON g.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante1 = x.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto <=> g.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 6: no se pudo crear el contrato del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM tmp_geo_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-031'
  FROM tmp_geo_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Facturas del principal (las NC no se vinculan: la base solo lo admite para facturas).
UPDATE tmp_geo_comprobante_resuelto c
  JOIN tmp_geo_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ContratoNuevo = x.IdContrato
 WHERE c.Contrato = 'PRINCIPAL';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_geo_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-031'
  FROM tmp_geo_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_geo_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 4. entregable

DROP TEMPORARY TABLE IF EXISTS tmp_geo_linea;
CREATE TEMPORARY TABLE tmp_geo_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_geo_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdAnterior, c.IdNuevo, c.CodigoAnterior, c.CodigoNuevo
  FROM tmp_geo_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdAnterior
 WHERE c.IdAnterior <> c.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_geo_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-031'
  FROM tmp_geo_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_geo_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 5. condición de pago

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_geo_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-031'
  FROM tmp_geo_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_geo_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

-- ----------------------------------------------------------------------------- 6. observación del comprobante

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-31', 'comprobantespago', Registro, 'Observacion', Anterior, Nueva
  FROM tmp_geo_observacion_resuelta
 WHERE NOT (Anterior <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

-- Mismo formato que la API (PATCH del comprobante).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Anterior), JSON_OBJECT('observacion', Nueva), 'migracion-031'
  FROM tmp_geo_observacion_resuelta
 WHERE NOT (Anterior <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_geo_observacion_resuelta o ON o.IdComprobante = cp.IdComprobante
   SET cp.Observacion = o.Nueva
 WHERE NOT (cp.Observacion <=> o.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 7. detracciones

-- Una fila de bitácora por cada dato que cambia (H-21: quién depositó, el código y el número
-- de operación de la constancia).
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_geo_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_geo_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '031', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_geo_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_031', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorActual), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoActual), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorNuevo), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoNuevo), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionNueva), JSON_OBJECT())),
       'migracion-031'
  FROM tmp_geo_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

UPDATE detracciones d
  JOIN tmp_geo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_geo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 6: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_geo_ubicacion u JOIN tmp_geo_proyecto_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 6: falta una ubicación de un proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_geo_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdContratante <=> c.ClienteFinal)
                  OR NOT (cp.IdProyecto <=> c.ProyectoCaso)
                  OR NOT (cp.IdContratoProyecto <=> IF(c.Contrato = 'PRINCIPAL', c.ContratoNuevo, c.ContratoAnterior))),
  'Lote 6: un comprobante no quedó con su cliente, su proyecto o su contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_geo_reasignacion_resuelta r ON r.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdDireccion <=> r.DireccionNueva)),
  'Lote 6: un comprobante reasignado no quedó con la dirección de su cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_geo_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)
      JOIN comprobantespago n ON n.IdComprobante = x.IdComprobanteNC
      JOIN comprobantespago fa ON fa.IdComprobante = x.IdComprobanteFactura
     WHERE n.IdContratante <> fa.IdContratante OR NOT (n.IdProyecto <=> fa.IdProyecto)),
  'Lote 6: una nota de crédito quedó con otro cliente o proyecto que su factura.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratantedirecciones d JOIN tmp_geo_direccion_resuelta r ON r.IdDireccion = d.IdDireccion
               WHERE d.Activa <> 0
                  OR EXISTS (SELECT 1 FROM comprobantespago cp
                              WHERE cp.IdContratante = d.IdContratante AND cp.IdDireccion = d.IdDireccion)),
  'Lote 6: una dirección no quedó desactivada o aún la usa un comprobante.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_geo_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdNuevo)),
  'Lote 6: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_geo_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 6: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_geo_observacion_resuelta o ON o.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.Observacion <=> o.Nueva COLLATE utf8mb4_bin)),
  'Lote 6: un comprobante no quedó con la observación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_geo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado)
                  OR NOT (d.DepositadoPor <=> r.PorNuevo) OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 6: una detracción no quedó con los datos de su constancia.');

-- Todo comprobante de los consorcios sigue en el lote; el facturado neto de cada proyecto es
-- el de sus documentos, y el de cada cliente no cambió.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
      JOIN tmp_geo_cliente k ON k.IdContratante = cp.IdContratante AND k.TodoEnLote = 1
     WHERE NOT EXISTS (SELECT 1 FROM tmp_geo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 6: un consorcio del lote quedó con comprobantes fuera del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 6: el facturado neto de un proyecto no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_geo_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdContratante = k.IdContratante)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = k.IdContratante)),
  'Lote 6: el facturado neto de un cliente cambió.');

DROP TEMPORARY TABLE tmp_geo_linea;
DROP TEMPORARY TABLE tmp_geo_auditoria;
DROP TEMPORARY TABLE tmp_geo_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_geo_observacion_resuelta;
DROP TEMPORARY TABLE tmp_geo_condicion_resuelta;
DROP TEMPORARY TABLE tmp_geo_contrato_resuelto;
DROP TEMPORARY TABLE tmp_geo_direccion_resuelta;
DROP TEMPORARY TABLE tmp_geo_reasignacion_resuelta;
DROP TEMPORARY TABLE tmp_geo_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_geo_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_geo_detraccion;
DROP TEMPORARY TABLE tmp_geo_observacion;
DROP TEMPORARY TABLE tmp_geo_condicion;
DROP TEMPORARY TABLE tmp_geo_contrato;
DROP TEMPORARY TABLE tmp_geo_direccion;
DROP TEMPORARY TABLE tmp_geo_reasignacion;
DROP TEMPORARY TABLE tmp_geo_comprobante;
DROP TEMPORARY TABLE tmp_geo_ubicacion;
DROP TEMPORARY TABLE tmp_geo_proyecto;
DROP TEMPORARY TABLE tmp_geo_cliente;

COMMIT;
