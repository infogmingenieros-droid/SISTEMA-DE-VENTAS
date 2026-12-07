-- =============================================================================
-- 028_lote3_ecocel.sql
--
-- Objetivo : lote 3, ECOCEL SOLUCIONES AMBIENTALES SAC (RUC 20570763564), con los datos que
--            Eleazar verificó el 2026-12-07 en los PDF de SUNAT, el contrato firmado, las
--            constancias SPOT y los estados de cuenta.
--            Diagnóstico previo: docs/db/verificacion_lote3_ecocel.sql (solo lectura).
--
--   1. Proyectos (H-13), sin IDs nuevos: nombre oficial, línea y ámbito de los 7 servicios.
--      Los caminos vecinales de Cajamarca estaban en 2 proyectos: quedan en el que tenía 3 de
--      sus 4 facturas. El otro, ya vacío, se elimina junto con sus 4 filas de la tabla heredada
--      bkproyectoxobjetoestudio (sin llave foránea ni uso en el backend), que quedan en la
--      bitácora. Los comprobantes conservan su ID: solo cambian de proyecto.
--   2. Contrato (H-14): el de Cerro Blanco, ECO-GG-CPS-18-001, por S/ 13,011.86 con IGV (el
--      monto literal: sus 4 facturas suman S/ 0.02 más por redondeo), con sus 4 facturas.
--   3. Catálogo: la línea de E001-245 pasa de AMBIENTAL a PAC (Expedientes individuales), como
--      las otras 3 facturas del servicio.
--   4. H-30: la fecha de emisión de E001-250 y E001-296 queda como en su PDF.
--   5. H-18: E001-293 y E001-303 son al crédito, con la cuota de su PDF.
--   6. H-22 y H-21: 9 detracciones pendientes quedan registradas con la fecha y el monto de su
--      constancia SPOT, depositadas por el cliente.
--   El proyecto 43 (Fortaleza, lote 1) no se modifica: solo cuenta en el control del cliente.
--   Fuera de esta migración: los pagos y saldos que solo se reportaron (E001-264, E001-245 y
--   E001-246, E001-269, E001-259, E001-305 y E001-29).
--
-- Antes de cambiar nada verifica el cliente por RUC y su facturado neto total; cada proyecto
-- por su nombre actual (o el oficial, si ya se aplicó); el proyecto a eliminar y sus objetos
-- de estudio; cada comprobante por tipo, serie y número, su cliente y su proyecto, y que
-- ningún proyecto del lote tenga comprobantes fuera de él; el contrato; las fechas de emisión,
-- la condición de pago, las cuotas, el entregable y las detracciones con su valor anterior (o
-- el nuevo); y el facturado neto de cada servicio. Si algo no coincide, se detiene sin
-- cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_028», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '028'): restaurar nombres, proyectos y fechas de
--            emisión de los comprobantes, el entregable, la condición de pago y las
--            detracciones; borrar las cuotas, las ubicaciones y el contrato (desvinculando
--            antes sus facturas) y volver a crear el proyecto eliminado con su cliente y sus
--            filas de bkproyectoxobjetoestudio.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_cliente;
CREATE TEMPORARY TABLE tmp_ecocel_cliente (
  Ruc  CHAR(11)      NOT NULL PRIMARY KEY,
  Neto DECIMAL(18,2) NOT NULL COMMENT 'Control: facturado neto de todo el cliente, incluidos los proyectos fuera del lote'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_cliente (Ruc, Neto) VALUES
  ('20570763564', 220093.83);

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_proyecto;
CREATE TEMPORARY TABLE tmp_ecocel_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado: facturas menos lo que afectan sus NC'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_proyecto (Caso, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'MONITOREO AMBIENTAL CERRO BLANCO', 'Servicio de Monitoreo Ambiental en el Paso a Desnivel Cerro Blanco Km 210+504 de la Red Vial 4: Pativilca - Trujillo', 'AMBIENTAL', 13011.88),
  (2, 'PROYECTO CHACHAPOYAS', 'Elaboración de Expedientes Individuales para el Estudio Definitivo del Proyecto: Mejoramiento de la Ruta Nacional PE-8B, Tramo Chachapoyas - Rodríguez de Mendoza', 'PAC', 0.00),
  (3, 'EXPEDIENTES INDIVIDUALES CAJAMARCA', 'Elaboración de Expedientes Individuales para la DIA - Estudios Definitivos de Caminos Vecinales (Cajamarca): EMP. PE-08 Quinden - El Guayo - El Molino (El Prado, San Miguel) y EMP. PE-08 Zapotal - Dv. El Gigante (San Bernardino, San Pablo)', 'PAC', 13216.00),
  (4, 'VÍA EVITAMIENTO JAÉN', 'Complementación de Información de Campo y Gabinete del Componente de Afectaciones Prediales para el Estudio Definitivo: Creación de la Vía de Evitamiento en la Ciudad de Jaén', 'PAC', 132376.75),
  (5, 'FAUCETT TRANSITIBILIDAD RUTA PE-20B-20K', 'Servicio del Componente Predial - Proyecto: Mejoramiento de Transitabilidad Vial Interurbana Ruta PE-20B y PE-20K desde Conexión Línea Amarilla a Nuevo Acceso Puente Santa Rosa', 'PAC', 6015.00),
  (6, 'AFECTACIONES PUENTES HUÁNUCO-UCAYALI', 'Complementación de Información de Campo y Gabinete del Componente de Afectaciones Prediales para el Estudio Definitivo: Construcción de Puentes por Reemplazo en Huánuco - Ucayali', 'PAC', 22000.04),
  (7, 'CORREDOR VIAL ALIMENTADOR', 'Revisión de Informe Mensual de Corredor Vial Alimentador', 'SUPERVISION', 2360.00);

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_ubicacion;
CREATE TEMPORARY TABLE tmp_ecocel_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '150202'),
  (2, '0101'), (2, '0106'),
  (3, '061105'), (3, '061202'),
  (4, '060801'),
  (5, '0701'),
  (6, '10'), (6, '25');

