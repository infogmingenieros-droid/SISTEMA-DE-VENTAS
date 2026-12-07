-- =============================================================================
-- 033_lote8_consejo_fiscal.sql
--
-- Objetivo : lote 8, carpeta CONTRATOS/MONITOREO DE VENTILACION: SECRETARIA TECNICA DEL
--            CONSEJO FISCAL (MEF, RUC 20601644691), con los datos que Eleazar verificó el
--            2026-12-07 en la orden de servicio, el PDF de SUNAT de E001-210, la constancia
--            SPOT y el estado de cuenta del BCP de octubre de 2022.
--            Diagnóstico previo: docs/db/verificacion_lote8_consejo_fiscal.sql (solo lectura).
--
--   1. Proyecto (H-13), con el mismo ID: «MONITOREO OCUPACIONAL TECNICO» pasa a su nombre
--      oficial, con ámbito en Magdalena del Mar (150120) y línea SST. La línea VIAL venía de
--      clasificar el texto «EVALUACION-DISEÑO» como evaluación de diseño vial (migraciones 018
--      y 019), pero el servicio es un estudio de ventilación con monitoreo y medición de CO2.
--   2. Contrato (H-14): la Orden de Servicio N° 0000101 del 20/09/2022, por S/ 5,664.00 con
--      IGV, sin fecha de inicio ni de fin (la orden no las indica), con E001-210 (100 %).
--   3. Catálogo: la línea de E001-210 pasa de «Evaluación de diseño» (VIAL) a «Monitoreo
--      ocupacional» (SST). El tipo de entregable VIAL sigue activo en el catálogo.
--   4. H-18: E001-210 es al crédito, con 1 cuota al 13/10/2022 por S/ 4,984.00 (total menos
--      la detracción), como dice su PDF.
--   5. H-21: su detracción registrada la depositó el cliente, con el código 022 y el número
--      de operación de su constancia.
--   6. H-09: el abono del 18/10/2022 (BCP) registra su número de operación (985153) y su canal
--      (transferencia: giro SIAF del Banco de la Nación). El monto, la fecha, el voucher (el
--      estado de cuenta mensual, compartido con el abono de E001-208 de otro cliente) y la
--      cuenta de destino no cambian.
--   Sin cambios: el cliente, su dirección, la descripción (igual al PDF), los montos, el pago,
--   la constancia y el saldo.
--
-- Antes de cambiar nada verifica el cliente por RUC y su facturado neto total; el proyecto
-- por su cliente y su nombre actual (o el oficial, si ya se aplicó), su línea (la anterior o
-- la nueva), que no tenga otros clientes ni otra ubicación; el comprobante por tipo, serie y
-- número, su cliente, su proyecto, su contrato y el entregable de sus líneas (el anterior o el
-- nuevo), sin notas de crédito; que el proyecto no tenga otros comprobantes; el contrato; la
-- condición de pago y las cuotas; la detracción y el depósito con su valor anterior (o el
-- nuevo); y que la factura sume el importe de la orden. Si algo no coincide, se detiene sin
-- cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_033», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '033'): restaurar el nombre y la línea del
--            proyecto, el entregable, la condición de pago, la detracción y el depósito;
--            borrar la cuota y la ubicación, y el contrato (desvinculando antes la factura).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_cf_cliente;
CREATE TEMPORARY TABLE tmp_cf_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente (no cambia)'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_cliente (Ruc, Neto) VALUES
  ('20601644691', 5664.00);

DROP TEMPORARY TABLE IF EXISTS tmp_cf_proyecto;
CREATE TEMPORARY TABLE tmp_cf_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  LineaAnterior VARCHAR(20)      NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado del servicio'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_proyecto (Caso, NombreActual, NombreOficial, LineaAnterior, Linea, Neto) VALUES
  (1, 'MONITOREO OCUPACIONAL TECNICO', 'Estudio del Sistema de Ventilación Mecánica y Natural para las Oficinas de la Secretaría Técnica del Consejo Fiscal', 'VIAL', 'SST', 5664.00);

-- Distrito de Magdalena del Mar (Lima): Calle Contralmirante Montero N° 411, Of. 1402.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_ubicacion;
CREATE TEMPORARY TABLE tmp_cf_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '150120');

