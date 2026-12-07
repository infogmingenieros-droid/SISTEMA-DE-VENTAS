-- =============================================================================
-- 032_lote7_monitoreo_ocupacional.sql
--
-- Objetivo : lote 7, carpeta CONTRATOS/MONITOREO OCUPACIONAL, con los datos que Eleazar
--            verificó el 2026-12-07 en los PDF de SUNAT, las dos órdenes de servicio y las
--            constancias SPOT. Diagnóstico previo:
--            docs/db/verificacion_lote7_monitoreo_ocupacional.sql (solo lectura).
--
--   Caso 1: EMPRESA DE SERVICIOS MULTIPLES SAN ANTONIO S.A.C. (RUC 20467491467), OS-00000592.
--   Caso 2: PACIFIC PERU CARGO S.A.C. (RUC 20514527475), OS-00001705.
--   Es un solo servicio de 2018: la propuesta PTE-2018-55 (.1 y .2), en el mismo local de
--   Santa Anita, con una orden de servicio por empresa.
--
--   1. H-33 (nuevo): la razón social de PACIFIC PERU CARGO pasa a la de SUNAT, con «S.A.C.».
--   2. Proyecto nuevo (H-13) para el servicio de 2018: «Servicio de Monitoreo Ocupacional /
--      SSOMA (Propuesta PTE-2018-55)», línea SST, ámbito en Santa Anita (150137), con los dos
--      clientes. El proyecto genérico «MONITOREO OCUPACIONAL» no cambia: conserva los
--      servicios de 2017 de los mismos clientes y el de otro cliente de 2024.
--   3. Contratos (H-14): las dos órdenes de servicio, por S/ 2,784.80 y S/ 2,773.00 con IGV.
--   4. E001-51 y E001-55 (San Antonio) y E001-52 y E001-56 (Pacific) pasan al proyecto nuevo,
--      con el mismo ID, y a la orden de servicio de su cliente (100 % facturado).
--   5. H-29: sus descripciones quedan literales como en su PDF (faltaba «PAGO DEL 30/70%...
--      SEGUN OS-...»).
--   6. H-21: sus 4 detracciones registradas: depositadas por el cliente, código 037 y el número
--      de operación de su constancia.
--   Sin cambios: la condición de pago (los PDF no la indican), pagos, depósitos, constancias y
--   montos; los entregables (ya son «Monitoreo ocupacional» de SST, se verifican); las
--   direcciones; los comprobantes de 2017 (E001-3, E001-4, NC E001-1 y E001-5) y los del otro
--   cliente.
--
-- Antes de cambiar nada verifica cada cliente por RUC y su facturado neto total; la razón
-- social anterior (o la nueva, si ya se aplicó); el proyecto genérico por su nombre y sus dos
-- clientes, y que el proyecto nuevo no exista o ya esté completo; que las órdenes de servicio
-- no estén registradas en otro proyecto y, si existen, que tengan sus datos; cada
-- comprobante por tipo, serie y número, su cliente, su proyecto (el genérico o el nuevo), su
-- contrato y su entregable, sin notas de crédito, relaciones ni borradores; que sus facturas
-- sumen el importe de su orden y el neto del servicio; las descripciones, y las detracciones
-- con su valor anterior (o el nuevo). Si algo no coincide, se detiene sin cambios. Sin los
-- clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_032», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '032'): restaurar la razón social, el proyecto y
--            el contrato de los 4 comprobantes (vuelven al genérico, sin contrato), sus
--            descripciones y sus detracciones; borrar los 2 contratos y el proyecto nuevo con
--            sus clientes y su ubicación.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_mo_cliente;
CREATE TEMPORARY TABLE tmp_mo_cliente (
  Clave         VARCHAR(10)   NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)      NOT NULL,
  Neto          DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente (no cambia)',
  IdContratante INT           NULL,
  UNIQUE KEY uq_tmp_mo_cliente_ruc (Ruc)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- El neto incluye los servicios de 2017, que no cambian.
INSERT INTO tmp_mo_cliente (Clave, Ruc, Neto) VALUES
  ('SA', '20467491467', 6773.20),
  ('PC', '20514527475', 5864.60);

