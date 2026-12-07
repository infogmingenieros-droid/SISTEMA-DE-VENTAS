-- =============================================================================
-- 029_lote4_fcisa.sql
--
-- Objetivo : lote 4, FC INGENIERIA Y SERVICIOS AMBIENTALES S.A.C. (FCISA, RUC 20543616967),
--            con los datos que Eleazar verificó el 2026-12-07 en los PDF de SUNAT, el contrato
--            firmado, las constancias SPOT y el estado de cuenta del BBVA.
--            Diagnóstico previo: docs/db/verificacion_lote4_fcisa.sql (solo lectura).
--
--   1. Proyectos (H-13), sin IDs nuevos: nombre oficial y ámbito de sus 2 servicios (la línea
--      ya es PAC). Quebrada León queda sin ámbito: su factura no lo indica.
--   2. Contrato (H-14): el principal de la Vía Expresa Santa Rosa, sin número (el contrato no
--      lo consigna), por S/ 275,133.50 con IGV, con sus 2 facturas. Quebrada León no tiene.
--   3. Catálogo: E001-195 pasa de «Servicio PAC» a «Expedientes individuales».
--   4. H-18: E001-189 al contado; E001-195 y E001-212 al crédito, con la cuota de su PDF.
--   5. H-22 y H-21: la detracción de E001-212 queda registrada con su constancia SPOT; las
--      de E001-189 y E001-195 indican quién depositó y su código.
--   6. H-09: el abono del 14/02/2022 de E001-189 fue de S/ 10,529.38 (estado de cuenta del
--      BBVA, operación 1061), no de S/ 10,529.00: se corrigen el depósito y su aplicación.
--   Los vouchers de los depósitos de E001-195 y E001-212 son estados de cuenta mensuales que
--   también respaldan abonos de otros clientes: no se cambian.
--
-- Antes de cambiar nada verifica el cliente por RUC y su facturado neto total; cada proyecto
-- por su nombre actual (o el oficial, si ya se aplicó); cada comprobante por tipo, serie y
-- número, su cliente y su proyecto, y que ningún proyecto del lote tenga comprobantes fuera
-- de él; el contrato; la condición de pago, las cuotas, el entregable, las detracciones y el
-- depósito con su valor anterior (o el nuevo); y el facturado neto de cada servicio. Si algo
-- no coincide, se detiene sin cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_029», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '029'): restaurar nombres, entregable, condición
--            de pago, detracciones, depósito y aplicación; borrar las cuotas, las ubicaciones y
--            el contrato (desvinculando antes sus facturas).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_cliente;
CREATE TEMPORARY TABLE tmp_fcisa_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_cliente (Ruc, Neto) VALUES
  ('20543616967', 82501.12);

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_proyecto;
CREATE TEMPORARY TABLE tmp_fcisa_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado: facturas menos lo que afectan sus NC'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_proyecto (Caso, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'V.E. STA. ROSA', 'Plan de Afectaciones, Interferencias, Permisología y Trabajo de Campo - Vía Expresa Santa Rosa (Ruta PE-20I): Expediente Liberación y Reasentamiento', 'PAC', 80813.72),
  (2, 'QUEBRADA LEÓN', 'Elaboración de 26 Expedientes y Búsqueda Catastral - Proyecto Quebrada León (P008-07-2021-BESALCO-05)', 'PAC', 1687.40);

-- Cláusula 4.1.5 c) del contrato: municipalidades de Callao, Bellavista y La Perla.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_ubicacion;
CREATE TEMPORARY TABLE tmp_fcisa_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '070101'), (1, '070102'), (1, '070104');

-- Todos los comprobantes de los proyectos del lote, con el caso al que pertenecen.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_comprobante;
CREATE TEMPORARY TABLE tmp_fcisa_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Contrato    VARCHAR(20)      NULL COMMENT 'PRINCIPAL: la factura se vincula al contrato principal del caso',
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_comprobante (CodigoSunat, Serie, Correlativo, Caso, Contrato) VALUES
  ('01', 'E001', 189, 1, 'PRINCIPAL'), ('01', 'E001', 212, 1, 'PRINCIPAL'),
  ('01', 'E001', 195, 2, NULL);