-- Contrato principal: la orden de servicio (monto con IGV; su factura suma el 100 %).
DROP TEMPORARY TABLE IF EXISTS tmp_cf_contrato;
CREATE TEMPORARY TABLE tmp_cf_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Numero           VARCHAR(150)     NOT NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  Observacion      VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_contrato (Caso, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Observacion) VALUES
  (1, 'OS-0000101', 'Servicio de Estudio del Sistema de Ventilación Mecánica y Natural para las Oficinas de la Secretaría Técnica del Consejo Fiscal (evaluación y propuesta de mejoramiento de instalaciones de ventilación: dimensionamiento, trazado de ductos y rejillas, croquis, monitoreo de ventilación natural/mecánica, inspección de filtros/ductos y medición de CO2)', '2022-09-20', NULL, NULL, 5664.00, 'Orden de Servicio N° 0000101 (UE 011 MEF - Secretaría Técnica del Consejo Fiscal, Exp. SIAF 0000000143, Cuadro Adquisición 000102, Proceso ASP, Cód. SIGA 071100388296, Nro. Identificación 001649). Lugar: Calle Contralmirante Montero N° 411, Of. 1402, Magdalena del Mar, Lima.');

-- Todos los comprobantes del proyecto, con su caso y el entregable de todas sus líneas: el
-- anterior y el nuevo (iguales si no cambia).
DROP TEMPORARY TABLE IF EXISTS tmp_cf_comprobante;
CREATE TEMPORARY TABLE tmp_cf_comprobante (
  CodigoSunat        CHAR(2)          NOT NULL,
  Serie              CHAR(4)          NOT NULL,
  Correlativo        INT              NOT NULL,
  Caso               TINYINT UNSIGNED NOT NULL,
  LineaAnterior      VARCHAR(20)      NOT NULL,
  EntregableAnterior VARCHAR(30)      NOT NULL,
  Linea              VARCHAR(20)      NOT NULL,
  Entregable         VARCHAR(30)      NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_comprobante (CodigoSunat, Serie, Correlativo, Caso, LineaAnterior, EntregableAnterior, Linea, Entregable) VALUES
  ('01', 'E001', 210, 1, 'VIAL', 'EVALUACION_DISENO', 'SST', 'MONITOREO');

DROP TEMPORARY TABLE IF EXISTS tmp_cf_condicion;
CREATE TEMPORARY TABLE tmp_cf_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 210, 'CREDITO');

