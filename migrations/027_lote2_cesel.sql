-- =============================================================================
-- 027_lote2_cesel.sql
--
-- Objetivo : lote 2, CESEL S.A. (RUC 20101064191), con los datos que Eleazar verificó el
--            2026-12-07 en los PDF de SUNAT, los contratos firmados y la constancia SPOT.
--            Diagnóstico previo: docs/db/verificacion_lote2_cesel.sql (solo lectura).
--
--   1. Proyectos (H-13), sin IDs nuevos: nombre oficial, línea y ámbito de los 6 servicios.
--      El Corredor Vial Apurímac - Cusco T3 ST3 estaba partido en 3 proyectos: queda en uno
--      (el que conserva su relación histórica de objetos de estudio), otro se reutiliza para
--      el EIA-SD de los tramos 3 y 5 (E001-148 y E001-149, que estaban mezcladas) y el
--      tercero, ya vacío y sin otras referencias, se elimina.
--      Los comprobantes conservan su ID: solo cambian de proyecto.
--   2. Contratos (H-14): el principal del T3 ST3 (S/ 566,831.88 con IGV), la Adenda N° 1
--      (sin cambio de monto) y la Adenda N° 2 (reducción de S/ 187,697.88: monto vigente
--      S/ 379,134.00). Sus 9 facturas quedan vinculadas al principal.
--   3. H-04 y H-18: las NC E001-59 y E001-60 (tipo 13) modifican la factura E001-231 de
--      CESEL, no la E001-321 de otro cliente. E001-231 es al crédito (su cuota original,
--      del PDF) y cada NC registra su cuota (el nuevo cronograma).
--   4. Catálogo: las líneas de los Ejes Viales 4 Amazonas pasan de «Propuesta técnica» a
--      «Servicio PAC», y las de las NC E001-59 y E001-60 al entregable de su factura
--      (Conservación vial).
--   5. H-29: las descripciones de E001-148 y E001-149 quedan como en su PDF (E001-148 tenía
--      el tramo de E001-149 y ambas guiones perdidos, guardados como «?»).
--   6. H-20: la fecha de la detracción de E001-282 (2005-05-23) pasa a 2025-05-23, según la
--      constancia SPOT N° 270718467.
--   Fuera de esta migración: el saldo de E001-144 (S/ 15,768.00), los céntimos por redondeo
--   y las otras NC tipo 13 de la base.
--
-- Antes de cambiar nada verifica el cliente por RUC; cada proyecto por su nombre actual (o el
-- oficial, si ya se aplicó); cada comprobante por tipo, serie y número, su cliente y su
-- proyecto, y que ningún proyecto del lote tenga comprobantes fuera de él; los contratos ya
-- existentes; las referencias y cuotas de las NC; las descripciones, los entregables y la
-- detracción con su valor anterior (o el nuevo); y el facturado neto de cada servicio. Si
-- algo no coincide, se detiene sin cambios. Sin el cliente (p. ej. una base nueva) no hace
-- nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_027», visible en la página de Auditoría).
-- Fecha    : 2026-12-07
-- Reversión: según la bitácora (Migracion = '027'): restaurar nombres, líneas, proyectos de
--            los comprobantes, entregables, descripciones, la fecha de la detracción, la
--            condición de pago y las referencias de las NC; borrar las cuotas, las
--            ubicaciones y los contratos creados (primero las adendas) y volver a crear el
--            proyecto eliminado con su cliente.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_cliente;
CREATE TEMPORARY TABLE tmp_cesel_cliente (
  Ruc CHAR(11) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_cliente (Ruc) VALUES
  ('20101064191');

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_proyecto;
CREATE TEMPORARY TABLE tmp_cesel_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL,
  Neto          DECIMAL(18,2)    NOT NULL COMMENT 'Facturado neto esperado: facturas menos lo que afectan sus NC'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_proyecto (Caso, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'CV APURIMAC - CUSCO T3 ST3', 'Corredor Vial Apurímac - Cusco, Tramo 3 Subtramo 3 (Pte. Ichuray - Pte. Sayhua): Componente de Afectaciones Prediales', 'PAC', 345863.91),
  (2, 'PREDIAL T3 ST 3', 'Estudio de Impacto Ambiental Semidetallado (EIA-SD) - Mejoramiento del Corredor Vial Apurímac - Cusco (Tramos 3 y 5)', 'AMBIENTAL', 30550.20),
  (3, 'CERRO NEGRO', 'Revisión, Conformidad y Cotejo de Datos al Undécimo Informe Semestral - Mejoramiento y Conservación Vial: Corredor Vial Andahuaylas (Empalme PE-3S) - Pampachiri - Negromayo (Empalme PE-30A)', 'VIAL', 53383.20),
  (4, 'AEROP.INTERN. J. CHAVEZ', 'Revisión del Informe sobre la Gestión Socio Ambiental del Servicio de Supervisión de la Ejecución de Mejoras en el Aeropuerto Internacional Jorge Chávez (AIJCH)', 'SUPERVISION', 53553.13),
  (5, 'TRAMO 3 SIASME - SARAMIRIZA', 'Estudio de Preinversión a Nivel de Perfil del Eje Vial 4 - Amazonas: Tramo 3 Nuevo Siasme - Saramiriza', 'PAC', 35046.00),
  (6, 'TRAMO 2 PTE. WAWICO - NIEVA', 'Revisión, Actualización y Optimización del Estudio de Preinversión a Nivel de Perfil del Eje Vial 4 Amazonas: Tramo 2 Pte. Wawico - Nuevo Siasme - Santa María de Nieva', 'PAC', 40186.08);

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_ubicacion;
CREATE TEMPORARY TABLE tmp_cesel_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '03'), (1, '08'),
  (2, '03'), (2, '0807'),
  (3, '030201'), (3, '030210'),
  (4, '070101'),
  (5, '0104'), (5, '160703'),
  (6, '010205'), (6, '010401');

