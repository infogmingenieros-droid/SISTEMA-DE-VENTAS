-- =============================================================================
-- 038_lote13_comprobantes_pendientes.sql
--
-- Objetivo : lote 13, el resto de los comprobantes que no estaban en ningún lote (144: 111
--            facturas y 33 NC de 71 clientes, de 2017 a 2025) y correcciones generales, con los
--            datos que Eleazar verificó el 2026-12-19 en los PDF de SUNAT. Diagnóstico previo:
--            docs/db/verificacion_lote13.sql (solo lectura).
--
--   1. H-12: la dirección de ESPARTANAS EN LA INGENIERIA termina en «SAN MIGUEL», como su PDF.
--   2. Catálogo: tipo de entregable AMBIENTAL «Estudio de impacto ambiental» (EIA).
--   3. Importes del PDF (las dos facturas siguen anuladas, sin pagos: ningún saldo cambia):
--      H-05: la NC E001-48 de PUENTES PIURA es por S/ 13,366.56 (11,327.59 + 2,038.97), el
--      total de E001-182, que anula. H-35: la factura E001-159 de BIM MANAGEMENT es por
--      S/ 350.00 (296.61 + 53.39), el total de la NC E001-32, que la anula.
--   4. Proyectos (H-13): los cursos de 2020-2021 (proyecto 131 y los proyectos 20 y 31, que
--      se fusionan en él) quedan en «Cursos y capacitaciones virtuales (SST y Ambiental)», de
--      CAPACITACION; las 4 facturas del 131 que no son cursos (mascarillas, documentos de SST
--      e inspección del SPCI) pasan a un proyecto SST nuevo; las ventas de activo (68 y 72)
--      quedan en «Venta de activos», sin línea; ESPARTANAS sale del 40 (que queda con los
--      monitoreos de 2017) a un proyecto propio; el 11 pasa a «Camposanto Ancón» (Ancón,
--      150102); los Estudios de Impacto Ambiental del 15 (QUISPE FLOREZ, con Colquemarca
--      080704 y Quiñota 080707) y del 51 (CARE y BAYOVAR) pasan a la línea AMBIENTAL. Cada
--      proyecto queda vinculado a los clientes de sus comprobantes. No se crean contratos.
--   5. Entregables (catálogo): los cursos a CAPACITACION/CURSO; los EIA (proyectos 15, 51, 61
--      y 62) a AMBIENTAL/EIA; HARIUS de PROPUESTA_TECNICA a GENERAL; ESPARTANAS a
--      SST/MONITOREO y la inspección del SPCI a SST/SPCI.
--   6. H-19 y H-29: motivo literal de 10 NC (en la nota y en su línea) y descripción literal de
--      8 facturas.
--   7. H-18 y H-31: condición de pago de las 69 facturas desde el 2021-09-01 (18 al crédito con
--      la cuota de su PDF, 50 al contado y E001-182 sin condición, como su PDF) y 13
--      observaciones literales.
--   8. REVISION: los comprobantes del lote sin nada que corregir quedan en la bitácora como
--      revisados contra su PDF (sin valores), para que los 402 queden cubiertos por un lote.
--   Sin cambios: los pagos, los depósitos, las detracciones, los ajustes, los saldos, ningún
--   ID de cliente ni de comprobante y las erratas que imprime el PDF de SUNAT («?», «MATPE.»,
--   «AMBIENTA», «LEY 29786» en E001-118, «HAYLLAY»...).
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 76 o ninguno) y su facturado neto
-- (el anterior o el nuevo); la dirección con su texto anterior (o el nuevo); el tipo de
-- entregable nuevo; cada proyecto por un cliente y su nombre (actual u oficial), con su línea
-- (la anterior o la nueva), sin otra ubicación, contratos, borradores ni clientes sin
-- comprobantes; los proyectos por fusionar (o que ya no existan) y sus filas heredadas; que
-- los proyectos del lote solo tengan los comprobantes del lote, cada uno de su cliente, en el
-- proyecto de su caso (o ya en el final) y con su entregable; los documentos de otros lotes;
-- los importes, los motivos, las descripciones, la condición, las cuotas y las observaciones
-- con su valor anterior (o el nuevo). Si algo no coincide, se detiene sin cambios. Sin los
-- clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_038», visible en la página de Auditoría).
-- Fecha    : 2026-12-19
-- Reversión: según la bitácora (Migracion = '038'): restaurar la dirección, los importes (el
--            monto afectado de la NC antes que su valor de venta), los nombres, las líneas, los
--            motivos, las descripciones, la condición, las observaciones y los entregables;
--            borrar las cuotas, las ubicaciones y el tipo de entregable nuevo; volver los
--            comprobantes a su proyecto anterior (creando de nuevo los fusionados, con su
--            cliente y sus filas heredadas, y restaurando los vínculos quitados); borrar los
--            proyectos nuevos y los vínculos agregados. Las filas REVISION no cambian datos.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Los 76 clientes con comprobantes del lote o con facturas de otros lotes que reciben su
-- condición de pago, y su facturado neto (antes y después de corregir los importes).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_cliente;
CREATE TEMPORARY TABLE tmp_l13_cliente (
  Clave         VARCHAR(20)   NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)      NOT NULL,
  IdContratante INT           NULL,
  NetoAnterior  DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente antes del lote',
  NetoNuevo     DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente después del lote',
  UNIQUE KEY uq_tmp_l13_cliente_ruc (Ruc)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_cliente (Clave, Ruc, NetoAnterior, NetoNuevo) VALUES
  ('PASTOR', '10067962805', 35.40, 35.40),
  ('CONZA', '10095942216', 50.00, 50.00),
  ('MUNOZ', '10099311300', 150.00, 150.00),
  ('VALENTIN', '10404472866', 0.00, 0.00),
  ('RIVERA', '10408219065', 59.00, 59.00),
  ('CONTRERAS', '10413712195', 0.00, 0.00),
  ('PELAEZ', '10422781183', 0.00, 0.00),
  ('SANCHEZ', '10425602034', 0.00, 0.00),
  ('MEDINA', '10426778799', 12500.00, 12500.00),
  ('BOZA', '10428808971', 59.00, 59.00),
  ('PAUCARA', '10429296931', 0.00, 0.00),
  ('QUISPE', '10433217476', 38782.00, 38782.00),
  ('SAN_FELIPE', '20100162742', 472.00, 472.00),
  ('CESEL', '20101064191', 558582.52, 558582.52),
  ('VELAS', '20102048106', 118.00, 118.00),
  ('EDF_MAN', '20109195848', 430.11, 430.11),
  ('CONTADORES', '20168903597', 120.01, 120.01),
  ('PLATINUM', '20327514581', 45.01, 45.01),
  ('VIAMERICA', '20425718577', 200.00, 200.00),
  ('FULMITEX', '20448405614', 59.00, 59.00),
  ('SAN_ANTONIO', '20467491467', 6773.20, 6773.20),
  ('NAYLAMP', '20477905731', 186030.39, 186030.39),
  ('FIRENO', '20478110589', 0.00, 0.00),
  ('NETAFIM', '20481450510', 599.97, 599.97),
  ('MYPES', '20486081750', 2666.80, 2666.80),
  ('MANIOPERU', '20492064298', 306.80, 306.80),
  ('INTERINSUMOS', '20498279628', 59.00, 59.00),
  ('CROVISA', '20507667300', 8131.38, 8131.38),
  ('ANDES_EXPRESS', '20508022566', 590.00, 590.00),
  ('HIDELEMIN', '20510433590', 370.00, 370.00),
  ('PACIFIC', '20514527475', 5864.60, 5864.60),
  ('EDIF_INTELIGENTES', '20515390368', 59.00, 59.00),
  ('SCIENTIFIC', '20517977871', 45.01, 45.01),
  ('OK_COMPUTER', '20519865476', 200.00, 200.00),
  ('NAVAL_RADIO', '20522151611', 150.00, 150.00),
  ('ERICK', '20525737188', 119.99, 119.99),
  ('BIOGENETIC', '20539185579', 90.00, 90.00),
  ('EPCM', '20546233481', 10828.45, 10828.45),
  ('WORLD', '20547140924', 59.00, 59.00),
  ('AQUAMAT', '20547391412', 350.00, 350.00),
  ('RS_CONTROL', '20548412219', 177.00, 177.00),
  ('PYUNGHWA', '20549322434', 38645.00, 38645.00),
  ('MARAN_JALPA', '20551261515', 2360.00, 2360.00),
  ('PSI', '20552780672', 0.00, 0.00),
  ('SI_CONSULTORES', '20558732084', 350.00, 350.00),
  ('GEOMETRICA', '20563186314', 115982.13, 115982.13),
  ('ECOCEL', '20570763564', 220093.83, 220093.83),
  ('CARE', '20574718326', 55900.00, 55900.00),
  ('ECODES', '20600330820', 141.60, 141.60),
  ('ANALYTICAL', '20600651901', 4300.00, 4300.00),
  ('HARIUS', '20601074240', 66925.34, 66925.34),
  ('NATIVA', '20601225566', 270.00, 270.00),
  ('RAPM', '20601411190', 0.00, 0.00),
  ('FRUTAS_PIURA', '20601435421', 0.00, 0.00),
  ('ZATATEL', '20601758742', 354.00, 354.00),
  ('REDES_OPERATIVAS', '20602046983', 0.00, 0.00),
  ('SAMLI', '20602233686', 1616.00, 1616.00),
  ('GESTOP', '20602420109', 3600.68, 3600.68),
  ('AVIZOR', '20602521240', 118.00, 118.00),
  ('FIRE_CONTROL', '20602752705', 0.00, 0.00),
  ('GESTAR', '20602919413', 90.00, 90.00),
  ('BAYOVAR', '20603707070', 23600.00, 23600.00),
  ('ABP', '20603952406', 59.00, 59.00),
  ('SHITSUKE', '20604176248', 119.99, 119.99),
  ('PERKGANA', '20604407355', 400.00, 400.00),
  ('CALIDAD_JUSTA', '20604863695', 0.00, 0.00),
  ('PUENTES_PIURA', '20605135537', 205182.14, 205183.32),
  ('CHINA_ROAD', '20605171941', 22892.00, 22892.00),
  ('SAMIN', '20605469231', 50.00, 50.00),
  ('BIM', '20605802410', 63.00, 0.00),
  ('MEC_FIRE', '20605843884', 0.00, 0.00),
  ('DESARROLLO_MEJORA', '20606093081', 0.00, 0.00),
  ('GYD', '20606545101', 0.00, 0.00),
  ('CONCREMAT', '20607312461', 35253.33, 35253.33),
  ('PUENTES_ANCASH', '20607626384', 72909.84, 72909.84),
  ('ESPARTANAS', '20610271571', 3610.80, 3610.80);