-- Contrato principal (leído del PDF firmado), sin adendas. Numero NULL: el contrato no lo
-- consigna (003-SE8326-004 es el del contrato principal de FCISA, va en la observación).
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_contrato;
CREATE TEMPORARY TABLE tmp_fcisa_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Numero           VARCHAR(150)     NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  Observacion      VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_contrato (Caso, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Observacion) VALUES
  (1, NULL, 'Elaboración del Plan de Afectaciones, Interferencias, Permisología y Trabajo de Campo para el Proyecto ''VÍA EXPRESA SANTA ROSA - EXPEDIENTE LIBERACIÓN Y REASENTAMIENTO''', '2021-12-02', '2021-12-01', NULL, 275133.50, 'Monto pactado: S/ 233,163.98 más IGV (Interferencias S/ 90,384.00; Liberación y Reasentamiento S/ 104,992.32; Permisos S/ 37,787.66). Plazo: 130 días calendario. Subcontrato vinculado al Contrato Principal N° 003-SE8326-004 (Consorcio Santa Rosa - Airtificial - TYPSA / Provías Nacional). La factura E001-212 menciona ''ADENDA'', pero no obra documento de adenda en archivo.');

-- Entregable de todas las líneas de cada comprobante: de LineaAnterior/Anterior a LineaNueva/Nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_entregable;
CREATE TEMPORARY TABLE tmp_fcisa_entregable (
  CodigoSunat   CHAR(2)     NOT NULL,
  Serie         CHAR(4)     NOT NULL,
  Correlativo   INT         NOT NULL,
  LineaAnterior VARCHAR(20) NOT NULL,
  Anterior      VARCHAR(30) NOT NULL,
  LineaNueva    VARCHAR(20) NOT NULL,
  Nuevo         VARCHAR(30) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_entregable (CodigoSunat, Serie, Correlativo, LineaAnterior, Anterior, LineaNueva, Nuevo) VALUES
  ('01', 'E001', 195, 'PAC', 'GENERAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL');

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_condicion;
CREATE TEMPORARY TABLE tmp_fcisa_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 189, 'CONTADO'),
  ('E001', 195, 'CREDITO'),
  ('E001', 212, 'CREDITO');

-- Cuotas de las facturas al crédito, las de su PDF (suman el total menos la detracción).
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_cuota;
CREATE TEMPORARY TABLE tmp_fcisa_cuota (
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_cuota (Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('E001', 195, 1, '2022-03-15', 1485.40),
  ('E001', 212, 1, '2022-11-24', 10586.34);

-- Detracciones según su constancia SPOT: el estado final de cada una. Una columna vacía o
-- con su valor final se completa; Observacion es la final (NULL: sin observación).
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_detraccion;
CREATE TEMPORARY TABLE tmp_fcisa_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  DepositadoPor   VARCHAR(10)   NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_detraccion (Serie, Correlativo, Constancia, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 189, '197194597', 8254.00, '2023-04-19', 8254.00, 'CLIENTE', '022', NULL),
  ('E001', 195, '184681473', 202.00, '2022-11-25', 202.00, 'CLIENTE', '022', NULL),
  ('E001', 212, '183930165', 1444.00, '2022-11-11', 1444.00, 'CLIENTE', '022', 'Operación 1702054944, periodo 202210 (constancia SPOT del 11/11/2022 16:32:34)');

-- Observación que dejó la migración 021 en la detracción pendiente de E001-212 (se reemplaza).
SET @lote029_observacion_anterior = 'El Excel enlaza la constancia, sin número ni fecha: registrarla desde el documento o el extracto del Banco de la Nación.';

-- Depósito por corregir según el estado de cuenta: el abono aplicado a la factura en esa
-- fecha y banco pasa de MontoAnterior a MontoNuevo, con su número de operación.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_deposito;
CREATE TEMPORARY TABLE tmp_fcisa_deposito (
  Serie          CHAR(4)       NOT NULL,
  Correlativo    INT           NOT NULL,
  Banco          VARCHAR(50)   NOT NULL,
  FechaAbono     DATE          NOT NULL,
  MontoAnterior  DECIMAL(18,2) NOT NULL,
  MontoNuevo     DECIMAL(18,2) NOT NULL,
  OperacionNueva VARCHAR(100)  NOT NULL,
  PRIMARY KEY (Serie, Correlativo, Banco, FechaAbono)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_deposito (Serie, Correlativo, Banco, FechaAbono, MontoAnterior, MontoNuevo, OperacionNueva) VALUES
  ('E001', 189, 'BBVA', '2022-02-14', 10529.00, 10529.38, '1061');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote029_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_fcisa_cliente t ON t.Ruc = c.NroDocumento);
SET @lote029_aplica = @lote029_cliente IS NOT NULL;
SET @lote029_neto_cliente = (SELECT Neto FROM tmp_fcisa_cliente);

-- 0. Control: el facturado neto de todo el cliente.
CALL sis_exigir(
  NOT @lote029_aplica
  OR @lote029_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote029_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote029_cliente),
  'Lote 4: el facturado neto del cliente no coincide con el del diagnóstico.');

-- 1. Proyectos del lote: por su nombre actual o, si ya se aplicó, por el oficial.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_fcisa_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio, t.Neto
  FROM tmp_fcisa_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote029_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote029_casos = (SELECT COUNT(*) FROM tmp_fcisa_proyecto);

CALL sis_exigir(
  NOT @lote029_aplica
  OR (SELECT COUNT(*) = @lote029_casos AND COUNT(DISTINCT Caso) = @lote029_casos
           AND COUNT(DISTINCT IdProyecto) = @lote029_casos
        FROM tmp_fcisa_proyecto_resuelto),
  'Lote 4: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_proyecto_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 4: una línea de servicio indicada no existe en el catálogo.');

-- 2. Comprobantes del lote: existen, son del cliente y ya están en el proyecto de su caso.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_fcisa_comprobante_resuelto (
  IdComprobante    INT              NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)          NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  Caso             TINYINT UNSIGNED NOT NULL,
  Contrato         VARCHAR(20)      NULL,
  IdContratante    INT              NOT NULL,
  IdProyecto       INT              NULL,
  ProyectoCaso     INT              NOT NULL,
  ContratoAnterior INT              NULL,
  ContratoNuevo    INT              NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_comprobante_resuelto
  (IdComprobante, CodigoSunat, Registro, Caso, Contrato, IdContratante, IdProyecto, ProyectoCaso, ContratoAnterior)
SELECT cp.IdComprobante, t.CodigoSunat, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso,
       t.Contrato, cp.IdContratante, cp.IdProyecto, r.IdProyecto, cp.IdContratoProyecto
  FROM tmp_fcisa_comprobante t
  JOIN tmp_fcisa_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo;

SET @lote029_comprobantes = (SELECT COUNT(*) FROM tmp_fcisa_comprobante);

CALL sis_exigir(
  NOT @lote029_aplica
  OR (SELECT COUNT(*) = @lote029_comprobantes FROM tmp_fcisa_comprobante_resuelto),
  'Lote 4: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_comprobante_resuelto WHERE IdContratante <> @lote029_cliente),
  'Lote 4: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_comprobante_resuelto WHERE NOT (IdProyecto <=> ProyectoCaso)),
  'Lote 4: algún comprobante del lote no está en el proyecto de su caso.');

-- Todo comprobante de los proyectos del lote figura en el lote (ninguno queda donde no va).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto IN (SELECT IdProyecto FROM tmp_fcisa_proyecto_resuelto)
       AND NOT EXISTS (SELECT 1 FROM tmp_fcisa_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 4: un proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_comprobante WHERE Contrato IS NOT NULL AND (Contrato <> 'PRINCIPAL' OR CodigoSunat <> '01')),
  'Lote 4: solo una factura se vincula, y solo al contrato principal.');