-- Razón social según SUNAT (H-33).
DROP TEMPORARY TABLE IF EXISTS tmp_mo_razon_social;
CREATE TEMPORARY TABLE tmp_mo_razon_social (
  Cliente  VARCHAR(10)  NOT NULL PRIMARY KEY,
  Anterior VARCHAR(200) NOT NULL,
  Nueva    VARCHAR(200) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_razon_social (Cliente, Anterior, Nueva) VALUES
  ('PC', 'PACIFIC PERU CARGO', 'PACIFIC PERU CARGO S.A.C.');

-- Proyecto del servicio: se crea con los clientes del lote. Sus comprobantes vienen del
-- proyecto genérico (por su nombre y vinculado a los dos clientes).
DROP TEMPORARY TABLE IF EXISTS tmp_mo_proyecto;
CREATE TEMPORARY TABLE tmp_mo_proyecto (
  Id             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreAnterior VARCHAR(500)     NOT NULL COMMENT 'Proyecto genérico donde están hoy los comprobantes',
  Nombre         VARCHAR(500)     NOT NULL,
  Linea          VARCHAR(20)      NOT NULL,
  Neto           DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado del servicio'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_proyecto (Id, NombreAnterior, Nombre, Linea, Neto) VALUES
  (1, 'MONITOREO OCUPACIONAL', 'Servicio de Monitoreo Ocupacional / SSOMA (Propuesta PTE-2018-55)', 'SST', 5557.80);

-- Distrito de Santa Anita (Lima): Calle las Hiedras N° 197, Urb. Primavera.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_ubicacion;
CREATE TEMPORARY TABLE tmp_mo_ubicacion (
  CodigoUbigeo VARCHAR(6) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_ubicacion (CodigoUbigeo) VALUES
  ('150137');

-- Contrato principal de cada caso: la orden de servicio de su cliente (monto con IGV; sus
-- facturas suman el 100 %).
DROP TEMPORARY TABLE IF EXISTS tmp_mo_contrato;
CREATE TEMPORARY TABLE tmp_mo_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Cliente          VARCHAR(10)      NOT NULL,
  Numero           VARCHAR(150)     NOT NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  Observacion      VARCHAR(500)     NULL,
  UNIQUE KEY uq_tmp_mo_contrato_cliente (Cliente)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_contrato (Caso, Cliente, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Observacion) VALUES
  (1, 'SA', 'OS-00000592', 'Servicio de Monitoreo Ocupacional / SSOMA: sonometría (1), iluminación (3), vibración cuerpo completo/mano-brazo (1), polvo respirable (1), ergonomía (3), agente psicosocial (2), personal asignado, gastos administrativos y elaboración de informe', '2018-12-07', '2018-12-07', '2018-12-20', 2784.80, 'Orden de Servicio 00000592 (N° O/C 592 LOG-P02018, formato LOG-F-03 v01), propuesta PTE-2018-55.1. Forma de pago: 30% adelanto y 70% al finalizar el servicio. Garantía: 1 año. Lugar: Calle las Hiedras N° 197, Urb. Primavera, Santa Anita. Suscrita bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).'),
  (2, 'PC', 'OS-00001705', 'Servicio de Monitoreo Ocupacional / SSOMA: sonometría (2), iluminación (2), vibración cuerpo completo/mano-brazo (1), polvo respirable (1), ergonomía (3), agente psicosocial (2), personal asignado, gastos administrativos y elaboración de informe', '2018-12-07', '2018-12-07', '2018-12-20', 2773.00, 'Orden de Servicio 00001705 (N° O/C 1705 LOG-P02018, formato LOG-F-03 v01), propuesta PTE-2018-55.2. Forma de pago: 30% adelanto y 70% al finalizar el servicio. Garantía: 1 año. Lugar: Calle las Hiedras N° 197, Urb. Primavera, Santa Anita. Suscrita bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).');

-- Comprobantes del lote (todas facturas): su caso y el entregable de sus líneas, que no cambia.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_comprobante;
CREATE TEMPORARY TABLE tmp_mo_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Linea       VARCHAR(20)      NOT NULL,
  Entregable  VARCHAR(30)      NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_comprobante (CodigoSunat, Serie, Correlativo, Caso, Linea, Entregable) VALUES
  ('01', 'E001', 51, 1, 'SST', 'MONITOREO'),
  ('01', 'E001', 55, 1, 'SST', 'MONITOREO'),
  ('01', 'E001', 52, 2, 'SST', 'MONITOREO'),
  ('01', 'E001', 56, 2, 'SST', 'MONITOREO');

-- Descripción literal del PDF de SUNAT (H-29), con la anterior exacta. «ILIMINACION» de
-- E001-52 es el texto emitido; E001-51 y E001-52 terminan sin punto.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_descripcion;
CREATE TEMPORARY TABLE tmp_mo_descripcion (
  CodigoSunat CHAR(2)           NOT NULL,
  Serie       CHAR(4)           NOT NULL,
  Correlativo INT               NOT NULL,
  Orden       SMALLINT UNSIGNED NOT NULL,
  Anterior    VARCHAR(2000)     NOT NULL,
  Nueva       VARCHAR(2000)     NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 51, 1, 'MONITOREO OCUPACIONAL: SONOMETRIA (1),ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1),POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).', 'PAGO DEL 30% POR INICIO DE SERVICIO SEGUN OS-00000592, MONITOREO OCUPACIONAL: SONOMETRIA (1), ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2)'),
  ('01', 'E001', 55, 1, 'MONITOREO OCUPACIONAL: SONOMETRIA (1),ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1),POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).', 'PAGO DEL 70% COMO TERMINO DE SERVICIO SEGUN OS-00000592, MONITOREO OCUPACIONAL: SONOMETRIA (1), ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).'),
  ('01', 'E001', 52, 1, 'MONITOREO OCUPACIONAL: SONOMETRIA (2), ILUMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).', 'PAGO DEL 30% POR INICIO DE SERVICIO SEGUN OS-00001705, MONITOREO OCUPACIONAL: SONOMETRIA (2), ILIMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2)'),
  ('01', 'E001', 56, 1, 'MONITOREO OCUPACIONAL: SONOMETRIA (2), ILUMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).', 'PAGO DEL 70% COMO TERMINO DE SERVICIO SEGUN OS-00001705, MONITOREO OCUPACIONAL: SONOMETRIA (2), ILUMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).');

-- Detracciones registradas según su constancia SPOT: la constancia, el cálculo, la fecha y
-- el monto depositado no cambian (se verifican); quién depositó, el código (037, «Demás
-- servicios gravados con el IGV») y el número de operación se completan.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_detraccion;
CREATE TEMPORARY TABLE tmp_mo_detraccion (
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

INSERT INTO tmp_mo_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 51, '89032979', 12.00, 100.00, '2018-12-11', 100.00, 'CLIENTE', '037', 'Operación 506238389'),
  ('E001', 55, '90540568', 12.00, 234.00, '2019-01-12', 234.00, 'CLIENTE', '037', 'Operación 511499558'),
  ('E001', 52, '89064971', 12.00, 100.00, '2018-12-11', 100.00, 'CLIENTE', '037', 'Operación 506394283'),
  ('E001', 56, '90543183', 12.00, 233.00, '2019-01-12', 233.00, 'CLIENTE', '037', 'Operación 511538240');

-- ----------------------------------------------------------------------------- verificación

-- Sin los clientes (base nueva) la migración no hace nada; con alguno solo, se detiene.
UPDATE tmp_mo_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote032_clientes = (SELECT COUNT(*) FROM tmp_mo_cliente WHERE IdContratante IS NOT NULL);
SET @lote032_esperados = (SELECT COUNT(*) FROM tmp_mo_cliente);
SET @lote032_aplica = @lote032_clientes > 0;

CALL sis_exigir(
  @lote032_clientes IN (0, @lote032_esperados),
  'Lote 7: falta alguno de los clientes del lote.');

-- 0. Control: el facturado neto de todo cada cliente.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdContratante = k.IdContratante)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = k.IdContratante)),
  'Lote 7: el facturado neto de un cliente no coincide con el del diagnóstico.');