-- H-12: texto de la dirección principal según la «Dirección del Cliente» del PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_direccion_texto;
CREATE TEMPORARY TABLE tmp_l13_direccion_texto (
  Cliente  VARCHAR(20)  NOT NULL PRIMARY KEY,
  Anterior VARCHAR(300) NOT NULL,
  Nueva    VARCHAR(300) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_direccion_texto (Cliente, Anterior, Nueva) VALUES
  ('ESPARTANAS', 'CAL. CALLE PADRE URRACA 111 URB. CONDOMINIO PARQUES DE LA DPTO. 1101 LIMA-LIMA-SAN', 'CAL. CALLE PADRE URRACA 111 URB. CONDOMINIO PARQUES DE LA DPTO. 1101 LIMA-LIMA-SAN MIGUEL');

-- Tipo de entregable nuevo del catálogo (se crea si no existe).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_entregable;
CREATE TEMPORARY TABLE tmp_l13_entregable (
  Linea  VARCHAR(20)  NOT NULL,
  Codigo VARCHAR(30)  NOT NULL,
  Nombre VARCHAR(150) NOT NULL,
  PRIMARY KEY (Linea, Codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_entregable (Linea, Codigo, Nombre) VALUES
  ('AMBIENTAL', 'EIA', 'Estudio de impacto ambiental');

-- Un caso por proyecto: por uno de sus clientes y su nombre actual (o, si ya se aplicó, el
-- oficial). Sin nombre actual: proyecto nuevo, por su nombre oficial exacto. Con FusionarEn:
-- se fusiona en el proyecto de ese caso (sus comprobantes pasan a él) y se elimina; si ya
-- no existe, la fusión ya se aplicó. Las líneas son la anterior y la nueva (NULL: sin línea).
-- El neto es el facturado neto esperado de los documentos del proyecto al final del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_proyecto;
CREATE TEMPORARY TABLE tmp_l13_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(20)      NOT NULL,
  NombreActual  VARCHAR(500)     NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  LineaAnterior VARCHAR(20)      NULL,
  Linea         VARCHAR(20)      NULL,
  FusionarEn    TINYINT UNSIGNED NULL,
  Neto          DECIMAL(18,2)    NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_proyecto (Caso, Cliente, NombreActual, NombreOficial, LineaAnterior, Linea, FusionarEn, Neto) VALUES
  (1, 'HARIUS', 'ANDA', 'ANDA', 'PAC', 'PAC', NULL, 27300.00),
  (2, 'GESTOP', 'CAMPSANTO-ANCON', 'Camposanto Ancón', 'VIAL', 'VIAL', NULL, 3600.68),
  (3, 'MYPES', 'CHINCHA', 'CHINCHA', 'AMBIENTAL', 'AMBIENTAL', NULL, 2666.80),
  (4, 'QUISPE', 'COLQUEMARCA - QUINOTA', 'COLQUEMARCA - QUINOTA', 'PAC', 'AMBIENTAL', NULL, 38782.00),
  (5, 'ZATATEL', 'HOMOLOGACIÓN Y GESTIÓN SST', 'HOMOLOGACIÓN Y GESTIÓN SST', 'SST', 'SST', NULL, 354.00),
  (6, 'CHINA_ROAD', 'HUAYLLAY', 'HUAYLLAY', 'VIAL', 'VIAL', NULL, 22892.00),
  (7, 'ANDES_EXPRESS', 'INFORME CONTROL EFLUENTES', 'INFORME CONTROL EFLUENTES', 'AMBIENTAL', 'AMBIENTAL', NULL, 590.00),
  (8, 'PYUNGHWA', 'LONGITUDINAL DE LA SIERRA-CAJAMARCA-SAN MARCOS', 'LONGITUDINAL DE LA SIERRA-CAJAMARCA-SAN MARCOS', 'PAC', 'PAC', NULL, 38645.00),
  (9, 'SAN_ANTONIO', 'MONITOREO OCUPACIONAL', 'MONITOREO OCUPACIONAL', 'SST', 'SST', NULL, 7080.00),
  (10, 'CROVISA', 'MONITOREO OYON,IQUITOS, ETC', 'MONITOREO OYON,IQUITOS, ETC', 'AMBIENTAL', 'AMBIENTAL', NULL, 8131.38),
  (11, 'CARE', 'PTE. AMARILLO - OLMOS', 'PTE. AMARILLO - OLMOS', 'PAC', 'AMBIENTAL', NULL, 23600.00),
  (12, 'GEOMETRICA', 'PTE. CUMBIL - CHOTANO', 'PTE. CUMBIL - CHOTANO', 'PAC', 'PAC', NULL, 105759.98),
  (13, 'EPCM', 'PTE. PICHARI', 'PTE. PICHARI', 'VIAL', 'VIAL', NULL, 10828.45),
  (14, 'HARIUS', 'PUQUINA', 'PUQUINA', 'PAC', 'PAC', NULL, 33083.42),
  (15, 'GEOMETRICA', 'QUINUA - SAN FRANCISCO', 'QUINUA - SAN FRANCISCO', 'AMBIENTAL', 'AMBIENTAL', NULL, 45475.48),
  (16, 'CARE', 'REHABILIT.Y MEJORAMIENTO DE CAMINOS VECINAL', 'REHABILIT.Y MEJORAMIENTO DE CAMINOS VECINAL', 'AMBIENTAL', 'AMBIENTAL', NULL, 55900.00),
  (17, 'SAN_FELIPE', 'SEGURIDAD LABORAL', 'SEGURIDAD LABORAL', 'SST', 'SST', NULL, 472.00),
  (18, 'HARIUS', 'SULLANA', 'SULLANA', 'PAC', 'PAC', NULL, 6541.92),
  (19, 'MEDINA', 'VENTA DE ACTIVO', 'Venta de activos', NULL, NULL, NULL, 18416.00),
  (20, 'BOZA', 'GESTION DE SEGURIDAD Y SALUD EN EL TRABAJO', 'Cursos y capacitaciones virtuales (SST y Ambiental)', 'SST', 'CAPACITACION', NULL, 4679.78),
  (21, 'EDF_MAN', NULL, 'Servicios SST 2020 (documentos, EPP e inspección del SPCI)', NULL, 'SST', NULL, 3190.11),
  (22, 'ESPARTANAS', NULL, 'Monitoreo Ocupacional - Espartanas en la Ingeniería (2024)', NULL, 'SST', NULL, 3610.80),
  (23, 'CONTADORES', 'CURSO DE VERIFICACION DE SISTEMA DE SEGURIDAD Y SALUD EN EL TRABAJO', 'CURSO DE VERIFICACION DE SISTEMA DE SEGURIDAD Y SALUD EN EL TRABAJO', 'SST', 'SST', 20, NULL),
  (24, 'HIDELEMIN', 'INSCRIPCION AL CURSO', 'INSCRIPCION AL CURSO', 'CAPACITACION', 'CAPACITACION', 20, NULL),
  (25, 'ANALYTICAL', 'THERMO SCIENTIFIC MODELO:RFPS-1287-063 SERIE NO. 1879406', 'THERMO SCIENTIFIC MODELO:RFPS-1287-063 SERIE NO. 1879406', NULL, NULL, 19, NULL);

-- Ámbito (ubigeo del INEI): Ancón (Lima); Colquemarca y Quiñota (Chumbivilcas, Cusco).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_ubicacion;
CREATE TEMPORARY TABLE tmp_l13_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_ubicacion (Caso, CodigoUbigeo) VALUES
  (2, '150102'),
  (4, '080704'),
  (4, '080707');

-- Filas de la tabla heredada bkproyectoxobjetoestudio (sin llave foránea ni uso en el
-- sistema) de los proyectos por fusionar, tal como las mostró el diagnóstico: se borran con
-- el proyecto y quedan completas en la bitácora.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_objeto;
CREATE TEMPORARY TABLE tmp_l13_objeto (
  Caso            TINYINT UNSIGNED NOT NULL,
  IdObjetoEstudio INT              NOT NULL,
  Estado          VARCHAR(1)       NULL,
  PRIMARY KEY (Caso, IdObjetoEstudio)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_objeto (Caso, IdObjetoEstudio, Estado) VALUES
  (23, 1, 'N'),
  (23, 2, 'S'),
  (23, 3, 'N'),
  (23, 4, 'N');

-- Todos los comprobantes de los proyectos del lote, con su cliente, el caso de su proyecto
-- actual y el final, y el entregable de sus líneas: el anterior y el nuevo (iguales si no
-- cambia; NULL en las ventas de activo, que no tienen).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_comprobante;
CREATE TEMPORARY TABLE tmp_l13_comprobante (
  CodigoSunat        CHAR(2)          NOT NULL,
  Serie              CHAR(4)          NOT NULL,
  Correlativo        INT              NOT NULL,
  Cliente            VARCHAR(20)      NOT NULL,
  CasoAnterior       TINYINT UNSIGNED NOT NULL,
  Caso               TINYINT UNSIGNED NOT NULL,
  LineaAnterior      VARCHAR(20)      NULL,
  EntregableAnterior VARCHAR(30)      NULL,
  Linea              VARCHAR(20)      NULL,
  Entregable         VARCHAR(30)      NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_comprobante (CodigoSunat, Serie, Correlativo, Cliente, CasoAnterior, Caso, LineaAnterior, EntregableAnterior, Linea, Entregable) VALUES
  ('01', 'E001', 217, 'HARIUS', 1, 1, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 17, 'GESTOP', 2, 2, 'VIAL', 'EIV', 'VIAL', 'EIV'),
  ('01', 'E001', 21, 'GESTOP', 2, 2, 'VIAL', 'EIV', 'VIAL', 'EIV'),
  ('01', 'E001', 235, 'MYPES', 3, 3, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'MONITOREO'),
  ('01', 'E001', 179, 'QUISPE', 4, 4, 'PAC', 'GENERAL', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 6, 'ZATATEL', 5, 5, 'SST', 'HOMOLOGACION', 'SST', 'HOMOLOGACION'),
  ('01', 'E001', 209, 'CHINA_ROAD', 6, 6, 'VIAL', 'CONSERVACION', 'VIAL', 'CONSERVACION'),
  ('01', 'E001', 211, 'CHINA_ROAD', 6, 6, 'VIAL', 'CONSERVACION', 'VIAL', 'CONSERVACION'),
  ('01', 'E001', 16, 'ANDES_EXPRESS', 7, 7, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'MONITOREO'),
  ('01', 'E001', 188, 'PYUNGHWA', 8, 8, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 273, 'PYUNGHWA', 8, 8, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 3, 'SAN_ANTONIO', 9, 9, 'SST', 'MONITOREO', 'SST', 'MONITOREO'),
  ('01', 'E001', 4, 'SAN_ANTONIO', 9, 9, 'SST', 'MONITOREO', 'SST', 'MONITOREO'),
  ('01', 'E001', 5, 'PACIFIC', 9, 9, 'SST', 'MONITOREO', 'SST', 'MONITOREO'),
  ('07', 'E001', 1, 'SAN_ANTONIO', 9, 9, 'SST', 'MONITOREO', 'SST', 'MONITOREO'),
  ('01', 'E001', 80, 'CROVISA', 10, 10, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'MONITOREO'),
  ('01', 'E001', 81, 'CROVISA', 10, 10, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'MONITOREO'),
  ('01', 'E001', 62, 'CARE', 11, 11, 'PAC', 'GENERAL', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 63, 'BAYOVAR', 11, 11, 'PAC', 'GENERAL', 'AMBIENTAL', 'EIA'),
  ('07', 'E001', 11, 'CARE', 11, 11, 'PAC', 'GENERAL', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 130, 'GEOMETRICA', 12, 12, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 178, 'CONCREMAT', 12, 12, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 19, 'EPCM', 13, 13, 'VIAL', 'INTERFERENCIAS', 'VIAL', 'INTERFERENCIAS'),
  ('01', 'E001', 20, 'EPCM', 13, 13, 'VIAL', 'INTERFERENCIAS', 'VIAL', 'INTERFERENCIAS'),
  ('01', 'E001', 79, 'EPCM', 13, 13, 'VIAL', 'INTERFERENCIAS', 'VIAL', 'INTERFERENCIAS'),
  ('01', 'E001', 216, 'HARIUS', 14, 14, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 220, 'HARIUS', 14, 14, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 221, 'HARIUS', 14, 14, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 53, 'HARIUS', 14, 14, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 82, 'GEOMETRICA', 15, 15, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 168, 'GEOMETRICA', 15, 15, 'AMBIENTAL', 'MONITOREO', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 57, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 58, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 61, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 67, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 77, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('07', 'E001', 7, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('07', 'E001', 12, 'CARE', 16, 16, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'AMBIENTAL', 'EIA'),
  ('01', 'E001', 66, 'SAN_FELIPE', 17, 17, 'SST', 'GENERAL', 'SST', 'GENERAL'),
  ('01', 'E001', 74, 'SAN_FELIPE', 17, 17, 'SST', 'GENERAL', 'SST', 'GENERAL'),
  ('01', 'E001', 199, 'HARIUS', 18, 18, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 89, 'ANALYTICAL', 25, 19, NULL, NULL, NULL, NULL),
  ('01', 'E001', 203, 'MEDINA', 19, 19, NULL, NULL, NULL, NULL),
  ('01', 'E001', 232, 'SAMLI', 19, 19, NULL, NULL, NULL, NULL),
  ('01', 'E001', 233, 'SAMLI', 19, 19, NULL, NULL, NULL, NULL),
  ('01', 'E001', 95, 'ABP', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 96, 'BOZA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 97, 'BOZA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 98, 'ECODES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 99, 'EDIF_INTELIGENTES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 100, 'MANIOPERU', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 101, 'MANIOPERU', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 102, 'RIVERA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 103, 'AVIZOR', 20, 20, 'SST', 'IPERC', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 104, 'AVIZOR', 20, 20, 'SST', 'IPERC', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 105, 'INTERINSUMOS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 106, 'FULMITEX', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 107, 'WORLD', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 108, 'VELAS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 109, 'VELAS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 110, 'NATIVA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 111, 'PASTOR', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 112, 'PLATINUM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 113, 'GESTAR', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 114, 'BIOGENETIC', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 115, 'SCIENTIFIC', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 117, 'OK_COMPUTER', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 118, 'MUNOZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 119, 'VIAMERICA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 120, 'NAVAL_RADIO', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 121, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 122, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 123, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 124, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 125, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 126, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 127, 'OK_COMPUTER', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 129, 'CONTADORES', 23, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 131, 'CONZA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 132, 'HIDELEMIN', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 133, 'ERICK', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 134, 'RS_CONTROL', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 135, 'HIDELEMIN', 24, 20, 'CAPACITACION', 'CURSO', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 136, 'SHITSUKE', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 137, 'SI_CONSULTORES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 139, 'AQUAMAT', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 143, 'CONTRERAS', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 146, 'SAMIN', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 151, 'AQUAMAT', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 152, 'PSI', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 153, 'RAPM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 154, 'CALIDAD_JUSTA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 155, 'VALENTIN', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 156, 'PELAEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 157, 'GYD', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 158, 'DESARROLLO_MEJORA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 159, 'BIM', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 160, 'FIRE_CONTROL', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 161, 'MEC_FIRE', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 162, 'PAUCARA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 163, 'SI_CONSULTORES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 164, 'SANCHEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 165, 'FIRENO', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 166, 'FIRENO', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 167, 'PELAEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 169, 'SI_CONSULTORES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 170, 'FRUTAS_PIURA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 171, 'REDES_OPERATIVAS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 172, 'HIDELEMIN', 20, 20, 'SST', 'MONITOREO', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 173, 'PAUCARA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 17, 'BOZA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 18, 'VELAS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 20, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 21, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 22, 'NETAFIM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 23, 'CONTRERAS', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 24, 'AQUAMAT', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 25, 'PSI', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 26, 'RAPM', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 27, 'CALIDAD_JUSTA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 28, 'VALENTIN', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 29, 'PELAEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 30, 'GYD', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 31, 'DESARROLLO_MEJORA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 32, 'BIM', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 33, 'FIRE_CONTROL', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 34, 'MEC_FIRE', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 35, 'PAUCARA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 36, 'SI_CONSULTORES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 37, 'SANCHEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 38, 'FIRENO', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 39, 'FIRENO', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 40, 'PELAEZ', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 41, 'SI_CONSULTORES', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 42, 'FRUTAS_PIURA', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 43, 'REDES_OPERATIVAS', 20, 20, 'SST', 'GENERAL', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 44, 'HIDELEMIN', 20, 20, 'SST', 'MONITOREO', 'CAPACITACION', 'CURSO'),
  ('07', 'E001', 45, 'PAUCARA', 20, 20, 'SST', 'SPCI', 'CAPACITACION', 'CURSO'),
  ('01', 'E001', 94, 'EDF_MAN', 20, 21, 'SST', 'EPP', 'SST', 'EPP'),
  ('01', 'E001', 138, 'MARAN_JALPA', 20, 21, 'SST', 'GENERAL', 'SST', 'GENERAL'),
  ('01', 'E001', 140, 'MARAN_JALPA', 20, 21, 'SST', 'GENERAL', 'SST', 'GENERAL'),
  ('01', 'E001', 145, 'PERKGANA', 20, 21, 'SST', 'GENERAL', 'SST', 'SPCI'),
  ('01', 'E001', 251, 'ESPARTANAS', 9, 22, 'SST', 'GENERAL', 'SST', 'MONITOREO'),
  ('01', 'E001', 256, 'ESPARTANAS', 9, 22, 'SST', 'GENERAL', 'SST', 'MONITOREO');

-- Documentos de otros lotes que solo reciben su condición de pago, su cuota o su
-- observación, o cuyo importe se corrige (la NC E001-48 y la factura E001-182, que anula).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_otro;
CREATE TEMPORARY TABLE tmp_l13_otro (
  CodigoSunat CHAR(2)     NOT NULL,
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Cliente     VARCHAR(20) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_otro (CodigoSunat, Serie, Correlativo, Cliente) VALUES
  ('01', 'E001', 182, 'PUENTES_PIURA'),
  ('01', 'E001', 183, 'PUENTES_PIURA'),
  ('01', 'E001', 184, 'PUENTES_PIURA'),
  ('01', 'E001', 185, 'PUENTES_ANCASH'),
  ('01', 'E001', 190, 'PUENTES_ANCASH'),
  ('01', 'E001', 191, 'PUENTES_ANCASH'),
  ('01', 'E001', 197, 'PUENTES_ANCASH'),
  ('01', 'E001', 202, 'PUENTES_ANCASH'),
  ('01', 'E001', 206, 'PUENTES_PIURA'),
  ('01', 'E001', 224, 'PUENTES_PIURA'),
  ('01', 'E001', 227, 'PUENTES_PIURA'),
  ('01', 'E001', 228, 'CESEL'),
  ('01', 'E001', 229, 'CESEL'),
  ('01', 'E001', 230, 'CESEL'),
  ('01', 'E001', 234, 'CESEL'),
  ('01', 'E001', 236, 'CESEL'),
  ('01', 'E001', 237, 'CESEL'),
  ('01', 'E001', 238, 'CESEL'),
  ('01', 'E001', 240, 'NAYLAMP'),
  ('01', 'E001', 243, 'ECOCEL'),
  ('01', 'E001', 244, 'ECOCEL'),
  ('01', 'E001', 245, 'ECOCEL'),
  ('01', 'E001', 246, 'ECOCEL'),
  ('01', 'E001', 247, 'ECOCEL'),
  ('01', 'E001', 248, 'ECOCEL'),
  ('01', 'E001', 249, 'PUENTES_ANCASH'),
  ('01', 'E001', 250, 'ECOCEL'),
  ('01', 'E001', 254, 'ECOCEL'),
  ('01', 'E001', 255, 'ECOCEL'),
  ('01', 'E001', 259, 'ECOCEL'),
  ('01', 'E001', 260, 'ECOCEL'),
  ('01', 'E001', 261, 'ECOCEL'),
  ('01', 'E001', 263, 'ECOCEL'),
  ('01', 'E001', 264, 'ECOCEL'),
  ('01', 'E001', 265, 'ECOCEL'),
  ('01', 'E001', 266, 'ECOCEL'),
  ('01', 'E001', 268, 'ECOCEL'),
  ('01', 'E001', 269, 'ECOCEL'),
  ('01', 'E001', 270, 'ECOCEL'),
  ('01', 'E001', 274, 'CESEL'),
  ('01', 'E001', 275, 'CESEL'),
  ('01', 'E001', 276, 'CESEL'),
  ('01', 'E001', 277, 'CESEL'),
  ('01', 'E001', 278, 'CESEL'),
  ('01', 'E001', 279, 'CESEL'),
  ('01', 'E001', 280, 'CESEL'),
  ('01', 'E001', 281, 'CESEL'),
  ('01', 'E001', 282, 'CESEL'),
  ('01', 'E001', 283, 'CESEL'),
  ('01', 'E001', 296, 'ECOCEL'),
  ('01', 'E001', 305, 'ECOCEL'),
  ('01', 'E001', 306, 'ECOCEL'),
  ('01', 'E001', 307, 'ECOCEL'),
  ('01', 'E001', 310, 'ECOCEL'),
  ('07', 'E001', 48, 'PUENTES_PIURA');

-- Importe según el PDF (una sola línea, cantidad 1, por el valor de venta). En la NC, también
-- el monto que afecta a su única factura. H-05: anulación que superaba su factura en 1.18;
-- H-35: factura registrada por un importe distinto del de su PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_importe;
CREATE TEMPORARY TABLE tmp_l13_importe (
  CodigoSunat        CHAR(2)       NOT NULL,
  Serie              CHAR(4)       NOT NULL,
  Correlativo        INT           NOT NULL,
  ValorVentaAnterior DECIMAL(18,2) NOT NULL,
  ValorVentaNuevo    DECIMAL(18,2) NOT NULL,
  TotalNuevo         DECIMAL(18,2) NOT NULL,
  MontoAnterior      DECIMAL(18,2) NULL COMMENT 'Solo NC: monto afectado anterior',
  MontoNuevo         DECIMAL(18,2) NULL COMMENT 'Solo NC: monto afectado nuevo',
  Hallazgo           VARCHAR(10)   NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_importe (CodigoSunat, Serie, Correlativo, ValorVentaAnterior, ValorVentaNuevo, TotalNuevo, MontoAnterior, MontoNuevo, Hallazgo) VALUES
  ('07', 'E001', 48, 11328.59, 11327.59, 13366.56, 13367.74, 13366.56, 'H-05'),
  ('01', 'E001', 159, 350.00, 296.61, 350.00, NULL, NULL, 'H-35');

-- H-19: motivo literal de la NC (en la nota y en su única línea).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_motivo;
CREATE TEMPORARY TABLE tmp_l13_motivo (
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Anterior    VARCHAR(1000) NOT NULL,
  Nuevo       VARCHAR(1000) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_motivo (Serie, Correlativo, Anterior, Nuevo) VALUES
  ('E001', 33, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 34, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 35, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 36, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 37, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 38, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 39, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 41, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 45, 'ANULACION DE OPERACION / FACTURA EMITA POR ERROR', 'ANULACION DE OPERACION / FACTURA EMITIDA POR ERROR'),
  ('E001', 53, 'ANULACION DE OPERACION / ERRO DE INSCRIPCION', 'ANULACION DE OPERACION / ERROR EN DESCRIPCIÓN');

-- H-29: descripción literal de la línea según el PDF (con sus erratas).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_descripcion;
CREATE TEMPORARY TABLE tmp_l13_descripcion (
  CodigoSunat CHAR(2)       NOT NULL,
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Orden       INT           NOT NULL,
  Anterior    VARCHAR(2000) NOT NULL,
  Nueva       VARCHAR(2000) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 20, 1, 'ELABORACION DEL ESTUDIO DE INTERFERENCIAS PARA EL PROYECTO DEL PUENTE PICHARI,SEGUN CONTRATO 0101004-PTE-17-022', 'ELABORACION DEL ESTUDIO DE INTERFERENCIAS PARA EL PROYECTO DEL PUENTE PICHARI,SEGUN CONTRATO 0101004-PTE-17-021'),
  ('01', 'E001', 58, 1, 'ESTUDIO DE IMPACTO AMBIENTAL-PERFIL DEF. REHABILIT. Y MEJORAMAMIENTO CAMINO VECINAL TRAMO1:EMP 5N(NARANJOS)-ORIENTE NUEVO;TRAMO2:EMP 5N(ANGAIZA)-BUENOS 516;TRAMO3:EMP 5N (EL PORVENIR)-NUEVA ESPERANZA.', 'ESTUDIO DE IMPACTO AMBIENTAL-PERFIL DEF. REHABILIT. Y MEJORAMAMIENTO CAMINO VECINAL TRAMO1:EMP 5N(NARANJOS)-ORIENTE NUEVO;TRAMO2:EMP 5N(ANGAIZA)-BUENOS 516;TRAMO3:EMP 5N (EL PORVENIR)-NUEVA ESPERANZA.ADELANTO DE 1ER. PAGO'),
  ('01', 'E001', 79, 1, 'ELABORACION DEL ESTUDIO DE INTERFERENCIAS PARA EL PROYECTO DEL PUENTE PICHARI,SEGUN CONTRATO 0101004-PTE-17-023', 'ELABORACION DEL ESTUDIO DE INTERFERENCIAS PARA EL PROYECTO DEL PUENTE PICHARI,SEGUN CONTRATO 0101004-PTE-17-021'),
  ('01', 'E001', 81, 1, 'SERVICIO MONITOREO AMBIENTAL DE MEJORAMIENTO DE JRS OYON,IQUITOS,VICTOR ANDRES BELAUNDE,MAZAMARI,ANDAHUAYLAS,FELIX RIVERA,MARANON,AMAZONAS,UCAYALI Y PSJE NUEVO BARRIO PUENTE PIEDRA, LOCALIDAD OYON,DIST.OYON,PROV OYON,REG LIMA. INICIO DE CONTRATO 50%', 'SERVICIO MONITOREO AMBIENTAL DE MEJORAMIENTO JRS OYON,IQUITOS,VICTOR ANDRES BELAUNDE,MAZAMARI,ANDAHUAYLAS,FELIX RIVERA,MARANON,AMAZONAS,UCAYALI Y PSJE NUEVO BARRIO PUENTE PIEDRA, LOCALIDAD OYON,DIST.OYON,PROV OYON,REG LIMA. TERMINO DE SERVICIO 50%'),
  ('01', 'E001', 119, 1, 'CURSO DE ESP. SISTEMA DE GESTIÓN DE SEGURIDAD Y SALUD EN EL TRABAJO- LEY 29786', 'CURSO ESP. SISTEMA DE GESTIÓN DE SEGURIDAD Y SALUD EN EL TRABAJO- LEY 29783'),
  ('01', 'E001', 120, 1, 'CURSO DE ESP. SISTEMA DE GESTIÓN DE SEGURIDAD Y SALUD EN EL TRABAJO- LEY 29786', 'CURSO DE ESP, SISTEMA DE GESTION DE SEGURIDAD Y SALUD EN EL TRABAJO - LEY 29783'),
  ('01', 'E001', 162, 1, 'CURSO DE ACTUALIZACIÓN PROFESIONAL MANTENIMIENTO DEL SISTEMA DE PROTECCIÓN CONTRA INCENDIOS BASADOEN AGUA', 'CURSO DE ACTUALIZACIÓN PROFESIONAL MANTENIMIENTO DEL SISTEMA DE PROTECCIÓN CONTRA INCENDIOS BASADO EN AGUA'),
  ('01', 'E001', 209, 1, 'MEJORAMIENTO,REHABILITACION,CONSERVACION POR NIVELES DE SERVICIO Y OPERACION DEL CORREDOR VIAL LIMA-CANTA-HAYLLAY-DIV. COCHAMARCA-EMP.PE 3N, PAGO DEL 40 POR CIENTO SEGUN OS N 0827', 'MEJORAMIENTO,REHABILITACION,CONSERVACION POR NIVELES DE SERVICIO Y OPERACION DEL CORREDOR VIAL LIMA-CANTA-HAYLLAY-DIV. COCHAMARCA-EMP.PE 3N, PAGO DEL 60 POR CIENTO SEGUN OS N 0827');

-- H-18: condición de pago de las facturas desde el 2021-09-01 según su PDF (NULL: el PDF no
-- la indica, como E001-182, que se anuló justamente por no llevar forma de pago).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_condicion;
CREATE TEMPORARY TABLE tmp_l13_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 182, NULL),
  ('E001', 183, 'CONTADO'),
  ('E001', 184, 'CONTADO'),
  ('E001', 185, 'CONTADO'),
  ('E001', 188, 'CONTADO'),
  ('E001', 190, 'CONTADO'),
  ('E001', 191, 'CONTADO'),
  ('E001', 197, 'CONTADO'),
  ('E001', 199, 'CONTADO'),
  ('E001', 202, 'CONTADO'),
  ('E001', 203, 'CONTADO'),
  ('E001', 206, 'CREDITO'),
  ('E001', 209, 'CREDITO'),
  ('E001', 211, 'CREDITO'),
  ('E001', 216, 'CONTADO'),
  ('E001', 217, 'CONTADO'),
  ('E001', 220, 'CONTADO'),
  ('E001', 221, 'CONTADO'),
  ('E001', 224, 'CONTADO'),
  ('E001', 227, 'CONTADO'),
  ('E001', 228, 'CREDITO'),
  ('E001', 229, 'CREDITO'),
  ('E001', 230, 'CREDITO'),
  ('E001', 232, 'CONTADO'),
  ('E001', 233, 'CONTADO'),
  ('E001', 234, 'CREDITO'),
  ('E001', 235, 'CONTADO'),
  ('E001', 236, 'CREDITO'),
  ('E001', 237, 'CREDITO'),
  ('E001', 238, 'CREDITO'),
  ('E001', 240, 'CONTADO'),
  ('E001', 243, 'CONTADO'),
  ('E001', 244, 'CONTADO'),
  ('E001', 245, 'CONTADO'),
  ('E001', 246, 'CONTADO'),
  ('E001', 247, 'CONTADO'),
  ('E001', 248, 'CONTADO'),
  ('E001', 249, 'CONTADO'),
  ('E001', 250, 'CONTADO'),
  ('E001', 251, 'CONTADO'),
  ('E001', 254, 'CONTADO'),
  ('E001', 255, 'CONTADO'),
  ('E001', 256, 'CONTADO'),
  ('E001', 259, 'CONTADO'),
  ('E001', 260, 'CONTADO'),
  ('E001', 261, 'CONTADO'),
  ('E001', 263, 'CONTADO'),
  ('E001', 264, 'CONTADO'),
  ('E001', 265, 'CONTADO'),
  ('E001', 266, 'CONTADO'),
  ('E001', 268, 'CONTADO'),
  ('E001', 269, 'CONTADO'),
  ('E001', 270, 'CONTADO'),
  ('E001', 273, 'CONTADO'),
  ('E001', 274, 'CREDITO'),
  ('E001', 275, 'CREDITO'),
  ('E001', 276, 'CREDITO'),
  ('E001', 277, 'CREDITO'),
  ('E001', 278, 'CREDITO'),
  ('E001', 279, 'CREDITO'),
  ('E001', 280, 'CREDITO'),
  ('E001', 281, 'CREDITO'),
  ('E001', 282, 'CONTADO'),
  ('E001', 283, 'CONTADO'),
  ('E001', 296, 'CONTADO'),
  ('E001', 305, 'CONTADO'),
  ('E001', 306, 'CONTADO'),
  ('E001', 307, 'CONTADO'),
  ('E001', 310, 'CONTADO');

-- H-18: cuota de las facturas al crédito (literal del PDF).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_cuota;
CREATE TEMPORARY TABLE tmp_l13_cuota (
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_cuota (Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('E001', 206, 1, '2022-08-12', 58812.82),
  ('E001', 209, 1, '2022-09-23', 12087.20),
  ('E001', 211, 1, '2022-11-04', 8057.98),
  ('E001', 228, 1, '2023-09-26', 14092.96),
  ('E001', 229, 1, '2023-10-20', 18790.89),
  ('E001', 230, 1, '2023-10-20', 18791.28),
  ('E001', 234, 1, '2023-12-01', 14093.16),
  ('E001', 236, 1, '2023-12-15', 14138.02),
  ('E001', 237, 1, '2024-01-12', 18850.70),
  ('E001', 238, 1, '2024-01-31', 14138.02),
  ('E001', 274, 1, '2025-04-04', 3426.72),
  ('E001', 275, 1, '2025-04-04', 3426.72),
  ('E001', 276, 1, '2025-04-04', 6853.44),
  ('E001', 277, 1, '2025-04-08', 3426.72),
  ('E001', 278, 1, '2025-04-08', 3426.72),
  ('E001', 279, 1, '2025-04-08', 6853.44),
  ('E001', 280, 1, '2025-05-02', 6853.44),
  ('E001', 281, 1, '2025-05-02', 10280.16);

-- H-31: observación literal del PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_observacion;
CREATE TEMPORARY TABLE tmp_l13_observacion (
  CodigoSunat CHAR(2)      NOT NULL,
  Serie       CHAR(4)      NOT NULL,
  Correlativo INT          NOT NULL,
  Observacion VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 20, '85% DE ADELANTO A LA EMISION DE LA PRESENTE FACTURA'),
  ('01', 'E001', 21, '40 % A LA ENTREGA DEL INFORME FINAL, SEGUN PROPUESTA ECONOMICA'),
  ('01', 'E001', 183, 'FORMA DE PAGO: CONTADO'),
  ('01', 'E001', 184, 'FORMA DE PAGO: CONTADO'),
  ('01', 'E001', 188, '1RO 35% - A LA FIRMA DEL CONTRATO'),
  ('01', 'E001', 229, 'CRÉDITO 10 DÍAS'),
  ('01', 'E001', 230, 'CRÉDITO 10 DÍAS'),
  ('01', 'E001', 255, 'SALDO DE ADELANTO'),
  ('01', 'E001', 260, 'PAGO A CUENTA SEGUNDO INFORME'),
  ('01', 'E001', 261, 'CANCELA PAGO SEGUNDO INFORME'),
  ('01', 'E001', 263, 'PAGO A CUENTA'),
  ('01', 'E001', 273, 'PAGO A CUENTA'),
  ('01', 'E001', 307, 'PAGO A CUENTA');

-- ----------------------------------------------------------------------------- verificación

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_l13_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote038_clientes = (SELECT COUNT(*) FROM tmp_l13_cliente WHERE IdContratante IS NOT NULL);
SET @lote038_esperados = (SELECT COUNT(*) FROM tmp_l13_cliente);
SET @lote038_aplica = @lote038_clientes > 0;

CALL sis_exigir(
  @lote038_clientes IN (0, @lote038_esperados),
  'Lote 13: falta alguno de los clientes del lote.');

-- 0. Control: el facturado neto de todo cada cliente (el anterior o, si ya se aplicó, el nuevo).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND (SELECT COALESCE(SUM(cp.Total), 0)
              FROM comprobantespago cp
              JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
             WHERE cp.IdContratante = k.IdContratante)
           - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                FROM notacredito_referencia x
                JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
               WHERE f.IdContratante = k.IdContratante)
           NOT IN (k.NetoAnterior, k.NetoNuevo)),
  'Lote 13: el facturado neto de un cliente no coincide con el del diagnóstico.');

-- 1. Texto de la dirección: la principal activa del cliente, con el texto anterior o ya el
--    nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_direccion_texto_resuelta;
CREATE TEMPORARY TABLE tmp_l13_direccion_texto_resuelta (
  IdDireccion   INT          NOT NULL PRIMARY KEY,
  IdContratante INT          NOT NULL,
  Registro      VARCHAR(100) NOT NULL,
  Actual        VARCHAR(300) NOT NULL,
  Nueva         VARCHAR(300) NOT NULL,
  EsPrincipal   TINYINT      NOT NULL,
  Activa        TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_direccion_texto_resuelta (IdDireccion, IdContratante, Registro, Actual, Nueva, EsPrincipal, Activa)
SELECT d.IdDireccion, d.IdContratante, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'),
       d.Direccion, t.Nueva, d.EsPrincipal, d.Activa
  FROM tmp_l13_direccion_texto t
  JOIN tmp_l13_cliente k ON k.Clave = t.Cliente
  JOIN contratantedirecciones d
    ON d.IdContratante = k.IdContratante
   AND (d.Direccion = t.Anterior COLLATE utf8mb4_bin OR d.Direccion = t.Nueva COLLATE utf8mb4_bin);

SET @lote038_textos = (SELECT COUNT(*) FROM tmp_l13_direccion_texto);

CALL sis_exigir(
  NOT @lote038_aplica
  OR (SELECT COUNT(*) = @lote038_textos AND COUNT(DISTINCT IdContratante) = @lote038_textos
        FROM tmp_l13_direccion_texto_resuelta),
  'Lote 13: una dirección por corregir no se encontró (texto anterior o nuevo) o es ambigua.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_direccion_texto_resuelta WHERE EsPrincipal <> 1 OR Activa <> 1),
  'Lote 13: una dirección por corregir no es la principal activa de su cliente.');

-- 2. Tipo de entregable nuevo (solo si los clientes existen): su línea existe; si ya existe,
--    está activo y con su nombre.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_l13_entregable_resuelto (
  Clave            VARCHAR(60)       NOT NULL PRIMARY KEY,
  IdLineaServicio  SMALLINT UNSIGNED NULL,
  Codigo           VARCHAR(30)       NOT NULL,
  Nombre           VARCHAR(150)      NOT NULL,
  IdTipoEntregable SMALLINT UNSIGNED NULL,
  NombreActual     VARCHAR(150)      NULL,
  Activo           TINYINT           NULL,
  Nuevo            TINYINT UNSIGNED  NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_entregable_resuelto
  (Clave, IdLineaServicio, Codigo, Nombre, IdTipoEntregable, NombreActual, Activo, Nuevo)
SELECT CONCAT(t.Linea, '/', t.Codigo), l.IdLineaServicio, t.Codigo, t.Nombre, e.IdTipoEntregable, e.Nombre,
       e.Activo, e.IdTipoEntregable IS NULL
  FROM tmp_l13_entregable t
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Codigo
 WHERE @lote038_aplica;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_entregable_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 13: la línea del tipo de entregable nuevo no existe en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_entregable_resuelto
               WHERE IdTipoEntregable IS NOT NULL AND (Activo <> 1 OR NombreActual <> Nombre COLLATE utf8mb4_bin)),
  'Lote 13: el tipo de entregable nuevo ya existe con otro nombre o inactivo.');

-- 3. Proyectos: cada caso por uno de sus clientes y su nombre actual o, si ya se aplicó, el
--    oficial (a lo sumo uno); el nuevo, por su nombre oficial exacto. Con la línea anterior o
--    la nueva (el fusionado, con la suya), sin contratos ni borradores, sin otra ubicación y
--    sin clientes que no tengan comprobantes en él.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_l13_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL PRIMARY KEY,
  IdProyecto      INT               NULL COMMENT 'NULL: el proyecto nuevo aún no existe o el fusionado ya no',
  Coincidencias   INT               NOT NULL,
  IdContratante   INT               NOT NULL COMMENT 'Cliente con el que se busca el proyecto',
  NombreActual    VARCHAR(5000)     NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  IdLineaAnterior SMALLINT UNSIGNED NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  LineaAnterior   VARCHAR(20)       NULL,
  Linea           VARCHAR(20)       NULL,
  FusionarEn      TINYINT UNSIGNED  NULL,
  EsNuevo         TINYINT UNSIGNED  NOT NULL,
  Crear           TINYINT UNSIGNED  NOT NULL DEFAULT 0,
  Neto            DECIMAL(18,2)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_proyecto_resuelto
  (Caso, IdProyecto, Coincidencias, IdContratante, NombreOficial, IdLineaAnterior, IdLineaServicio, LineaAnterior,
   Linea, FusionarEn, EsNuevo, Neto)
SELECT t.Caso,
       IF(t.NombreActual IS NULL,
          (SELECT MIN(p.IdProyecto) FROM proyectos p WHERE p.Nombre = t.NombreOficial COLLATE utf8mb4_bin),
          (SELECT MIN(p.IdProyecto) FROM proyectoxcontratante x JOIN proyectos p ON p.IdProyecto = x.IdProyecto
            WHERE x.IdContratante = k.IdContratante
              AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial))),
       IF(t.NombreActual IS NULL,
          (SELECT COUNT(*) FROM proyectos p WHERE p.Nombre = t.NombreOficial COLLATE utf8mb4_bin),
          (SELECT COUNT(*) FROM proyectoxcontratante x JOIN proyectos p ON p.IdProyecto = x.IdProyecto
            WHERE x.IdContratante = k.IdContratante
              AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial))),
       k.IdContratante, t.NombreOficial, la.IdLineaServicio, ln.IdLineaServicio, t.LineaAnterior, t.Linea,
       t.FusionarEn, t.NombreActual IS NULL, t.Neto
  FROM tmp_l13_proyecto t
  JOIN tmp_l13_cliente k ON k.Clave = t.Cliente
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.Linea
 WHERE @lote038_aplica;

UPDATE tmp_l13_proyecto_resuelto r
  JOIN proyectos p ON p.IdProyecto = r.IdProyecto
   SET r.NombreActual = p.Nombre,
       r.LineaActual = p.IdLineaServicio;

UPDATE tmp_l13_proyecto_resuelto SET Crear = 1 WHERE EsNuevo = 1 AND IdProyecto IS NULL;

SET @lote038_casos = (SELECT COUNT(*) FROM tmp_l13_proyecto);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_casos FROM tmp_l13_proyecto_resuelto),
  'Lote 13: un caso de proyecto no tiene su cliente entre los del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto
               WHERE Coincidencias > 1 OR (EsNuevo = 0 AND FusionarEn IS NULL AND IdProyecto IS NULL)),
  'Lote 13: algún proyecto no se encontró (cliente y nombre) o el nombre es ambiguo.');

CALL sis_exigir(
  (SELECT COUNT(IdProyecto) = COUNT(DISTINCT IdProyecto) FROM tmp_l13_proyecto_resuelto),
  'Lote 13: dos casos del lote resuelven al mismo proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto
               WHERE (Linea IS NOT NULL AND IdLineaServicio IS NULL)
                  OR (LineaAnterior IS NOT NULL AND IdLineaAnterior IS NULL)),
  'Lote 13: una línea de servicio indicada no existe en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto
               WHERE IdProyecto IS NOT NULL
                 AND NOT ((EsNuevo = 0 AND LineaActual <=> IdLineaAnterior)
                          OR (FusionarEn IS NULL AND LineaActual <=> IdLineaServicio))),
  'Lote 13: un proyecto no tiene la línea de servicio anterior ni la nueva.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = k.IdProyecto),
  'Lote 13: un proyecto del lote tiene contratos (el lote no los registra).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM fac_borrador b JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = b.IdProyecto),
  'Lote 13: un proyecto del lote tiene borradores.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE r.FusionarEn IS NOT NULL
        OR NOT EXISTS (SELECT 1 FROM tmp_l13_ubicacion u WHERE u.Caso = r.Caso AND u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 13: un proyecto del lote ya tiene otra ubicación.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyectoxcontratante x
      JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM comprobantespago cp
                        WHERE cp.IdProyecto = x.IdProyecto AND cp.IdContratante = x.IdContratante)),
  'Lote 13: un proyecto del lote tiene un cliente vinculado sin comprobantes en él.');

-- El proyecto por fusionar (si aún existe): solo con el cliente de su caso, sin estudios
-- vigentes y con las filas heredadas del diagnóstico.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_proyecto_resuelto r
     WHERE r.FusionarEn IS NOT NULL AND r.IdProyecto IS NOT NULL
       AND (EXISTS (SELECT 1 FROM proyectoxcontratante x
                     WHERE x.IdProyecto = r.IdProyecto AND x.IdContratante <> r.IdContratante)
            OR EXISTS (SELECT 1 FROM proyectoxobjetoestudio o WHERE o.IdProyecto = r.IdProyecto))),
  'Lote 13: el proyecto por fusionar tiene otros clientes u objetos de estudio vigentes.');