-- 3. Contrato: si ya existe (principal de su proyecto con el mismo número, o ambos sin
--    número), con el mismo monto y fecha de suscripción; su proyecto no tiene otros contratos.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_fcisa_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_contrato_resuelto (Caso, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, r.IdProyecto, @lote029_cliente,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = @lote029_cliente
           AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto <=> k.Numero COLLATE utf8mb4_bin)
  FROM tmp_fcisa_contrato k
  JOIN tmp_fcisa_proyecto_resuelto r ON r.Caso = k.Caso;

SET @lote029_contratos = (SELECT COUNT(*) FROM tmp_fcisa_contrato);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_contratos FROM tmp_fcisa_contrato_resuelto),
  'Lote 4: el contrato no corresponde a ningún proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_fcisa_contrato_resuelto x ON x.IdProyecto = c.IdProyecto
     WHERE NOT (c.IdContratoProyecto <=> x.IdContrato)),
  'Lote 4: el proyecto del contrato ya tiene contratos o adendas distintos al del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_fcisa_contrato k ON k.Caso = x.Caso
     WHERE NOT (c.ImporteTotal <=> k.ImporteTotal) OR NOT (c.FechaSuscripcion <=> k.FechaSuscripcion)
        OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 4: el contrato del lote ya existe con otro monto, otra fecha, otra moneda o inactivo.');

-- Una factura del lote solo puede estar sin contrato o ya en el principal de su caso.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.Contrato <=> 'PRINCIPAL'
                AND c.ContratoAnterior <=> (SELECT x.IdContrato FROM tmp_fcisa_contrato_resuelto x
                                             WHERE x.Caso = c.Caso))),
  'Lote 4: un comprobante del lote ya está vinculado a otro contrato.');

-- 4. Condición de pago: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_fcisa_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.CondicionPago, t.Condicion
  FROM tmp_fcisa_condicion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote029_cliente;

SET @lote029_condiciones = (SELECT COUNT(*) FROM tmp_fcisa_condicion);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_condiciones FROM tmp_fcisa_condicion_resuelta),
  'Lote 4: alguna factura con condición de pago del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 4: una factura del lote ya tiene otra condición de pago.');