-- 1. Razón social: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_mo_razon_social_resuelta;
CREATE TEMPORARY TABLE tmp_mo_razon_social_resuelta (
  IdContratante INT          NOT NULL PRIMARY KEY,
  Actual        VARCHAR(200) NOT NULL,
  Nueva         VARCHAR(200) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_razon_social_resuelta (IdContratante, Actual, Nueva)
SELECT k.IdContratante, c.NombreEmpresa, t.Nueva
  FROM tmp_mo_razon_social t
  JOIN tmp_mo_cliente k ON k.Clave = t.Cliente
  JOIN contratantes c ON c.IdContratante = k.IdContratante
 WHERE c.NombreEmpresa = t.Anterior COLLATE utf8mb4_bin
    OR c.NombreEmpresa = t.Nueva COLLATE utf8mb4_bin;

SET @lote032_razones = (SELECT COUNT(*) FROM tmp_mo_razon_social);

CALL sis_exigir(
  NOT @lote032_aplica OR (SELECT COUNT(*) = @lote032_razones FROM tmp_mo_razon_social_resuelta),
  'Lote 7: la razón social de un cliente no es la anterior ni la nueva.');

-- 2. Proyectos: el genérico (por su nombre y vinculado a los dos clientes) y el nuevo, que no
--    existe o ya está completo (con su línea, solo los clientes del lote y su ubicación).
SET @lote032_linea = (SELECT l.IdLineaServicio FROM tmp_mo_proyecto t JOIN cat_linea_servicio l ON l.Codigo = t.Linea);

CALL sis_exigir(
  NOT @lote032_aplica OR @lote032_linea IS NOT NULL,
  'Lote 7: la línea de servicio indicada no existe en el catálogo.');

SET @lote032_anteriores = (
  SELECT COUNT(*) FROM proyectos p
    JOIN tmp_mo_proyecto t ON TRIM(p.Nombre) = t.NombreAnterior COLLATE utf8mb4_bin
   WHERE (SELECT COUNT(*) FROM proyectoxcontratante x JOIN tmp_mo_cliente k ON k.IdContratante = x.IdContratante
           WHERE x.IdProyecto = p.IdProyecto) = @lote032_esperados);

SET @lote032_anterior = (
  SELECT MIN(p.IdProyecto) FROM proyectos p
    JOIN tmp_mo_proyecto t ON TRIM(p.Nombre) = t.NombreAnterior COLLATE utf8mb4_bin
   WHERE (SELECT COUNT(*) FROM proyectoxcontratante x JOIN tmp_mo_cliente k ON k.IdContratante = x.IdContratante
           WHERE x.IdProyecto = p.IdProyecto) = @lote032_esperados);

CALL sis_exigir(
  NOT @lote032_aplica OR @lote032_anteriores = 1,
  'Lote 7: el proyecto genérico no se encontró (nombre y clientes) o es ambiguo.');

SET @lote032_nuevos = (SELECT COUNT(*) FROM proyectos p JOIN tmp_mo_proyecto t ON p.Nombre = t.Nombre COLLATE utf8mb4_bin);
SET @lote032_nuevo = (SELECT MIN(p.IdProyecto) FROM proyectos p JOIN tmp_mo_proyecto t ON p.Nombre = t.Nombre COLLATE utf8mb4_bin);
SET @lote032_crear = @lote032_aplica AND @lote032_nuevos = 0;

CALL sis_exigir(
  NOT @lote032_aplica OR @lote032_nuevos <= 1,
  'Lote 7: hay más de un proyecto con el nombre del proyecto nuevo.');

CALL sis_exigir(
  NOT @lote032_aplica OR @lote032_nuevo IS NULL
  OR ((SELECT p.IdLineaServicio FROM proyectos p WHERE p.IdProyecto = @lote032_nuevo) <=> @lote032_linea
      AND (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
             FROM proyectoxcontratante x WHERE x.IdProyecto = @lote032_nuevo)
          = (SELECT GROUP_CONCAT(k.IdContratante ORDER BY k.IdContratante) FROM tmp_mo_cliente k)
      AND (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
             FROM proyecto_ubicacion u WHERE u.IdProyecto = @lote032_nuevo)
          = (SELECT GROUP_CONCAT(t.CodigoUbigeo ORDER BY t.CodigoUbigeo) FROM tmp_mo_ubicacion t)),
  'Lote 7: el proyecto nuevo ya existe con otra línea, otros clientes u otra ubicación.');

-- 3. Contratos: las órdenes de servicio no están registradas en otro proyecto; si ya existen
--    (principal del proyecto nuevo y su cliente, con su número), tienen el mismo monto y fecha
--    de suscripción, y el proyecto nuevo no tiene otros contratos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_mo_contrato g ON c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin
      JOIN tmp_mo_cliente k ON k.Clave = g.Cliente AND k.IdContratante = c.IdContratante1
     WHERE NOT (c.IdProyecto <=> @lote032_nuevo)),
  'Lote 7: una orden de servicio del lote ya está registrada en otro proyecto.');