DROP TEMPORARY TABLE IF EXISTS tmp_l13_objeto_resuelto;
CREATE TEMPORARY TABLE tmp_l13_objeto_resuelto (
  IdFila          INT              NOT NULL PRIMARY KEY COMMENT 'IdProyectoxObjectoEstudio',
  Caso            TINYINT UNSIGNED NOT NULL,
  IdProyecto      INT              NOT NULL,
  IdObjetoEstudio INT              NOT NULL,
  Estado          VARCHAR(1)       NULL,
  Esperada        TINYINT          NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_objeto_resuelto (IdFila, Caso, IdProyecto, IdObjetoEstudio, Estado, Esperada)
SELECT o.IdProyectoxObjectoEstudio, r.Caso, o.IdProyecto, o.IdObjetoEstudio, o.Estado,
       EXISTS (SELECT 1 FROM tmp_l13_objeto t
                WHERE t.Caso = r.Caso AND t.IdObjetoEstudio = o.IdObjetoEstudio AND t.Estado <=> o.Estado)
  FROM bkproyectoxobjetoestudio o
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = o.IdProyecto AND r.FusionarEn IS NOT NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_objeto_resuelto WHERE Esperada = 0),
  'Lote 13: el proyecto por fusionar tiene filas heredadas de objetos de estudio no esperadas.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_proyecto_resuelto r
     WHERE r.FusionarEn IS NOT NULL AND r.IdProyecto IS NOT NULL
       AND (SELECT COUNT(*) FROM bkproyectoxobjetoestudio o WHERE o.IdProyecto = r.IdProyecto)
           <> (SELECT COUNT(*) FROM tmp_l13_objeto t WHERE t.Caso = r.Caso)),
  'Lote 13: al proyecto por fusionar le faltan filas heredadas de objetos de estudio.');