-- Cuotas del PDF de SUNAT (suman el total menos la detracción).
DROP TEMPORARY TABLE IF EXISTS tmp_cf_cuota;
CREATE TEMPORARY TABLE tmp_cf_cuota (
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_cuota (Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('E001', 210, 1, '2022-10-13', 4984.00);

-- Detracción registrada según su constancia SPOT: la constancia, el cálculo, la fecha y el
-- monto depositado no cambian (se verifican); quién depositó, el código (022, «Otros
-- servicios empresariales») y el número de operación se completan.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_detraccion;
CREATE TEMPORARY TABLE tmp_cf_detraccion (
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

INSERT INTO tmp_cf_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 210, '181757744', 12.00, 680.00, '2022-10-18', 680.00, 'CLIENTE', '022', 'Operación 1689956504');

-- Depósito según el estado de cuenta: el abono aplicado a la factura en esa fecha y banco,
-- con su monto (no cambia), recibe su número de operación y su canal.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_deposito;
CREATE TEMPORARY TABLE tmp_cf_deposito (
  Serie          CHAR(4)       NOT NULL,
  Correlativo    INT           NOT NULL,
  Banco          VARCHAR(50)   NOT NULL,
  FechaAbono     DATE          NOT NULL,
  Monto          DECIMAL(18,2) NOT NULL,
  OperacionNueva VARCHAR(100)  NOT NULL,
  CanalNuevo     VARCHAR(20)   NOT NULL,
  PRIMARY KEY (Serie, Correlativo, Banco, FechaAbono)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_deposito (Serie, Correlativo, Banco, FechaAbono, Monto, OperacionNueva, CanalNuevo) VALUES
  ('E001', 210, 'BCP', '2022-10-18', 4984.00, '985153', 'TRANSFERENCIA');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote033_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_cf_cliente t ON t.Ruc = c.NroDocumento);
SET @lote033_aplica = @lote033_cliente IS NOT NULL;
SET @lote033_neto_cliente = (SELECT Neto FROM tmp_cf_cliente);

-- 0. Control: el facturado neto de todo el cliente.
CALL sis_exigir(
  NOT @lote033_aplica
  OR @lote033_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote033_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote033_cliente),
  'Lote 8: el facturado neto del cliente no coincide con el del diagnóstico.');

-- 1. Proyecto del lote: por su cliente y su nombre actual o, si ya se aplicó, el oficial; con
--    la línea anterior o la nueva, sin otros clientes y sin otra ubicación.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_cf_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  LineaAnterior   SMALLINT UNSIGNED NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_proyecto_resuelto
  (Caso, IdProyecto, NombreOficial, LineaActual, LineaAnterior, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, p.IdLineaServicio, la.IdLineaServicio, t.Linea,
       l.IdLineaServicio, t.Neto
  FROM tmp_cf_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote033_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote033_casos = (SELECT COUNT(*) FROM tmp_cf_proyecto);

CALL sis_exigir(
  NOT @lote033_aplica
  OR (SELECT COUNT(*) = @lote033_casos AND COUNT(DISTINCT Caso) = @lote033_casos
           AND COUNT(DISTINCT IdProyecto) = @lote033_casos
        FROM tmp_cf_proyecto_resuelto),
  'Lote 8: el proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_proyecto_resuelto WHERE IdLineaServicio IS NULL OR LineaAnterior IS NULL),
  'Lote 8: una línea de servicio indicada no existe en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_proyecto_resuelto
               WHERE NOT (LineaActual <=> LineaAnterior OR LineaActual <=> IdLineaServicio)),
  'Lote 8: el proyecto no tiene la línea de servicio anterior ni la nueva.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote033_cliente),
  'Lote 8: el proyecto está vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_cf_ubicacion u WHERE u.Caso = r.Caso AND u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 8: el proyecto ya tiene otra ubicación.');

-- 2. Comprobantes del lote: existen, son del cliente, están en el proyecto de su caso, sin
--    notas de crédito, y cada línea tiene el entregable anterior o, si ya se aplicó, el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_cf_comprobante_resuelto (
  IdComprobante    INT               NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)           NOT NULL,
  Registro         VARCHAR(100)      NOT NULL,
  Caso             TINYINT UNSIGNED  NOT NULL,
  IdContratante    INT               NOT NULL,
  IdProyecto       INT               NULL,
  ProyectoCaso     INT               NOT NULL,
  Total            DECIMAL(18,2)     NOT NULL,
  ContratoAnterior INT               NULL,
  ContratoNuevo    INT               NULL,
  IdAnterior       SMALLINT UNSIGNED NULL,
  IdNuevo          SMALLINT UNSIGNED NULL,
  CodigoAnterior   VARCHAR(60)       NOT NULL,
  CodigoNuevo      VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_comprobante_resuelto
  (IdComprobante, CodigoSunat, Registro, Caso, IdContratante, IdProyecto, ProyectoCaso, Total, ContratoAnterior,
   IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, t.CodigoSunat, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso,
       cp.IdContratante, cp.IdProyecto, r.IdProyecto, cp.Total, cp.IdContratoProyecto,
       ea.IdTipoEntregable, en.IdTipoEntregable,
       CONCAT(t.LineaAnterior, '/', t.EntregableAnterior), CONCAT(t.Linea, '/', t.Entregable)
  FROM tmp_cf_comprobante t
  JOIN tmp_cf_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.EntregableAnterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Entregable;

SET @lote033_comprobantes = (SELECT COUNT(*) FROM tmp_cf_comprobante);

CALL sis_exigir(
  NOT @lote033_aplica
  OR (SELECT COUNT(*) = @lote033_comprobantes FROM tmp_cf_comprobante_resuelto),
  'Lote 8: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_comprobante WHERE CodigoSunat <> '01'),
  'Lote 8: solo una factura se vincula a la orden de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_comprobante_resuelto WHERE IdContratante <> @lote033_cliente),
  'Lote 8: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_comprobante_resuelto WHERE NOT (IdProyecto <=> ProyectoCaso)),
  'Lote 8: algún comprobante del lote no está en el proyecto de su caso.');

-- Todo comprobante del proyecto del lote figura en el lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto IN (SELECT IdProyecto FROM tmp_cf_proyecto_resuelto)
       AND NOT EXISTS (SELECT 1 FROM tmp_cf_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 8: el proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_cf_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)),
  'Lote 8: un comprobante del lote tiene notas de crédito.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_comprobante_resuelto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Lote 8: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdAnterior OR cc.IdTipoEntregable <=> c.IdNuevo))),
  'Lote 8: una línea de un comprobante del lote no tiene el entregable anterior ni el nuevo.');