DROP TEMPORARY TABLE IF EXISTS tmp_mo_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_mo_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_contrato_resuelto (Caso, IdContratante, IdContrato)
SELECT g.Caso, k.IdContratante,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = @lote032_nuevo AND c.IdContratante1 = k.IdContratante
           AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
  FROM tmp_mo_contrato g
  JOIN tmp_mo_cliente k ON k.Clave = g.Cliente
 WHERE k.IdContratante IS NOT NULL;

SET @lote032_contratos = (SELECT COUNT(*) FROM tmp_mo_contrato);

CALL sis_exigir(
  NOT @lote032_aplica OR (SELECT COUNT(*) = @lote032_contratos FROM tmp_mo_contrato_resuelto),
  'Lote 7: una orden de servicio no corresponde a ningún cliente del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
     WHERE c.IdProyecto <=> @lote032_nuevo
       AND NOT EXISTS (SELECT 1 FROM tmp_mo_contrato_resuelto x WHERE x.IdContrato = c.IdContratoProyecto)),
  'Lote 7: el proyecto nuevo ya tiene contratos o adendas distintos a los del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_mo_contrato g ON g.Caso = x.Caso
     WHERE NOT (c.ImporteTotal <=> g.ImporteTotal) OR NOT (c.FechaSuscripcion <=> g.FechaSuscripcion)
        OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 7: una orden de servicio ya existe con otro monto, otra fecha, otra moneda o inactiva.');