-- Copia del proyecto de cada caso (MySQL no admite usar dos veces la misma tabla temporal en
-- una consulta).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_caso;
CREATE TEMPORARY TABLE tmp_l13_caso (
  Caso       TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto INT              NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_caso (Caso, IdProyecto)
SELECT Caso, IdProyecto FROM tmp_l13_proyecto_resuelto;

-- 4. Comprobantes del lote: existen, son de su cliente, están en el proyecto de su caso
--    anterior (o ya en el final), sin contrato; los proyectos del lote no tienen otros; cada
--    línea tiene el entregable anterior o el nuevo. Sin los clientes no se resuelve ninguno
--    (los mismos números pueden ser de otro cliente en otra base).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_l13_comprobante_resuelto (
  IdComprobante   INT               NOT NULL PRIMARY KEY,
  CodigoSunat     CHAR(2)           NOT NULL,
  Serie           CHAR(4)           NOT NULL,
  Correlativo     INT               NOT NULL,
  Registro        VARCHAR(100)      NOT NULL,
  CasoAnterior    TINYINT UNSIGNED  NOT NULL,
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdContratante   INT               NOT NULL,
  ClienteEsperado INT               NOT NULL,
  IdProyecto      INT               NULL,
  ProyectoAnterior INT              NULL,
  ProyectoFinal   INT               NULL,
  IdContrato      INT               NULL,
  IdAnterior      SMALLINT UNSIGNED NULL,
  IdNuevo         SMALLINT UNSIGNED NULL,
  PorCrear        TINYINT UNSIGNED  NOT NULL DEFAULT 0,
  CodigoAnterior  VARCHAR(60)       NULL,
  CodigoNuevo     VARCHAR(60)       NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, CasoAnterior, Caso, IdContratante, ClienteEsperado,
   IdProyecto, ProyectoAnterior, ProyectoFinal, IdContrato, IdAnterior, IdNuevo, PorCrear, CodigoAnterior,
   CodigoNuevo)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.CasoAnterior, t.Caso, cp.IdContratante,
       k.IdContratante, cp.IdProyecto, ra.IdProyecto, rf.IdProyecto, cp.IdContratoProyecto,
       ea.IdTipoEntregable, en.IdTipoEntregable,
       t.Entregable IS NOT NULL AND en.IdTipoEntregable IS NULL
         AND EXISTS (SELECT 1 FROM tmp_l13_entregable x WHERE x.Linea = t.Linea AND x.Codigo = t.Entregable),
       CONCAT(t.LineaAnterior, '/', t.EntregableAnterior), CONCAT(t.Linea, '/', t.Entregable)
  FROM tmp_l13_comprobante t
  JOIN tmp_l13_cliente k ON k.Clave = t.Cliente
  LEFT JOIN tmp_l13_proyecto_resuelto ra ON ra.Caso = t.CasoAnterior
  LEFT JOIN tmp_l13_caso rf ON rf.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.EntregableAnterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Entregable
 WHERE @lote038_aplica;

SET @lote038_comprobantes = (SELECT COUNT(*) FROM tmp_l13_comprobante);

CALL sis_exigir(
  NOT @lote038_aplica
  OR (SELECT COUNT(*) = @lote038_comprobantes FROM tmp_l13_comprobante_resuelto),
  'Lote 13: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_comprobante_resuelto
     WHERE NOT (IdProyecto <=> ProyectoAnterior) AND NOT (ProyectoFinal IS NOT NULL AND IdProyecto <=> ProyectoFinal)),
  'Lote 13: algún comprobante del lote no está en el proyecto de su caso.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE cp.IdProyecto IN (SELECT r.IdProyecto FROM tmp_l13_proyecto_resuelto r WHERE r.IdProyecto IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 13: los proyectos del lote tienen comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto WHERE IdContrato IS NOT NULL),
  'Lote 13: un comprobante del lote está vinculado a un contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto
               WHERE (CodigoAnterior IS NOT NULL AND IdAnterior IS NULL)
                  OR (CodigoNuevo IS NOT NULL AND IdNuevo IS NULL AND PorCrear = 0)),
  'Lote 13: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdAnterior)
                      AND NOT (c.PorCrear = 0 AND cc.IdTipoEntregable <=> c.IdNuevo))),
  'Lote 13: una línea de un comprobante del lote no tiene el entregable indicado.');