-- Proyecto que queda vacío al consolidar el caso 3 y se elimina.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_eliminar;
CREATE TEMPORARY TABLE tmp_ecocel_eliminar (
  Nombre VARCHAR(500) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_eliminar (Nombre) VALUES
  ('DIA CAMINOS VECINALES CAJAMARCA');

-- Sus filas de la tabla heredada bkproyectoxobjetoestudio, tal como las mostró el diagnóstico.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_objeto_estudio;
CREATE TEMPORARY TABLE tmp_ecocel_objeto_estudio (
  Nombre          VARCHAR(500) NOT NULL,
  IdObjetoEstudio INT          NOT NULL,
  Estado          VARCHAR(1)   NULL,
  PRIMARY KEY (Nombre, IdObjetoEstudio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_objeto_estudio (Nombre, IdObjetoEstudio, Estado) VALUES
  ('DIA CAMINOS VECINALES CAJAMARCA', 1, 'S'),
  ('DIA CAMINOS VECINALES CAJAMARCA', 2, 'S'),
  ('DIA CAMINOS VECINALES CAJAMARCA', 3, 'S'),
  ('DIA CAMINOS VECINALES CAJAMARCA', 4, 'N');

-- Todos los comprobantes de los proyectos del lote, con el caso al que pertenecen.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_comprobante;
CREATE TEMPORARY TABLE tmp_ecocel_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Contrato    VARCHAR(20)      NULL COMMENT 'PRINCIPAL: la factura se vincula al contrato principal del caso',
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_comprobante (CodigoSunat, Serie, Correlativo, Caso, Contrato) VALUES
  ('01', 'E001', 23, 1, 'PRINCIPAL'), ('01', 'E001', 28, 1, 'PRINCIPAL'), ('01', 'E001', 39, 1, 'PRINCIPAL'),
  ('01', 'E001', 40, 1, 'PRINCIPAL'),
  ('01', 'E001', 243, 2, NULL), ('01', 'E001', 244, 2, NULL), ('07', 'E001', 64, 2, NULL), ('07', 'E001', 65, 2, NULL),
  ('01', 'E001', 245, 3, NULL), ('01', 'E001', 246, 3, NULL), ('01', 'E001', 247, 3, NULL), ('01', 'E001', 248, 3, NULL),
  ('01', 'E001', 250, 4, NULL), ('01', 'E001', 255, 4, NULL), ('01', 'E001', 260, 4, NULL), ('01', 'E001', 261, 4, NULL),
  ('01', 'E001', 263, 4, NULL), ('01', 'E001', 264, 4, NULL), ('01', 'E001', 265, 4, NULL), ('01', 'E001', 266, 4, NULL),
  ('01', 'E001', 270, 4, NULL), ('01', 'E001', 293, 4, NULL), ('01', 'E001', 305, 4, NULL), ('01', 'E001', 306, 4, NULL),
  ('01', 'E001', 307, 4, NULL), ('01', 'E001', 310, 4, NULL),
  ('01', 'E001', 254, 5, NULL), ('01', 'E001', 259, 5, NULL), ('01', 'E001', 269, 5, NULL),
  ('01', 'E001', 268, 6, NULL), ('01', 'E001', 303, 6, NULL),
  ('01', 'E001', 296, 7, NULL);

-- Contrato principal (leído del PDF firmado), sin adendas.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_contrato;
CREATE TEMPORARY TABLE tmp_ecocel_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Numero           VARCHAR(150)     NOT NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  Observacion      VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_contrato (Caso, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, Observacion) VALUES
  (1, 'ECO-GG-CPS-18-001', 'Servicio de Monitoreo Ambiental en el Paso a Desnivel Cerro Blanco Km 210+504 de la Red Vial 4: Pativilca Trujillo', '2018-03-20', '2018-03-21', NULL, 13011.86, 'Propuesta N° PTE-18-005 del 19/03/2018. Plazo: 20 días calendario para 1er monitoreo (desde 21/03/2018) y 20 días calendario para 2do monitoreo al cierre de obra. Suscrito bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).');

-- Entregable de todas las líneas de cada comprobante: de LineaAnterior/Anterior a LineaNueva/Nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_entregable;
CREATE TEMPORARY TABLE tmp_ecocel_entregable (
  CodigoSunat   CHAR(2)     NOT NULL,
  Serie         CHAR(4)     NOT NULL,
  Correlativo   INT         NOT NULL,
  LineaAnterior VARCHAR(20) NOT NULL,
  Anterior      VARCHAR(30) NOT NULL,
  LineaNueva    VARCHAR(20) NOT NULL,
  Nuevo         VARCHAR(30) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_entregable (CodigoSunat, Serie, Correlativo, LineaAnterior, Anterior, LineaNueva, Nuevo) VALUES
  ('01', 'E001', 245, 'AMBIENTAL', 'EXPEDIENTE_INDIVIDUAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL');

-- Fechas de emisión según el PDF de SUNAT (H-30).
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_fecha;
CREATE TEMPORARY TABLE tmp_ecocel_fecha (
  Serie         CHAR(4) NOT NULL,
  Correlativo   INT     NOT NULL,
  FechaAnterior DATE    NOT NULL,
  FechaNueva    DATE    NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_fecha (Serie, Correlativo, FechaAnterior, FechaNueva) VALUES
  ('E001', 250, '2024-07-20', '2024-08-16'),
  ('E001', 296, '2025-09-29', '2025-09-22');

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_condicion;
CREATE TEMPORARY TABLE tmp_ecocel_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 293, 'CREDITO'),
  ('E001', 303, 'CREDITO');

-- Cuotas de las facturas al crédito, las de su PDF (suman el total menos la detracción).
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_cuota;
CREATE TEMPORARY TABLE tmp_ecocel_cuota (
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_cuota (Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('E001', 293, 1, '2025-09-04', 13207.18),
  ('E001', 303, 1, '2025-11-17', 11968.03);

-- Detracciones pendientes con su constancia SPOT: MontoDetraccion es el de la factura y
-- MontoDepositado el que recibió SUNAT según la constancia.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_detraccion;
CREATE TEMPORARY TABLE tmp_ecocel_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  DepositadoPor   VARCHAR(10)   NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_detraccion (Serie, Correlativo, Constancia, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor) VALUES
  ('E001', 263, '282642709', 346.00, '2025-09-06', 347.00, 'CLIENTE'),
  ('E001', 264, '282642711', 480.00, '2025-09-06', 480.00, 'CLIENTE'),
  ('E001', 265, '282642721', 332.00, '2025-09-06', 332.00, 'CLIENTE'),
  ('E001', 266, '282642731', 222.00, '2025-09-06', 222.00, 'CLIENTE'),
  ('E001', 269, '282642735', 475.00, '2025-09-06', 476.00, 'CLIENTE'),
  ('E001', 270, '282642737', 660.00, '2025-09-06', 660.00, 'CLIENTE'),
  ('E001', 293, '303939733', 1801.00, '2026-05-05', 1801.00, 'CLIENTE'),
  ('E001', 306, '303940622', 600.00, '2026-05-05', 600.00, 'CLIENTE'),
  ('E001', 307, '303941180', 1200.00, '2026-05-05', 1200.00, 'CLIENTE');

-- Observación de las detracciones pendientes que se limpia al registrarlas.
SET @lote028_observacion_pendiente = 'Existe informacion de detraccion incompleta; pendiente completar datos';

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote028_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_ecocel_cliente t ON t.Ruc = c.NroDocumento);
SET @lote028_aplica = @lote028_cliente IS NOT NULL;
SET @lote028_neto_cliente = (SELECT Neto FROM tmp_ecocel_cliente);

-- 0. Control: el facturado neto de todo el cliente (incluye los proyectos fuera del lote).
CALL sis_exigir(
  NOT @lote028_aplica
  OR @lote028_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote028_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote028_cliente),
  'Lote 3: el facturado neto del cliente no coincide con el del diagnóstico.');

-- 1. Proyectos del lote: por su nombre actual o, si ya se aplicó, por el oficial.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio, t.Neto
  FROM tmp_ecocel_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote028_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote028_casos = (SELECT COUNT(*) FROM tmp_ecocel_proyecto);

CALL sis_exigir(
  NOT @lote028_aplica
  OR (SELECT COUNT(*) = @lote028_casos AND COUNT(DISTINCT Caso) = @lote028_casos
           AND COUNT(DISTINCT IdProyecto) = @lote028_casos
        FROM tmp_ecocel_proyecto_resuelto),
  'Lote 3: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_proyecto_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 3: una línea de servicio indicada no existe en el catálogo.');

-- Proyecto a eliminar: debe existir, salvo que esta migración ya lo haya eliminado.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_eliminar_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_eliminar_resuelto (
  IdProyecto      INT               NOT NULL PRIMARY KEY,
  Nombre          VARCHAR(500)      NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_eliminar_resuelto (IdProyecto, Nombre, IdLineaServicio)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio
  FROM tmp_ecocel_eliminar t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote028_cliente
  JOIN proyectos p ON p.IdProyecto = x.IdProyecto AND TRIM(p.Nombre) = t.Nombre;

CALL sis_exigir(
  NOT @lote028_aplica
  OR NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_eliminar t
     WHERE (SELECT COUNT(*) FROM tmp_ecocel_eliminar_resuelto e WHERE TRIM(e.Nombre) = t.Nombre) <> 1
       AND NOT EXISTS (SELECT 1 FROM sis_correccion_historica h
                        WHERE h.Migracion = '028' AND h.Tabla = 'proyectos' AND h.Columna = 'Nombre'
                          AND h.ValorNuevo IS NULL AND TRIM(h.ValorAnterior) = t.Nombre)),
  'Lote 3: el proyecto a eliminar no se encontró (cliente y nombre) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_eliminar_resuelto e
                JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = e.IdProyecto),
  'Lote 3: el proyecto a eliminar es también un proyecto del lote.');

-- Solo puede tener a este cliente y los comprobantes del lote (que se trasladan).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_eliminar_resuelto e
     WHERE EXISTS (SELECT 1 FROM proyectoxcontratante x
                    WHERE x.IdProyecto = e.IdProyecto AND x.IdContratante <> @lote028_cliente)
        OR EXISTS (SELECT 1 FROM contratosdeproyectos k WHERE k.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM fac_borrador b WHERE b.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM proyecto_ubicacion u WHERE u.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM proyectoxobjetoestudio o WHERE o.IdProyecto = e.IdProyecto)),
  'Lote 3: el proyecto a eliminar tiene otros clientes, contratos, borradores, ubicaciones u objetos de estudio vigentes.');

-- Sus filas de bkproyectoxobjetoestudio son exactamente las del diagnóstico.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_objeto_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_objeto_resuelto (
  IdFila          INT          NOT NULL PRIMARY KEY COMMENT 'IdProyectoxObjectoEstudio',
  IdProyecto      INT          NOT NULL,
  IdObjetoEstudio INT          NOT NULL,
  Estado          VARCHAR(1)   NULL,
  Esperada        TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_objeto_resuelto (IdFila, IdProyecto, IdObjetoEstudio, Estado, Esperada)
SELECT o.IdProyectoxObjectoEstudio, o.IdProyecto, o.IdObjetoEstudio, o.Estado,
       EXISTS (SELECT 1 FROM tmp_ecocel_objeto_estudio t
                WHERE t.Nombre = TRIM(e.Nombre) AND t.IdObjetoEstudio = o.IdObjetoEstudio
                  AND t.Estado <=> o.Estado)
  FROM bkproyectoxobjetoestudio o
  JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = o.IdProyecto;

SET @lote028_eliminar = (SELECT COUNT(*) FROM tmp_ecocel_eliminar_resuelto);
SET @lote028_objetos = (SELECT COUNT(*) FROM tmp_ecocel_objeto_estudio);
SET @lote028_objetos_hallados = (SELECT COUNT(*) FROM tmp_ecocel_objeto_resuelto);
SET @lote028_objetos_distintos = (SELECT COUNT(*) FROM tmp_ecocel_objeto_resuelto WHERE Esperada = 0);

CALL sis_exigir(
  @lote028_objetos_distintos = 0 AND (@lote028_eliminar = 0 OR @lote028_objetos_hallados = @lote028_objetos),
  'Lote 3: los objetos de estudio del proyecto a eliminar no son los del diagnóstico.');

-- 2. Comprobantes del lote: existen, son del cliente y están en un proyecto del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_comprobante_resuelto (
  IdComprobante    INT              NOT NULL PRIMARY KEY,
  CodigoSunat      CHAR(2)          NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  Caso             TINYINT UNSIGNED NOT NULL,
  Contrato         VARCHAR(20)      NULL,
  IdContratante    INT              NOT NULL,
  ProyectoAnterior INT              NULL,
  ProyectoNuevo    INT              NOT NULL,
  ContratoAnterior INT              NULL,
  ContratoNuevo    INT              NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_comprobante_resuelto
  (IdComprobante, CodigoSunat, Registro, Caso, Contrato, IdContratante, ProyectoAnterior, ProyectoNuevo, ContratoAnterior)
SELECT cp.IdComprobante, t.CodigoSunat, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso,
       t.Contrato, cp.IdContratante, cp.IdProyecto, r.IdProyecto, cp.IdContratoProyecto
  FROM tmp_ecocel_comprobante t
  JOIN tmp_ecocel_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo;

SET @lote028_comprobantes = (SELECT COUNT(*) FROM tmp_ecocel_comprobante);

CALL sis_exigir(
  NOT @lote028_aplica
  OR (SELECT COUNT(*) = @lote028_comprobantes FROM tmp_ecocel_comprobante_resuelto),
  'Lote 3: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_comprobante_resuelto WHERE IdContratante <> @lote028_cliente),
  'Lote 3: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM tmp_ecocel_proyecto_resuelto r WHERE r.IdProyecto = c.ProyectoAnterior)
       AND NOT EXISTS (SELECT 1 FROM tmp_ecocel_eliminar_resuelto e WHERE e.IdProyecto = c.ProyectoAnterior)),
  'Lote 3: algún comprobante del lote está en un proyecto que no es del lote.');

-- Todo comprobante de los proyectos del lote figura en el lote (ninguno queda donde no va).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdProyecto IN (SELECT IdProyecto FROM tmp_ecocel_proyecto_resuelto)
            OR cp.IdProyecto IN (SELECT IdProyecto FROM tmp_ecocel_eliminar_resuelto))
       AND NOT EXISTS (SELECT 1 FROM tmp_ecocel_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 3: un proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_comprobante WHERE Contrato IS NOT NULL AND (Contrato <> 'PRINCIPAL' OR CodigoSunat <> '01')),
  'Lote 3: solo una factura se vincula, y solo al contrato principal.');

