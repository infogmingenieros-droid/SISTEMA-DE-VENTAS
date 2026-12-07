-- =============================================================================
-- 030_lote5_gbo.sql
--
-- Objetivo : lote 5, GBO INGENIEROS S.A.C. (RUC 20601176298), con los datos que Eleazar
--            verificó el 2026-12-07 en los PDF de SUNAT y el estado de cuenta del BBVA de
--            octubre de 2024. Diagnóstico previo: docs/db/verificacion_lote5_gbo.sql (solo
--            lectura).
--
--   1. Proyecto (H-13), sin IDs nuevos: nombre oficial y ámbito (departamento de Cajamarca:
--      las facturas no indican provincia ni distrito). La línea ya es PAC.
--   2. H-18: E001-187, E001-257 y E001-258 son al contado (sin cuotas).
--   3. H-31 (nuevo): E001-187 registra la observación de su PDF.
--   4. H-23: la detracción de E001-187 sigue NO_UBICADA; su observación indica que el PDF no
--      trae la leyenda SPOT y que no hay constancia.
--   5. H-09: los depósitos de E001-257 y E001-258 registran su número de operación y su canal
--      (Banca por Internet) según el estado de cuenta.
--   Sin cambios, solo verificados: el entregable de las 3 facturas («Servicio PAC»), la
--   descripción de E001-258 (fiel al PDF), las detracciones de E001-257 y E001-258 (sin
--   constancia hasta cruzar el extracto del Banco de la Nación) y los montos, fechas, banco y
--   voucher de los depósitos. No hay contrato ni orden de servicio: no se crea ninguno.
--
-- Antes de cambiar nada verifica el cliente por RUC y su facturado neto total; el proyecto
-- por su nombre actual (o el oficial, si ya se aplicó); cada comprobante por tipo, serie y
-- número, su cliente, su proyecto y su entregable, y que el proyecto no tenga comprobantes
-- fuera del lote; la condición de pago, la observación, las detracciones y los depósitos con
-- su valor anterior (o el nuevo); y el facturado neto del servicio. Si algo no coincide, se
-- detiene sin cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_030», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '030'): restaurar el nombre, la condición de pago,
--            las observaciones y el número de operación y el canal de los depósitos; borrar la
--            ubicación.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_gbo_cliente;
CREATE TEMPORARY TABLE tmp_gbo_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_cliente (Ruc, Neto) VALUES
  ('20601176298', 17620.00);

DROP TEMPORARY TABLE IF EXISTS tmp_gbo_proyecto;
CREATE TEMPORARY TABLE tmp_gbo_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado: facturas menos lo que afectan sus NC'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_proyecto (Caso, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'LONGITUDINAL DE LA SIERRA-CAJAMARCA', 'Elaboración del Informe de Afectaciones Prediales - Estudio Definitivo para la Culminación de las Obras de la Carretera Longitudinal de la Sierra PE-3N (Cajamarca)', 'PAC', 17620.00);

-- Departamento de Cajamarca (06): las facturas y las carpetas no indican provincia ni distrito.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_ubicacion;
CREATE TEMPORARY TABLE tmp_gbo_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '06');

-- Todos los comprobantes del proyecto del lote, con su caso y el entregable confirmado de
-- todas sus líneas (no cambia: se verifica).
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_comprobante;
CREATE TEMPORARY TABLE tmp_gbo_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Linea       VARCHAR(20)      NOT NULL,
  Entregable  VARCHAR(30)      NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_comprobante (CodigoSunat, Serie, Correlativo, Caso, Linea, Entregable) VALUES
  ('01', 'E001', 187, 1, 'PAC', 'GENERAL'),
  ('01', 'E001', 257, 1, 'PAC', 'GENERAL'),
  ('01', 'E001', 258, 1, 'PAC', 'GENERAL');

DROP TEMPORARY TABLE IF EXISTS tmp_gbo_condicion;
CREATE TEMPORARY TABLE tmp_gbo_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 187, 'CONTADO'),
  ('E001', 257, 'CONTADO'),
  ('E001', 258, 'CONTADO');

-- Observación impresa en el PDF de SUNAT (literal). El comprobante no tiene ninguna.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_observacion;
CREATE TEMPORARY TABLE tmp_gbo_observacion (
  CodigoSunat CHAR(2)       NOT NULL,
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Observacion VARCHAR(1000) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 187, '1RO 30%- INFORME TECNICO N° 01');