-- 4. Comprobantes del lote: existen, son del cliente de su caso, están en el proyecto
--    genérico (o ya en el nuevo), sin otro contrato, y sus líneas tienen su entregable.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_mo_comprobante_resuelto (
  IdComprobante    INT               NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)           NOT NULL,
  Serie            CHAR(4)           NOT NULL,
  Correlativo      INT               NOT NULL,
  Registro         VARCHAR(100)      NOT NULL,
  Caso             TINYINT UNSIGNED  NOT NULL,
  IdContratante    INT               NOT NULL,
  ClienteCaso      INT               NULL,
  Total            DECIMAL(18,2)     NULL,
  ProyectoAnterior INT               NULL,
  ProyectoNuevo    INT               NULL,
  ContratoAnterior INT               NULL,
  ContratoNuevo    INT               NULL,
  IdEntregable     SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, Caso, IdContratante, ClienteCaso, Total,
   ProyectoAnterior, ContratoAnterior, IdEntregable)
SELECT cp.IdComprobante, t.CodigoSunat, t.Serie, t.Correlativo, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       t.Caso, cp.IdContratante, k.IdContratante, cp.Total, cp.IdProyecto, cp.IdContratoProyecto, e.IdTipoEntregable
  FROM tmp_mo_comprobante t
  JOIN tmp_mo_contrato g ON g.Caso = t.Caso
  JOIN tmp_mo_cliente k ON k.Clave = g.Cliente
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Entregable;

SET @lote032_comprobantes = (SELECT COUNT(*) FROM tmp_mo_comprobante);

CALL sis_exigir(
  NOT @lote032_aplica
  OR (SELECT COUNT(*) = @lote032_comprobantes FROM tmp_mo_comprobante_resuelto),
  'Lote 7: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante WHERE CodigoSunat <> '01'),
  'Lote 7: solo una factura se vincula a una orden de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante_resuelto WHERE NOT (IdContratante <=> ClienteCaso)),
  'Lote 7: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante_resuelto
               WHERE NOT (ProyectoAnterior <=> @lote032_anterior OR ProyectoAnterior <=> @lote032_nuevo)),
  'Lote 7: algún comprobante del lote no está en el proyecto genérico ni en el nuevo.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.ContratoAnterior <=> (SELECT x.IdContrato FROM tmp_mo_contrato_resuelto x WHERE x.Caso = c.Caso))),
  'Lote 7: un comprobante del lote ya está vinculado a otro contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante_resuelto WHERE IdEntregable IS NULL),
  'Lote 7: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante AND NOT (cc.IdTipoEntregable <=> c.IdEntregable))),
  'Lote 7: una línea de un comprobante del lote tiene otro entregable.');