-- 3. Contrato: si ya existe (por su número, en su proyecto), con el mismo monto; su proyecto no
--    tiene otros contratos y ningún otro contrato usa el número.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_contrato_resuelto (Caso, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, r.IdProyecto, @lote028_cliente,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = @lote028_cliente
           AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = k.Numero COLLATE utf8mb4_bin)
  FROM tmp_ecocel_contrato k
  JOIN tmp_ecocel_proyecto_resuelto r ON r.Caso = k.Caso;

SET @lote028_contratos = (SELECT COUNT(*) FROM tmp_ecocel_contrato);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_contratos FROM tmp_ecocel_contrato_resuelto),
  'Lote 3: el contrato no corresponde a ningún proyecto del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_ecocel_contrato_resuelto x ON x.IdProyecto = c.IdProyecto
     WHERE NOT (c.IdContratoProyecto <=> x.IdContrato)),
  'Lote 3: el proyecto del contrato ya tiene contratos o adendas distintos al del lote.');

CALL sis_exigir(
  NOT @lote028_aplica
  OR NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos c
      JOIN tmp_ecocel_contrato k
        ON REPLACE(c.NroDocumentoProyecto, '-', '') = REPLACE(k.Numero, '-', '') COLLATE utf8mb4_bin
     WHERE NOT (c.IdProyecto <=> (SELECT r.IdProyecto FROM tmp_ecocel_proyecto_resuelto r WHERE r.Caso = k.Caso))),
  'Lote 3: el número del contrato ya lo usa un contrato de otro proyecto.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_ecocel_contrato k ON k.Caso = x.Caso
     WHERE NOT (c.ImporteTotal <=> k.ImporteTotal) OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 3: el contrato del lote ya existe con otro monto, otra moneda o inactivo.');