-- Proyecto que queda vacío al consolidar el caso 1 y se elimina.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_eliminar;
CREATE TEMPORARY TABLE tmp_cesel_eliminar (
  Nombre VARCHAR(500) NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_eliminar (Nombre) VALUES
  ('T3-SUBT 3');

-- Todos los comprobantes de los proyectos del lote, con el caso al que pertenecen.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_comprobante;
CREATE TEMPORARY TABLE tmp_cesel_comprobante (
  CodigoSunat CHAR(2)          NOT NULL,
  Serie       CHAR(4)          NOT NULL,
  Correlativo INT              NOT NULL,
  Caso        TINYINT UNSIGNED NOT NULL,
  Contrato    VARCHAR(20)      NULL COMMENT 'PRINCIPAL: la factura se vincula al contrato principal del caso',
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_comprobante (CodigoSunat, Serie, Correlativo, Caso, Contrato) VALUES
  ('01', 'E001', 64, 1, 'PRINCIPAL'), ('01', 'E001', 65, 1, 'PRINCIPAL'), ('01', 'E001', 69, 1, 'PRINCIPAL'),
  ('01', 'E001', 71, 1, 'PRINCIPAL'), ('01', 'E001', 78, 1, 'PRINCIPAL'), ('01', 'E001', 84, 1, 'PRINCIPAL'),
  ('01', 'E001', 86, 1, 'PRINCIPAL'), ('01', 'E001', 92, 1, 'PRINCIPAL'), ('01', 'E001', 144, 1, 'PRINCIPAL'),
  ('07', 'E001', 13, 1, NULL),
  ('01', 'E001', 148, 2, NULL), ('01', 'E001', 149, 2, NULL),
  ('01', 'E001', 228, 3, NULL), ('01', 'E001', 229, 3, NULL), ('01', 'E001', 230, 3, NULL), ('01', 'E001', 231, 3, NULL),
  ('07', 'E001', 58, 3, NULL), ('07', 'E001', 59, 3, NULL), ('07', 'E001', 60, 3, NULL),
  ('01', 'E001', 234, 4, NULL), ('01', 'E001', 236, 4, NULL), ('01', 'E001', 237, 4, NULL), ('01', 'E001', 238, 4, NULL),
  ('07', 'E001', 61, 4, NULL),
  ('01', 'E001', 274, 5, NULL), ('01', 'E001', 275, 5, NULL), ('01', 'E001', 276, 5, NULL), ('01', 'E001', 277, 5, NULL),
  ('01', 'E001', 278, 5, NULL), ('01', 'E001', 279, 5, NULL), ('01', 'E001', 280, 5, NULL), ('01', 'E001', 281, 5, NULL),
  ('07', 'E001', 68, 5, NULL), ('07', 'E001', 69, 5, NULL), ('07', 'E001', 70, 5, NULL),
  ('01', 'E001', 282, 6, NULL), ('01', 'E001', 283, 6, NULL);

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_contrato;
CREATE TEMPORARY TABLE tmp_cesel_contrato (
  Caso             TINYINT UNSIGNED NOT NULL,
  Orden            TINYINT UNSIGNED NOT NULL COMMENT '0 = principal; 1, 2… = adendas',
  Tipo             VARCHAR(20)      NOT NULL,
  Numero           VARCHAR(150)     NULL,
  Objeto           VARCHAR(2000)    NULL,
  FechaSuscripcion DATE             NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NULL,
  VariacionImporte DECIMAL(18,2)    NULL,
  Observacion      VARCHAR(500)     NULL,
  PRIMARY KEY (Caso, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_contrato (Caso, Orden, Tipo, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Observacion) VALUES
  (1, 0, 'PRINCIPAL', NULL, 'Estudios del Componente de Afectaciones Prediales referido al Tramo 3, Subtramo 3 del Proyecto: Elaboración del Estudio de Perfil, Evaluación Preliminar - EVAP y la Ingeniería de Detalle del Corredor Vial Apurímac - Cusco (Pte. Ichuray - Pte. Sayhua)', '2019-02-21', '2019-02-21', NULL, 566831.88, NULL, 'Propuesta Técnico-Económica N° 0101008-PTE-20-001 Rev. 1 (S/ 480,366.00 más IGV). Plazo hasta la aprobación del Informe Final por PROVÍAS-MTC. Modificado por Adenda N° 1 y Adenda N° 2.'),
  (1, 1, 'ADENDA', 'Adenda N° 1', 'Modificación de la Cláusula Novena (Monto total y forma de pago): mantiene el monto de S/ 566,831.88 inc. IGV y divide el 20 % inicial en Adelanto a la firma (S/ 36,952.52 sin IGV) y Despliegue a campo (S/ 59,120.68 sin IGV).', '2019-03-04', NULL, NULL, NULL, NULL, NULL),
  (1, 2, 'ADENDA', 'Adenda N° 2', 'Modificación de la Cláusula Novena: reduce el monto total del servicio a suma alzada a S/ 379,134.00 incluido IGV (S/ 321,300.00 más IGV) con nuevo cronograma de hitos (8%, 12%, 30%, 40%, 10%).', '2020-03-13', NULL, NULL, NULL, -187697.88, NULL);

-- NC tipo 13 que apuntan a una factura equivocada.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_nota;
CREATE TEMPORARY TABLE tmp_cesel_nota (
  Serie           CHAR(4) NOT NULL,
  Correlativo     INT     NOT NULL,
  SerieFactura    CHAR(4) NOT NULL,
  FacturaAnterior INT     NOT NULL,
  FacturaNueva    INT     NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_nota (Serie, Correlativo, SerieFactura, FacturaAnterior, FacturaNueva) VALUES
  ('E001', 59, 'E001', 321, 231),
  ('E001', 60, 'E001', 321, 231);

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_condicion;
CREATE TEMPORARY TABLE tmp_cesel_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 231, 'CREDITO');

-- Cuotas de la factura (las de su PDF) y de cada NC tipo 13 (el nuevo cronograma).
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_cuota;
CREATE TEMPORARY TABLE tmp_cesel_cuota (
  CodigoSunat      CHAR(2)          NOT NULL,
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_cuota (CodigoSunat, Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('01', 'E001', 231, 1, '2023-11-10', 16014.96),
  ('07', 'E001', 59, 1, '2023-11-10', 14092.96),
  ('07', 'E001', 60, 1, '2023-11-10', 14093.16);

-- Entregable de todas las líneas de cada comprobante: de LineaAnterior/Anterior a LineaNueva/Nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_entregable;
CREATE TEMPORARY TABLE tmp_cesel_entregable (
  CodigoSunat   CHAR(2)     NOT NULL,
  Serie         CHAR(4)     NOT NULL,
  Correlativo   INT         NOT NULL,
  LineaAnterior VARCHAR(20) NOT NULL,
  Anterior      VARCHAR(30) NOT NULL,
  LineaNueva    VARCHAR(20) NOT NULL,
  Nuevo         VARCHAR(30) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_entregable (CodigoSunat, Serie, Correlativo, LineaAnterior, Anterior, LineaNueva, Nuevo) VALUES
  ('01', 'E001', 274, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 275, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 276, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 277, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 278, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 279, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 280, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 281, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 68, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 69, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 70, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 282, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 283, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 59, 'PAC', 'PROPUESTA_TECNICA', 'VIAL', 'CONSERVACION'),
  ('07', 'E001', 60, 'PAC', 'PROPUESTA_TECNICA', 'VIAL', 'CONSERVACION');

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_descripcion;
CREATE TEMPORARY TABLE tmp_cesel_descripcion (
  CodigoSunat CHAR(2)       NOT NULL,
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Orden       INT           NOT NULL,
  Anterior    VARCHAR(2000) NOT NULL,
  Nueva       VARCHAR(2000) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 148, 1, 'ESTUDIO DE IMPACTO AMBIENTAL SEMI-DETALLADO, MEJORAMIENTO DEL CORREDOR VIAL APURIMAC? CUSCO, TRAMO: DV. COLQUEMARCA ? VELILLE - T5', 'ESTUDIO DE IMPACTO AMBIENTAL SEMI-DETALLADO, MEJORAMIENTO DEL CORREDOR VIAL APURIMAC - CUSCO, TRAMO: PTE. ICHURAY - PTE SAYHUA - T3, CORRESPONDE AL 25% DEL SERVICIO'),
  ('01', 'E001', 149, 1, 'ESTUDIO DE IMPACTO AMBIENTAL SEMI-DETALLADO, MEJORAMIENTO DEL CORREDOR VIAL APURIMAC? CUSCO, TRAMO: DV. COLQUEMARCA ? VELILLE - T5', 'ESTUDIO DE IMPACTO AMBIENTAL SEMI-DETALLADO, MEJORAMIENTO DEL CORREDOR VIAL APURIMAC - CUSCO, TRAMO: DV. COLQUEMARCA - VELILLE - T5, CORRESPONDE AL 25% DEL SERVICIO');

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_detraccion;
CREATE TEMPORARY TABLE tmp_cesel_detraccion (
  Serie         CHAR(4)       NOT NULL,
  Correlativo   INT           NOT NULL,
  Constancia    VARCHAR(50)   NOT NULL,
  Monto         DECIMAL(18,2) NOT NULL,
  FechaAnterior DATE          NOT NULL,
  FechaNueva    DATE          NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_detraccion (Serie, Correlativo, Constancia, Monto, FechaAnterior, FechaNueva) VALUES
  ('E001', 282, '270718467', 2143.00, '2005-05-23', '2025-05-23');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote027_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_cesel_cliente t ON t.Ruc = c.NroDocumento);
SET @lote027_aplica = @lote027_cliente IS NOT NULL;

-- 1. Proyectos del lote: por su nombre actual o, si ya se aplicó, por el oficial.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_cesel_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaCodigo     VARCHAR(20)       NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaCodigo, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, t.Linea, l.IdLineaServicio, t.Neto
  FROM tmp_cesel_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote027_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote027_casos = (SELECT COUNT(*) FROM tmp_cesel_proyecto);

CALL sis_exigir(
  NOT @lote027_aplica
  OR (SELECT COUNT(*) = @lote027_casos AND COUNT(DISTINCT Caso) = @lote027_casos
           AND COUNT(DISTINCT IdProyecto) = @lote027_casos
        FROM tmp_cesel_proyecto_resuelto),
  'Lote 2: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_proyecto_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 2: una línea de servicio indicada no existe en el catálogo.');

-- Proyecto a eliminar: debe existir, salvo que esta migración ya lo haya eliminado.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_eliminar_resuelto;
CREATE TEMPORARY TABLE tmp_cesel_eliminar_resuelto (
  IdProyecto      INT               NOT NULL PRIMARY KEY,
  Nombre          VARCHAR(500)      NOT NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_eliminar_resuelto (IdProyecto, Nombre, IdLineaServicio)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio
  FROM tmp_cesel_eliminar t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote027_cliente
  JOIN proyectos p ON p.IdProyecto = x.IdProyecto AND TRIM(p.Nombre) = t.Nombre;

CALL sis_exigir(
  NOT @lote027_aplica
  OR NOT EXISTS (
    SELECT 1 FROM tmp_cesel_eliminar t
     WHERE (SELECT COUNT(*) FROM tmp_cesel_eliminar_resuelto e WHERE TRIM(e.Nombre) = t.Nombre) <> 1
       AND NOT EXISTS (SELECT 1 FROM sis_correccion_historica h
                        WHERE h.Migracion = '027' AND h.Tabla = 'proyectos' AND h.Columna = 'Nombre'
                          AND h.ValorNuevo IS NULL AND TRIM(h.ValorAnterior) = t.Nombre)),
  'Lote 2: el proyecto a eliminar no se encontró (cliente y nombre) o es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_eliminar_resuelto e
                JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = e.IdProyecto),
  'Lote 2: el proyecto a eliminar es también un proyecto del lote.');

-- Solo puede tener a este cliente y los comprobantes del lote (que se trasladan).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_eliminar_resuelto e
     WHERE EXISTS (SELECT 1 FROM proyectoxcontratante x
                    WHERE x.IdProyecto = e.IdProyecto AND x.IdContratante <> @lote027_cliente)
        OR EXISTS (SELECT 1 FROM contratosdeproyectos k WHERE k.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM fac_borrador b WHERE b.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM proyecto_ubicacion u WHERE u.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM proyectoxobjetoestudio o WHERE o.IdProyecto = e.IdProyecto)
        OR EXISTS (SELECT 1 FROM bkproyectoxobjetoestudio o WHERE o.IdProyecto = e.IdProyecto)),
  'Lote 2: el proyecto a eliminar tiene otros clientes, contratos, borradores, ubicaciones u objetos de estudio.');

-- 2. Comprobantes del lote: existen, son del cliente y están en un proyecto del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_cesel_comprobante_resuelto (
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

INSERT INTO tmp_cesel_comprobante_resuelto
  (IdComprobante, CodigoSunat, Registro, Caso, Contrato, IdContratante, ProyectoAnterior, ProyectoNuevo, ContratoAnterior)
SELECT cp.IdComprobante, t.CodigoSunat, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso,
       t.Contrato, cp.IdContratante, cp.IdProyecto, r.IdProyecto, cp.IdContratoProyecto
  FROM tmp_cesel_comprobante t
  JOIN tmp_cesel_proyecto_resuelto r ON r.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo;

SET @lote027_comprobantes = (SELECT COUNT(*) FROM tmp_cesel_comprobante);

CALL sis_exigir(
  NOT @lote027_aplica
  OR (SELECT COUNT(*) = @lote027_comprobantes FROM tmp_cesel_comprobante_resuelto),
  'Lote 2: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_comprobante_resuelto WHERE IdContratante <> @lote027_cliente),
  'Lote 2: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM tmp_cesel_proyecto_resuelto r WHERE r.IdProyecto = c.ProyectoAnterior)
       AND NOT EXISTS (SELECT 1 FROM tmp_cesel_eliminar_resuelto e WHERE e.IdProyecto = c.ProyectoAnterior)),
  'Lote 2: algún comprobante del lote está en un proyecto que no es del lote.');

-- Todo comprobante de los proyectos del lote figura en el lote (ninguno queda donde no va).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdProyecto IN (SELECT IdProyecto FROM tmp_cesel_proyecto_resuelto)
            OR cp.IdProyecto IN (SELECT IdProyecto FROM tmp_cesel_eliminar_resuelto))
       AND NOT EXISTS (SELECT 1 FROM tmp_cesel_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 2: un proyecto del lote tiene comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_comprobante WHERE Contrato IS NOT NULL AND (Contrato <> 'PRINCIPAL' OR CodigoSunat <> '01')),
  'Lote 2: solo una factura se vincula, y solo al contrato principal.');

-- 3. Contratos: los del lote, si ya existen, con los mismos montos; ningún otro en su proyecto.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos k
      JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = k.IdProyecto
     WHERE k.TipoContrato = 'PRINCIPAL'
     GROUP BY k.IdProyecto
    HAVING COUNT(*) > 1),
  'Lote 2: un proyecto del lote ya tiene más de un contrato principal.');

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_principal;
CREATE TEMPORARY TABLE tmp_cesel_principal (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL
) ENGINE=InnoDB;

INSERT INTO tmp_cesel_principal (Caso, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, r.IdProyecto, @lote027_cliente,
       (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
         WHERE c.IdProyecto = r.IdProyecto AND c.IdContratante1 = @lote027_cliente
           AND c.TipoContrato = 'PRINCIPAL')
  FROM tmp_cesel_contrato k
  JOIN tmp_cesel_proyecto_resuelto r ON r.Caso = k.Caso
 WHERE k.Tipo = 'PRINCIPAL';

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_cesel_contrato_resuelto (
  Caso          TINYINT UNSIGNED NOT NULL,
  Orden         TINYINT UNSIGNED NOT NULL,
  Tipo          VARCHAR(20)      NOT NULL,
  IdProyecto    INT              NOT NULL,
  IdContratante INT              NOT NULL,
  IdContrato    INT              NULL,
  Nuevo         TINYINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (Caso, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Las adendas existentes se reconocen por su número dentro del principal.
INSERT INTO tmp_cesel_contrato_resuelto (Caso, Orden, Tipo, IdProyecto, IdContratante, IdContrato)
SELECT k.Caso, k.Orden, k.Tipo, p.IdProyecto, p.IdContratante,
       IF(k.Tipo = 'PRINCIPAL', p.IdContrato,
          (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
            WHERE c.IdContratoPadre = p.IdContrato AND c.TipoContrato = k.Tipo
              AND c.NroDocumentoProyecto = k.Numero COLLATE utf8mb4_bin))
  FROM tmp_cesel_contrato k
  JOIN tmp_cesel_principal p ON p.Caso = k.Caso;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos k
      JOIN tmp_cesel_principal p ON p.IdProyecto = k.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_cesel_contrato_resuelto x WHERE x.IdContrato = k.IdContratoProyecto)),
  'Lote 2: el proyecto del contrato ya tiene contratos o adendas distintos a los del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_contrato_resuelto x
      JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
      JOIN tmp_cesel_contrato k ON k.Caso = x.Caso AND k.Orden = x.Orden
     WHERE NOT (c.ImporteTotal <=> k.ImporteTotal) OR NOT (c.VariacionImporte <=> k.VariacionImporte)
        OR c.Estado <> 'A' OR c.Moneda <> 'PEN'),
  'Lote 2: un contrato del lote ya existe con otro monto, otra moneda o inactivo.');