-- 3. Contrato: la orden no está registrada para el cliente en otro proyecto; si ya existe
--    (principal del proyecto, con su número) tiene el mismo monto y fecha, y el proyecto no
--    tiene otros contratos. La factura no tiene contrato o ya tiene el del lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_cf_contrato g ON c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin
      JOIN tmp_cf_proyecto_resuelto r ON r.Caso = g.Caso
     WHERE c.IdContratante1 = @lote033_cliente AND c.IdProyecto <> r.IdProyecto),
  'Lote 8: la orden de servicio ya está registrada en otro proyecto.');

DROP TEMPORARY TABLE IF EXISTS tmp_cf_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_cf_contrato_resuelto (
  Caso       TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto INT              NOT NULL,
  IdContrato INT              NULL,
  Nuevo      TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_contrato_resuelto (Caso, IdProyecto, IdContrato)
SELECT g.Caso, r.IdProyecto,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = @lote033_cliente
           AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
  FROM tmp_cf_contrato g
  JOIN tmp_cf_proyecto_resuelto r ON r.Caso = g.Caso;

SET @lote033_contratos = (SELECT COUNT(*) FROM tmp_cf_contrato);

CALL sis_exigir(
  NOT @lote033_aplica OR (SELECT COUNT(*) = @lote033_contratos FROM tmp_cf_contrato_resuelto),
  'Lote 8: la orden de servicio no corresponde a ningún proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_cf_contrato_resuelto x ON x.IdProyecto = c.IdProyecto
     WHERE NOT (c.IdContratoProyecto <=> x.IdContrato)),
  'Lote 8: el proyecto ya tiene contratos o adendas distintos al del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_cf_contrato g ON g.Caso = x.Caso
     WHERE NOT (c.ImporteTotal <=> g.ImporteTotal) OR NOT (c.FechaSuscripcion <=> g.FechaSuscripcion)
        OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 8: la orden de servicio ya existe con otro monto, otra fecha, otra moneda o inactiva.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.ContratoAnterior <=> (SELECT x.IdContrato FROM tmp_cf_contrato_resuelto x WHERE x.Caso = c.Caso))),
  'Lote 8: un comprobante del lote ya está vinculado a otro contrato.');

-- Los montos no cambian: las facturas suman el importe de la orden y el neto del servicio.
CALL sis_exigir(
  NOT @lote033_aplica
  OR NOT EXISTS (
    SELECT 1 FROM tmp_cf_contrato g
     WHERE g.ImporteTotal <> (SELECT COALESCE(SUM(c.Total), 0) FROM tmp_cf_comprobante_resuelto c
                               WHERE c.Caso = g.Caso)),
  'Lote 8: las facturas de la orden de servicio no suman su importe total.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(c.Total), 0) FROM tmp_cf_comprobante_resuelto c
                       WHERE c.Caso = r.Caso)),
  'Lote 8: el facturado neto del servicio no coincide con el de sus documentos.');

-- 4. Condición de pago: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_cf_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.CondicionPago, t.Condicion
  FROM tmp_cf_condicion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote033_cliente;

SET @lote033_condiciones = (SELECT COUNT(*) FROM tmp_cf_condicion);

CALL sis_exigir(
  NOT @lote033_aplica OR (SELECT COUNT(*) = @lote033_condiciones FROM tmp_cf_condicion_resuelta),
  'Lote 8: alguna factura con condición de pago del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 8: una factura del lote ya tiene otra condición de pago.');