-- 5. Cuotas: la factura no tiene ninguna o ya tiene exactamente las del lote, y suman el
--    total menos la detracción.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_fcisa_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_fcisa_cuota t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote029_cliente;

SET @lote029_cuotas = (SELECT COUNT(*) FROM tmp_fcisa_cuota);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_cuotas FROM tmp_fcisa_cuota_resuelta),
  'Lote 4: alguna factura con cuotas del lote no existe o es de otro cliente.');

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_fcisa_cuota_comprobante (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Cuotas        INT           NOT NULL,
  Suma          DECIMAL(18,2) NOT NULL,
  Existentes    INT           NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_cuota_comprobante (IdComprobante, Registro, Cuotas, Suma)
SELECT IdComprobante, MIN(Registro), COUNT(*), SUM(Monto)
  FROM tmp_fcisa_cuota_resuelta
 GROUP BY IdComprobante;

UPDATE tmp_fcisa_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_fcisa_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_fcisa_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 4: una factura del lote ya tiene otras cuotas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_cuota_comprobante k
      JOIN comprobantespago cp ON cp.IdComprobante = k.IdComprobante
      LEFT JOIN detracciones d ON d.IdComprobante = k.IdComprobante
     WHERE k.Suma <> cp.Total - COALESCE(d.MontoDetraccion, 0)),
  'Lote 4: las cuotas de una factura no suman el total menos la detracción.');

-- Una factura al contado no lleva cuotas.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_condicion_resuelta c
     WHERE c.Nueva = 'CONTADO'
       AND (EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)
            OR EXISTS (SELECT 1 FROM tmp_fcisa_cuota_resuelta r WHERE r.IdComprobante = c.IdComprobante))),
  'Lote 4: una factura al contado tiene cuotas.');

-- 6. Entregables: cada línea del comprobante tiene el anterior o, si ya se aplicó, el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_fcisa_entregable_resuelto (
  IdComprobante  INT               NOT NULL PRIMARY KEY,
  Registro       VARCHAR(100)      NOT NULL,
  IdAnterior     SMALLINT UNSIGNED NULL,
  IdNuevo        SMALLINT UNSIGNED NULL,
  CodigoAnterior VARCHAR(60)       NOT NULL,
  CodigoNuevo    VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_entregable_resuelto (IdComprobante, Registro, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       ea.IdTipoEntregable, en.IdTipoEntregable,
       CONCAT(t.LineaAnterior, '/', t.Anterior), CONCAT(t.LineaNueva, '/', t.Nuevo)
  FROM tmp_fcisa_entregable t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote029_cliente
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.Anterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.LineaNueva
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Nuevo;

SET @lote029_entregables = (SELECT COUNT(*) FROM tmp_fcisa_entregable);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_entregables FROM tmp_fcisa_entregable_resuelto),
  'Lote 4: algún comprobante con cambio de entregable no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_entregable_resuelto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Lote 4: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_entregable_resuelto e
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = e.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = e.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> e.IdAnterior OR cc.IdTipoEntregable <=> e.IdNuevo))),
  'Lote 4: una línea de un comprobante del lote tiene otro entregable.');

-- 7. Detracciones: el monto de la factura y el porcentaje ya están; cada dato del depósito
--    está vacío o ya tiene su valor final; la observación es la final o, si estaba
--    pendiente, la que dejó la 021.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_fcisa_detraccion_resuelta (
  IdDetraccion       INT           NOT NULL PRIMARY KEY,
  Registro           VARCHAR(100)  NOT NULL,
  Estado             VARCHAR(20)   NOT NULL,
  Constancia         VARCHAR(100)  NULL,
  MontoDetraccion    DECIMAL(18,2) NULL,
  Porcentaje         DECIMAL(5,2)  NULL,
  FechaActual        DATE          NULL,
  DepositadoActual   DECIMAL(18,2) NULL,
  PorActual          VARCHAR(10)   NULL,
  CodigoActual       CHAR(3)       NULL,
  ObservacionActual  VARCHAR(500)  NULL,
  ConstanciaNueva    VARCHAR(100)  NOT NULL,
  MontoEsperado      DECIMAL(18,2) NOT NULL,
  FechaNueva         DATE          NOT NULL,
  DepositadoNuevo    DECIMAL(18,2) NOT NULL,
  PorNuevo           VARCHAR(10)   NOT NULL,
  CodigoNuevo        CHAR(3)       NOT NULL,
  ObservacionNueva   VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, MontoDetraccion, Porcentaje, FechaActual, DepositadoActual,
   PorActual, CodigoActual, ObservacionActual, ConstanciaNueva, MontoEsperado, FechaNueva, DepositadoNuevo,
   PorNuevo, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), d.Estado, d.NumeroConstancia,
       d.MontoDetraccion, d.PorcentajeDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor,
       d.CodigoBienServicio, d.Observacion, t.Constancia, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado,
       t.DepositadoPor, t.Codigo, t.Observacion
  FROM tmp_fcisa_detraccion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote029_cliente
  JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