-- Una factura del lote solo puede estar sin contrato o ya en el principal de su caso.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_comprobante_resuelto c
     WHERE c.ContratoAnterior IS NOT NULL
       AND NOT (c.Contrato <=> 'PRINCIPAL'
                AND c.ContratoAnterior <=> (SELECT p.IdContrato FROM tmp_cesel_principal p WHERE p.Caso = c.Caso))),
  'Lote 2: un comprobante del lote ya está vinculado a otro contrato.');

-- 4. NC tipo 13: del cliente, con una sola referencia (la anterior o, si ya se aplicó, la nueva).
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_nota_resuelta;
CREATE TEMPORARY TABLE tmp_cesel_nota_resuelta (
  IdNota            INT           NOT NULL PRIMARY KEY,
  Registro          VARCHAR(100)  NOT NULL,
  CodigoTipoNota    CHAR(2)       NULL,
  Referencias       INT           NOT NULL,
  MontoAfectado     DECIMAL(18,2) NULL,
  IdFacturaActual   INT           NULL,
  IdFacturaAnterior INT           NULL,
  IdFacturaNueva    INT           NULL,
  RegistroActual    VARCHAR(100)  NULL,
  RegistroNueva     VARCHAR(100)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_nota_resuelta
  (IdNota, Registro, CodigoTipoNota, Referencias, MontoAfectado, IdFacturaActual, IdFacturaAnterior,
   IdFacturaNueva, RegistroActual, RegistroNueva)
SELECT nc.IdComprobante, CONCAT('07-', nc.Serie, '-', nc.Correlativo), n.CodigoTipoNota,
       (SELECT COUNT(*) FROM notacredito_referencia r WHERE r.IdComprobanteNC = nc.IdComprobante),
       (SELECT MAX(r.MontoAfectado) FROM notacredito_referencia r WHERE r.IdComprobanteNC = nc.IdComprobante),
       (SELECT MIN(r.IdComprobanteFactura) FROM notacredito_referencia r WHERE r.IdComprobanteNC = nc.IdComprobante),
       fa.IdComprobante, fn.IdComprobante,
       (SELECT CONCAT('01-', f.Serie, '-', f.Correlativo) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = nc.IdComprobante ORDER BY r.IdComprobanteFactura LIMIT 1),
       CONCAT('01-', t.SerieFactura, '-', t.FacturaNueva)
  FROM tmp_cesel_nota t
  JOIN tiposcomprobante tn ON tn.CodigoSunat = '07'
  JOIN comprobantespago nc
    ON nc.IdTipoComprobante = tn.IdTipoComprobante AND nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
   AND nc.IdContratante = @lote027_cliente
  JOIN tiposcomprobante tf ON tf.CodigoSunat = '01'
  LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
  LEFT JOIN comprobantespago fa
    ON fa.IdTipoComprobante = tf.IdTipoComprobante AND fa.Serie = t.SerieFactura AND fa.Correlativo = t.FacturaAnterior
  LEFT JOIN comprobantespago fn
    ON fn.IdTipoComprobante = tf.IdTipoComprobante AND fn.Serie = t.SerieFactura AND fn.Correlativo = t.FacturaNueva
   AND fn.IdContratante = @lote027_cliente;

SET @lote027_notas = (SELECT COUNT(*) FROM tmp_cesel_nota);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_notas FROM tmp_cesel_nota_resuelta),
  'Lote 2: alguna nota de crédito del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_nota_resuelta
               WHERE IdFacturaNueva IS NULL OR NOT (CodigoTipoNota <=> '13')
                  OR Referencias <> 1 OR MontoAfectado <> 0
                  OR NOT (IdFacturaActual = IdFacturaNueva OR IdFacturaActual <=> IdFacturaAnterior)),
  'Lote 2: una nota de crédito del lote no es tipo 13 o no modifica la factura esperada.');