-- Detracciones: el estado, el cálculo y la observación final de cada una. Siguen sin
-- constancia, fecha, monto depositado ni depositante (no se ubicó ninguna constancia); solo
-- cambia la observación de E001-187.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_detraccion;
CREATE TEMPORARY TABLE tmp_gbo_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Estado          VARCHAR(20)   NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Porcentaje      DECIMAL(5,2)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  Observacion     VARCHAR(500)  NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_detraccion (Serie, Correlativo, Estado, Codigo, Porcentaje, MontoDetraccion, Observacion) VALUES
  ('E001', 187, 'NO_UBICADA', '022', 12.00, 1274.00, 'El PDF de SUNAT no trae la leyenda SPOT y no hay constancia en Drive; pendiente de cruzar con el extracto del Banco de la Nación'),
  ('E001', 257, 'NO_UBICADA', '022', 12.00, 480.00, 'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece'),
  ('E001', 258, 'NO_UBICADA', '022', 12.00, 360.00, 'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece');

-- Observación que dejó la carga del Excel en las detracciones no ubicadas (se reemplaza).
SET @lote030_observacion_anterior = 'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece';

-- Depósitos según el estado de cuenta: el abono aplicado a la factura en esa fecha y banco,
-- con su monto (no cambia), recibe su número de operación y su canal.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_deposito;
CREATE TEMPORARY TABLE tmp_gbo_deposito (
  Serie          CHAR(4)       NOT NULL,
  Correlativo    INT           NOT NULL,
  Banco          VARCHAR(50)   NOT NULL,
  FechaAbono     DATE          NOT NULL,
  Monto          DECIMAL(18,2) NOT NULL,
  OperacionNueva VARCHAR(100)  NOT NULL,
  CanalNuevo     VARCHAR(20)   NOT NULL,
  PRIMARY KEY (Serie, Correlativo, Banco, FechaAbono)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_deposito (Serie, Correlativo, Banco, FechaAbono, Monto, OperacionNueva, CanalNuevo) VALUES
  ('E001', 257, 'BBVA', '2024-10-06', 3520.00, '1682', 'TRANSFERENCIA'),
  ('E001', 258, 'BBVA', '2024-10-15', 2640.00, '1696', 'TRANSFERENCIA');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote030_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_gbo_cliente t ON t.Ruc = c.NroDocumento);
SET @lote030_aplica = @lote030_cliente IS NOT NULL;
SET @lote030_neto_cliente = (SELECT Neto FROM tmp_gbo_cliente);

-- 0. Control: el facturado neto de todo el cliente.
CALL sis_exigir(
  NOT @lote030_aplica
  OR @lote030_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote030_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote030_cliente),
  'Lote 5: el facturado neto del cliente no coincide con el del diagnóstico.');

-- 1. Proyecto del lote: por su nombre actual o, si ya se aplicó, por el oficial.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_gbo_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio, t.Neto
  FROM tmp_gbo_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote030_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote030_casos = (SELECT COUNT(*) FROM tmp_gbo_proyecto);

CALL sis_exigir(
  NOT @lote030_aplica
  OR (SELECT COUNT(*) = @lote030_casos AND COUNT(DISTINCT Caso) = @lote030_casos
           AND COUNT(DISTINCT IdProyecto) = @lote030_casos
        FROM tmp_gbo_proyecto_resuelto),
  'Lote 5: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_proyecto_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 5: una línea de servicio indicada no existe en el catálogo.');

-- 2. Comprobantes del lote: existen, son del cliente, están en el proyecto de su caso y
--    todas sus líneas tienen el entregable confirmado.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_gbo_comprobante_resuelto (
  IdComprobante    INT               NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)           NOT NULL,
  Caso             TINYINT UNSIGNED  NOT NULL,
  IdContratante    INT               NOT NULL,
  IdProyecto       INT               NULL,
  ProyectoCaso     INT               NOT NULL,
  IdEntregable     SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_comprobante_resuelto
  (IdComprobante, CodigoSunat, Caso, IdContratante, IdProyecto, ProyectoCaso, IdEntregable)
SELECT cp.IdComprobante, t.CodigoSunat, t.Caso, cp.IdContratante, cp.IdProyecto, r.IdProyecto, e.IdTipoEntregable
  FROM tmp_gbo_comprobante t
  JOIN tmp_gbo_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Entregable;

SET @lote030_comprobantes = (SELECT COUNT(*) FROM tmp_gbo_comprobante);

CALL sis_exigir(
  NOT @lote030_aplica
  OR (SELECT COUNT(*) = @lote030_comprobantes FROM tmp_gbo_comprobante_resuelto),
  'Lote 5: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_comprobante_resuelto WHERE IdContratante <> @lote030_cliente),
  'Lote 5: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_comprobante_resuelto WHERE NOT (IdProyecto <=> ProyectoCaso)),
  'Lote 5: algún comprobante del lote no está en el proyecto de su caso.');