-- 5. Cuotas: la factura no tiene ninguna o ya tiene exactamente las del lote, que suman el
--    total menos la detracción, y su condición es al crédito.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_cf_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_cf_cuota t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote033_cliente;

SET @lote033_cuotas = (SELECT COUNT(*) FROM tmp_cf_cuota);

CALL sis_exigir(
  NOT @lote033_aplica OR (SELECT COUNT(*) = @lote033_cuotas FROM tmp_cf_cuota_resuelta),
  'Lote 8: alguna factura con cuotas del lote no existe o es de otro cliente.');

DROP TEMPORARY TABLE IF EXISTS tmp_cf_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_cf_cuota_comprobante (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Cuotas        INT           NOT NULL,
  Suma          DECIMAL(18,2) NOT NULL,
  Existentes    INT           NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_cuota_comprobante (IdComprobante, Registro, Cuotas, Suma)
SELECT IdComprobante, MIN(Registro), COUNT(*), SUM(Monto)
  FROM tmp_cf_cuota_resuelta
 GROUP BY IdComprobante;

UPDATE tmp_cf_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_cf_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_cf_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 8: una factura del lote ya tiene otras cuotas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_cuota_comprobante k
      JOIN comprobantespago cp ON cp.IdComprobante = k.IdComprobante
      LEFT JOIN detracciones d ON d.IdComprobante = k.IdComprobante
     WHERE k.Suma <> cp.Total - COALESCE(d.MontoDetraccion, 0)),
  'Lote 8: las cuotas de una factura no suman el total menos la detracción.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_cuota_comprobante k
     WHERE NOT EXISTS (SELECT 1 FROM tmp_cf_condicion_resuelta c
                        WHERE c.IdComprobante = k.IdComprobante AND c.Nueva = 'CREDITO')),
  'Lote 8: una factura con cuotas no queda al crédito.');

-- 6. Detracción: registrada con la constancia, el cálculo, la fecha y el monto depositado de
--    su constancia; quién depositó, el código y la observación están vacíos o ya son los
--    nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_cf_detraccion_resuelta (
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

INSERT INTO tmp_cf_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion, MontoDepositado,
   PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado, MontoEsperado,
   FechaEsperada, DepositadoEsperado, PorNuevo, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), d.Estado, d.NumeroConstancia,
       d.PorcentajeDetraccion, d.MontoDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor,
       d.CodigoBienServicio, d.Observacion, t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito,
       t.MontoDepositado, t.DepositadoPor, t.Codigo, t.Observacion
  FROM tmp_cf_detraccion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote033_cliente
  JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

SET @lote033_detracciones = (SELECT COUNT(*) FROM tmp_cf_detraccion);

CALL sis_exigir(
  NOT @lote033_aplica OR (SELECT COUNT(*) = @lote033_detracciones FROM tmp_cf_detraccion_resuelta),
  'Lote 8: alguna detracción del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 8: la detracción no tiene la constancia, el cálculo, el depósito, el depositante o la observación esperados.');