-- El proyecto nuevo que ya existe solo tiene clientes de sus comprobantes.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyectoxcontratante x
      JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto AND r.EsNuevo = 1
     WHERE NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto c
                        WHERE c.Caso = r.Caso AND c.ClienteEsperado = x.IdContratante)),
  'Lote 13: el proyecto nuevo ya existe con otros clientes.');

-- 5. Documentos: los del lote y los de otros lotes (por su cliente, tipo, serie y número).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_documento;
CREATE TEMPORARY TABLE tmp_l13_documento (
  IdComprobante   INT              NOT NULL PRIMARY KEY,
  CodigoSunat     CHAR(2)          NOT NULL,
  Serie           CHAR(4)          NOT NULL,
  Correlativo     INT              NOT NULL,
  Registro        VARCHAR(100)     NOT NULL,
  IdContratante   INT              NOT NULL,
  ClienteEsperado INT              NOT NULL,
  Caso            TINYINT UNSIGNED NULL COMMENT 'NULL: documento de otro lote',
  EnLote          TINYINT UNSIGNED NOT NULL,
  Importe         TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '1: su importe se corrige',
  UNIQUE KEY uq_tmp_l13_documento_numero (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_documento
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, IdContratante, ClienteEsperado, Caso, EnLote)
SELECT IdComprobante, CodigoSunat, Serie, Correlativo, Registro, IdContratante, ClienteEsperado, Caso, 1
  FROM tmp_l13_comprobante_resuelto;

INSERT INTO tmp_l13_documento
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, IdContratante, ClienteEsperado, Caso, EnLote)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), cp.IdContratante, k.IdContratante, NULL, 0
  FROM tmp_l13_otro t
  JOIN tmp_l13_cliente k ON k.Clave = t.Cliente
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
 WHERE @lote038_aplica;

SET @lote038_otros = (SELECT COUNT(*) FROM tmp_l13_otro);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_otros FROM tmp_l13_documento WHERE EnLote = 0),
  'Lote 13: algún documento de otro lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_documento WHERE IdContratante <> ClienteEsperado),
  'Lote 13: algún comprobante del lote es de otro cliente.');

-- Copia de los documentos (para cruzar las NC con sus facturas en una sola consulta).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_documento_copia;
CREATE TEMPORARY TABLE tmp_l13_documento_copia (
  IdComprobante INT              NOT NULL PRIMARY KEY,
  IdContratante INT              NOT NULL,
  Caso          TINYINT UNSIGNED NULL,
  EnLote        TINYINT UNSIGNED NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_documento_copia (IdComprobante, IdContratante, Caso, EnLote)
SELECT IdComprobante, IdContratante, Caso, EnLote FROM tmp_l13_documento;

-- Las NC del lote modifican solo facturas del lote del mismo cliente y del mismo caso, y las
-- facturas del lote no tienen NC fuera del lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      LEFT JOIN tmp_l13_documento n ON n.IdComprobante = x.IdComprobanteNC
      LEFT JOIN tmp_l13_documento_copia f ON f.IdComprobante = x.IdComprobanteFactura
     WHERE (n.EnLote = 1 OR f.EnLote = 1)
       AND (n.IdComprobante IS NULL OR f.IdComprobante IS NULL OR n.IdContratante <> f.IdContratante
            OR NOT (n.Caso <=> f.Caso))),
  'Lote 13: una NC del lote no es de una factura del lote del mismo cliente y proyecto.');