SET @lote029_detracciones = (SELECT COUNT(*) FROM tmp_fcisa_detraccion);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_detracciones FROM tmp_fcisa_detraccion_resuelta),
  'Lote 4: alguna detracción del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_detraccion_resuelta
     WHERE NOT (MontoDetraccion <=> MontoEsperado) OR Porcentaje IS NULL
        OR Estado NOT IN ('PENDIENTE', 'REGISTRADA')
        OR NOT (Constancia IS NULL OR TRIM(Constancia) = ConstanciaNueva)
        OR NOT (FechaActual IS NULL OR FechaActual = FechaNueva)
        OR NOT (DepositadoActual IS NULL OR DepositadoActual = DepositadoNuevo)
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin
                OR (Estado = 'PENDIENTE'
                    AND ObservacionActual = @lote029_observacion_anterior COLLATE utf8mb4_bin))),
  'Lote 4: una detracción no tiene la constancia, el monto, el estado o la observación esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM detracciones d
      JOIN tmp_fcisa_detraccion_resuelta r ON TRIM(d.NumeroConstancia) = r.ConstanciaNueva
     WHERE d.IdDetraccion <> r.IdDetraccion),
  'Lote 4: la constancia de una detracción del lote ya la usa otra detracción.');

-- 8. Depósito: el único abono vigente aplicado a la factura en esa fecha y banco, aplicado
--    solo a ella, con el monto anterior o el nuevo (depósito y aplicación) y sin otra
--    operación. Con el monto nuevo, lo pagado no supera el total menos la detracción.
DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_deposito_resuelto;
CREATE TEMPORARY TABLE tmp_fcisa_deposito_resuelto (
  IdDeposito       INT           NOT NULL PRIMARY KEY,
  IdPago           INT           NOT NULL,
  IdComprobante    INT           NOT NULL,
  IdBanco          INT           NOT NULL,
  Registro         VARCHAR(100)  NOT NULL,
  FechaAbono       DATE          NOT NULL,
  MontoActual      DECIMAL(18,2) NOT NULL,
  AplicadoActual   DECIMAL(18,2) NOT NULL,
  ConsumidoActual  DECIMAL(18,2) NULL,
  OperacionActual  VARCHAR(100)  NULL,
  MontoAnterior    DECIMAL(18,2) NOT NULL,
  MontoNuevo       DECIMAL(18,2) NOT NULL,
  OperacionNueva   VARCHAR(100)  NOT NULL,
  Aplicaciones     INT           NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_deposito_resuelto
  (IdDeposito, IdPago, IdComprobante, IdBanco, Registro, FechaAbono, MontoActual, AplicadoActual,
   ConsumidoActual, OperacionActual, MontoAnterior, MontoNuevo, OperacionNueva, Aplicaciones)
SELECT d.IdDepositoBancario, pg.IdPagoFactura, cp.IdComprobante, d.IdBanco,
       CONCAT('deposito ', d.IdDepositoBancario, ' (01-', cp.Serie, '-', cp.Correlativo, ')'), d.FechaAbono,
       d.MontoTotalDepositado, pg.MontoAplicado, pg.MontoConsumidoDeposito, d.NumeroOperacion,
       t.MontoAnterior, t.MontoNuevo, t.OperacionNueva,
       (SELECT COUNT(*) FROM pagosfactura p2 WHERE p2.IdDepositoBancario = d.IdDepositoBancario)
  FROM tmp_fcisa_deposito t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote029_cliente
  JOIN pagosfactura pg ON pg.IdComprobante = cp.IdComprobante
  JOIN depositosbanco d
    ON d.IdDepositoBancario = pg.IdDepositoBancario AND d.FechaAbono = t.FechaAbono AND d.Estado = 'VIGENTE'
  JOIN bancos b ON b.IdBanco = d.IdBanco AND b.descripcion = t.Banco;

SET @lote029_depositos = (SELECT COUNT(*) FROM tmp_fcisa_deposito);

CALL sis_exigir(
  NOT @lote029_aplica OR (SELECT COUNT(*) = @lote029_depositos FROM tmp_fcisa_deposito_resuelto),
  'Lote 4: el depósito a corregir no se encontró (factura, banco y fecha) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_deposito_resuelto
     WHERE Aplicaciones <> 1
        OR MontoActual NOT IN (MontoAnterior, MontoNuevo)
        OR AplicadoActual NOT IN (MontoAnterior, MontoNuevo)
        OR NOT (OperacionActual IS NULL OR OperacionActual = OperacionNueva)),
  'Lote 4: el depósito a corregir no tiene el monto, la aplicación o la operación esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_deposito_resuelto r
      JOIN depositosbanco d
        ON d.IdBanco = r.IdBanco AND d.FechaAbono = r.FechaAbono AND d.OperacionVigente = r.OperacionNueva
     WHERE d.IdDepositoBancario <> r.IdDeposito),
  'Lote 4: el número de operación ya lo usa otro depósito vigente del mismo banco y fecha.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_deposito_resuelto r
      JOIN tes_movimiento_bancario m ON m.IdDepositoBancario = r.IdDeposito
     WHERE m.Monto <> r.MontoNuevo),
  'Lote 4: el depósito a corregir está conciliado con otro monto del estado de cuenta.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_deposito_resuelto r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
      LEFT JOIN detracciones dt ON dt.IdComprobante = r.IdComprobante
     WHERE (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
              JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
             WHERE pg.IdComprobante = r.IdComprobante AND d.Estado = 'VIGENTE')
           - r.AplicadoActual + r.MontoNuevo
           > cp.Total - COALESCE(dt.MontoDetraccion, 0)),
  'Lote 4: con el pago corregido, la factura quedaría pagada por encima de su neto.');