-- Todo comprobante del proyecto del lote figura en el lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto IN (SELECT IdProyecto FROM tmp_gbo_proyecto_resuelto)
       AND NOT EXISTS (SELECT 1 FROM tmp_gbo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 5: el proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_comprobante_resuelto WHERE IdEntregable IS NULL),
  'Lote 5: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante AND NOT (cc.IdTipoEntregable <=> c.IdEntregable))),
  'Lote 5: una línea de un comprobante del lote tiene otro entregable.');

-- 3. Condición de pago: vacía o ya la nueva; una factura al contado no tiene cuotas.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_gbo_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.CondicionPago, t.Condicion
  FROM tmp_gbo_condicion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote030_cliente;

SET @lote030_condiciones = (SELECT COUNT(*) FROM tmp_gbo_condicion);

CALL sis_exigir(
  NOT @lote030_aplica OR (SELECT COUNT(*) = @lote030_condiciones FROM tmp_gbo_condicion_resuelta),
  'Lote 5: alguna factura con condición de pago del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 5: una factura del lote ya tiene otra condición de pago.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_condicion_resuelta c
     WHERE c.Nueva = 'CONTADO'
       AND EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)),
  'Lote 5: una factura al contado tiene cuotas.');

-- 4. Observación del comprobante: vacía o ya la del PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_gbo_observacion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Anterior      VARCHAR(1000) NULL,
  Nueva         VARCHAR(1000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_observacion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), cp.Observacion, t.Observacion
  FROM tmp_gbo_observacion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote030_cliente;

SET @lote030_observaciones = (SELECT COUNT(*) FROM tmp_gbo_observacion);

CALL sis_exigir(
  NOT @lote030_aplica OR (SELECT COUNT(*) = @lote030_observaciones FROM tmp_gbo_observacion_resuelta),
  'Lote 5: algún comprobante con observación del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_observacion_resuelta
               WHERE NOT (Anterior IS NULL OR Anterior = Nueva COLLATE utf8mb4_bin)),
  'Lote 5: un comprobante del lote ya tiene otra observación.');

-- 5. Detracciones: el estado y el cálculo son los esperados; no tienen constancia, fecha,
--    monto depositado ni depositante; la observación es la final o la que dejó el Excel.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_gbo_detraccion_resuelta (
  IdDetraccion      INT           NOT NULL PRIMARY KEY,
  Registro          VARCHAR(100)  NOT NULL,
  Estado            VARCHAR(20)   NOT NULL,
  Constancia        VARCHAR(100)  NULL,
  FechaDetraccion   DATE          NULL,
  MontoDepositado   DECIMAL(18,2) NULL,
  DepositadoPor     VARCHAR(10)   NULL,
  Codigo            CHAR(3)       NULL,
  Porcentaje        DECIMAL(5,2)  NULL,
  MontoDetraccion   DECIMAL(18,2) NULL,
  ObservacionActual VARCHAR(500)  NULL,
  EstadoEsperado    VARCHAR(20)   NOT NULL,
  CodigoEsperado    CHAR(3)       NOT NULL,
  PorcentajeEsperado DECIMAL(5,2) NOT NULL,
  MontoEsperado     DECIMAL(18,2) NOT NULL,
  ObservacionNueva  VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, FechaDetraccion, MontoDepositado, DepositadoPor, Codigo,
   Porcentaje, MontoDetraccion, ObservacionActual, EstadoEsperado, CodigoEsperado, PorcentajeEsperado,
   MontoEsperado, ObservacionNueva)
SELECT d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), d.Estado, d.NumeroConstancia,
       d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio, d.PorcentajeDetraccion,
       d.MontoDetraccion, d.Observacion, t.Estado, t.Codigo, t.Porcentaje, t.MontoDetraccion, t.Observacion
  FROM tmp_gbo_detraccion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote030_cliente
  JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

SET @lote030_detracciones = (SELECT COUNT(*) FROM tmp_gbo_detraccion);

CALL sis_exigir(
  NOT @lote030_aplica OR (SELECT COUNT(*) = @lote030_detracciones FROM tmp_gbo_detraccion_resuelta),
  'Lote 5: alguna detracción del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_detraccion_resuelta
     WHERE Estado <> EstadoEsperado
        OR NOT (Codigo <=> CodigoEsperado)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR Constancia IS NOT NULL OR FechaDetraccion IS NOT NULL
        OR MontoDepositado IS NOT NULL OR DepositadoPor IS NOT NULL
        OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin
                OR ObservacionActual <=> @lote030_observacion_anterior COLLATE utf8mb4_bin)),
  'Lote 5: una detracción no tiene el estado, el cálculo o la observación esperados, o ya tiene constancia.');