-- 5. Condición de pago: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_cesel_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo), cp.CondicionPago, t.Condicion
  FROM tmp_cesel_condicion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote027_cliente;

SET @lote027_condiciones = (SELECT COUNT(*) FROM tmp_cesel_condicion);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_condiciones FROM tmp_cesel_condicion_resuelta),
  'Lote 2: alguna factura con condición de pago del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 2: una factura del lote ya tiene otra condición de pago.');

-- 6. Cuotas: el comprobante no tiene ninguna o ya tiene exactamente las del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_cesel_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  CodigoSunat      CHAR(2)          NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_cuota_resuelta (IdComprobante, CodigoSunat, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT cp.IdComprobante, t.CodigoSunat, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_cesel_cuota t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote027_cliente;

SET @lote027_cuotas = (SELECT COUNT(*) FROM tmp_cesel_cuota);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_cuotas FROM tmp_cesel_cuota_resuelta),
  'Lote 2: algún comprobante con cuotas del lote no existe o es de otro cliente.');

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_cesel_cuota_comprobante (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  CodigoSunat   CHAR(2)      NOT NULL,
  Registro      VARCHAR(100) NOT NULL,
  Cuotas        INT          NOT NULL,
  Existentes    INT          NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_cuota_comprobante (IdComprobante, CodigoSunat, Registro, Cuotas)
SELECT IdComprobante, MIN(CodigoSunat), MIN(Registro), COUNT(*)
  FROM tmp_cesel_cuota_resuelta
 GROUP BY IdComprobante;

UPDATE tmp_cesel_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_cesel_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_cesel_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 2: un comprobante del lote ya tiene otras cuotas.');

-- 7. Entregables: cada línea del comprobante tiene el anterior o, si ya se aplicó, el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_cesel_entregable_resuelto (
  IdComprobante  INT               NOT NULL PRIMARY KEY,
  Registro       VARCHAR(100)      NOT NULL,
  IdAnterior     SMALLINT UNSIGNED NULL,
  IdNuevo        SMALLINT UNSIGNED NULL,
  CodigoAnterior VARCHAR(60)       NOT NULL,
  CodigoNuevo    VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_entregable_resuelto (IdComprobante, Registro, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo),
       ea.IdTipoEntregable, en.IdTipoEntregable,
       CONCAT(t.LineaAnterior, '/', t.Anterior), CONCAT(t.LineaNueva, '/', t.Nuevo)
  FROM tmp_cesel_entregable t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote027_cliente
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.Anterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.LineaNueva
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Nuevo;

SET @lote027_entregables = (SELECT COUNT(*) FROM tmp_cesel_entregable);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_entregables FROM tmp_cesel_entregable_resuelto),
  'Lote 2: algún comprobante con cambio de entregable no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_entregable_resuelto WHERE IdAnterior IS NULL OR IdNuevo IS NULL),
  'Lote 2: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_entregable_resuelto e
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = e.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = e.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> e.IdAnterior OR cc.IdTipoEntregable <=> e.IdNuevo))),
  'Lote 2: una línea de un comprobante del lote tiene otro entregable.');