-- 6. Importes (H-05, H-35): una sola línea, por cantidad 1, con el valor de venta anterior o el
--    nuevo; con el nuevo, el total del PDF. La NC anula entera su única factura (que queda con
--    ese total); la factura queda anulada entera por sus NC. Sin pagos ni ajustes: ningún
--    saldo cambia.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_importe_resuelto;
CREATE TEMPORARY TABLE tmp_l13_importe_resuelto (
  IdComprobante         INT           NOT NULL PRIMARY KEY,
  CodigoSunat           CHAR(2)       NOT NULL,
  IdComprobanteConcepto INT           NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Lineas                INT           NOT NULL,
  Cantidad              DECIMAL(18,6) NULL,
  ValorUnitario         DECIMAL(18,6) NULL,
  ValorVentaActual      DECIMAL(18,2) NOT NULL,
  ValorVentaAnterior    DECIMAL(18,2) NOT NULL,
  ValorVentaNuevo       DECIMAL(18,2) NOT NULL,
  TotalActual           DECIMAL(18,2) NOT NULL,
  TotalNuevo            DECIMAL(18,2) NOT NULL,
  TotalCalculado        DECIMAL(18,2) NOT NULL,
  TipoNota              CHAR(2)       NULL,
  Referencias           INT           NOT NULL,
  IdFactura             INT           NULL,
  MontoActual           DECIMAL(18,2) NULL,
  MontoAnterior         DECIMAL(18,2) NULL,
  MontoNuevo            DECIMAL(18,2) NULL,
  Hallazgo              VARCHAR(10)   NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_importe_resuelto
  (IdComprobante, CodigoSunat, IdComprobanteConcepto, Registro, Lineas, Cantidad, ValorUnitario, ValorVentaActual,
   ValorVentaAnterior, ValorVentaNuevo, TotalActual, TotalNuevo, TotalCalculado, TipoNota, Referencias, IdFactura,
   MontoActual, MontoAnterior, MontoNuevo, Hallazgo)
SELECT d.IdComprobante, t.CodigoSunat, cc.IdComprobanteConcepto, d.Registro,
       (SELECT COUNT(*) FROM comprobanteconceptos k WHERE k.IdComprobante = cp.IdComprobante),
       cc.Cantidad, cc.ValorUnitario, cp.ValorVenta, t.ValorVentaAnterior, t.ValorVentaNuevo, cp.Total, t.TotalNuevo,
       ROUND(t.ValorVentaNuevo + ROUND(t.ValorVentaNuevo * cp.TasaIGV / 100, 2), 2), n.CodigoTipoNota,
       (SELECT COUNT(*) FROM notacredito_referencia x WHERE x.IdComprobanteNC = cp.IdComprobante),
       (SELECT MIN(x.IdComprobanteFactura) FROM notacredito_referencia x WHERE x.IdComprobanteNC = cp.IdComprobante),
       (SELECT MIN(x.MontoAfectado) FROM notacredito_referencia x WHERE x.IdComprobanteNC = cp.IdComprobante),
       t.MontoAnterior, t.MontoNuevo, t.Hallazgo
  FROM tmp_l13_importe t
  JOIN tmp_l13_documento d ON d.CodigoSunat = t.CodigoSunat AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante
  LEFT JOIN notascredito n ON n.IdComprobanteNC = cp.IdComprobante
  LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = cp.IdComprobante AND cc.OrdenDetalle = 1;

SET @lote038_importes = (SELECT COUNT(*) FROM tmp_l13_importe);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_importes FROM tmp_l13_importe_resuelto),
  'Lote 13: un comprobante con importe por corregir no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_importe_resuelto
     WHERE IdComprobanteConcepto IS NULL OR Lineas <> 1 OR NOT (Cantidad <=> 1.000000)
        OR ValorVentaActual NOT IN (ValorVentaAnterior, ValorVentaNuevo)
        OR NOT (ValorUnitario <=> CAST(ValorVentaActual AS DECIMAL(18,6)))
        OR TotalCalculado <> TotalNuevo),
  'Lote 13: un importe por corregir no tiene el valor de venta anterior ni el nuevo en su única línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_importe_resuelto i
      LEFT JOIN comprobantespago f ON f.IdComprobante = i.IdFactura
     WHERE i.CodigoSunat = '07'
       AND (i.Referencias <> 1 OR NOT (i.TipoNota <=> '01' OR i.TipoNota <=> '02') OR i.MontoNuevo IS NULL
            OR NOT (i.MontoActual <=> i.MontoAnterior OR i.MontoActual <=> i.MontoNuevo)
            OR i.MontoNuevo <> i.TotalNuevo OR NOT (f.Total <=> i.TotalNuevo)
            OR EXISTS (SELECT 1 FROM pagosfactura pg WHERE pg.IdComprobante = i.IdFactura)
            OR EXISTS (SELECT 1 FROM regularizacionesfactura a WHERE a.IdComprobante = i.IdFactura))),
  'Lote 13: la NC por corregir no anula entera su factura o esta tiene pagos o ajustes.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_importe_resuelto i
     WHERE i.CodigoSunat = '01'
       AND (i.MontoAnterior IS NOT NULL OR i.MontoNuevo IS NOT NULL
            OR (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                 WHERE x.IdComprobanteFactura = i.IdComprobante) <> i.TotalNuevo
            OR EXISTS (SELECT 1 FROM notacredito_referencia x
                         JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                        WHERE x.IdComprobanteFactura = i.IdComprobante AND n.CodigoTipoNota NOT IN ('01', '02'))
            OR EXISTS (SELECT 1 FROM pagosfactura pg WHERE pg.IdComprobante = i.IdComprobante)
            OR EXISTS (SELECT 1 FROM regularizacionesfactura a WHERE a.IdComprobante = i.IdComprobante)
            OR EXISTS (SELECT 1 FROM detracciones d WHERE d.IdComprobante = i.IdComprobante AND d.Estado <> 'NO_APLICA'))),
  'Lote 13: la factura por corregir no queda anulada entera por sus NC o tiene pagos, ajustes o detracción.');

UPDATE tmp_l13_documento d
  JOIN tmp_l13_importe_resuelto i ON i.IdComprobante = d.IdComprobante
   SET d.Importe = 1;

DROP TEMPORARY TABLE IF EXISTS tmp_l13_nc_importe;
CREATE TEMPORARY TABLE tmp_l13_nc_importe (
  IdNC INT NOT NULL PRIMARY KEY
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_nc_importe (IdNC)
SELECT IdComprobante FROM tmp_l13_importe_resuelto WHERE CodigoSunat = '07';

-- Huella de lo que determina el saldo de cada documento (total, pagos y sus depósitos,
-- detracción, notas de crédito y ajustes; sin el importe que se corrige): al final debe ser
-- la misma.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_huella;
CREATE TEMPORARY TABLE tmp_l13_huella (
  IdComprobante INT              NOT NULL PRIMARY KEY,
  Importe       TINYINT UNSIGNED NOT NULL,
  Huella        TEXT             NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_huella (IdComprobante, Importe, Huella)
SELECT cp.IdComprobante, d.Importe,
       CONCAT_WS('|', IF(d.Importe, 'IMPORTE', cp.ValorVenta), IF(d.Importe, 'IMPORTE', cp.Total), cp.Moneda,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), dp.MontoTotalDepositado,
                                                 dp.Estado, COALESCE(dp.DepositadoPor, ''), COALESCE(dp.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco dp ON dp.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', dt.Estado, COALESCE(dt.MontoDetraccion, ''), COALESCE(dt.MontoDepositado, ''),
                                    COALESCE(dt.DepositadoPor, ''), COALESCE(dt.FechaDetraccion, ''),
                                    COALESCE(dt.PorcentajeDetraccion, ''))
                     FROM detracciones dt WHERE dt.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.IdComprobanteFactura,
                                                 IF(EXISTS (SELECT 1 FROM tmp_l13_nc_importe i WHERE i.IdNC = x.IdComprobanteNC),
                                                    'IMPORTE', x.MontoAfectado))
                                       ORDER BY x.IdComprobanteNC, x.IdComprobanteFactura)
                     FROM notacredito_referencia x
                    WHERE cp.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''))
  FROM tmp_l13_documento d
  JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante;

-- 7. Motivo de las NC (H-19): en la nota y en su primera línea, el anterior o ya el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_motivo_resuelto;
CREATE TEMPORARY TABLE tmp_l13_motivo_resuelto (
  IdNC                  INT           NOT NULL PRIMARY KEY,
  IdComprobanteConcepto INT           NULL,
  Registro              VARCHAR(100)  NOT NULL,
  MotivoActual          VARCHAR(1000) NULL,
  LineaActual           VARCHAR(2000) NULL,
  Anterior              VARCHAR(1000) NOT NULL,
  Nuevo                 VARCHAR(1000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_motivo_resuelto (IdNC, IdComprobanteConcepto, Registro, MotivoActual, LineaActual, Anterior, Nuevo)
SELECT d.IdComprobante, cc.IdComprobanteConcepto, d.Registro, n.Motivo, cc.Descripcion, t.Anterior, t.Nuevo
  FROM tmp_l13_motivo t
  JOIN tmp_l13_documento d ON d.CodigoSunat = '07' AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo
  JOIN notascredito n ON n.IdComprobanteNC = d.IdComprobante
  LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = d.IdComprobante AND cc.OrdenDetalle = 1;

SET @lote038_motivos = (SELECT COUNT(*) FROM tmp_l13_motivo);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_motivos FROM tmp_l13_motivo_resuelto),
  'Lote 13: una NC con motivo por corregir no figura entre las notas del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_motivo_resuelto
     WHERE NOT (MotivoActual = Anterior COLLATE utf8mb4_bin OR MotivoActual = Nuevo COLLATE utf8mb4_bin)
        OR NOT (LineaActual = Anterior COLLATE utf8mb4_bin OR LineaActual = Nuevo COLLATE utf8mb4_bin)),
  'Lote 13: una NC del lote no tiene el motivo anterior ni el nuevo (en la nota o en su línea).');

-- 8. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_l13_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, d.IdComprobante, CONCAT(d.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_l13_descripcion t
  JOIN tmp_l13_documento d ON d.CodigoSunat = t.CodigoSunat AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo
  JOIN comprobanteconceptos cc ON cc.IdComprobante = d.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote038_descripciones = (SELECT COUNT(*) FROM tmp_l13_descripcion);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_descripciones FROM tmp_l13_descripcion_resuelta),
  'Lote 13: alguna línea con descripción no existe o su comprobante no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 13: una línea del lote no tiene la descripción anterior ni la nueva.');

-- 9. Condición de pago: cada factura de los documentos desde el 2021-09-01 la tiene en el
--    lote; vacía o ya la nueva; la que no queda al crédito no tiene cuotas.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_l13_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT d.IdComprobante, d.Registro, cp.CondicionPago, t.Condicion
  FROM tmp_l13_condicion t
  JOIN tmp_l13_documento d ON d.CodigoSunat = '01' AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante;

SET @lote038_condiciones = (SELECT COUNT(*) FROM tmp_l13_condicion);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_condiciones FROM tmp_l13_condicion_resuelta),
  'Lote 13: alguna factura con condición de pago no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_documento d
                JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante
               WHERE d.CodigoSunat = '01' AND cp.FechaEmision >= '2021-09-01'
                 AND NOT EXISTS (SELECT 1 FROM tmp_l13_condicion_resuelta r WHERE r.IdComprobante = d.IdComprobante)),
  'Lote 13: una factura del lote desde el 2021-09-01 no tiene su condición de pago en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_condicion_resuelta WHERE Anterior IS NOT NULL AND NOT (Anterior <=> Nueva)),
  'Lote 13: una factura del lote ya tiene otra condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_condicion_resuelta c
               WHERE NOT (c.Nueva <=> 'CREDITO')
                 AND EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)),
  'Lote 13: una factura del lote que no queda al crédito tiene cuotas.');

-- 10. Cuotas (literales del PDF): de facturas que quedan al crédito, sin superar su total,
--     vencen después de la emisión; la factura no tiene ninguna o ya tiene exactamente esas.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_l13_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT d.IdComprobante, d.Registro, t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_l13_cuota t
  JOIN tmp_l13_documento d ON d.CodigoSunat = '01' AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo;

SET @lote038_cuotas = (SELECT COUNT(*) FROM tmp_l13_cuota);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_cuotas FROM tmp_l13_cuota_resuelta),
  'Lote 13: alguna factura con cuotas no figura en el lote.');

DROP TEMPORARY TABLE IF EXISTS tmp_l13_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_l13_cuota_comprobante (
  IdComprobante INT NOT NULL PRIMARY KEY,
  Cuotas        INT NOT NULL,
  Existentes    INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_cuota_comprobante (IdComprobante, Cuotas)
SELECT r.IdComprobante, COUNT(*) FROM tmp_l13_cuota_resuelta r GROUP BY r.IdComprobante;

UPDATE tmp_l13_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cuota_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM tmp_l13_condicion_resuelta c
                        WHERE c.IdComprobante = r.IdComprobante AND c.Nueva = 'CREDITO')),
  'Lote 13: una factura con cuotas no queda al crédito.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cuota_resuelta r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
     WHERE r.FechaVencimiento <= cp.FechaEmision OR r.Monto > cp.Total),
  'Lote 13: una cuota vence antes de la emisión o supera el total de su factura.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_l13_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_l13_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 13: una factura del lote ya tiene otras cuotas.');

-- 11. Observación: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_l13_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_l13_observacion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Actual        VARCHAR(1000) NULL,
  Nueva         VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_observacion_resuelta (IdComprobante, Registro, Actual, Nueva)
SELECT d.IdComprobante, d.Registro, cp.Observacion, t.Observacion
  FROM tmp_l13_observacion t
  JOIN tmp_l13_documento d ON d.CodigoSunat = t.CodigoSunat AND d.Serie = t.Serie AND d.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = d.IdComprobante;

SET @lote038_observaciones = (SELECT COUNT(*) FROM tmp_l13_observacion);

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_observaciones FROM tmp_l13_observacion_resuelta),
  'Lote 13: algún comprobante con observación no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_observacion_resuelta
               WHERE NOT (COALESCE(TRIM(Actual), '') = '' OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 13: un comprobante del lote ya tiene otra observación.');

-- ----------------------------------------------------------------------------- 1. texto de la dirección (H-12)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-12', 'contratantedirecciones', Registro, 'Direccion', Actual, Nueva
  FROM tmp_l13_direccion_texto_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('direccion', Actual), JSON_OBJECT('direccion', Nueva), 'migracion-038'
  FROM tmp_l13_direccion_texto_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_l13_direccion_texto_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Direccion = r.Nueva
 WHERE d.Direccion <> r.Nueva COLLATE utf8mb4_bin;

-- ----------------------------------------------------------------------------- 2. catálogo

INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo)
SELECT IdLineaServicio, Codigo, Nombre, 1
  FROM tmp_l13_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_l13_entregable_resuelto r
  JOIN cat_tipo_entregable e ON e.IdLineaServicio = r.IdLineaServicio AND e.Codigo = r.Codigo
   SET r.IdTipoEntregable = e.IdTipoEntregable
 WHERE r.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_entregable_resuelto WHERE IdTipoEntregable IS NULL),
  'Lote 13: no se pudo crear el tipo de entregable nuevo.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'CATALOGO', 'cat_tipo_entregable', Clave, 'Nombre', NULL, Nombre
  FROM tmp_l13_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

-- Mismo contenido que registra la API al crear un tipo de entregable.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'CREAR', 'tipo_entregable', CAST(IdTipoEntregable AS CHAR), NULL,
       JSON_OBJECT('id_linea_servicio', IdLineaServicio, 'codigo', Codigo, 'nombre', Nombre),
       'migracion-038'
  FROM tmp_l13_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_l13_comprobante_resuelto c
  JOIN tmp_l13_entregable_resuelto r ON r.Clave = c.CodigoNuevo
   SET c.IdNuevo = r.IdTipoEntregable
 WHERE c.IdNuevo IS NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto WHERE CodigoNuevo IS NOT NULL AND IdNuevo IS NULL),
  'Lote 13: un comprobante del lote quedó sin su tipo de entregable nuevo.');