-- 9. Los montos no cambian: el facturado neto de cada servicio ya debe ser el de los documentos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM tmp_fcisa_comprobante_resuelto c
                        JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
                       WHERE c.Caso = r.Caso AND c.CodigoSunat = '01')
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = @lote029_cliente
                         AND EXISTS (SELECT 1 FROM tmp_fcisa_comprobante t
                                      WHERE t.Caso = r.Caso AND t.CodigoSunat = '01'
                                        AND t.Serie = f.Serie AND t.Correlativo = f.Correlativo))),
  'Lote 4: el facturado neto de un servicio no coincide con el de sus documentos.');

-- ----------------------------------------------------------------------------- 1. proyectos

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_auditoria;
CREATE TEMPORARY TABLE tmp_fcisa_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_fcisa_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_fcisa_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_fcisa_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_fcisa_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_fcisa_ubicacion u
  JOIN tmp_fcisa_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_fcisa_ubicacion u
  JOIN tmp_fcisa_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_fcisa_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-029'
  FROM tmp_fcisa_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. contrato

UPDATE tmp_fcisa_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, 'PRINCIPAL', NULL, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal, NULL, 'PEN', k.Observacion, 'A'
  FROM tmp_fcisa_contrato_resuelto x
  JOIN tmp_fcisa_contrato k ON k.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_fcisa_contrato_resuelto x
  JOIN tmp_fcisa_contrato k ON k.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante1 = x.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto <=> k.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 4: no se pudo crear el contrato del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM tmp_fcisa_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-029'
  FROM tmp_fcisa_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Facturas del principal.
UPDATE tmp_fcisa_comprobante_resuelto c
  JOIN tmp_fcisa_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ContratoNuevo = x.IdContrato
 WHERE c.Contrato = 'PRINCIPAL';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_fcisa_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-029'
  FROM tmp_fcisa_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_fcisa_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 3. entregable