-- 8. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_cesel_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, cp.IdComprobante,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo, ' #', cc.OrdenDetalle),
       cc.OrdenDetalle, cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_cesel_descripcion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote027_cliente
  JOIN comprobanteconceptos cc ON cc.IdComprobante = cp.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote027_descripciones = (SELECT COUNT(*) FROM tmp_cesel_descripcion);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_descripciones FROM tmp_cesel_descripcion_resuelta),
  'Lote 2: alguna línea con descripción a corregir no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin) AND NOT (Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 2: la descripción de una línea no es la esperada (¿se editó desde la web?).');

-- 9. Detracción: misma constancia y monto; fecha anterior o, si ya se aplicó, la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_cesel_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_cesel_detraccion_resuelta (
  IdDetraccion INT           NOT NULL PRIMARY KEY,
  Registro     VARCHAR(100)  NOT NULL,
  Constancia   VARCHAR(50)   NULL,
  Monto        DECIMAL(18,2) NULL,
  Actual       DATE          NULL,
  Anterior     DATE          NOT NULL,
  Nueva        DATE          NOT NULL,
  ConstanciaEsperada VARCHAR(50)   NOT NULL,
  MontoEsperado      DECIMAL(18,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_detraccion_resuelta
  (IdDetraccion, Registro, Constancia, Monto, Actual, Anterior, Nueva, ConstanciaEsperada, MontoEsperado)
SELECT d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), d.NumeroConstancia, d.MontoDetraccion,
       d.FechaDetraccion, t.FechaAnterior, t.FechaNueva, t.Constancia, t.Monto
  FROM tmp_cesel_detraccion t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = '01'
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
   AND cp.IdContratante = @lote027_cliente
  JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

SET @lote027_detracciones = (SELECT COUNT(*) FROM tmp_cesel_detraccion);

CALL sis_exigir(
  NOT @lote027_aplica OR (SELECT COUNT(*) = @lote027_detracciones FROM tmp_cesel_detraccion_resuelta),
  'Lote 2: alguna detracción del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_detraccion_resuelta
               WHERE NOT (Constancia <=> ConstanciaEsperada) OR NOT (Monto <=> MontoEsperado)
                  OR NOT (Actual <=> Anterior OR Actual <=> Nueva)),
  'Lote 2: la detracción no tiene la constancia, el monto o la fecha esperados.');