-- Nada que dependa del proyecto queda atrás: sin notas de crédito, relaciones ni borradores.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_mo_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)),
  'Lote 7: un comprobante del lote tiene notas de crédito.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_comprobante_resuelto c
     WHERE EXISTS (SELECT 1 FROM comprobantesrelacionados x
                    WHERE c.IdComprobante IN (x.IdComprobanteOrigen, x.IdComprobanteRelacionado))
        OR EXISTS (SELECT 1 FROM fac_borrador b
                    WHERE c.IdComprobante IN (b.IdComprobante, b.IdComprobanteCorregido))),
  'Lote 7: un comprobante del lote tiene comprobantes relacionados o borradores.');

-- El proyecto nuevo, si ya existe, solo tiene comprobantes del lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto <=> @lote032_nuevo
       AND NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 7: el proyecto nuevo tiene comprobantes que no figuran en el lote.');

-- Los montos no cambian: las facturas de cada orden suman su importe y el servicio, su neto.
CALL sis_exigir(
  NOT @lote032_aplica
  OR NOT EXISTS (
    SELECT 1 FROM tmp_mo_contrato g
     WHERE g.ImporteTotal <> (SELECT COALESCE(SUM(c.Total), 0) FROM tmp_mo_comprobante_resuelto c
                               WHERE c.Caso = g.Caso)),
  'Lote 7: las facturas de una orden de servicio no suman su importe total.');

CALL sis_exigir(
  NOT @lote032_aplica
  OR (SELECT t.Neto FROM tmp_mo_proyecto t)
     = (SELECT COALESCE(SUM(c.Total), 0) FROM tmp_mo_comprobante_resuelto c),
  'Lote 7: el facturado neto del servicio no coincide con el de sus documentos.');

-- 5. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_mo_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_mo_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_mo_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_mo_descripcion t
  JOIN tmp_mo_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote032_descripciones = (SELECT COUNT(*) FROM tmp_mo_descripcion);

CALL sis_exigir(
  NOT @lote032_aplica OR (SELECT COUNT(*) = @lote032_descripciones FROM tmp_mo_descripcion_resuelta),
  'Lote 7: alguna línea con descripción no existe o su comprobante no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 7: una línea del lote no tiene la descripción anterior ni la nueva.');

-- 6. Detracciones: registradas con la constancia, el cálculo, la fecha y el monto depositado
--    de su constancia; quién depositó, el código y la observación están vacíos o ya son los
--    nuevos.
DROP TEMPORARY TABLE IF EXISTS tmp_mo_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_mo_detraccion_resuelta (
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

INSERT INTO tmp_mo_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion, MontoDepositado,
   PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado, MontoEsperado,
   FechaEsperada, DepositadoEsperado, PorNuevo, CodigoNuevo, ObservacionNueva)
SELECT d.IdDetraccion, c.Registro, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion, d.MontoDetraccion,
       d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio, d.Observacion,
       t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado, t.DepositadoPor,
       t.Codigo, t.Observacion
  FROM tmp_mo_detraccion t
  JOIN tmp_mo_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote032_detracciones = (SELECT COUNT(*) FROM tmp_mo_detraccion);

CALL sis_exigir(
  NOT @lote032_aplica OR (SELECT COUNT(*) = @lote032_detracciones FROM tmp_mo_detraccion_resuelta),
  'Lote 7: alguna detracción del lote no existe o su factura no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 7: una detracción no tiene la constancia, el cálculo, el depósito, el depositante o la observación esperados.');

-- ----------------------------------------------------------------------------- 1. razón social (H-33)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-33', 'contratantes', CONCAT('cliente ', IdContratante), 'NombreEmpresa', Actual, Nueva
  FROM tmp_mo_razon_social_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdContratante;