-- 6. Depósitos: el único abono vigente aplicado a la factura en esa fecha y banco, aplicado
--    solo a ella y por su monto; sin operación ni canal, o ya con los nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_gbo_deposito_resuelto;
CREATE TEMPORARY TABLE tmp_gbo_deposito_resuelto (
  IdDeposito      INT           NOT NULL PRIMARY KEY,
  IdBanco         INT           NOT NULL,
  Registro        VARCHAR(100)  NOT NULL,
  FechaAbono      DATE          NOT NULL,
  MontoActual     DECIMAL(18,2) NOT NULL,
  AplicadoActual  DECIMAL(18,2) NOT NULL,
  OperacionActual VARCHAR(100)  NULL,
  CanalActual     VARCHAR(20)   NULL,
  Monto           DECIMAL(18,2) NOT NULL,
  OperacionNueva  VARCHAR(100)  NOT NULL,
  CanalNuevo      VARCHAR(20)   NOT NULL,
  Aplicaciones    INT           NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_deposito_resuelto
  (IdDeposito, IdBanco, Registro, FechaAbono, MontoActual, AplicadoActual, OperacionActual, CanalActual,
   Monto, OperacionNueva, CanalNuevo, Aplicaciones)
SELECT d.IdDepositoBancario, d.IdBanco,
       CONCAT('deposito ', d.IdDepositoBancario, ' (01-', cp.Serie, '-', cp.Correlativo, ')'), d.FechaAbono,
       d.MontoTotalDepositado, pg.MontoAplicado, d.NumeroOperacion, d.Canal, t.Monto, t.OperacionNueva,
       t.CanalNuevo, (SELECT COUNT(*) FROM pagosfactura p2 WHERE p2.IdDepositoBancario = d.IdDepositoBancario)
  FROM tmp_gbo_deposito t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote030_cliente
  JOIN pagosfactura pg ON pg.IdComprobante = cp.IdComprobante
  JOIN depositosbanco d
    ON d.IdDepositoBancario = pg.IdDepositoBancario AND d.FechaAbono = t.FechaAbono AND d.Estado = 'VIGENTE'
  JOIN bancos b ON b.IdBanco = d.IdBanco AND b.descripcion = t.Banco;

SET @lote030_depositos = (SELECT COUNT(*) FROM tmp_gbo_deposito);

CALL sis_exigir(
  NOT @lote030_aplica OR (SELECT COUNT(*) = @lote030_depositos FROM tmp_gbo_deposito_resuelto),
  'Lote 5: algún depósito del lote no se encontró (factura, banco y fecha) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_deposito_resuelto
     WHERE Aplicaciones <> 1 OR MontoActual <> Monto OR AplicadoActual <> Monto
        OR NOT (OperacionActual IS NULL OR OperacionActual = OperacionNueva)
        OR NOT (CanalActual IS NULL OR CanalActual = CanalNuevo)),
  'Lote 5: un depósito del lote no tiene el monto, la aplicación, la operación o el canal esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_deposito_resuelto r
      JOIN depositosbanco d
        ON d.IdBanco = r.IdBanco AND d.FechaAbono = r.FechaAbono AND d.OperacionVigente = r.OperacionNueva
     WHERE d.IdDepositoBancario <> r.IdDeposito),
  'Lote 5: el número de operación ya lo usa otro depósito vigente del mismo banco y fecha.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_deposito_resuelto r
      JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = r.IdDeposito
     WHERE m.Monto <> r.Monto OR m.FechaOperacion <> r.FechaAbono),
  'Lote 5: un depósito del lote está conciliado con otro abono del estado de cuenta.');

-- 7. Los montos no cambian: el facturado neto del servicio ya debe ser el de sus documentos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM tmp_gbo_comprobante_resuelto c
                        JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
                       WHERE c.Caso = r.Caso AND c.CodigoSunat = '01')
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = @lote030_cliente
                         AND EXISTS (SELECT 1 FROM tmp_gbo_comprobante t
                                      WHERE t.Caso = r.Caso AND t.CodigoSunat = '01'
                                        AND t.Serie = f.Serie AND t.Correlativo = f.Correlativo))),
  'Lote 5: el facturado neto del servicio no coincide con el de sus documentos.');

-- ----------------------------------------------------------------------------- 1. proyecto