-- ----------------------------------------------------------------------------- 3. importes (H-05, H-35)

-- Primero el monto que anula la NC (el trigger revalida que no supere el total de la factura),
-- luego el valor de venta (el IGV y el total son columnas calculadas) y la línea.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', Hallazgo, 'notacredito_referencia', Registro, 'MontoAfectado',
       CAST(MontoActual AS CHAR), CAST(MontoNuevo AS CHAR)
  FROM tmp_l13_importe_resuelto
 WHERE CodigoSunat = '07' AND MontoActual <> MontoNuevo
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', Hallazgo, 'comprobantespago', Registro, 'ValorVenta',
       CAST(ValorVentaActual AS CHAR), CAST(ValorVentaNuevo AS CHAR)
  FROM tmp_l13_importe_resuelto
 WHERE ValorVentaActual <> ValorVentaNuevo
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', Hallazgo, 'comprobanteconceptos', CONCAT(Registro, ' #1'), 'ValorUnitario',
       CAST(ValorUnitario AS CHAR), CAST(CAST(ValorVentaNuevo AS DECIMAL(18,6)) AS CHAR)
  FROM tmp_l13_importe_resuelto
 WHERE ValorVentaActual <> ValorVentaNuevo
 ORDER BY IdComprobante;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_MERGE_PRESERVE(
         JSON_OBJECT('valor_venta', CAST(ValorVentaActual AS CHAR), 'total', CAST(TotalActual AS CHAR)),
         IF(CodigoSunat = '07',
            JSON_OBJECT('facturas', JSON_ARRAY(JSON_OBJECT('id_factura', IdFactura,
                                                           'monto_afectado', CAST(MontoActual AS CHAR)))),
            JSON_OBJECT()),
         JSON_OBJECT('linea', 1, 'valor_unitario', CAST(ValorUnitario AS CHAR))),
       JSON_MERGE_PRESERVE(
         JSON_OBJECT('valor_venta', CAST(ValorVentaNuevo AS CHAR), 'total', CAST(TotalNuevo AS CHAR)),
         IF(CodigoSunat = '07',
            JSON_OBJECT('facturas', JSON_ARRAY(JSON_OBJECT('id_factura', IdFactura,
                                                           'monto_afectado', CAST(MontoNuevo AS CHAR)))),
            JSON_OBJECT()),
         JSON_OBJECT('linea', 1, 'valor_unitario', CAST(CAST(ValorVentaNuevo AS DECIMAL(18,6)) AS CHAR))),
       'migracion-038'
  FROM tmp_l13_importe_resuelto
 WHERE ValorVentaActual <> ValorVentaNuevo OR NOT (MontoActual <=> MontoNuevo)
 ORDER BY IdComprobante;

UPDATE notacredito_referencia x
  JOIN tmp_l13_importe_resuelto i ON i.IdComprobante = x.IdComprobanteNC AND i.IdFactura = x.IdComprobanteFactura
   SET x.MontoAfectado = i.MontoNuevo
 WHERE i.CodigoSunat = '07' AND x.MontoAfectado <> i.MontoNuevo;

UPDATE comprobantespago cp
  JOIN tmp_l13_importe_resuelto i ON i.IdComprobante = cp.IdComprobante
   SET cp.ValorVenta = i.ValorVentaNuevo
 WHERE cp.ValorVenta <> i.ValorVentaNuevo;

UPDATE comprobanteconceptos cc
  JOIN tmp_l13_importe_resuelto i ON i.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.ValorUnitario = i.ValorVentaNuevo
 WHERE cc.ValorUnitario <> i.ValorVentaNuevo;

-- ----------------------------------------------------------------------------- 4. proyectos: nombre, línea y ámbito (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_l13_auditoria;
CREATE TEMPORARY TABLE tmp_l13_auditoria (
  IdProyecto         INT               NOT NULL PRIMARY KEY,
  Caso               TINYINT UNSIGNED  NOT NULL,
  NombreAntes        VARCHAR(5000)     NOT NULL,
  NombreDespues      VARCHAR(5000)     NULL,
  LineaAntes         SMALLINT UNSIGNED NULL,
  LineaDespues       SMALLINT UNSIGNED NULL,
  UbicacionesAntes   VARCHAR(1000)     NOT NULL,
  UbicacionesDespues VARCHAR(1000)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_auditoria (IdProyecto, Caso, NombreAntes, LineaAntes, UbicacionesAntes)
SELECT p.IdProyecto, r.Caso, p.Nombre, p.IdLineaServicio,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE r.FusionarEn IS NULL;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE r.FusionarEn IS NULL AND p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY r.Caso;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'IdLineaServicio', r.LineaAnterior, r.Linea
  FROM proyectos p
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE r.FusionarEn IS NULL AND NOT (p.IdLineaServicio <=> r.IdLineaServicio)
 ORDER BY r.Caso;

UPDATE proyectos p
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial,
       p.IdLineaServicio = r.IdLineaServicio
 WHERE r.FusionarEn IS NULL
   AND (p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin OR NOT (p.IdLineaServicio <=> r.IdLineaServicio));

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_l13_ubicacion u
  JOIN tmp_l13_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.IdProyecto IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_l13_ubicacion u
  JOIN tmp_l13_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.IdProyecto IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

UPDATE tmp_l13_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.LineaDespues = p.IdLineaServicio,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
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
       'migracion-038'
  FROM tmp_l13_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR NOT (LineaAntes <=> LineaDespues)
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY Caso;

-- ----------------------------------------------------------------------------- 5. proyectos nuevos (H-13)

INSERT INTO proyectos (Nombre, IdLineaServicio)
SELECT r.NombreOficial, r.IdLineaServicio FROM tmp_l13_proyecto_resuelto r WHERE r.Crear = 1 ORDER BY r.Caso;

UPDATE tmp_l13_proyecto_resuelto r
  JOIN proyectos p ON p.Nombre = r.NombreOficial COLLATE utf8mb4_bin
   SET r.IdProyecto = p.IdProyecto
 WHERE r.Crear = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto WHERE Crear = 1 AND IdProyecto IS NULL),
  'Lote 13: no se pudo crear un proyecto nuevo.');

UPDATE tmp_l13_caso k
  JOIN tmp_l13_proyecto_resuelto r ON r.Caso = k.Caso
   SET k.IdProyecto = r.IdProyecto
 WHERE r.Crear = 1;

UPDATE tmp_l13_comprobante_resuelto c
  JOIN tmp_l13_caso k ON k.Caso = c.Caso
   SET c.ProyectoFinal = k.IdProyecto
 WHERE c.ProyectoFinal IS NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_comprobante_resuelto WHERE ProyectoFinal IS NULL),
  'Lote 13: un comprobante del lote quedó sin el proyecto de su caso.');

-- Cada proyecto nuevo queda vinculado a los clientes de sus comprobantes.
INSERT INTO proyectoxcontratante (IdProyecto, IdContratante)
SELECT DISTINCT c.ProyectoFinal, c.ClienteEsperado
  FROM tmp_l13_comprobante_resuelto c
  JOIN tmp_l13_proyecto_resuelto r ON r.Caso = c.Caso
 WHERE r.Crear = 1
 ORDER BY c.ProyectoFinal, c.ClienteEsperado;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectos', CONCAT('proyecto ', r.IdProyecto), 'Nombre', NULL, r.NombreOficial
  FROM tmp_l13_proyecto_resuelto r WHERE r.Crear = 1 ORDER BY r.Caso;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectos', CONCAT('proyecto ', r.IdProyecto), 'IdLineaServicio', NULL, r.Linea
  FROM tmp_l13_proyecto_resuelto r WHERE r.Crear = 1 ORDER BY r.Caso;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante', NULL,
       CAST(x.IdContratante AS CHAR)
  FROM proyectoxcontratante x
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
 WHERE r.Crear = 1
 ORDER BY r.Caso, x.IdContratante;

-- Mismo contenido que registra la API al crear un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'CREAR', 'proyecto', CAST(r.IdProyecto AS CHAR), NULL,
       JSON_OBJECT(
         'nombre', r.NombreOficial,
         'id_linea_servicio', r.IdLineaServicio,
         'clientes', (SELECT CAST(CONCAT('[', GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante), ']') AS JSON)
                        FROM proyectoxcontratante x WHERE x.IdProyecto = r.IdProyecto),
         'ubicaciones', JSON_ARRAY()),
       'migracion-038'
  FROM tmp_l13_proyecto_resuelto r WHERE r.Crear = 1 ORDER BY r.Caso;

-- ----------------------------------------------------------------------------- 6. vínculos nuevos (H-13)

-- El cliente de cada comprobante queda vinculado al proyecto al que pasa (la clave foránea
-- del comprobante lo exige).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_vinculo;
CREATE TEMPORARY TABLE tmp_l13_vinculo (
  IdProyecto    INT NOT NULL,
  IdContratante INT NOT NULL,
  PRIMARY KEY (IdProyecto, IdContratante)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_vinculo (IdProyecto, IdContratante)
SELECT DISTINCT c.ProyectoFinal, c.ClienteEsperado
  FROM tmp_l13_comprobante_resuelto c
 WHERE NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
                    WHERE x.IdProyecto = c.ProyectoFinal AND x.IdContratante = c.ClienteEsperado);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', IdProyecto), 'IdContratante', NULL,
       CAST(IdContratante AS CHAR)
  FROM tmp_l13_vinculo
 ORDER BY IdProyecto, IdContratante;

-- Mismo contenido que registra la API al vincular un cliente a un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ASOCIAR', 'proyecto', CAST(IdProyecto AS CHAR),
       NULL, JSON_OBJECT('id_cliente', IdContratante), 'migracion-038'
  FROM tmp_l13_vinculo
 ORDER BY IdProyecto, IdContratante;

INSERT INTO proyectoxcontratante (IdProyecto, IdContratante)
SELECT IdProyecto, IdContratante FROM tmp_l13_vinculo ORDER BY IdProyecto, IdContratante;

-- ----------------------------------------------------------------------------- 7. comprobantes que cambian de proyecto (H-13)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(IdProyecto AS CHAR), CAST(ProyectoFinal AS CHAR)
  FROM tmp_l13_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoFinal)
 ORDER BY IdComprobante;

-- Mismo formato que la API (corregir el proyecto de un comprobante).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_proyecto', IdProyecto), JSON_OBJECT('id_proyecto', ProyectoFinal), 'migracion-038'
  FROM tmp_l13_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoFinal)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l13_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoFinal
 WHERE NOT (cp.IdProyecto <=> c.ProyectoFinal);

-- ----------------------------------------------------------------------------- 8. fusión de proyectos (H-13)

-- El proyecto fusionado queda vacío y se elimina, con su único cliente y sus filas heredadas
-- de objetos de estudio (completas en la bitácora, para poder reponerlas).
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp
                JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = cp.IdProyecto AND r.FusionarEn IS NOT NULL),
  'Lote 13: el proyecto fusionado aún tiene comprobantes.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'bkproyectoxobjetoestudio', CONCAT('proyecto ', IdProyecto, ' objeto ', IdObjetoEstudio),
       'fila', CONCAT('IdProyectoxObjectoEstudio=', IdFila, '; IdObjetoEstudio=', IdObjetoEstudio,
                      '; Estado=', COALESCE(Estado, 'NULL')),
       NULL
  FROM tmp_l13_objeto_resuelto
 ORDER BY IdProyecto, IdObjetoEstudio;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto AND r.FusionarEn IS NOT NULL
 ORDER BY x.IdProyecto, x.IdContratante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectos', CONCAT('proyecto ', r.IdProyecto), 'Nombre', r.NombreActual, NULL
  FROM tmp_l13_proyecto_resuelto r
 WHERE r.FusionarEn IS NOT NULL AND r.IdProyecto IS NOT NULL
 ORDER BY r.IdProyecto;

-- Mismo contenido que registra la API al eliminar un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ELIMINAR', 'proyecto', CAST(r.IdProyecto AS CHAR),
       JSON_OBJECT('nombre', r.NombreActual, 'id_linea_servicio', r.LineaActual,
                   'clientes', JSON_ARRAY(r.IdContratante), 'ubicaciones', JSON_ARRAY()),
       NULL, 'migracion-038'
  FROM tmp_l13_proyecto_resuelto r
 WHERE r.FusionarEn IS NOT NULL AND r.IdProyecto IS NOT NULL
 ORDER BY r.IdProyecto;

DELETE o FROM bkproyectoxobjetoestudio o
  JOIN tmp_l13_objeto_resuelto r ON r.IdFila = o.IdProyectoxObjectoEstudio;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto AND r.FusionarEn IS NOT NULL;

DELETE p FROM proyectos p
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto AND r.FusionarEn IS NOT NULL;

-- ----------------------------------------------------------------------------- 9. vínculos por quitar (H-13)