-- 7. Depósito: el único abono vigente aplicado a la factura en esa fecha y banco, aplicado
--    solo a ella y por su monto; sin operación ni canal, o ya con los nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_cf_deposito_resuelto;
CREATE TEMPORARY TABLE tmp_cf_deposito_resuelto (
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

INSERT INTO tmp_cf_deposito_resuelto
  (IdDeposito, IdBanco, Registro, FechaAbono, MontoActual, AplicadoActual, OperacionActual, CanalActual,
   Monto, OperacionNueva, CanalNuevo, Aplicaciones)
SELECT d.IdDepositoBancario, d.IdBanco,
       CONCAT('deposito ', d.IdDepositoBancario, ' (01-', cp.Serie, '-', cp.Correlativo, ')'), d.FechaAbono,
       d.MontoTotalDepositado, pg.MontoAplicado, d.NumeroOperacion, d.Canal, t.Monto, t.OperacionNueva,
       t.CanalNuevo, (SELECT COUNT(*) FROM pagosfactura p2 WHERE p2.IdDepositoBancario = d.IdDepositoBancario)
  FROM tmp_cf_deposito t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote033_cliente
  JOIN pagosfactura pg ON pg.IdComprobante = cp.IdComprobante
  JOIN depositosbanco d
    ON d.IdDepositoBancario = pg.IdDepositoBancario AND d.FechaAbono = t.FechaAbono AND d.Estado = 'VIGENTE'
  JOIN bancos b ON b.IdBanco = d.IdBanco AND b.descripcion = t.Banco;

SET @lote033_depositos = (SELECT COUNT(*) FROM tmp_cf_deposito);

CALL sis_exigir(
  NOT @lote033_aplica OR (SELECT COUNT(*) = @lote033_depositos FROM tmp_cf_deposito_resuelto),
  'Lote 8: el depósito del lote no se encontró (factura, banco y fecha) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_deposito_resuelto
     WHERE Aplicaciones <> 1 OR MontoActual <> Monto OR AplicadoActual <> Monto
        OR NOT (OperacionActual IS NULL OR OperacionActual = OperacionNueva)
        OR NOT (CanalActual IS NULL OR CanalActual = CanalNuevo)),
  'Lote 8: el depósito del lote no tiene el monto, la aplicación, la operación o el canal esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_deposito_resuelto r
      JOIN depositosbanco d
        ON d.IdBanco = r.IdBanco AND d.FechaAbono = r.FechaAbono AND d.OperacionVigente = r.OperacionNueva
     WHERE d.IdDepositoBancario <> r.IdDeposito),
  'Lote 8: el número de operación ya lo usa otro depósito vigente del mismo banco y fecha.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_deposito_resuelto r
      JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = r.IdDeposito
     WHERE m.Monto <> r.Monto OR m.FechaOperacion <> r.FechaAbono),
  'Lote 8: el depósito del lote está conciliado con otro abono del estado de cuenta.');

-- ----------------------------------------------------------------------------- 1. proyecto (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_cf_auditoria;
CREATE TEMPORARY TABLE tmp_cf_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin OR NOT (p.IdLineaServicio <=> r.IdLineaServicio);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_cf_ubicacion u
  JOIN tmp_cf_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_cf_ubicacion u
  JOIN tmp_cf_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_cf_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-033'
  FROM tmp_cf_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. contrato (H-14)

UPDATE tmp_cf_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, @lote033_cliente, 'PRINCIPAL', NULL, g.Numero, g.Objeto,
       g.FechaSuscripcion, g.FechaInicio, g.FechaFin, g.ImporteTotal, NULL, 'PEN', g.Observacion, 'A'
  FROM tmp_cf_contrato_resuelto x
  JOIN tmp_cf_contrato g ON g.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_cf_contrato_resuelto x
  JOIN tmp_cf_contrato g ON g.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante1 = @lote033_cliente
                          AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 8: no se pudo crear la orden de servicio del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM tmp_cf_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-033'
  FROM tmp_cf_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- La factura pasa a la orden de su caso.
UPDATE tmp_cf_comprobante_resuelto c
  JOIN tmp_cf_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ContratoNuevo = x.IdContrato;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_cf_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-033'
  FROM tmp_cf_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_cf_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 3. entregable (catálogo)

DROP TEMPORARY TABLE IF EXISTS tmp_cf_linea;
CREATE TEMPORARY TABLE tmp_cf_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cf_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdAnterior, c.IdNuevo, c.CodigoAnterior, c.CodigoNuevo
  FROM tmp_cf_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdAnterior
 WHERE c.IdAnterior <> c.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_cf_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-033'
  FROM tmp_cf_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_cf_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 4. condición y cuotas (H-18)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_cf_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-033'
  FROM tmp_cf_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_cf_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_cf_cuota_resuelta r
  JOIN tmp_cf_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-033'
  FROM tmp_cf_cuota_resuelta r
  JOIN tmp_cf_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_cf_cuota_resuelta r
  JOIN tmp_cf_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 5. detracción (H-21)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_cf_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_cf_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_cf_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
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
       'migracion-033'
  FROM tmp_cf_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

UPDATE detracciones d
  JOIN tmp_cf_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 6. depósito (H-09)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-09', 'depositosbanco', Registro, 'NumeroOperacion', OperacionActual, OperacionNueva
  FROM tmp_cf_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva)
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '033', 'H-09', 'depositosbanco', Registro, 'Canal', CanalActual, CanalNuevo
  FROM tmp_cf_deposito_resuelto
 WHERE NOT (CanalActual <=> CanalNuevo)
 ORDER BY IdDeposito;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_033', 'ACTUALIZAR', 'deposito', CAST(IdDeposito AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionActual), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionNueva), JSON_OBJECT()),
         IF(NOT (CanalActual <=> CanalNuevo), JSON_OBJECT('canal', CanalNuevo), JSON_OBJECT())),
       'migracion-033'
  FROM tmp_cf_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva) OR NOT (CanalActual <=> CanalNuevo)
 ORDER BY IdDeposito;