DROP TEMPORARY TABLE IF EXISTS tmp_fcisa_linea;
CREATE TEMPORARY TABLE tmp_fcisa_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_fcisa_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, e.IdComprobante, CONCAT(e.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       e.IdAnterior, e.IdNuevo, e.CodigoAnterior, e.CodigoNuevo
  FROM tmp_fcisa_entregable_resuelto e
  JOIN comprobanteconceptos cc ON cc.IdComprobante = e.IdComprobante AND cc.IdTipoEntregable = e.IdAnterior
 WHERE e.IdAnterior <> e.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_fcisa_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-029'
  FROM tmp_fcisa_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_fcisa_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 4. condición y cuotas

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_fcisa_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-029'
  FROM tmp_fcisa_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_fcisa_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_fcisa_cuota_resuelta r
  JOIN tmp_fcisa_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-029'
  FROM tmp_fcisa_cuota_resuelta r
  JOIN tmp_fcisa_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_fcisa_cuota_resuelta r
  JOIN tmp_fcisa_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 5. detracciones

-- Una fila de bitácora por cada dato que cambia (H-21: quién depositó y el código).
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-22', 'detracciones', Registro, 'Estado', Estado, 'REGISTRADA'
  FROM tmp_fcisa_detraccion_resuelta
 WHERE Estado <> 'REGISTRADA'
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-22', 'detracciones', Registro, 'NumeroConstancia', Constancia, ConstanciaNueva
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (Constancia <=> ConstanciaNueva)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-22', 'detracciones', Registro, 'FechaDetraccion',
       DATE_FORMAT(FechaActual, '%Y-%m-%d'), DATE_FORMAT(FechaNueva, '%Y-%m-%d')
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (FechaActual <=> FechaNueva)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-22', 'detracciones', Registro, 'MontoDepositado',
       CAST(DepositadoActual AS CHAR), CAST(DepositadoNuevo AS CHAR)
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (DepositadoActual <=> DepositadoNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-22', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_fcisa_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(Estado <> 'REGISTRADA', JSON_OBJECT('estado', Estado), JSON_OBJECT()),
         IF(NOT (Constancia <=> ConstanciaNueva), JSON_OBJECT('numero_constancia', Constancia), JSON_OBJECT()),
         IF(NOT (FechaActual <=> FechaNueva),
            JSON_OBJECT('fecha_detraccion', DATE_FORMAT(FechaActual, '%Y-%m-%d')), JSON_OBJECT()),
         IF(NOT (DepositadoActual <=> DepositadoNuevo),
            JSON_OBJECT('monto_depositado', CAST(DepositadoActual AS CHAR)), JSON_OBJECT()),
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorActual), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoActual), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(Estado <> 'REGISTRADA', JSON_OBJECT('estado', 'REGISTRADA'), JSON_OBJECT()),
         IF(NOT (Constancia <=> ConstanciaNueva), JSON_OBJECT('numero_constancia', ConstanciaNueva), JSON_OBJECT()),
         IF(NOT (FechaActual <=> FechaNueva),
            JSON_OBJECT('fecha_detraccion', DATE_FORMAT(FechaNueva, '%Y-%m-%d')), JSON_OBJECT()),
         IF(NOT (DepositadoActual <=> DepositadoNuevo),
            JSON_OBJECT('monto_depositado', CAST(DepositadoNuevo AS CHAR)), JSON_OBJECT()),
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorNuevo), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoNuevo), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionNueva), JSON_OBJECT())),
       'migracion-029'
  FROM tmp_fcisa_detraccion_resuelta
 WHERE Estado <> 'REGISTRADA'
    OR NOT (Constancia <=> ConstanciaNueva)
    OR NOT (FechaActual <=> FechaNueva)
    OR NOT (DepositadoActual <=> DepositadoNuevo)
    OR NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

-- Todo en una sola actualización: el CHECK de REGISTRADA exige constancia y fecha a la vez.
-- El trigger valida la fecha contra la emisión de la factura y que no sea futura.
UPDATE detracciones d
  JOIN tmp_fcisa_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.Estado = 'REGISTRADA',
       d.NumeroConstancia = r.ConstanciaNueva,
       d.FechaDetraccion = r.FechaNueva,
       d.MontoDepositado = r.DepositadoNuevo,
       d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE r.Estado <> 'REGISTRADA'
    OR NOT (r.Constancia <=> r.ConstanciaNueva)
    OR NOT (r.FechaActual <=> r.FechaNueva)
    OR NOT (r.DepositadoActual <=> r.DepositadoNuevo)
    OR NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 6. depósito

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-09', 'depositosbanco', Registro, 'MontoTotalDepositado',
       CAST(MontoActual AS CHAR), CAST(MontoNuevo AS CHAR)
  FROM tmp_fcisa_deposito_resuelto
 WHERE MontoActual <> MontoNuevo
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-09', 'depositosbanco', Registro, 'NumeroOperacion', OperacionActual, OperacionNueva
  FROM tmp_fcisa_deposito_resuelto
 WHERE NOT (OperacionActual <=> OperacionNueva)
 ORDER BY IdDeposito;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '029', 'H-09', 'pagosfactura', CONCAT('aplicacion ', IdPago, SUBSTRING(Registro, LOCATE(' (', Registro))),
       'MontoAplicado', CAST(AplicadoActual AS CHAR), CAST(MontoNuevo AS CHAR)
  FROM tmp_fcisa_deposito_resuelto
 WHERE AplicadoActual <> MontoNuevo
 ORDER BY IdDeposito;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'deposito', CAST(IdDeposito AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(MontoActual <> MontoNuevo, JSON_OBJECT('monto_total', CAST(MontoActual AS CHAR)), JSON_OBJECT()),
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(MontoActual <> MontoNuevo, JSON_OBJECT('monto_total', CAST(MontoNuevo AS CHAR)), JSON_OBJECT()),
         IF(NOT (OperacionActual <=> OperacionNueva), JSON_OBJECT('numero_operacion', OperacionNueva), JSON_OBJECT())),
       'migracion-029'
  FROM tmp_fcisa_deposito_resuelto
 WHERE MontoActual <> MontoNuevo OR NOT (OperacionActual <=> OperacionNueva)
 ORDER BY IdDeposito;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_029', 'ACTUALIZAR', 'aplicacion_pago', CAST(IdPago AS CHAR),
       JSON_OBJECT('monto_aplicado', CAST(AplicadoActual AS CHAR), 'monto_consumido', CAST(ConsumidoActual AS CHAR)),
       JSON_OBJECT('monto_aplicado', CAST(MontoNuevo AS CHAR), 'monto_consumido', CAST(MontoNuevo AS CHAR)),
       'migracion-029'
  FROM tmp_fcisa_deposito_resuelto
 WHERE AplicadoActual <> MontoNuevo
 ORDER BY IdDeposito;