-- El cliente que ya no tiene comprobantes en un proyecto del lote deja de estar vinculado a
-- él (antes del lote todo cliente vinculado tenía comprobantes en su proyecto).
DROP TEMPORARY TABLE IF EXISTS tmp_l13_desvincular;
CREATE TEMPORARY TABLE tmp_l13_desvincular (
  IdProyecto    INT NOT NULL,
  IdContratante INT NOT NULL,
  PRIMARY KEY (IdProyecto, IdContratante)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_desvincular (IdProyecto, IdContratante)
SELECT x.IdProyecto, x.IdContratante
  FROM proyectoxcontratante x
  JOIN tmp_l13_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto AND r.FusionarEn IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM comprobantespago cp
                    WHERE cp.IdProyecto = x.IdProyecto AND cp.IdContratante = x.IdContratante);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', IdProyecto), 'IdContratante',
       CAST(IdContratante AS CHAR), NULL
  FROM tmp_l13_desvincular
 ORDER BY IdProyecto, IdContratante;

-- Mismo contenido que registra la API al desvincular un cliente de un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'DESASOCIAR', 'proyecto', CAST(IdProyecto AS CHAR),
       JSON_OBJECT('id_cliente', IdContratante), NULL, 'migracion-038'
  FROM tmp_l13_desvincular
 ORDER BY IdProyecto, IdContratante;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_l13_desvincular d ON d.IdProyecto = x.IdProyecto AND d.IdContratante = x.IdContratante;

-- ----------------------------------------------------------------------------- 10. entregables (catálogo)

DROP TEMPORARY TABLE IF EXISTS tmp_l13_linea;
CREATE TEMPORARY TABLE tmp_l13_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l13_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdAnterior, c.IdNuevo, c.CodigoAnterior, c.CodigoNuevo
  FROM tmp_l13_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdAnterior
 WHERE c.IdAnterior <> c.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_l13_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-038'
  FROM tmp_l13_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_l13_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 11. motivo de las NC (H-19)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-19', 'notascredito', Registro, 'Motivo', MotivoActual, Nuevo
  FROM tmp_l13_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-19', 'comprobanteconceptos', CONCAT(Registro, ' #1'), 'Descripcion', LineaActual, Nuevo
  FROM tmp_l13_motivo_resuelto
 WHERE NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdNC AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', MotivoActual), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', LineaActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', Nuevo), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', Nuevo), JSON_OBJECT())),
       'migracion-038'
  FROM tmp_l13_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin) OR NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

UPDATE notascredito n
  JOIN tmp_l13_motivo_resuelto r ON r.IdNC = n.IdComprobanteNC
   SET n.Motivo = r.Nuevo
 WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin);

UPDATE comprobanteconceptos cc
  JOIN tmp_l13_motivo_resuelto r ON r.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = r.Nuevo
 WHERE NOT (cc.Descripcion = r.Nuevo COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 12. descripciones (H-29)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_l13_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-038'
  FROM tmp_l13_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_l13_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 13. condición y cuotas (H-18)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_l13_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-038'
  FROM tmp_l13_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l13_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_l13_cuota_resuelta r
  JOIN tmp_l13_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-038'
  FROM tmp_l13_cuota_resuelta r
  JOIN tmp_l13_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_l13_cuota_resuelta r
  JOIN tmp_l13_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 14. observación (H-31)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'H-31', 'comprobantespago', Registro, 'Observacion', Actual, Nueva
  FROM tmp_l13_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_038', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Actual), JSON_OBJECT('observacion', Nueva), 'migracion-038'
  FROM tmp_l13_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l13_observacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.Observacion = r.Nueva
 WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 15. revisión contra el PDF

-- El comprobante del lote que no tiene nada que corregir (ni él ni el nombre, la línea o el
-- ámbito de su proyecto) queda en la bitácora como revisado contra su PDF, sin valores.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '038', 'REVISION', 'comprobantespago', c.Registro, 'HipervinculoComprobante', NULL, NULL
  FROM tmp_l13_comprobante_resuelto c
 WHERE NOT EXISTS (SELECT 1 FROM sis_correccion_historica b
                    WHERE b.Migracion = '038'
                      AND (b.Registro = c.Registro OR b.Registro LIKE CONCAT(c.Registro, ' %')
                           OR (b.Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
                               AND b.Registro = CONCAT('proyecto ', c.ProyectoFinal))))
 ORDER BY c.IdComprobante;

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_direccion_texto_resuelta r
                JOIN contratantedirecciones d ON d.IdDireccion = r.IdDireccion
               WHERE NOT (d.Direccion = r.Nueva COLLATE utf8mb4_bin) OR d.Activa <> 1 OR d.EsPrincipal <> 1),
  'Lote 13: una dirección no quedó con el texto de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_entregable_resuelto r
                LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = r.IdTipoEntregable
               WHERE NOT (e.IdLineaServicio <=> r.IdLineaServicio) OR NOT (e.Codigo <=> r.Codigo)
                  OR NOT (e.Nombre <=> r.Nombre COLLATE utf8mb4_bin) OR NOT (e.Activo <=> 1)),
  'Lote 13: el tipo de entregable nuevo no quedó en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_importe_resuelto i
                JOIN comprobantespago cp ON cp.IdComprobante = i.IdComprobante
                LEFT JOIN comprobanteconceptos cc ON cc.IdComprobanteConcepto = i.IdComprobanteConcepto
               WHERE cp.ValorVenta <> i.ValorVentaNuevo OR cp.Total <> i.TotalNuevo
                  OR NOT (cc.ValorUnitario <=> CAST(i.ValorVentaNuevo AS DECIMAL(18,6)))
                  OR (i.CodigoSunat = '07'
                      AND NOT ((SELECT x.MontoAfectado FROM notacredito_referencia x
                                 WHERE x.IdComprobanteNC = i.IdComprobante AND x.IdComprobanteFactura = i.IdFactura)
                               <=> i.MontoNuevo))),
  'Lote 13: un comprobante no quedó con el importe de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto r
                LEFT JOIN proyectos p ON p.IdProyecto = r.IdProyecto
               WHERE r.FusionarEn IS NULL
                 AND (NOT (p.Nombre <=> r.NombreOficial COLLATE utf8mb4_bin)
                      OR NOT (p.IdLineaServicio <=> r.IdLineaServicio))),
  'Lote 13: un proyecto no quedó con su nombre o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto r
               WHERE r.FusionarEn IS NULL
                 AND NOT ((SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                             FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                 FROM tmp_l13_ubicacion u WHERE u.Caso = r.Caso))),
  'Lote 13: un proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto r
               WHERE r.FusionarEn IS NULL
                 AND NOT ((SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
                             FROM proyectoxcontratante x WHERE x.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(DISTINCT cp.IdContratante ORDER BY cp.IdContratante)
                                 FROM comprobantespago cp WHERE cp.IdProyecto = r.IdProyecto))),
  'Lote 13: un proyecto del lote no quedó vinculado justo a los clientes de sus comprobantes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_proyecto_resuelto r
                JOIN proyectos p ON p.IdProyecto = r.IdProyecto
               WHERE r.FusionarEn IS NOT NULL),
  'Lote 13: el proyecto fusionado no se eliminó.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_objeto_resuelto r
                JOIN bkproyectoxobjetoestudio o ON o.IdProyectoxObjectoEstudio = r.IdFila),
  'Lote 13: las filas heredadas del proyecto fusionado no se borraron.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_l13_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> c.ClienteEsperado OR NOT (cp.IdProyecto <=> c.ProyectoFinal)
                  OR cp.IdContratoProyecto IS NOT NULL),
  'Lote 13: un comprobante no quedó con su cliente y el proyecto de su caso.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_l13_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdNuevo)),
  'Lote 13: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_motivo_resuelto r
                JOIN notascredito n ON n.IdComprobanteNC = r.IdNC
                LEFT JOIN comprobanteconceptos cc ON cc.IdComprobanteConcepto = r.IdComprobanteConcepto
               WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin) OR NOT (cc.Descripcion <=> r.Nuevo COLLATE utf8mb4_bin)),
  'Lote 13: una NC no quedó con el motivo de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN tmp_l13_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 13: una línea no quedó con la descripción de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_condicion_resuelta c JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 13: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cuota_comprobante k
     WHERE k.Cuotas <> (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante)),
  'Lote 13: una factura no quedó con el número de cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cuota_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                        WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                          AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 13: una factura no quedó con las cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l13_observacion_resuelta r JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 13: un comprobante no quedó con la observación de su PDF.');

-- Cada comprobante del lote queda en la bitácora: corregido, en un proyecto corregido o
-- revisado contra su PDF.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM sis_correccion_historica b
                        WHERE b.Migracion = '038'
                          AND (b.Registro = c.Registro OR b.Registro LIKE CONCAT(c.Registro, ' %')
                               OR (b.Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
                                   AND b.Registro = CONCAT('proyecto ', c.ProyectoFinal))))),
  'Lote 13: un comprobante del lote no quedó en la bitácora (corregido o revisado).');

-- Lo que determina el saldo de cada documento no cambió (salvo el importe corregido); el
-- facturado neto de cada proyecto es el de sus documentos, y el de cada cliente es el nuevo.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_huella h
      JOIN comprobantespago cp ON cp.IdComprobante = h.IdComprobante
     WHERE NOT (h.Huella <=>
       CONCAT_WS('|', IF(h.Importe, 'IMPORTE', cp.ValorVenta), IF(h.Importe, 'IMPORTE', cp.Total), cp.Moneda,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), dp.MontoTotalDepositado,
                                                 dp.Estado, COALESCE(dp.DepositadoPor, ''), COALESCE(dp.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco dp ON dp.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', dt.Estado, COALESCE(dt.MontoDetraccion, ''), COALESCE(dt.MontoDepositado, ''),
                                    COALESCE(dt.DepositadoPor, ''), COALESCE(dt.FechaDetraccion, ''),
                                    COALESCE(dt.PorcentajeDetraccion, ''))
                     FROM detracciones dt WHERE dt.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.IdComprobanteFactura,
                                                 IF(EXISTS (SELECT 1 FROM tmp_l13_nc_importe i WHERE i.IdNC = x.IdComprobanteNC),
                                                    'IMPORTE', x.MontoAfectado))
                                       ORDER BY x.IdComprobanteNC, x.IdComprobanteFactura)
                     FROM notacredito_referencia x
                    WHERE cp.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), '')))),
  'Lote 13: cambió un pago, un depósito, la detracción, una NC o un ajuste de un comprobante.');

CALL sis_exigir(
  NOT @lote038_aplica OR (SELECT COUNT(*) = @lote038_comprobantes + @lote038_otros FROM tmp_l13_huella),
  'Lote 13: falta la huella de saldo de algún documento del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_proyecto_resuelto r
     WHERE r.FusionarEn IS NULL
       AND NOT (r.Neto <=> (SELECT COALESCE(SUM(cp.Total), 0)
                              FROM comprobantespago cp
                              JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                             WHERE cp.IdProyecto = r.IdProyecto)
                         - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                              FROM notacredito_referencia x
                              JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                             WHERE f.IdProyecto = r.IdProyecto))),
  'Lote 13: el facturado neto de un proyecto no es el de sus documentos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l13_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.NetoNuevo <> (SELECT COALESCE(SUM(cp.Total), 0)
                             FROM comprobantespago cp
                             JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                            WHERE cp.IdContratante = k.IdContratante)
                        - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                             FROM notacredito_referencia x
                             JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                            WHERE f.IdContratante = k.IdContratante)),
  'Lote 13: el facturado neto de un cliente no quedó en el de sus PDF.');

DROP TEMPORARY TABLE tmp_l13_linea;
DROP TEMPORARY TABLE tmp_l13_desvincular;
DROP TEMPORARY TABLE tmp_l13_vinculo;
DROP TEMPORARY TABLE tmp_l13_auditoria;
DROP TEMPORARY TABLE tmp_l13_observacion_resuelta;
DROP TEMPORARY TABLE tmp_l13_cuota_comprobante;
DROP TEMPORARY TABLE tmp_l13_cuota_resuelta;
DROP TEMPORARY TABLE tmp_l13_condicion_resuelta;
DROP TEMPORARY TABLE tmp_l13_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_l13_motivo_resuelto;
DROP TEMPORARY TABLE tmp_l13_huella;
DROP TEMPORARY TABLE tmp_l13_nc_importe;
DROP TEMPORARY TABLE tmp_l13_importe_resuelto;
DROP TEMPORARY TABLE tmp_l13_documento_copia;
DROP TEMPORARY TABLE tmp_l13_documento;
DROP TEMPORARY TABLE tmp_l13_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_l13_caso;
DROP TEMPORARY TABLE tmp_l13_objeto_resuelto;
DROP TEMPORARY TABLE tmp_l13_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_l13_entregable_resuelto;
DROP TEMPORARY TABLE tmp_l13_direccion_texto_resuelta;
DROP TEMPORARY TABLE tmp_l13_observacion;
DROP TEMPORARY TABLE tmp_l13_cuota;
DROP TEMPORARY TABLE tmp_l13_condicion;
DROP TEMPORARY TABLE tmp_l13_descripcion;
DROP TEMPORARY TABLE tmp_l13_motivo;
DROP TEMPORARY TABLE tmp_l13_importe;
DROP TEMPORARY TABLE tmp_l13_otro;
DROP TEMPORARY TABLE tmp_l13_comprobante;
DROP TEMPORARY TABLE tmp_l13_objeto;
DROP TEMPORARY TABLE tmp_l13_ubicacion;
DROP TEMPORARY TABLE tmp_l13_proyecto;
DROP TEMPORARY TABLE tmp_l13_entregable;
DROP TEMPORARY TABLE tmp_l13_direccion_texto;
DROP TEMPORARY TABLE tmp_l13_cliente;

COMMIT;