-- Una factura del lote solo puede estar sin contrato o ya en el principal de su caso.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.Contrato <=> 'PRINCIPAL'
                AND c.ContratoAnterior <=> (SELECT x.IdContrato FROM tmp_ecocel_contrato_resuelto x
                                             WHERE x.Caso = c.Caso))),
  'Lote 3: un comprobante del lote ya está vinculado a otro contrato.');

-- 4. Fechas de emisión: la anterior o, si ya se aplicó, la nueva. Con la nueva, nada de lo
--    que depende de la factura (detracción, cuotas, NC, ajustes) queda antes de la emisión.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_fecha_resuelta;
CREATE TEMPORARY TABLE tmp_ecocel_fecha_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Actual        DATE         NOT NULL,
  Anterior      DATE         NOT NULL,
  Nueva         DATE         NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_fecha_resuelta (IdComprobante, Registro, Actual, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.FechaEmision, t.FechaAnterior, t.FechaNueva
  FROM tmp_ecocel_fecha t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote028_cliente;

SET @lote028_fechas = (SELECT COUNT(*) FROM tmp_ecocel_fecha);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_fechas FROM tmp_ecocel_fecha_resuelta),
  'Lote 3: alguna factura con fecha de emisión a corregir no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_fecha_resuelta WHERE Actual <> Anterior AND Actual <> Nueva),
  'Lote 3: la fecha de emisión de una factura no es la esperada.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_fecha_resuelta r
     WHERE EXISTS (SELECT 1 FROM detracciones d
                    WHERE d.IdComprobante = r.IdComprobante AND d.FechaDetraccion < r.Nueva)
        OR EXISTS (SELECT 1 FROM comprobante_cuota q
                    WHERE q.IdComprobante = r.IdComprobante AND q.FechaVencimiento <= r.Nueva)
        OR EXISTS (SELECT 1 FROM notacredito_referencia x
                     JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
                    WHERE x.IdComprobanteFactura = r.IdComprobante AND nc.FechaEmision < r.Nueva)
        OR EXISTS (SELECT 1 FROM regularizacionesfactura a
                    WHERE a.IdComprobante = r.IdComprobante AND a.FechaRegularizacion < r.Nueva)),
  'Lote 3: con la nueva fecha de emisión, una detracción, cuota, nota de crédito o ajuste quedaría antes de la emisión.');