UPDATE depositosbanco d
  JOIN tmp_cf_deposito_resuelto r ON r.IdDeposito = d.IdDepositoBancario
   SET d.NumeroOperacion = r.OperacionNueva,
       d.Canal = r.CanalNuevo
 WHERE NOT (d.NumeroOperacion <=> r.OperacionNueva) OR NOT (d.Canal <=> r.CanalNuevo);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 8: el proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_proyecto_resuelto r
               WHERE (SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                        FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                     <> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                           FROM tmp_cf_ubicacion u WHERE u.Caso = r.Caso)),
  'Lote 8: el proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_cf_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote033_cliente),
  'Lote 8: el proyecto quedó vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_cf_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> @lote033_cliente OR NOT (cp.IdProyecto <=> c.ProyectoCaso)
                  OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo)),
  'Lote 8: un comprobante no quedó con su cliente, su proyecto o su orden de servicio.');

-- La orden de servicio queda facturada al 100 %.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_contrato_resuelto x
      JOIN tmp_cf_contrato g ON g.Caso = x.Caso
     WHERE g.ImporteTotal <> (SELECT COALESCE(SUM(cp.Total), 0) FROM comprobantespago cp
                               WHERE cp.IdContratoProyecto = x.IdContrato)),
  'Lote 8: las facturas de la orden de servicio no suman su importe total.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_cf_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdNuevo)),
  'Lote 8: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_cf_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 8: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_cuota_comprobante k
               WHERE k.Cuotas <> (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante))
  AND NOT EXISTS (SELECT 1 FROM tmp_cf_cuota_resuelta r
                   WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                                      WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                                        AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 8: una factura no quedó con las cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_cf_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado)
                  OR NOT (d.DepositadoPor <=> r.PorNuevo) OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 8: la detracción no quedó con los datos de su constancia.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cf_deposito_resuelto r
                JOIN depositosbanco d ON d.IdDepositoBancario = r.IdDeposito
               WHERE d.MontoTotalDepositado <> r.Monto OR NOT (d.NumeroOperacion <=> r.OperacionNueva)
                  OR NOT (d.Canal <=> r.CanalNuevo) OR d.FechaAbono <> r.FechaAbono OR d.IdBanco <> r.IdBanco),
  'Lote 8: el depósito no quedó con la operación y el canal del estado de cuenta.');

-- El facturado neto del proyecto es el de sus documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cf_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 8: el facturado neto del proyecto no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT @lote033_aplica
  OR @lote033_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote033_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote033_cliente),
  'Lote 8: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_cf_auditoria;
DROP TEMPORARY TABLE tmp_cf_linea;
DROP TEMPORARY TABLE tmp_cf_deposito_resuelto;
DROP TEMPORARY TABLE tmp_cf_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_cf_cuota_comprobante;
DROP TEMPORARY TABLE tmp_cf_cuota_resuelta;
DROP TEMPORARY TABLE tmp_cf_condicion_resuelta;
DROP TEMPORARY TABLE tmp_cf_contrato_resuelto;
DROP TEMPORARY TABLE tmp_cf_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_cf_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_cf_deposito;
DROP TEMPORARY TABLE tmp_cf_detraccion;
DROP TEMPORARY TABLE tmp_cf_cuota;
DROP TEMPORARY TABLE tmp_cf_condicion;
DROP TEMPORARY TABLE tmp_cf_comprobante;
DROP TEMPORARY TABLE tmp_cf_contrato;
DROP TEMPORARY TABLE tmp_cf_ubicacion;
DROP TEMPORARY TABLE tmp_cf_proyecto;
DROP TEMPORARY TABLE tmp_cf_cliente;

COMMIT;