-- 10. Los montos no cambian: el facturado neto de cada servicio ya debe ser el de los documentos
--     (facturas del lote menos lo que afectan sus NC, estén hoy en el proyecto que estén).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM tmp_cesel_comprobante_resuelto c
                        JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
                       WHERE c.Caso = r.Caso AND c.CodigoSunat = '01')
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdContratante = @lote027_cliente
                         AND EXISTS (SELECT 1 FROM tmp_cesel_comprobante t
                                      WHERE t.Caso = r.Caso AND t.CodigoSunat = '01'
                                        AND t.Serie = f.Serie AND t.Correlativo = f.Correlativo))),
  'Lote 2: el facturado neto de un servicio no coincide con el de sus documentos.');

-- ----------------------------------------------------------------------------- 1. proyectos

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_auditoria;
CREATE TEMPORARY TABLE tmp_cesel_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  NombreAntes        VARCHAR(500)      NOT NULL,
  NombreDespues      VARCHAR(500)      NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_auditoria (IdProyecto, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', la.Codigo, r.LineaCodigo
  FROM proyectos p
  JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
  LEFT JOIN cat_linea_servicio la ON la.IdLineaServicio = p.IdLineaServicio
 WHERE NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY p.IdProyecto;

UPDATE proyectos p
  JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_cesel_ubicacion u
  JOIN tmp_cesel_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.IdProyecto, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_cesel_ubicacion u
  JOIN tmp_cesel_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo);

UPDATE tmp_cesel_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-027'
  FROM tmp_cesel_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY IdProyecto;

-- ----------------------------------------------------------------------------- 2. comprobantes

-- Cada comprobante pasa al proyecto de su caso, con el mismo ID.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(ProyectoAnterior AS CHAR), CAST(ProyectoNuevo AS CHAR)
  FROM tmp_cesel_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_proyecto', ProyectoAnterior),
       JSON_OBJECT('id_proyecto', ProyectoNuevo),
       'migracion-027'
  FROM tmp_cesel_comprobante_resuelto
 WHERE NOT (ProyectoAnterior <=> ProyectoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_cesel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoNuevo
 WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo);

-- ----------------------------------------------------------------------------- 3. contratos