-- 5. Condición de pago: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_ecocel_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.CondicionPago, t.Condicion
  FROM tmp_ecocel_condicion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote028_cliente;

SET @lote028_condiciones = (SELECT COUNT(*) FROM tmp_ecocel_condicion);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_condiciones FROM tmp_ecocel_condicion_resuelta),
  'Lote 3: alguna factura con condición de pago del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 3: una factura del lote ya tiene otra condición de pago.');

-- 6. Cuotas: la factura no tiene ninguna o ya tiene exactamente las del lote, y suman el
--    total menos la detracción.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_ecocel_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_ecocel_cuota t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote028_cliente;

SET @lote028_cuotas = (SELECT COUNT(*) FROM tmp_ecocel_cuota);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_cuotas FROM tmp_ecocel_cuota_resuelta),
  'Lote 3: alguna factura con cuotas del lote no existe o es de otro cliente.');

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_ecocel_cuota_comprobante (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Cuotas        INT           NOT NULL,
  Suma          DECIMAL(18,2) NOT NULL,
  Existentes    INT           NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_cuota_comprobante (IdComprobante, Registro, Cuotas, Suma)
SELECT IdComprobante, MIN(Registro), COUNT(*), SUM(Monto)
  FROM tmp_ecocel_cuota_resuelta
 GROUP BY IdComprobante;

UPDATE tmp_ecocel_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_ecocel_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_ecocel_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 3: una factura del lote ya tiene otras cuotas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_cuota_comprobante k
      JOIN comprobantespago cp ON cp.IdComprobante = k.IdComprobante
      LEFT JOIN detracciones d ON d.IdComprobante = k.IdComprobante
     WHERE k.Suma <> cp.Total - COALESCE(d.MontoDetraccion, 0)),
  'Lote 3: las cuotas de una factura no suman el total menos la detracción.');