DROP TEMPORARY TABLE IF EXISTS tmp_gbo_auditoria;
CREATE TEMPORARY TABLE tmp_gbo_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_gbo_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_gbo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_gbo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_gbo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_gbo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_gbo_ubicacion u
  JOIN tmp_gbo_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_gbo_ubicacion u
  JOIN tmp_gbo_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_gbo_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_030', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-030'
  FROM tmp_gbo_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. condición de pago

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_gbo_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_030', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-030'
  FROM tmp_gbo_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_gbo_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

-- ----------------------------------------------------------------------------- 3. observación del comprobante

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-31', 'comprobantespago', Registro, 'Observacion', Anterior, Nueva
  FROM tmp_gbo_observacion_resuelta
 WHERE NOT (Anterior <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

-- Mismo formato que la API (PATCH del comprobante).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_030', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Anterior), JSON_OBJECT('observacion', Nueva), 'migracion-030'
  FROM tmp_gbo_observacion_resuelta
 WHERE NOT (Anterior <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_gbo_observacion_resuelta o ON o.IdComprobante = cp.IdComprobante
   SET cp.Observacion = o.Nueva
 WHERE NOT (cp.Observacion <=> o.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 4. detracciones

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-23', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_gbo_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_030', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT('observacion', ObservacionNueva), 'migracion-030'
  FROM tmp_gbo_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

UPDATE detracciones d
  JOIN tmp_gbo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.Observacion = r.ObservacionNueva
 WHERE NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 5. depósitos

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-09', 'depositosbanco', Registro, 'NumeroOperacion', OperacionActual, OperacionNueva
  FROM tmp_gbo_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva)
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '030', 'H-09', 'depositosbanco', Registro, 'Canal', CanalActual, CanalNuevo
  FROM tmp_gbo_deposito_resuelto
 WHERE NOT (CanalActual <=> CanalNuevo)
 ORDER BY IdDeposito;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_030', 'ACTUALIZAR', 'deposito', CAST(IdDeposito AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionActual), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionNueva), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalNuevo), JSON_OBJECT())),
       'migracion-030'
  FROM tmp_gbo_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva) OR NOT (CanalActual <=> CanalNuevo)
 ORDER BY IdDeposito;

UPDATE depositosbanco d
  JOIN tmp_gbo_deposito_resuelto r ON r.IdDeposito = d.IdDepositoBancario
   SET d.NumeroOperacion = r.OperacionNueva,
       d.Canal = r.CanalNuevo
 WHERE NOT (d.NumeroOperacion <=> r.OperacionNueva) OR NOT (d.Canal <=> r.CanalNuevo);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_gbo_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 5: el proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_ubicacion u JOIN tmp_gbo_proyecto_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 5: falta una ubicación del proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_gbo_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 5: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_gbo_observacion_resuelta o ON o.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.Observacion <=> o.Nueva COLLATE utf8mb4_bin)),
  'Lote 5: un comprobante no quedó con la observación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_gbo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> r.EstadoEsperado OR d.NumeroConstancia IS NOT NULL
                  OR d.FechaDetraccion IS NOT NULL OR d.MontoDepositado IS NOT NULL OR d.DepositadoPor IS NOT NULL
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 5: una detracción no quedó como se confirmó.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_gbo_deposito_resuelto r
                JOIN depositosbanco d ON d.IdDepositoBancario = r.IdDeposito
               WHERE d.MontoTotalDepositado <> r.Monto OR NOT (d.NumeroOperacion <=> r.OperacionNueva)
                  OR NOT (d.Canal <=> r.CanalNuevo) OR d.FechaAbono <> r.FechaAbono OR d.IdBanco <> r.IdBanco),
  'Lote 5: un depósito no quedó con la operación y el canal del estado de cuenta.');

-- El facturado neto del proyecto es el de sus documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_gbo_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 5: el facturado neto del proyecto no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT @lote030_aplica
  OR @lote030_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote030_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote030_cliente),
  'Lote 5: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_gbo_auditoria;
DROP TEMPORARY TABLE tmp_gbo_deposito_resuelto;
DROP TEMPORARY TABLE tmp_gbo_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_gbo_observacion_resuelta;
DROP TEMPORARY TABLE tmp_gbo_condicion_resuelta;
DROP TEMPORARY TABLE tmp_gbo_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_gbo_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_gbo_deposito;
DROP TEMPORARY TABLE tmp_gbo_detraccion;
DROP TEMPORARY TABLE tmp_gbo_observacion;
DROP TEMPORARY TABLE tmp_gbo_condicion;
DROP TEMPORARY TABLE tmp_gbo_comprobante;
DROP TEMPORARY TABLE tmp_gbo_ubicacion;
DROP TEMPORARY TABLE tmp_gbo_proyecto;
DROP TEMPORARY TABLE tmp_gbo_cliente;

COMMIT;