-- Mismo formato que la API (actualizar un cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'ACTUALIZAR', 'cliente', CAST(IdContratante AS CHAR),
       JSON_OBJECT('nombre_empresa', Actual), JSON_OBJECT('nombre_empresa', Nueva), 'migracion-032'
  FROM tmp_mo_razon_social_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdContratante;

UPDATE contratantes c
  JOIN tmp_mo_razon_social_resuelta r ON r.IdContratante = c.IdContratante
   SET c.NombreEmpresa = r.Nueva
 WHERE NOT (c.NombreEmpresa = r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 2. proyecto nuevo (H-13)

INSERT INTO proyectos (Nombre, IdLineaServicio)
SELECT t.Nombre, @lote032_linea FROM tmp_mo_proyecto t WHERE @lote032_crear;

SET @lote032_nuevo = (SELECT MIN(p.IdProyecto) FROM proyectos p JOIN tmp_mo_proyecto t ON p.Nombre = t.Nombre COLLATE utf8mb4_bin);

CALL sis_exigir(
  NOT @lote032_aplica OR @lote032_nuevo IS NOT NULL,
  'Lote 7: no se pudo crear el proyecto del servicio.');

INSERT INTO proyectoxcontratante (IdProyecto, IdContratante)
SELECT @lote032_nuevo, k.IdContratante FROM tmp_mo_cliente k WHERE @lote032_crear ORDER BY k.IdContratante;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT @lote032_nuevo, u.CodigoUbigeo FROM tmp_mo_ubicacion u WHERE @lote032_crear;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-13', 'proyectos', CONCAT('proyecto ', @lote032_nuevo), 'Nombre', NULL, t.Nombre
  FROM tmp_mo_proyecto t WHERE @lote032_crear;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-13', 'proyectos', CONCAT('proyecto ', @lote032_nuevo), 'IdLineaServicio', NULL, t.Linea
  FROM tmp_mo_proyecto t WHERE @lote032_crear;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', @lote032_nuevo), 'IdContratante', NULL,
       CAST(k.IdContratante AS CHAR)
  FROM tmp_mo_cliente k WHERE @lote032_crear ORDER BY k.IdContratante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', @lote032_nuevo), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_mo_ubicacion u WHERE @lote032_crear ORDER BY u.CodigoUbigeo;

-- Mismo contenido que registra la API al crear un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'CREAR', 'proyecto', CAST(@lote032_nuevo AS CHAR), NULL,
       JSON_OBJECT(
         'nombre', t.Nombre,
         'id_linea_servicio', @lote032_linea,
         'clientes', (SELECT CAST(CONCAT('[', GROUP_CONCAT(k.IdContratante ORDER BY k.IdContratante), ']') AS JSON)
                        FROM tmp_mo_cliente k),
         'ubicaciones', (SELECT CAST(CONCAT('["', GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo SEPARATOR '","'), '"]') AS JSON)
                           FROM tmp_mo_ubicacion u)),
       'migracion-032'
  FROM tmp_mo_proyecto t WHERE @lote032_crear;

-- ----------------------------------------------------------------------------- 3. contratos (H-14)

UPDATE tmp_mo_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT @lote032_nuevo, x.IdContratante, 'PRINCIPAL', NULL, g.Numero, g.Objeto,
       g.FechaSuscripcion, g.FechaInicio, g.FechaFin, g.ImporteTotal, NULL, 'PEN', g.Observacion, 'A'
  FROM tmp_mo_contrato_resuelto x
  JOIN tmp_mo_contrato g ON g.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_mo_contrato_resuelto x
  JOIN tmp_mo_contrato g ON g.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = @lote032_nuevo AND c.IdContratante1 = x.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_mo_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 7: no se pudo crear una orden de servicio del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM tmp_mo_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-032'
  FROM tmp_mo_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- ----------------------------------------------------------------------------- 4. comprobantes (H-13, H-14)

UPDATE tmp_mo_comprobante_resuelto c
  JOIN tmp_mo_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ProyectoNuevo = @lote032_nuevo,
       c.ContratoNuevo = x.IdContrato;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(ProyectoAnterior AS CHAR), CAST(ProyectoNuevo AS CHAR)
  FROM tmp_mo_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_mo_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (ProyectoAnterior <=> ProyectoNuevo), JSON_OBJECT('id_proyecto', ProyectoAnterior), JSON_OBJECT()),
         IF(NOT (ContratoAnterior <=> ContratoNuevo), JSON_OBJECT('id_contrato', ContratoAnterior), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (ProyectoAnterior <=> ProyectoNuevo), JSON_OBJECT('id_proyecto', ProyectoNuevo), JSON_OBJECT()),
         IF(NOT (ContratoAnterior <=> ContratoNuevo), JSON_OBJECT('id_contrato', ContratoNuevo), JSON_OBJECT())),
       'migracion-032'
  FROM tmp_mo_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo) OR NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