-- 7. Entregables: cada línea del comprobante tiene el anterior o, si ya se aplicó, el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_ecocel_entregable_resuelto (
  IdComprobante  INT               NOT NULL PRIMARY KEY,
  Registro       VARCHAR(100)      NOT NULL,
  IdAnterior     SMALLINT UNSIGNED NULL,
  IdNuevo        SMALLINT UNSIGNED NULL,
  CodigoAnterior VARCHAR(60)       NOT NULL,
  CodigoNuevo    VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_entregable_resuelto (IdComprobante, Registro, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       ea.IdTipoEntregable, en.IdTipoEntregable,
       CONCAT(t.LineaAnterior, '/', t.Anterior), CONCAT(t.LineaNueva, '/', t.Nuevo)
  FROM tmp_ecocel_entregable t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote028_cliente
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.Anterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.LineaNueva
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Nuevo;

SET @lote028_entregables = (SELECT COUNT(*) FROM tmp_ecocel_entregable);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_entregables FROM tmp_ecocel_entregable_resuelto),
  'Lote 3: algún comprobante con cambio de entregable no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_entregable_resuelto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Lote 3: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_entregable_resuelto e
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = e.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = e.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> e.IdAnterior OR cc.IdTipoEntregable <=> e.IdNuevo))),
  'Lote 3: una línea de un comprobante del lote tiene otro entregable.');

-- 8. Detracciones: misma constancia y monto de la factura; pendientes y sin datos del depósito
--    o, si ya se aplicó, registradas con los de la constancia.
DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_ecocel_detraccion_resuelta (
  IdDetraccion        INT           NOT NULL PRIMARY KEY,
  Registro            VARCHAR(100)  NOT NULL,
  Estado              VARCHAR(20)   NOT NULL,
  Constancia          VARCHAR(100)  NULL,
  MontoDetraccion     DECIMAL(18,2) NULL,
  Porcentaje          DECIMAL(5,2)  NULL,
  FechaActual         DATE          NULL,
  DepositadoActual    DECIMAL(18,2) NULL,
  PorActual           VARCHAR(10)   NULL,
  ObservacionActual   VARCHAR(500)  NULL,
  ConstanciaEsperada  VARCHAR(100)  NOT NULL,
  MontoEsperado       DECIMAL(18,2) NOT NULL,
  FechaNueva          DATE          NOT NULL,
  DepositadoNuevo     DECIMAL(18,2) NOT NULL,
  PorNuevo            VARCHAR(10)   NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_detraccion_resuelta
  (IdDetraccion, Registro, Estado, Constancia, MontoDetraccion, Porcentaje, FechaActual, DepositadoActual,
   PorActual, ObservacionActual, ConstanciaEsperada, MontoEsperado, FechaNueva, DepositadoNuevo, PorNuevo)
SELECT d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), d.Estado, d.NumeroConstancia,
       d.MontoDetraccion, d.PorcentajeDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor,
       d.Observacion, t.Constancia, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado, t.DepositadoPor
  FROM tmp_ecocel_detraccion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote028_cliente
  JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

SET @lote028_detracciones = (SELECT COUNT(*) FROM tmp_ecocel_detraccion);

CALL sis_exigir(
  NOT @lote028_aplica OR (SELECT COUNT(*) = @lote028_detracciones FROM tmp_ecocel_detraccion_resuelta),
  'Lote 3: alguna detracción del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_detraccion_resuelta
     WHERE NOT (TRIM(Constancia) <=> ConstanciaEsperada) OR NOT (MontoDetraccion <=> MontoEsperado)
        OR Porcentaje IS NULL
        OR NOT ((Estado = 'PENDIENTE' AND FechaActual IS NULL AND DepositadoActual IS NULL AND PorActual IS NULL
                 AND (ObservacionActual IS NULL
                      OR ObservacionActual = @lote028_observacion_pendiente COLLATE utf8mb4_bin))
                OR (Estado = 'REGISTRADA' AND FechaActual <=> FechaNueva AND DepositadoActual <=> DepositadoNuevo
                    AND PorActual <=> PorNuevo AND ObservacionActual IS NULL))),
  'Lote 3: una detracción no tiene la constancia, el monto o el estado esperados.');

-- 9. Los montos no cambian: el facturado neto de cada servicio ya debe ser el de los documentos
--    (facturas del lote menos lo que afectan sus NC, estén hoy en el proyecto que estén).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM tmp_ecocel_comprobante_resuelto c
                        JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
                       WHERE c.Caso = r.Caso AND c.CodigoSunat = '01')
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = @lote028_cliente
                         AND EXISTS (SELECT 1 FROM tmp_ecocel_comprobante t
                                      WHERE t.Caso = r.Caso AND t.CodigoSunat = '01'
                                        AND t.Serie = f.Serie AND t.Correlativo = f.Correlativo))),
  'Lote 3: el facturado neto de un servicio no coincide con el de sus documentos.');