UPDATE tmp_cesel_contrato_resuelto SET Nuevo = 1 WHERE IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, 'PRINCIPAL', NULL, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal, NULL, 'PEN', k.Observacion, 'A'
  FROM tmp_cesel_contrato_resuelto x
  JOIN tmp_cesel_contrato k ON k.Caso = x.Caso AND k.Orden = x.Orden
 WHERE x.Nuevo = 1 AND x.Tipo = 'PRINCIPAL'
 ORDER BY x.Caso;

UPDATE tmp_cesel_principal p
   SET p.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdProyecto = p.IdProyecto AND c.IdContratante1 = p.IdContratante
                          AND c.TipoContrato = 'PRINCIPAL');

UPDATE tmp_cesel_contrato_resuelto x
  JOIN tmp_cesel_principal p ON p.Caso = x.Caso
   SET x.IdContrato = p.IdContrato
 WHERE x.Nuevo = 1 AND x.Tipo = 'PRINCIPAL';

-- Adendas, en orden, colgadas del principal.
INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, x.IdContratante, x.Tipo, p.IdContrato, k.Numero, k.Objeto,
       k.FechaSuscripcion, k.FechaInicio, k.FechaFin, NULL, k.VariacionImporte, 'PEN', k.Observacion, 'A'
  FROM tmp_cesel_contrato_resuelto x
  JOIN tmp_cesel_contrato k ON k.Caso = x.Caso AND k.Orden = x.Orden
  JOIN tmp_cesel_principal p ON p.Caso = x.Caso
 WHERE x.Nuevo = 1 AND x.Tipo <> 'PRINCIPAL'
 ORDER BY x.Caso, x.Orden;

UPDATE tmp_cesel_contrato_resuelto x
  JOIN tmp_cesel_principal p ON p.Caso = x.Caso
  JOIN tmp_cesel_contrato k ON k.Caso = x.Caso AND k.Orden = x.Orden
   SET x.IdContrato = (SELECT MIN(c.IdContratoProyecto) FROM contratosdeproyectos c
                        WHERE c.IdContratoPadre = p.IdContrato AND c.TipoContrato = x.Tipo
                          AND c.NroDocumentoProyecto = k.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1 AND x.Tipo <> 'PRINCIPAL';

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 2: no se pudo crear un contrato del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', c.IdProyecto, ' ', c.TipoContrato, ' ', c.IdContratoProyecto),
       IF(c.TipoContrato = 'PRINCIPAL', 'ImporteTotal', 'VariacionImporte'),
       NULL, CAST(COALESCE(c.ImporteTotal, c.VariacionImporte) AS CHAR)
  FROM tmp_cesel_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'CREAR', 'contrato', CAST(c.IdContratoProyecto AS CHAR), NULL,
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
       'migracion-027'
  FROM tmp_cesel_contrato_resuelto x
  JOIN contratosdeproyectos c ON c.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY c.IdContratoProyecto;

-- Facturas del principal (las NC llegan al contrato por la factura que modifican).
UPDATE tmp_cesel_comprobante_resuelto c
  JOIN tmp_cesel_principal p ON p.Caso = c.Caso
   SET c.ContratoNuevo = p.IdContrato
 WHERE c.Contrato = 'PRINCIPAL';

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_cesel_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_contrato', ContratoAnterior),
       JSON_OBJECT('id_contrato', ContratoNuevo),
       'migracion-027'
  FROM tmp_cesel_comprobante_resuelto
 WHERE Contrato = 'PRINCIPAL' AND NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_cesel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdContratoProyecto = c.ContratoNuevo
 WHERE c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 4. proyecto vacío

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp
                JOIN tmp_cesel_eliminar_resuelto e ON e.IdProyecto = cp.IdProyecto),
  'Lote 2: el proyecto a eliminar aún tiene comprobantes.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
  JOIN tmp_cesel_eliminar_resuelto e ON e.IdProyecto = x.IdProyecto
 ORDER BY x.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-13', 'proyectos', CONCAT('proyecto ', e.IdProyecto), 'Nombre', e.Nombre, NULL
  FROM tmp_cesel_eliminar_resuelto e
 ORDER BY e.IdProyecto;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ELIMINAR', 'proyecto', CAST(e.IdProyecto AS CHAR),
       JSON_OBJECT('nombre', e.Nombre, 'id_linea_servicio', e.IdLineaServicio,
                   'clientes', JSON_ARRAY(@lote027_cliente), 'ubicaciones', JSON_ARRAY()),
       NULL, 'migracion-027'
  FROM tmp_cesel_eliminar_resuelto e
 ORDER BY e.IdProyecto;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_cesel_eliminar_resuelto e ON e.IdProyecto = x.IdProyecto;

DELETE p FROM proyectos p
  JOIN tmp_cesel_eliminar_resuelto e ON e.IdProyecto = p.IdProyecto;

-- ----------------------------------------------------------------------------- 5. NC tipo 13

-- La factura es al crédito (lo exige una NC tipo 13) y registra la cuota de su PDF.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_cesel_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-027'
  FROM tmp_cesel_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_cesel_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

-- Cuotas: primero las de las facturas (ya al crédito); las de las NC, tras su referencia.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', IF(r.CodigoSunat = '01', 'H-18', 'H-04'), 'comprobante_cuota',
       CONCAT(r.Registro, ' cuota ', r.NumeroCuota), 'FechaVencimiento y Monto', NULL,
       CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_cesel_cuota_resuelta r
  JOIN tmp_cesel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.CodigoSunat, r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-027'
  FROM tmp_cesel_cuota_resuelta r
  JOIN tmp_cesel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY MIN(r.CodigoSunat), r.IdComprobante;

INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_cesel_cuota_resuelta r
  JOIN tmp_cesel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0 AND r.CodigoSunat = '01'
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Cada NC pasa a modificar la factura correcta (el trigger revalida cliente, fecha y monto 0.00).
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-04', 'notacredito_referencia', Registro, 'IdComprobanteFactura', RegistroActual, RegistroNueva
  FROM tmp_cesel_nota_resuelta
 WHERE IdFacturaActual <> IdFacturaNueva
 ORDER BY IdNota;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdNota AS CHAR),
       JSON_OBJECT('facturas', JSON_ARRAY(IdFacturaActual)),
       JSON_OBJECT('facturas', JSON_ARRAY(IdFacturaNueva)),
       'migracion-027'
  FROM tmp_cesel_nota_resuelta
 WHERE IdFacturaActual <> IdFacturaNueva
 ORDER BY IdNota;

UPDATE notacredito_referencia x
  JOIN tmp_cesel_nota_resuelta n ON n.IdNota = x.IdComprobanteNC AND n.IdFacturaActual = x.IdComprobanteFactura
   SET x.IdComprobanteFactura = n.IdFacturaNueva
 WHERE n.IdFacturaActual <> n.IdFacturaNueva;

INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_cesel_cuota_resuelta r
  JOIN tmp_cesel_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0 AND r.CodigoSunat <> '01'
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 6. entregables

DROP TEMPORARY TABLE IF EXISTS tmp_cesel_linea;
CREATE TEMPORARY TABLE tmp_cesel_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_cesel_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, e.IdComprobante, CONCAT(e.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       e.IdAnterior, e.IdNuevo, e.CodigoAnterior, e.CodigoNuevo
  FROM tmp_cesel_entregable_resuelto e
  JOIN comprobanteconceptos cc ON cc.IdComprobante = e.IdComprobante AND cc.IdTipoEntregable = e.IdAnterior
 WHERE e.IdAnterior <> e.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_cesel_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-027'
  FROM tmp_cesel_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_cesel_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 7. descripciones

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_cesel_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-027'
  FROM tmp_cesel_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_cesel_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 8. detracción

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '027', 'H-20', 'detracciones', Registro, 'FechaDetraccion',
       DATE_FORMAT(Actual, '%Y-%m-%d'), DATE_FORMAT(Nueva, '%Y-%m-%d')
  FROM tmp_cesel_detraccion_resuelta
 WHERE NOT (Actual <=> Nueva)
 ORDER BY IdDetraccion;

-- Mismo formato que la API al editar una detracción.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_027', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_OBJECT('fecha_detraccion', DATE_FORMAT(Actual, '%Y-%m-%d')),
       JSON_OBJECT('fecha_detraccion', DATE_FORMAT(Nueva, '%Y-%m-%d')),
       'migracion-027'
  FROM tmp_cesel_detraccion_resuelta
 WHERE NOT (Actual <=> Nueva)
 ORDER BY IdDetraccion;

-- El trigger valida la fecha nueva contra la emisión de la factura.
UPDATE detracciones d
  JOIN tmp_cesel_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.FechaDetraccion = r.Nueva
 WHERE NOT (d.FechaDetraccion <=> r.Nueva);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_cesel_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
               WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 2: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_ubicacion u JOIN tmp_cesel_proyecto_resuelto r ON r.Caso = u.Caso
               WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                                  WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)),
  'Lote 2: falta una ubicación de un proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectos p JOIN tmp_cesel_eliminar_resuelto e ON e.IdProyecto = p.IdProyecto),
  'Lote 2: el proyecto vacío no se eliminó.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_cesel_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo)
                  OR (c.Contrato = 'PRINCIPAL' AND NOT (cp.IdContratoProyecto <=> c.ContratoNuevo))),
  'Lote 2: un comprobante no quedó en su proyecto o en su contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM notacredito_referencia x JOIN tmp_cesel_nota_resuelta n ON n.IdNota = x.IdComprobanteNC
               WHERE x.IdComprobanteFactura <> n.IdFacturaNueva),
  'Lote 2: una nota de crédito no quedó modificando la factura correcta.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_cesel_cuota_resuelta r
               WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                                  WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                                    AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 2: falta una cuota del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_cesel_entregable_resuelto e ON e.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> e.IdNuevo)),
  'Lote 2: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN tmp_cesel_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 2: una línea no quedó con su descripción.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_cesel_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE NOT (d.FechaDetraccion <=> r.Nueva)),
  'Lote 2: la detracción no quedó con su fecha.');

-- El facturado neto de cada proyecto es el de sus documentos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_cesel_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 2: el facturado neto de un proyecto no quedó como el de sus documentos.');

DROP TEMPORARY TABLE tmp_cesel_linea;
DROP TEMPORARY TABLE tmp_cesel_auditoria;
DROP TEMPORARY TABLE tmp_cesel_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_cesel_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_cesel_entregable_resuelto;
DROP TEMPORARY TABLE tmp_cesel_cuota_comprobante;
DROP TEMPORARY TABLE tmp_cesel_cuota_resuelta;
DROP TEMPORARY TABLE tmp_cesel_condicion_resuelta;
DROP TEMPORARY TABLE tmp_cesel_nota_resuelta;
DROP TEMPORARY TABLE tmp_cesel_contrato_resuelto;
DROP TEMPORARY TABLE tmp_cesel_principal;
DROP TEMPORARY TABLE tmp_cesel_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_cesel_eliminar_resuelto;
DROP TEMPORARY TABLE tmp_cesel_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_cesel_detraccion;
DROP TEMPORARY TABLE tmp_cesel_descripcion;
DROP TEMPORARY TABLE tmp_cesel_entregable;
DROP TEMPORARY TABLE tmp_cesel_cuota;
DROP TEMPORARY TABLE tmp_cesel_condicion;
DROP TEMPORARY TABLE tmp_cesel_nota;
DROP TEMPORARY TABLE tmp_cesel_contrato;
DROP TEMPORARY TABLE tmp_cesel_comprobante;
DROP TEMPORARY TABLE tmp_cesel_eliminar;
DROP TEMPORARY TABLE tmp_cesel_ubicacion;
DROP TEMPORARY TABLE tmp_cesel_proyecto;
DROP TEMPORARY TABLE tmp_cesel_cliente;

COMMIT;