-- Primero el depósito (el trigger impide dejarlo por debajo de lo aplicado) y luego la
-- aplicación (el trigger iguala el consumo del depósito y verifica que no lo supere).
UPDATE depositosbanco d
  JOIN tmp_fcisa_deposito_resuelto r ON r.IdDeposito = d.IdDepositoBancario
   SET d.MontoTotalDepositado = r.MontoNuevo,
       d.NumeroOperacion = r.OperacionNueva
 WHERE d.MontoTotalDepositado <> r.MontoNuevo OR NOT (d.NumeroOperacion <=> r.OperacionNueva);

UPDATE pagosfactura pg
  JOIN tmp_fcisa_deposito_resuelto r ON r.IdPago = pg.IdPagoFactura
   SET pg.MontoAplicado = r.MontoNuevo
 WHERE pg.MontoAplicado <> r.MontoNuevo;

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_fcisa_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 4: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_ubicacion u JOIN tmp_fcisa_proyecto_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 4: falta una ubicación de un proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_fcisa_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdProyecto <=> c.ProyectoCaso)
                  OR NOT (cp.IdContratoProyecto <=> IF(c.Contrato = 'PRINCIPAL', c.ContratoNuevo, c.ContratoAnterior))),
  'Lote 4: un comprobante no quedó en su proyecto o en su contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_fcisa_entregable_resuelto e ON e.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> e.IdNuevo)),
  'Lote 4: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_fcisa_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 4: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_cuota_resuelta r
               WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                                  WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                                    AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 4: falta una cuota del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_fcisa_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (d.NumeroConstancia <=> r.ConstanciaNueva)
                  OR NOT (d.FechaDetraccion <=> r.FechaNueva) OR NOT (d.MontoDepositado <=> r.DepositadoNuevo)
                  OR NOT (d.DepositadoPor <=> r.PorNuevo) OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado)),
  'Lote 4: una detracción no quedó registrada con los datos de su constancia.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_fcisa_deposito_resuelto r
                JOIN depositosbanco d ON d.IdDepositoBancario = r.IdDeposito
                JOIN pagosfactura pg ON pg.IdPagoFactura = r.IdPago
               WHERE d.MontoTotalDepositado <> r.MontoNuevo OR NOT (d.NumeroOperacion <=> r.OperacionNueva)
                  OR pg.MontoAplicado <> r.MontoNuevo OR NOT (pg.MontoConsumidoDeposito <=> r.MontoNuevo)),
  'Lote 4: el depósito o su aplicación no quedaron con el monto del estado de cuenta.');

-- El facturado neto de cada proyecto es el de sus documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_fcisa_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 4: el facturado neto de un proyecto no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT @lote029_aplica
  OR @lote029_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote029_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote029_cliente),
  'Lote 4: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_fcisa_linea;
DROP TEMPORARY TABLE tmp_fcisa_auditoria;
DROP TEMPORARY TABLE tmp_fcisa_deposito_resuelto;
DROP TEMPORARY TABLE tmp_fcisa_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_fcisa_entregable_resuelto;
DROP TEMPORARY TABLE tmp_fcisa_cuota_comprobante;
DROP TEMPORARY TABLE tmp_fcisa_cuota_resuelta;
DROP TEMPORARY TABLE tmp_fcisa_condicion_resuelta;
DROP TEMPORARY TABLE tmp_fcisa_contrato_resuelto;
DROP TEMPORARY TABLE tmp_fcisa_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_fcisa_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_fcisa_deposito;
DROP TEMPORARY TABLE tmp_fcisa_detraccion;
DROP TEMPORARY TABLE tmp_fcisa_cuota;
DROP TEMPORARY TABLE tmp_fcisa_condicion;
DROP TEMPORARY TABLE tmp_fcisa_entregable;
DROP TEMPORARY TABLE tmp_fcisa_contrato;
DROP TEMPORARY TABLE tmp_fcisa_comprobante;
DROP TEMPORARY TABLE tmp_fcisa_ubicacion;
DROP TEMPORARY TABLE tmp_fcisa_proyecto;
DROP TEMPORARY TABLE tmp_fcisa_cliente;

COMMIT;