-- ----------------------------------------------------------------------------- 1. proyectos

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_auditoria;
CREATE TEMPORARY TABLE tmp_ecocel_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_ecocel_ubicacion u
  JOIN tmp_ecocel_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_ecocel_ubicacion u
  JOIN tmp_ecocel_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_ecocel_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-028'
  FROM tmp_ecocel_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. comprobantes

-- Cada comprobante pasa al proyecto de su caso, con el mismo ID.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(ProyectoAnterior AS CHAR), CAST(ProyectoNuevo AS CHAR)
  FROM tmp_ecocel_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_proyecto', ProyectoAnterior),
       JSON_OBJECT('id_proyecto', ProyectoNuevo),
       'migracion-028'
  FROM tmp_ecocel_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_ecocel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoNuevo
 WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo);

-- ----------------------------------------------------------------------------- 3. contrato

UPDATE tmp_ecocel_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, 'PRINCIPAL', NULL, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal, NULL, 'PEN', k.Observacion, 'A'
  FROM tmp_ecocel_contrato_resuelto x
  JOIN tmp_ecocel_contrato k ON k.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_ecocel_contrato_resuelto x
  JOIN tmp_ecocel_contrato k ON k.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante1 = x.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL' AND c.NroDocumentoProyecto = k.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 3: no se pudo crear el contrato del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(c.ImporteTotal AS CHAR)
  FROM tmp_ecocel_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-028'
  FROM tmp_ecocel_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Facturas del principal.
UPDATE tmp_ecocel_comprobante_resuelto c
  JOIN tmp_ecocel_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ContratoNuevo = x.IdContrato
 WHERE c.Contrato = 'PRINCIPAL';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_ecocel_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-028'
  FROM tmp_ecocel_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_ecocel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 4. proyecto vacío

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp
                JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = cp.IdProyecto),
  'Lote 3: el proyecto a eliminar aún tiene comprobantes.');

-- Las filas heredadas de objetos de estudio quedan completas en la bitácora (para reponerlas).
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'bkproyectoxobjetoestudio', CONCAT('proyecto ', IdProyecto, ' objeto ', IdObjetoEstudio),
       'fila', CONCAT('IdProyectoxObjectoEstudio=', IdFila, '; IdObjetoEstudio=', IdObjetoEstudio,
                      '; Estado=', COALESCE(Estado, 'NULL')),
       NULL
  FROM tmp_ecocel_objeto_resuelto
 ORDER BY IdProyecto, IdObjetoEstudio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
  JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = x.IdProyecto
 ORDER BY x.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-13', 'proyectos', CONCAT('proyecto ', e.IdProyecto), 'Nombre', e.Nombre, NULL
  FROM tmp_ecocel_eliminar_resuelto e
 ORDER BY e.IdProyecto;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ELIMINAR', 'proyecto', CAST(e.IdProyecto AS CHAR),
       JSON_OBJECT('nombre', e.Nombre, 'id_linea_servicio', e.IdLineaServicio,
                   'clientes', JSON_ARRAY(@lote028_cliente), 'ubicaciones', JSON_ARRAY()),
       NULL, 'migracion-028'
  FROM tmp_ecocel_eliminar_resuelto e
 ORDER BY e.IdProyecto;

DELETE o FROM bkproyectoxobjetoestudio o
  JOIN tmp_ecocel_objeto_resuelto r ON r.IdFila = o.IdProyectoxObjectoEstudio;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = x.IdProyecto;

DELETE p FROM proyectos p
  JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = p.IdProyecto;

-- ----------------------------------------------------------------------------- 5. entregable

DROP TEMPORARY TABLE IF EXISTS tmp_ecocel_linea;
CREATE TEMPORARY TABLE tmp_ecocel_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_ecocel_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, e.IdComprobante, CONCAT(e.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       e.IdAnterior, e.IdNuevo, e.CodigoAnterior, e.CodigoNuevo
  FROM tmp_ecocel_entregable_resuelto e
  JOIN comprobanteconceptos cc ON cc.IdComprobante = e.IdComprobante AND cc.IdTipoEntregable = e.IdAnterior
 WHERE e.IdAnterior <> e.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_ecocel_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-028'
  FROM tmp_ecocel_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_ecocel_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 6. fechas de emisión

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-30', 'comprobantespago', Registro, 'FechaEmision',
       DATE_FORMAT(Actual, '%Y-%m-%d'), DATE_FORMAT(Nueva, '%Y-%m-%d')
  FROM tmp_ecocel_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Actual, '%Y-%m-%d')),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Nueva, '%Y-%m-%d')),
       'migracion-028'
  FROM tmp_ecocel_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_ecocel_fecha_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.FechaEmision = r.Nueva
 WHERE cp.FechaEmision <> r.Nueva;

-- ----------------------------------------------------------------------------- 7. crédito y cuotas

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_ecocel_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-028'
  FROM tmp_ecocel_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_ecocel_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_ecocel_cuota_resuelta r
  JOIN tmp_ecocel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-028'
  FROM tmp_ecocel_cuota_resuelta r
  JOIN tmp_ecocel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_ecocel_cuota_resuelta r
  JOIN tmp_ecocel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 8. detracciones