-- Proyecto y contrato a la vez: las claves foráneas exigen el cliente vinculado al proyecto y
-- el contrato del mismo cliente y proyecto.
UPDATE comprobantespago cp
  JOIN tmp_mo_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoNuevo,
       cp.IdContratoProyecto = c.ContratoNuevo
 WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo) OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 5. descripciones (H-29)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_mo_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-032'
  FROM tmp_mo_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_mo_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 6. detracciones (H-21)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_mo_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_mo_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '032', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_mo_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_032', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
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
       'migracion-032'
  FROM tmp_mo_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdDetraccion;

UPDATE detracciones d
  JOIN tmp_mo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratantes c JOIN tmp_mo_razon_social_resuelta r ON r.IdContratante = c.IdContratante
               WHERE NOT (c.NombreEmpresa = r.Nueva COLLATE utf8mb4_bin)),
  'Lote 7: un cliente no quedó con su razón social de SUNAT.');

CALL sis_exigir(
  NOT @lote032_aplica
  OR ((SELECT p.IdLineaServicio FROM proyectos p WHERE p.IdProyecto = @lote032_nuevo) <=> @lote032_linea
      AND (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
             FROM proyectoxcontratante x WHERE x.IdProyecto = @lote032_nuevo)
          = (SELECT GROUP_CONCAT(k.IdContratante ORDER BY k.IdContratante) FROM tmp_mo_cliente k)
      AND (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
             FROM proyecto_ubicacion u WHERE u.IdProyecto = @lote032_nuevo)
          = (SELECT GROUP_CONCAT(t.CodigoUbigeo ORDER BY t.CodigoUbigeo) FROM tmp_mo_ubicacion t)),
  'Lote 7: el proyecto nuevo no quedó con su línea, sus clientes o su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_mo_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdContratante <=> c.ClienteCaso)
                  OR NOT (cp.IdProyecto <=> @lote032_nuevo)
                  OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo)),
  'Lote 7: un comprobante no quedó con su cliente, el proyecto nuevo o su orden de servicio.');

-- Cada orden de servicio queda facturada al 100 % y el proyecto nuevo solo tiene el lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_contrato_resuelto x
      JOIN tmp_mo_contrato g ON g.Caso = x.Caso
     WHERE g.ImporteTotal <> (SELECT COALESCE(SUM(cp.Total), 0) FROM comprobantespago cp
                               WHERE cp.IdContratoProyecto = x.IdContrato)),
  'Lote 7: las facturas de una orden de servicio no suman su importe total.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto <=> @lote032_nuevo
       AND NOT EXISTS (SELECT 1 FROM tmp_mo_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 7: el proyecto nuevo quedó con comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT @lote032_aplica
  OR (SELECT t.Neto FROM tmp_mo_proyecto t)
     = (SELECT COALESCE(SUM(cp.Total), 0)
          FROM comprobantespago cp
          JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
         WHERE cp.IdProyecto = @lote032_nuevo)
       - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
            FROM notacredito_referencia x
            JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
           WHERE f.IdProyecto = @lote032_nuevo),
  'Lote 7: el facturado neto del proyecto nuevo no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_mo_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdEntregable)),
  'Lote 7: una línea no conservó su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_mo_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 7: una línea no quedó con la descripción de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_mo_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado)
                  OR NOT (d.DepositadoPor <=> r.PorNuevo) OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 7: una detracción no quedó con los datos de su constancia.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_mo_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdContratante = k.IdContratante)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = k.IdContratante)),
  'Lote 7: el facturado neto de un cliente cambió.');

DROP TEMPORARY TABLE tmp_mo_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_mo_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_mo_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_mo_contrato_resuelto;
DROP TEMPORARY TABLE tmp_mo_razon_social_resuelta;
DROP TEMPORARY TABLE tmp_mo_detraccion;
DROP TEMPORARY TABLE tmp_mo_descripcion;
DROP TEMPORARY TABLE tmp_mo_comprobante;
DROP TEMPORARY TABLE tmp_mo_contrato;
DROP TEMPORARY TABLE tmp_mo_ubicacion;
DROP TEMPORARY TABLE tmp_mo_proyecto;
DROP TEMPORARY TABLE tmp_mo_razon_social;
DROP TEMPORARY TABLE tmp_mo_cliente;

COMMIT;