-- Solo las pendientes: en ellas fecha, monto depositado y depositante están vacíos.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-22', 'detracciones', Registro, 'Estado', Estado, 'REGISTRADA'
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE'
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-22', 'detracciones', Registro, 'FechaDetraccion', NULL, DATE_FORMAT(FechaNueva, '%Y-%m-%d')
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE'
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-22', 'detracciones', Registro, 'MontoDepositado', NULL, CAST(DepositadoNuevo AS CHAR)
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE'
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-21', 'detracciones', Registro, 'DepositadoPor', NULL, PorNuevo
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE'
 ORDER BY IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '028', 'H-22', 'detracciones', Registro, 'Observacion', ObservacionActual, NULL
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE' AND ObservacionActual IS NOT NULL
 ORDER BY IdDetraccion;

-- Mismo formato que la API al registrar la constancia: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_028', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         JSON_OBJECT('estado', Estado, 'fecha_detraccion', NULL, 'monto_depositado', NULL, 'depositado_por', NULL),
         IF(ObservacionActual IS NULL, JSON_OBJECT(), JSON_OBJECT('observacion', ObservacionActual))),
       JSON_MERGE_PRESERVE(
         JSON_OBJECT('estado', 'REGISTRADA', 'fecha_detraccion', DATE_FORMAT(FechaNueva, '%Y-%m-%d'),
                     'monto_depositado', CAST(DepositadoNuevo AS CHAR), 'depositado_por', PorNuevo),
         IF(ObservacionActual IS NULL, JSON_OBJECT(), JSON_OBJECT('observacion', NULL))),
       'migracion-028'
  FROM tmp_ecocel_detraccion_resuelta
 WHERE Estado = 'PENDIENTE'
 ORDER BY IdDetraccion;

-- El trigger valida la fecha contra la emisión de la factura y que no sea futura.
UPDATE detracciones d
  JOIN tmp_ecocel_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.Estado = 'REGISTRADA',
       d.FechaDetraccion = r.FechaNueva,
       d.MontoDepositado = r.DepositadoNuevo,
       d.DepositadoPor = r.PorNuevo,
       d.Observacion = NULL
 WHERE d.Estado = 'PENDIENTE';

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_ecocel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 3: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_ubicacion u JOIN tmp_ecocel_proyecto_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 3: falta una ubicación de un proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_ecocel_eliminar_resuelto e ON e.IdProyecto = p.IdProyecto)
  AND NOT EXISTS (SELECT 1 FROM bkproyectoxobjetoestudio o
                    JOIN tmp_ecocel_objeto_resuelto r ON r.IdFila = o.IdProyectoxObjectoEstudio),
  'Lote 3: el proyecto vacío o sus objetos de estudio no se eliminaron.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_ecocel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo)
                  OR (c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo))),
  'Lote 3: un comprobante no quedó en su proyecto o en su contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_ecocel_entregable_resuelto e ON e.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> e.IdNuevo)),
  'Lote 3: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_ecocel_fecha_resuelta r ON r.IdComprobante = cp.IdComprobante
               WHERE cp.FechaEmision <> r.Nueva),
  'Lote 3: una factura no quedó con su fecha de emisión.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_ecocel_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 3: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_ecocel_cuota_resuelta r
               WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                                  WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                                    AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 3: falta una cuota del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_ecocel_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (d.FechaDetraccion <=> r.FechaNueva)
                  OR NOT (d.MontoDepositado <=> r.DepositadoNuevo) OR NOT (d.DepositadoPor <=> r.PorNuevo)
                  OR d.Observacion IS NOT NULL OR NOT (d.MontoDetraccion <=> r.MontoEsperado)),
  'Lote 3: una detracción no quedó registrada con los datos de su constancia.');

-- El facturado neto de cada proyecto es el de sus documentos, y el del cliente no cambió.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_ecocel_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 3: el facturado neto de un proyecto no quedó como el de sus documentos.');

CALL sis_exigir(
  NOT @lote028_aplica
  OR @lote028_neto_cliente =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote028_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote028_cliente),
  'Lote 3: el facturado neto del cliente cambió.');

DROP TEMPORARY TABLE tmp_ecocel_linea;
DROP TEMPORARY TABLE tmp_ecocel_auditoria;
DROP TEMPORARY TABLE tmp_ecocel_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_ecocel_entregable_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_cuota_comprobante;
DROP TEMPORARY TABLE tmp_ecocel_cuota_resuelta;
DROP TEMPORARY TABLE tmp_ecocel_condicion_resuelta;
DROP TEMPORARY TABLE tmp_ecocel_fecha_resuelta;
DROP TEMPORARY TABLE tmp_ecocel_contrato_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_objeto_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_eliminar_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_ecocel_detraccion;
DROP TEMPORARY TABLE tmp_ecocel_cuota;
DROP TEMPORARY TABLE tmp_ecocel_condicion;
DROP TEMPORARY TABLE tmp_ecocel_fecha;
DROP TEMPORARY TABLE tmp_ecocel_entregable;
DROP TEMPORARY TABLE tmp_ecocel_contrato;
DROP TEMPORARY TABLE tmp_ecocel_comprobante;
DROP TEMPORARY TABLE tmp_ecocel_objeto_estudio;
DROP TEMPORARY TABLE tmp_ecocel_eliminar;
DROP TEMPORARY TABLE tmp_ecocel_ubicacion;
DROP TEMPORARY TABLE tmp_ecocel_proyecto;
DROP TEMPORARY TABLE tmp_ecocel_cliente;

COMMIT;
