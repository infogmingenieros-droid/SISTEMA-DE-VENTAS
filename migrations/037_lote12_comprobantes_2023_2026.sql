-- =============================================================================
-- 037_lote12_comprobantes_2023_2026.sql
--
-- Objetivo : lote 12, los 57 comprobantes de 2023 a 2026 que no estaban en ningún lote, de 8
--            clientes: INGENIERIA SONDEOS Y EXPLORACIONES (ISE), CONSORCIO VIAL LA LIBERTAD
--            (CVLL), ZANELLI CONSULTORES, CONSORCIO VIAL ENVIRONMENTAL (CVE), LIZANA AGUILAR,
--            TECNICA Y PROYECTOS (TYPSA), CONSORCIO VIAL SSM (CVSSM) y CONSORCIO VIAL OVENTENI.
--            Con los datos que Eleazar verificó el 2026-12-11 en sus 57 PDF de SUNAT.
--            Diagnóstico previo: docs/db/verificacion_lote12.sql (solo lectura).
--
--   1. Razón social (H-33): ISE y OVENTENI quedan con la del padrón de SUNAT.
--   2. Direcciones (H-12): la principal de ZANELLI con guiones («LIMA-LIMA-SAN ISIDRO») y la
--      principal de CVLL con «URB. MUNICIPAL».
--   3. Catálogo: tipo de entregable nuevo de PAC «Levantamiento topográfico».
--   4. Proyectos (H-13): 12 proyectos conservan su ID y pasan a su nombre oficial, con su
--      ámbito (ubigeo del INEI). El proyecto «MATARA SOCIOAMBIENTAL» se fusiona en el de
--      Tambillo (la misma obra AY-125, CUI 265375): E001-300 y E001-301 pasan a ese proyecto y
--      el vacío se elimina. CVLL deja el proyecto de Corral Quemado, que queda solo de CVSSM.
--      No se crean contratos: no hay contratos firmados en la carpeta.
--   5. H-32: E001-313 es de CVSSM (su PDF): pasa del cliente CVLL a CVSSM, con la dirección de
--      CVSSM (mismo texto). La de CVLL, que solo usaba esa factura, se desactiva sin borrarse.
--      Sus dos depósitos solo pagan esa factura: pasan con ella, sin cambiar.
--   6. Entregables (catálogo): 15 líneas quedan con el de su PDF (Servicio PAC, Componente
--      socioambiental, Levantamiento topográfico y EVAP).
--   7. H-30: E001-311 se emitió el 12/03/2026, no el 13/03/2026.
--   8. H-03: E001-285 (S/ 590.00) pasa a 0101 (venta interna): su PDF no tiene leyenda de
--      detracción. Su detracción sigue pendiente (se revisa en el lote 14).
--   9. H-19 y H-29: motivo literal de 5 NC (en la nota y en su línea) y descripción literal de
--      31 facturas, tal como se emitieron (con las erratas de los PDF).
--  10. H-18 y H-31: condición de pago de las 44 facturas (6 al crédito, con la cuota de su PDF,
--      y 38 al contado), la cuota de la NC E001-75 (tipo 13, reprogramación de E001-299) y 15
--      observaciones literales.
--   Sin cambios: los montos (E001-320 y la NC E001-67 difieren del PDF en un céntimo y quedan
--   para el lote 15), los pagos, los depósitos, las detracciones, las NC, los ajustes, los
--   saldos y ningún ID de cliente, proyecto (salvo el fusionado), comprobante ni depósito.
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 8 o ninguno) y su facturado neto
-- (el anterior o el nuevo); la razón social y las direcciones con su texto anterior (o el
-- nuevo); el tipo de entregable nuevo; cada proyecto por su cliente y su nombre (actual u
-- oficial), su línea, sus clientes, sin otra ubicación ni contratos; el proyecto por fusionar
-- (o que ya no exista); que los clientes y los proyectos solo tengan los comprobantes del lote,
-- con su cliente, su proyecto y su entregable; la factura por reasignar, sus depósitos y sus
-- direcciones; el vínculo por quitar y la dirección por desactivar; la fecha, el tipo de
-- operación, los motivos, las descripciones, la condición, las cuotas y las observaciones con
-- su valor anterior (o el nuevo). Si algo no coincide, se detiene sin cambios. Sin los
-- clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_037», visible en la página de Auditoría).
-- Fecha    : 2026-12-11
-- Reversión: según la bitácora (Migracion = '037'): restaurar las razones sociales, las
--            direcciones, los nombres, la fecha, el tipo de operación, los motivos, las
--            descripciones, la condición, las observaciones y los entregables; borrar las
--            cuotas y las ubicaciones; volver E001-313 a CVLL con su dirección (reactivándola)
--            y vincular CVLL al proyecto de Corral Quemado; crear de nuevo el proyecto fusionado
--            (con ISE) y volver a él E001-300 y E001-301; borrar el tipo de entregable nuevo.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- Los 8 clientes y su facturado neto (antes y después de reasignar E001-313).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_cliente;
CREATE TEMPORARY TABLE tmp_l12_cliente (
  Clave         VARCHAR(20)   NOT NULL PRIMARY KEY,
  Ruc           CHAR(11)      NOT NULL,
  IdContratante INT           NULL,
  NetoAnterior  DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente antes del lote',
  NetoNuevo     DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente después del lote',
  UNIQUE KEY uq_tmp_l12_cliente_ruc (Ruc)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_cliente (Clave, Ruc, NetoAnterior, NetoNuevo) VALUES
  ('ISE', '20521694450', 342737.43, 342737.43),
  ('CVLL', '20613596721', 252750.92, 242860.16),
  ('ZANELLI', '20608898019', 116784.60, 116784.60),
  ('CVE', '20611950161', 9735.00, 9735.00),
  ('LIZANA', '10105011399', 8450.01, 8450.01),
  ('TYPSA', '20503028655', 5900.00, 5900.00),
  ('CVSSM', '20613101226', 19781.52, 29672.28),
  ('OVENTENI', '20612049069', 18004.44, 18004.44);

-- H-33: razón social del padrón de SUNAT (las demás coinciden: «S.A» sin punto es literal).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_razon_social;
CREATE TEMPORARY TABLE tmp_l12_razon_social (
  Cliente  VARCHAR(20)  NOT NULL PRIMARY KEY,
  Anterior VARCHAR(200) NOT NULL,
  Nueva    VARCHAR(200) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_razon_social (Cliente, Anterior, Nueva) VALUES
  ('ISE', 'INGENIERIA SONDEOS Y EXPLORACIONES', 'INGENIERIA SONDEOS Y EXPLORACIONES DEL PERU S.A.C. - INGESONDEX PERU S.A.C.'),
  ('OVENTENI', 'CONS. VIAL OVENTENI', 'CONSORCIO VIAL OVENTENI');

-- H-12: texto de la dirección principal según la «Dirección del Cliente» del PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_direccion_texto;
CREATE TEMPORARY TABLE tmp_l12_direccion_texto (
  Cliente  VARCHAR(20)  NOT NULL PRIMARY KEY,
  Anterior VARCHAR(300) NOT NULL,
  Nueva    VARCHAR(300) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_direccion_texto (Cliente, Anterior, Nueva) VALUES
  ('ZANELLI', 'CAL. FLORA TRISTÁN 486 LIMA LIMA SAN ISIDRO', 'CAL. FLORA TRISTÁN 486 LIMA-LIMA-SAN ISIDRO'),
  ('CVLL', 'AV. RICARDO PALMA 341 URB.MUNICIPAL DPTO. 1401 LIMA-LIMA-MIRAFLORES', 'AV. RICARDO PALMA 341 URB. MUNICIPAL DPTO. 1401 LIMA-LIMA-MIRAFLORES');

-- Tipo de entregable nuevo del catálogo (se crea si no existe).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_entregable;
CREATE TEMPORARY TABLE tmp_l12_entregable (
  Linea  VARCHAR(20)  NOT NULL,
  Codigo VARCHAR(30)  NOT NULL,
  Nombre VARCHAR(150) NOT NULL,
  PRIMARY KEY (Linea, Codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_entregable (Linea, Codigo, Nombre) VALUES
  ('PAC', 'LEVANTAMIENTO_TOPOGRAFICO', 'Levantamiento topográfico');

-- Un proyecto por caso, por su cliente y su nombre actual (o, si ya se aplicó, el oficial).
-- El neto es el facturado neto esperado de sus documentos al final del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_proyecto;
CREATE TEMPORARY TABLE tmp_l12_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Cliente       VARCHAR(20)      NOT NULL,
  NombreActual  VARCHAR(500)     NOT NULL,
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL COMMENT 'No cambia: se verifica',
  Neto          DECIMAL(18,2)    NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_proyecto (Caso, Cliente, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'ISE', 'TAMBILLO - AYACUCHO', 'Estudio Definitivo: Mejoramiento del Servicio de Transitabilidad Vial Urbana Ruta AY-125 Tambillo - Tambochuco - Matará - Emp. PE-3S (Dv. Ocros) (CUI 265375)', 'PAC', 327240.02),
  (2, 'ISE', 'PICHARI - AYACUCHO', 'Estudio de Impacto Ambiental Semidetallado - Puente Pichari (Componente Biológico)', 'AMBIENTAL', 15497.41),
  (3, 'ISE', 'SANEAMIENTO TÉCNICO-LEGAL PACOBAMBA', 'Estudio Definitivo: Mejoramiento del Camino Vecinal Pacobamba - Huironay - Ccercabamba - Abra Cusqueña (Afectaciones Prediales)', 'PAC', 0.00),
  (4, 'CVLL', 'PTE. PALLAR - CHAGUAL', 'Estudio Definitivo: Mejoramiento de la Carretera Emp. Acceso Nuevo Puente Pallar - Puente Chagual', 'PAC', 242860.16),
  (5, 'ZANELLI', 'CORREDOR VIAL N°42 - TACNA', 'Gestión, Mejoramiento y Conservación del Corredor Vial N.º 42 (Sama, Tacna)', 'SOCIAL', 4720.00),
  (6, 'ZANELLI', 'EVAP AV. UNIVERSITARIA (NORTE)', 'Ampliación del Servicio de Movilidad Urbana Av. Universitaria - Av. Metropolitana - Av. José Granda (CUI 2619225)', 'AMBIENTAL', 111474.60),
  (7, 'ZANELLI', 'LINEA 1 METRO LIMA', 'Mejoramiento del Servicio de Movilidad Urbana: Interconexión Estación Central Metropolitano y Estación Miguel Grau - Línea 1 del Metro de Lima', 'SOCIAL', 590.00),
  (8, 'CVE', 'CHACHAPOYAS - RODRÍGUEZ DE MENDOZA', 'Estudio Definitivo: Mejoramiento de la Ruta Nacional PE-8B, Tramo Chachapoyas - Rodríguez de Mendoza', 'PAC', 9735.00),
  (9, 'CVSSM', 'CORRAL QUEMADO', 'Estudio de Preinversión: Mejoramiento de Transitabilidad Vial Interurbana Emp. PE-5N Corral Quemado - Emp. PE-08B Pte. Utcubamba', 'PAC', 29672.28),
  (10, 'OVENTENI', 'PTO. OCOPA', 'Estudio Definitivo: Mejoramiento de la Carretera Puerto Ocopa - Atalaya, Tramo Puerto Ocopa - Dv. Pto. Prado - Dv. Oventeni', 'PAC', 18004.44),
  (11, 'TYPSA', 'PERMISOLOGIA', 'Autorización y Permiso para Investigaciones Geotécnicas ante la ANA (OP SE3147-OP-001-D01)', 'AMBIENTAL', 5900.00),
  (12, 'LIZANA', 'LEVANTAMIENTO DE OBSERVACIONES OEFA', 'Elaboración y Presentación del Levantamiento de Observaciones planteadas por el OEFA', 'AMBIENTAL', 8450.01);

-- Proyecto que se fusiona en el de su caso (mismo cliente y misma obra): sus comprobantes
-- pasan al del caso y se elimina. Si ya no existe, la fusión ya se aplicó.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_fusion;
CREATE TEMPORARY TABLE tmp_l12_fusion (
  Caso         TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreOrigen VARCHAR(500)     NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_fusion (Caso, NombreOrigen) VALUES
  (1, 'MATARA SOCIOAMBIENTAL');

-- Ámbito (ubigeo del INEI): Tambillo; Pichari; Pacobamba (030208; el 030210 es Pampachiri);
-- Chugay y Cochorco; Sama; Comas, Los Olivos y San Martín de Porres; Lima; Chachapoyas y
-- Rodríguez de Mendoza; Amazonas; Junín y Ucayali. Los de TYPSA y LIZANA no tienen.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_ubicacion;
CREATE TEMPORARY TABLE tmp_l12_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '050113'),
  (2, '080910'),
  (3, '030208'),
  (4, '130902'),
  (4, '130903'),
  (5, '230109'),
  (6, '150110'),
  (6, '150117'),
  (6, '150135'),
  (7, '150101'),
  (8, '0101'),
  (8, '0106'),
  (9, '01'),
  (10, '12'),
  (10, '25');

-- Clientes que dejan el proyecto de un caso (sin comprobantes ni contratos en él al final).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_desvincular;
CREATE TEMPORARY TABLE tmp_l12_desvincular (
  Caso    TINYINT UNSIGNED NOT NULL,
  Cliente VARCHAR(20)      NOT NULL,
  PRIMARY KEY (Caso, Cliente)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_desvincular (Caso, Cliente) VALUES
  (9, 'CVLL');

-- Todos los comprobantes de los clientes y de los proyectos del lote, con su cliente final, su
-- caso y el entregable de sus líneas: el anterior y el nuevo (iguales si no cambia).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_comprobante;
CREATE TEMPORARY TABLE tmp_l12_comprobante (
  CodigoSunat        CHAR(2)          NOT NULL,
  Serie              CHAR(4)          NOT NULL,
  Correlativo        INT              NOT NULL,
  Cliente            VARCHAR(20)      NOT NULL COMMENT 'Cliente al final del lote',
  Caso               TINYINT UNSIGNED NOT NULL,
  LineaAnterior      VARCHAR(20)      NOT NULL,
  EntregableAnterior VARCHAR(30)      NOT NULL,
  Linea              VARCHAR(20)      NOT NULL,
  Entregable         VARCHAR(30)      NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_comprobante (CodigoSunat, Serie, Correlativo, Cliente, Caso, LineaAnterior, EntregableAnterior, Linea, Entregable) VALUES
  ('01', 'E001', 225, 'ISE', 3, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 300, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 301, 'ISE', 1, 'SOCIAL', 'MONITOREO', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 308, 'ISE', 1, 'SUPERVISION', 'TECNICA', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 309, 'ISE', 1, 'PAC', 'SOCIOAMBIENTAL', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 312, 'ISE', 2, 'AMBIENTAL', 'EIA_SD', 'AMBIENTAL', 'EIA_SD'),
  ('01', 'E001', 315, 'ISE', 1, 'PAC', 'SOCIOAMBIENTAL', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 316, 'ISE', 1, 'PAC', 'SOCIOAMBIENTAL', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 317, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 318, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 319, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 320, 'ISE', 1, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 322, 'ISE', 1, 'PAC', 'ESTUDIO_SOCIAL', 'PAC', 'ESTUDIO_SOCIAL'),
  ('01', 'E001', 323, 'ISE', 1, 'PAC', 'ESTUDIO_SOCIAL', 'PAC', 'ESTUDIO_SOCIAL'),
  ('01', 'E001', 324, 'ISE', 1, 'PAC', 'ESTUDIO_SOCIAL', 'PAC', 'ESTUDIO_SOCIAL'),
  ('07', 'E001', 56, 'ISE', 3, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('07', 'E001', 77, 'ISE', 1, 'SUPERVISION', 'TECNICA', 'PAC', 'SOCIOAMBIENTAL'),
  ('07', 'E001', 78, 'ISE', 1, 'PAC', 'ESTUDIO_SOCIAL', 'PAC', 'ESTUDIO_SOCIAL'),
  ('01', 'E001', 271, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 272, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 289, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 290, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 304, 'CVLL', 4, 'AMBIENTAL', 'PROPUESTA_TECNICA', 'PAC', 'SOCIOAMBIENTAL'),
  ('01', 'E001', 311, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('01', 'E001', 321, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'LEVANTAMIENTO_TOPOGRAFICO'),
  ('07', 'E001', 71, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('07', 'E001', 73, 'CVLL', 4, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 284, 'ZANELLI', 5, 'SOCIAL', 'GESTION_SOCIAL', 'SOCIAL', 'GESTION_SOCIAL'),
  ('01', 'E001', 285, 'ZANELLI', 7, 'SOCIAL', 'ESTUDIO_SOCIAL', 'SOCIAL', 'ESTUDIO_SOCIAL'),
  ('01', 'E001', 286, 'ZANELLI', 6, 'AMBIENTAL', 'EVAP', 'AMBIENTAL', 'EVAP'),
  ('01', 'E001', 287, 'ZANELLI', 5, 'SOCIAL', 'GESTION_SOCIAL', 'SOCIAL', 'GESTION_SOCIAL'),
  ('01', 'E001', 288, 'ZANELLI', 6, 'AMBIENTAL', 'EVAP', 'AMBIENTAL', 'EVAP'),
  ('01', 'E001', 291, 'ZANELLI', 6, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('01', 'E001', 292, 'ZANELLI', 6, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('01', 'E001', 295, 'ZANELLI', 6, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'EVAP'),
  ('01', 'E001', 299, 'ZANELLI', 6, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('07', 'E001', 75, 'ZANELLI', 6, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('01', 'E001', 241, 'CVE', 8, 'PAC', 'EXPEDIENTE_INDIVIDUAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL'),
  ('01', 'E001', 242, 'CVE', 8, 'PAC', 'EXPEDIENTE_INDIVIDUAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL'),
  ('01', 'E001', 262, 'CVE', 8, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 294, 'CVE', 8, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('07', 'E001', 62, 'CVE', 8, 'PAC', 'EXPEDIENTE_INDIVIDUAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL'),
  ('07', 'E001', 63, 'CVE', 8, 'PAC', 'EXPEDIENTE_INDIVIDUAL', 'PAC', 'EXPEDIENTE_INDIVIDUAL'),
  ('01', 'E001', 313, 'CVSSM', 9, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 314, 'CVSSM', 9, 'PAC', 'PROPUESTA_TECNICA', 'PAC', 'GENERAL'),
  ('01', 'E001', 239, 'OVENTENI', 10, 'PAC', 'GENERAL', 'PAC', 'GENERAL'),
  ('01', 'E001', 297, 'TYPSA', 11, 'AMBIENTAL', 'PERMISOLOGIA', 'AMBIENTAL', 'PERMISOLOGIA'),
  ('01', 'E001', 298, 'TYPSA', 11, 'AMBIENTAL', 'PERMISOLOGIA', 'AMBIENTAL', 'PERMISOLOGIA'),
  ('01', 'E001', 302, 'TYPSA', 11, 'AMBIENTAL', 'PERMISOLOGIA', 'AMBIENTAL', 'PERMISOLOGIA'),
  ('07', 'E001', 74, 'TYPSA', 11, 'AMBIENTAL', 'PERMISOLOGIA', 'AMBIENTAL', 'PERMISOLOGIA'),
  ('07', 'E001', 76, 'TYPSA', 11, 'AMBIENTAL', 'PERMISOLOGIA', 'AMBIENTAL', 'PERMISOLOGIA'),
  ('01', 'E001', 252, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('01', 'E001', 253, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('01', 'E001', 267, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('07', 'E001', 66, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('07', 'E001', 67, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA'),
  ('07', 'E001', 72, 'LIZANA', 12, 'AMBIENTAL', 'IGA', 'AMBIENTAL', 'IGA');

-- H-32: comprobante emitido a otro cliente (su PDF), con la dirección anterior (del cliente
-- anterior) y la nueva (del cliente final, activa).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_reasignacion;
CREATE TEMPORARY TABLE tmp_l12_reasignacion (
  CodigoSunat       CHAR(2)      NOT NULL,
  Serie             CHAR(4)      NOT NULL,
  Correlativo       INT          NOT NULL,
  ClienteAnterior   VARCHAR(20)  NOT NULL,
  DireccionAnterior VARCHAR(300) NOT NULL,
  DireccionNueva    VARCHAR(300) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_reasignacion (CodigoSunat, Serie, Correlativo, ClienteAnterior, DireccionAnterior, DireccionNueva) VALUES
  ('01', 'E001', 313, 'CVLL', 'JR. FCO MONSERRATE 192 URB. EL BOSQUE LIMA-LIMA-RIMAC', 'JR. FCO MONSERRATE 192 URB. EL BOSQUE LIMA-LIMA-RIMAC');

-- La dirección que deja de usarse (era la de CVSSM, registrada en CVLL para E001-313).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_direccion_inactiva;
CREATE TEMPORARY TABLE tmp_l12_direccion_inactiva (
  Cliente   VARCHAR(20)  NOT NULL,
  Direccion VARCHAR(300) NOT NULL,
  PRIMARY KEY (Cliente, Direccion)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_direccion_inactiva (Cliente, Direccion) VALUES
  ('CVLL', 'JR. FCO MONSERRATE 192 URB. EL BOSQUE LIMA-LIMA-RIMAC');

-- H-30: fecha de emisión según el PDF de SUNAT.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_fecha;
CREATE TEMPORARY TABLE tmp_l12_fecha (
  Serie         CHAR(4) NOT NULL,
  Correlativo   INT     NOT NULL,
  FechaAnterior DATE    NOT NULL,
  FechaNueva    DATE    NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_fecha (Serie, Correlativo, FechaAnterior, FechaNueva) VALUES
  ('E001', 311, '2026-03-13', '2026-03-12');

-- H-03: tipo de operación (catálogo 51) según el PDF: sin leyenda de detracción.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_tipo_operacion;
CREATE TEMPORARY TABLE tmp_l12_tipo_operacion (
  Serie       CHAR(4)    NOT NULL,
  Correlativo INT        NOT NULL,
  Anterior    VARCHAR(4) NOT NULL,
  Nuevo       VARCHAR(4) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_tipo_operacion (Serie, Correlativo, Anterior, Nuevo) VALUES
  ('E001', 285, '1001', '0101');

-- H-19: motivo literal del PDF, en la nota y en su línea (que lo repite): el sustento después
-- de «/»; E001-62 y E001-63 no tienen sustento.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_motivo;
CREATE TEMPORARY TABLE tmp_l12_motivo (
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Anterior    VARCHAR(1000) NOT NULL,
  Nuevo       VARCHAR(1000) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_motivo (Serie, Correlativo, Anterior, Nuevo) VALUES
  ('E001', 62, 'ANULACION DE LA OPERACIÓN', 'ANULACION DE LA OPERACION'),
  ('E001', 63, 'ANULACION DE LA OPERACIÓN', 'ANULACION DE OPERACION'),
  ('E001', 71, 'ANULACION DE LA OPERACION / NO SE LLEVO ACABO EL SERVICIO', 'ANULACION DE LA OPERACION / NO SE LLEVO A CABO EL SERVICIO'),
  ('E001', 77, 'ANULACIÓN DE LA OPERACIÓN / ERROR AL CACULO DE IMPORTE', 'ANULACIÓN DE LA OPERACIÓN / ERROR CALCULO IMPORTE'),
  ('E001', 78, 'ANULACIÓN DE LA OPERACIÓN NO SE REALIZO SERVICIO', 'ANULACIÓN DE LA OPERACIÓN / NO SE REALIZO EL SERVICIO');

-- H-29: descripción literal del PDF de SUNAT, con la anterior exacta. Se conservan las
-- erratas del PDF (SOCIAMBIENTAL, AMBENTALY, TRANSITIBILIDAD, PE-35, METROPOLITATANA,
-- MEJORMAMIENTO, SANCHEZ CERRO, CHUGUY, «PE- 8B»...).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_descripcion;
CREATE TEMPORARY TABLE tmp_l12_descripcion (
  CodigoSunat CHAR(2)           NOT NULL,
  Serie       CHAR(4)           NOT NULL,
  Correlativo INT               NOT NULL,
  Orden       SMALLINT UNSIGNED NOT NULL,
  Anterior    VARCHAR(2000)     NOT NULL,
  Nueva       VARCHAR(2000)     NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 225, 1, 'ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DEL CAMINO VECINAL PACOBAMBA-HUIRONAYCCERCABAMBA-ABRA CUSQUEÑA, DISTRITO DE PACOBAMBA-ANDAHUAYLAS APURIMAC (COMPONENTE AFECTACIONES PREDIALES) - 10% DEL CONTRATO', 'ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DEL CAMINO VECINAL PACOBAMBA-HUIRONAY-CCERCABAMBA-ABRA CUSQUEÑA, DISTRITO DE PACOBAMBA-ANDAHUAYLAS-APURIMAC (COMPONENTE AFECTACIONES PREDIALES) - 10% DEL CONTRATO'),
  ('01', 'E001', 301, 1, 'PRESENTACION DEL PLAN DE TRABAJO SOCIAMBIENTAL- MEJORAMIENTO SERVICIO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, TAMBOCHUCO, MATARA -EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 26537', 'PRESENTACION DEL PLAN DE TRABAJO SOCIAMBIENTAL-MEJORAMIENTO SERVICIO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 265375'),
  ('01', 'E001', 308, 1, 'INFORME DE AVANCE NUMERO 1, SERVICIO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, DPTO AYACUCHO, CUI 265375', 'INFORME DE AVANCE NUMERO 1, SERVICIO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, TAMBOCHUCO, MATARA -EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 265375'),
  ('01', 'E001', 309, 1, 'AVANCE INFORME SOCIO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO,TAMBOCHUCO, MATARA -EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 265375', 'INFORME DE AVANCE NUMERO 1, SERVICIO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, TAMBOCHUCO, MATARA -EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 265375'),
  ('01', 'E001', 316, 1, 'AVANCE INFORME SOCIO BIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO,TAMBOCHUCO, MATARA -EMP PE-3S (DV. OCROS) PROV. DE HUAMANGA, DPTO AYACUCHO, CUI 265375', 'AVANCE BIOLOGICO AMBENTALY PREDIAL, DEL ESTUDIO DEFINITIVO DE TRANSITABILIDAD VIAL URBANA RUTA: AY-125 TAMBILLO, TAMBOCHUCO,MATARA - EMP PE-35 (DV. OCROS) PROV. DE HUAMANGA, DPTO. AYACUCHO, CUI 265375'),
  ('01', 'E001', 318, 1, 'AVANCE DE CAMPO BIOLOGICO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA: AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265376', 'AVANCE DE CAMPO BIOLOGICO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA:AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265375'),
  ('01', 'E001', 319, 1, 'AVANCE DE CAMPO BIOLOGICO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA: AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265377', 'AVANCE BIOLOGICO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA:AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265375'),
  ('01', 'E001', 320, 1, 'AVANCE DE CAMPO BIOLOGICO AMBIENTAL Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA: AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265378', 'AVANCE BIOLOGICO AMBIENTAL, DEL ESTUDIO DEFINITIVO TRANSITIBILIDAD VIAL URBANA RUTA:AY-125, TAMBILLO, TAMBOCHUCO, MATARA - EMP PE-35 (DV. OCROS) PROV. HUAMANGA DPTO. AYACUCHO, CUI 265375'),
  ('01', 'E001', 322, 1, 'AVANCE DE ENTREGABLES DEL COMPONENTE SOCIOECONOMICO Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO DV. OCROS.', 'AVANCE DE ENTREGABLES DEL COMPONENTE SOCIOECONOMICO Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO - DV. OCROS.'),
  ('01', 'E001', 323, 1, 'AVANCE DE ENTREGABLES DEL COMPONENTE SOCIOECONOMICO Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO DV. OCROS.', 'AVANCE DE ENTREGABLES DEL COMPONENTE PREDIAL Y SOCIOECONOMICO, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO DV. OCROS.'),
  ('01', 'E001', 324, 1, 'AVANCE DE ENTREGABLES DEL COMPONENTE SOCIOECONOMICO Y PREDIAL, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO DV. OCROS.', 'AVANCE DE ENTREGABLES DEL COMPONENTE PREDIAL Y SOCIOECONOMICO, DEL ESTUDIO DEFINITIVO TRANSITABILIDAD VIAL URBANA RUTA AY-125 - TAMBILLO DV. OCROS'),
  ('01', 'E001', 271, 1, 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD - PAGO 10% DEL CONTRATO', 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD - PAGO 10% DEL CONTRATO.'),
  ('01', 'E001', 272, 1, 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD - PAGO 10% DEL CONTRATO', 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD - 2DO. PAGO 10% DEL CONTRATO.'),
  ('01', 'E001', 304, 1, 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD', 'ESTUDIO DEFINITIVO PROYECTO MEJORAMIENTO DE LA CARRETERA EMP. ACCESO NUEVO PUENTE PALLAR - PUENTE CHAGUAL, DISTRITOS DE CHUGUY Y COCHORCO - PROV. DE SANCHEZ CARRION - DPTO. LA LIBERTAD - PAGO 20% APROBACION INFORME 1 AMBIENTAL.'),
  ('01', 'E001', 311, 1, 'POR LA FIRMA DEL SERVICIO DE TOPOGRAFÍA PREDIAL DEL PROYECTO MEJORMAMIENTO DE CARRETERA EMP. PTE. PALLAR - PTE CHAGUAL, DISTRITO DE CHUGAY Y COCHORCO, PROV. DE SANCHEZ CERRO, DPTO. LA LIBERTAD', 'POR LA FIRMA DEL SERVICIO DE TOPOGRAFÍA PREDIAL DEL PROYECTO MEJORMAMIENTO DE CARRETERA EMP. PTE. PALLAR - PTE CHAGUAL, DISTRITO DE CHUGAY Y COCHORCO, PROV. DE SANCHEZ CERRO, DPTO. LA LIBERTAD.'),
  ('01', 'E001', 321, 1, '1ER PAGO POR AVANCE DE TRABAJOS DEL SERVICIO DE TOPOGRAFIA PREDIAL DEL PROYECTO MEJORAMIENTO DE CARRETERA EMPATE PTE. PALLAR - PTE CHAGUAL DISTRITO DE CHUGAY Y COCHORCO, PROV. DE SANCHEZ CERRO, DPTO.LA LIBERTAD.', '1ER PAGO POR AVANCE DE TRABAJOS DEL SERVICIO DE TOPOGRAFIA PREDIAL DEL PROYECTO MEJORAMIENTO DE CARRETERA EMPATE PTE. PALLAR - PTE CHAGUAL DISTRITO DE CHUGAY Y COCHORCO, PROV. DE SANCHEZ CERRO, DPTO. LA LIBERTAD.'),
  ('01', 'E001', 314, 1, 'ESTUDIO PREINVERSION MEJORAMIENTO DE TRANSITABILIDAD VIAL INTERURBANA EMP. PE-5N CORRAL QUEMADO, TACTAGO,EL TRIUNFO, LONYA GRANDE,PROVIDENCIA,BELEN,LONYA CHICO. DV. INGUILPATA EMP. PE-08B PTE UTCUBAMBA, DPTO DE AMAZONAS', 'ESTUDIO PREINVERSION MEJORAMIENTO DE TRANSITABILIDAD VIAL INTERURBANA EMP. PE-5N CORRAL QUEMADO,TACTAGO,EL TRIUNFO,LONYA GRANDE,PROVIDENCIA,BELEN,LONYA CHICO. DV. INGUILPATA EMP. PE-08B PTE UTCUBAMBA,DPTO DE AMAZONAS'),
  ('01', 'E001', 284, 1, 'ESPECIALISTAS SOCIALES Y AMBIENTAL PARA LOS TALLERES DEL PROY: GESTION, MEJORAMIENTO Y CONSERVACION CORREDOR VIAL NRO. 42, DIST. DE SAMA, PROV. DE TACNA, DPTO. DE TACNA. 50%', 'ESPECIALISTAS SOCIALES Y AMBIENTAL PARA LOS TALLERES DEL PROY: GESTION, MEJORAMIENTO Y CONSERVACION CORREDOR VIAL NRO. 42, DIST. DE SAMA, PROV. DE TACNA, DPTO. DE TACNA'),
  ('01', 'E001', 285, 1, 'REALIZACION DE ENCUESTAS PARA EL PROYECTO:MEJORAMIENTO DEL SERVICIO DE MOVILIDAD URBANA INTERCONEXION DE LA ESTACION CENTRAL METROPOLITANO Y ESTACION MIGUEL GRAU - LINEA 1 DEL METRO DE LIMA,DIST. Y PROV DE LIMA, DPTO. DE LIMA 50%', 'REALIZACION DE ENCUESTAS PARA EL PROYECTO: MEJORAMIENTO DEL SERVICIO DE MOVILIDAD URBANA INTERCONEXION DE LA ESTACION CENTRAL METROPOLITANO Y ESTACION MIGUEL GRAU - LINEA 1 DEL METRO DE LIMA, DIST. Y PROV DE LIMA, DPTO. DE LIMA'),
  ('01', 'E001', 286, 1, 'EVAP AMPLIACION DE MOVILIDAD URBANA AV.UNIVERSITARIA-JOSE GRANDA, DIST. COMAS - LOS OLIVOS -DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 2619225. 50% INICIO SERVICIO', 'EVAP AMPLIACION DE MOVILIDAD URBANA AV. UNIVERSITARIA-JOSE GRANDA, DIST. COMAS - LOS OLIVOS - DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 2619225'),
  ('01', 'E001', 287, 1, 'ESPECIALISTAS SOCIALES Y AMBIENTAL PARA LOS TALLERES DEL PROY: GESTION, MEJORAMIENTO Y CONSERVACION CORREDOR VIAL NRO. 42, DIST. DE SAMA,PROV. DE TACNA, DPTO. DE TACNA. ENTREGA DE INFORME', 'ESPECIALISTAS SOCIALES Y AMBIENTAL PARA LOS TALLERES DEL PROY: GESTION, MEJORAMIENTO Y CONSERVACION CORREDOR VIAL NRO. 42, DIST. DE SAMA, PROV. DE TACNA, DPTO. DE TACNA. ENTREGA DE INFORME'),
  ('01', 'E001', 288, 1, 'EVAP AMPLIACION DE MOVILIDAD URBANA AV.UNIVERSITARIA-AV. METROPOLITATANA-AV. JOSE GRANDA, DIST. COMAS - LOS OLIVOS - DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 2619225. ENTREGA DE INFORME.', 'EVAP AMPLIACION DE MOVILIDAD URBANA AV. UNIVERSITARIA-AV. METROPOLITATANA-AV. JOSE GRANDA, DIST. COMAS - LOS OLIVOS - DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 2619225. ENTREGA DE INFORME.'),
  ('01', 'E001', 291, 1, 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA,DIST. COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO. LIMA - COMPONENTE AMBIENTAL', 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA, DIST. COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO. LIMA - COMPONENTE AMBIENTAL'),
  ('01', 'E001', 292, 1, 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA,DIST. COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO. LIMA - COMPONENTE AMBIENTAL', 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA, DIST. COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO. LIMA - COMPONENTE AMBIENTAL'),
  ('01', 'E001', 295, 1, 'EVAP AMPLIACION DE MOVILIDAD URBANA AV.UNIVERSITARIA-JOSE GRANDA, DIST. COMAS - LOS OLIVOS -DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 261922', 'EVAP AMPLIACION DE MOVILIDAD URBANA AV. UNIVERSITARIA-JOSE GRANDA, DIST. COMAS - LOS OLIVOS - DIST. SAN MARTIN DE PORRES, PROV Y DPTO. DE LIMA CUI NUM. 2619225'),
  ('01', 'E001', 299, 1, 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV.UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA, DIST.COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO.LIMA - COMPONENTE AMBIENTAL', 'AMPLIACION DEL SERV. MOVILIDAD URBANA: AV. UNIVERSITARIA-AV. METROPOLITANA-AV. JOSE GRANDA, DIST. COMAS-LOS OLIVOS-SN. MARTIN DE PORRES, PROV. Y DPTO. LIMA - COMPONENTE AMBIENTAL'),
  ('01', 'E001', 242, 1, 'ELABORACION DE EXPEDIENTES INDIVIDUALES PARA EL ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA RUTA NACIONAL PE-8B, TRAMO: CHACHAPOYAS-RODRIGUEZ DE MENDOZA', 'ELABORACION DE EXPEDIENTES INDIVIDUALES PARA EL ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA RUTA NACIONAL PE-8B, TRAMO: CHACHAPOYAS-RODRIGUEZ DE MENDOZA, 2DO PAGO POR INICIO DE TRABAJO'),
  ('01', 'E001', 294, 1, 'DIAGNOSTICO TECNICO LEGAL PARA ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA RUTA NACIONAL PE-8B, TRAMO: CHACHAPOYAS- RODRIGUEZ DE MENDOZA', 'DIAGNOSTICO TECNICO LEGAL PARA ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA RUTA NACIONAL PE- 8B, TRAMO: CHACHAPOYAS-RODRIGUEZ DE MENDOZA. 20% APROBACION DEL ESTUDIO'),
  ('01', 'E001', 298, 1, '50% SEGUN ORDEN DE PEDIDO NUM. SE3147-OP-001-D01,AUTORIZACION Y PERMISO PARA INVESTIGACIONES GEOTECNICAS ANTE LA AUTORIDAD NACIONAL DEL AGUA (ANA)', '50% SEGUN ORDEN DE PEDIDO NUM. SE3147-OP-001-D01, AUTORIZACION Y PERMISO PARA INVESTIGACIONES GEOTECNICAS ANTE LA AUTORIDAD NACIONAL DEL AGUA (ANA)'),
  ('01', 'E001', 302, 1, 'PAGO DEL 100% SEGUN ORDEN DE PEDIDO NUM.SE3147-OP-001-D01, AUTORIZACION Y PERMISO PARA INVESTIGACIONES GEOTECNICAS ANTE LA AUTORIDAD NACIONAL DEL AGUA (ANA)', 'PAGO DEL 100% SEGUN ORDEN DE PEDIDO NUM. SE3147-OP-001-D01, AUTORIZACION Y PERMISO PARA INVESTIGACIONES GEOTECNICAS ANTE LA AUTORIDAD NACIONAL DEL AGUA (ANA)'),
  ('01', 'E001', 239, 1, 'SERVICIO DE AFECTACIONES PREDIALES PARA EL ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA CARRETERA PUERTO OCOPA-ATALAYA', 'SERVICIO DE AFECTACIONES PREDIALES PARA EL ESTUDIO DEFINITIVO DEL PROYECTO MEJORAMIENTO DE LA CARRETERA PUERTO OCOPA-ATALAYA. TRAMO: PUERTO OCOPA-DV. PTO. PRADO-DV. OVENTENI, CONTRATO 000010-2024CVOLIMA-1ER. PAGO');

-- H-18: condición de pago de las 44 facturas según su PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_condicion;
CREATE TEMPORARY TABLE tmp_l12_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 225, 'CONTADO'),
  ('E001', 300, 'CONTADO'),
  ('E001', 301, 'CREDITO'),
  ('E001', 308, 'CONTADO'),
  ('E001', 309, 'CONTADO'),
  ('E001', 312, 'CONTADO'),
  ('E001', 315, 'CONTADO'),
  ('E001', 316, 'CONTADO'),
  ('E001', 317, 'CONTADO'),
  ('E001', 318, 'CONTADO'),
  ('E001', 319, 'CONTADO'),
  ('E001', 320, 'CONTADO'),
  ('E001', 322, 'CONTADO'),
  ('E001', 323, 'CONTADO'),
  ('E001', 324, 'CONTADO'),
  ('E001', 271, 'CONTADO'),
  ('E001', 272, 'CREDITO'),
  ('E001', 289, 'CONTADO'),
  ('E001', 290, 'CONTADO'),
  ('E001', 304, 'CONTADO'),
  ('E001', 311, 'CONTADO'),
  ('E001', 321, 'CONTADO'),
  ('E001', 284, 'CONTADO'),
  ('E001', 285, 'CONTADO'),
  ('E001', 286, 'CONTADO'),
  ('E001', 287, 'CONTADO'),
  ('E001', 288, 'CONTADO'),
  ('E001', 291, 'CONTADO'),
  ('E001', 292, 'CREDITO'),
  ('E001', 295, 'CONTADO'),
  ('E001', 299, 'CREDITO'),
  ('E001', 241, 'CONTADO'),
  ('E001', 242, 'CONTADO'),
  ('E001', 262, 'CONTADO'),
  ('E001', 294, 'CONTADO'),
  ('E001', 313, 'CONTADO'),
  ('E001', 314, 'CONTADO'),
  ('E001', 239, 'CONTADO'),
  ('E001', 297, 'CONTADO'),
  ('E001', 298, 'CREDITO'),
  ('E001', 302, 'CREDITO'),
  ('E001', 252, 'CONTADO'),
  ('E001', 253, 'CONTADO'),
  ('E001', 267, 'CONTADO');

-- Cuotas literales de los PDF: la única cuota de cada factura al crédito (neto de detracción)
-- y la reprogramada por la NC E001-75 (tipo 13, sobre E001-299). E001-272 y E001-298 están
-- anuladas, como E001-193 en el lote 9.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_cuota;
CREATE TEMPORARY TABLE tmp_l12_cuota (
  CodigoSunat      CHAR(2)          NOT NULL,
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_cuota (CodigoSunat, Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('01', 'E001', 301, 1, '2025-11-13', 17653.00),
  ('01', 'E001', 272, 1, '2025-03-27', 37480.01),
  ('01', 'E001', 292, 1, '2025-08-15', 16736.65),
  ('01', 'E001', 299, 1, '2025-11-11', 36820.03),
  ('07', 'E001', 75, 1, '2025-11-17', 36820.03),
  ('01', 'E001', 298, 1, '2025-11-13', 2596.00),
  ('01', 'E001', 302, 1, '2025-11-21', 5192.00);

-- H-31: observación impresa en el PDF de SUNAT (las demás facturas no tienen).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_observacion;
CREATE TEMPORARY TABLE tmp_l12_observacion (
  CodigoSunat CHAR(2)      NOT NULL,
  Serie       CHAR(4)      NOT NULL,
  Correlativo INT          NOT NULL,
  Observacion VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 312, 'MONITOREO BIOLOGICO 20%'),
  ('01', 'E001', 311, 'ADELANTO DE 40%'),
  ('01', 'E001', 321, '15% CONTRATO'),
  ('01', 'E001', 313, '10% DEL CONTRATO'),
  ('01', 'E001', 314, '20% SALIDA A CAMPO'),
  ('01', 'E001', 284, 'PAGO DEL 50%'),
  ('01', 'E001', 285, '50% DE ADELANTO'),
  ('01', 'E001', 286, '50% POR INICIO DE SERVICIO'),
  ('01', 'E001', 287, 'PAGO DE 50%'),
  ('01', 'E001', 288, 'PAGO DEL 30%'),
  ('01', 'E001', 291, 'CORRESPONDE AL 20% DEL CONTRATO'),
  ('01', 'E001', 292, '25% DEL CONTRATO'),
  ('01', 'E001', 295, '20% APROBACION DEL ESTUDIO'),
  ('01', 'E001', 299, 'CORRESPONDE 40% Y 15% SEGUN CONTRATO'),
  ('01', 'E001', 297, 'PAGO DEL 50% O.S. SE3147-OP-001-D01');

-- ----------------------------------------------------------------------------- verificación

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
UPDATE tmp_l12_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote037_clientes = (SELECT COUNT(*) FROM tmp_l12_cliente WHERE IdContratante IS NOT NULL);
SET @lote037_esperados = (SELECT COUNT(*) FROM tmp_l12_cliente);
SET @lote037_aplica = @lote037_clientes > 0;

CALL sis_exigir(
  @lote037_clientes IN (0, @lote037_esperados),
  'Lote 12: falta alguno de los clientes del lote.');

-- 0. Control: el facturado neto de todo cada cliente (el anterior o, si ya se aplicó, el nuevo).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cliente k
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
  'Lote 12: el facturado neto de un cliente no coincide con el del diagnóstico.');

-- 1. Razón social: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_razon_social_resuelta;
CREATE TEMPORARY TABLE tmp_l12_razon_social_resuelta (
  IdContratante INT          NOT NULL PRIMARY KEY,
  Actual        VARCHAR(200) NOT NULL,
  Anterior      VARCHAR(200) NOT NULL,
  Nueva         VARCHAR(200) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_razon_social_resuelta (IdContratante, Actual, Anterior, Nueva)
SELECT k.IdContratante, c.NombreEmpresa, t.Anterior, t.Nueva
  FROM tmp_l12_razon_social t
  JOIN tmp_l12_cliente k ON k.Clave = t.Cliente
  JOIN contratantes c ON c.IdContratante = k.IdContratante;

SET @lote037_razones = (SELECT COUNT(*) FROM tmp_l12_razon_social);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_razones FROM tmp_l12_razon_social_resuelta),
  'Lote 12: un cliente con razón social por corregir no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_razon_social_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 12: un cliente del lote no tiene la razón social anterior ni la nueva.');

-- 2. Texto de las direcciones: la principal activa del cliente, con el texto anterior o ya el
--    nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_direccion_texto_resuelta;
CREATE TEMPORARY TABLE tmp_l12_direccion_texto_resuelta (
  IdDireccion   INT          NOT NULL PRIMARY KEY,
  IdContratante INT          NOT NULL,
  Registro      VARCHAR(100) NOT NULL,
  Actual        VARCHAR(300) NOT NULL,
  Nueva         VARCHAR(300) NOT NULL,
  EsPrincipal   TINYINT      NOT NULL,
  Activa        TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_direccion_texto_resuelta (IdDireccion, IdContratante, Registro, Actual, Nueva, EsPrincipal, Activa)
SELECT d.IdDireccion, d.IdContratante, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'),
       d.Direccion, t.Nueva, d.EsPrincipal, d.Activa
  FROM tmp_l12_direccion_texto t
  JOIN tmp_l12_cliente k ON k.Clave = t.Cliente
  JOIN contratantedirecciones d
    ON d.IdContratante = k.IdContratante
   AND (d.Direccion = t.Anterior COLLATE utf8mb4_bin OR d.Direccion = t.Nueva COLLATE utf8mb4_bin);

SET @lote037_textos = (SELECT COUNT(*) FROM tmp_l12_direccion_texto);

CALL sis_exigir(
  NOT @lote037_aplica
  OR (SELECT COUNT(*) = @lote037_textos AND COUNT(DISTINCT IdContratante) = @lote037_textos
        FROM tmp_l12_direccion_texto_resuelta),
  'Lote 12: una dirección por corregir no se encontró (texto anterior o nuevo) o es ambigua.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_direccion_texto_resuelta WHERE EsPrincipal <> 1 OR Activa <> 1),
  'Lote 12: una dirección por corregir no es la principal activa de su cliente.');

-- 3. Tipo de entregable nuevo (solo si los clientes existen): su línea existe; si ya existe,
--    está activo y con su nombre.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_entregable_resuelto;
CREATE TEMPORARY TABLE tmp_l12_entregable_resuelto (
  Clave            VARCHAR(60)       NOT NULL PRIMARY KEY,
  IdLineaServicio  SMALLINT UNSIGNED NULL,
  Codigo           VARCHAR(30)       NOT NULL,
  Nombre           VARCHAR(150)      NOT NULL,
  IdTipoEntregable SMALLINT UNSIGNED NULL,
  NombreActual     VARCHAR(150)      NULL,
  Activo           TINYINT           NULL,
  Nuevo            TINYINT UNSIGNED  NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_entregable_resuelto
  (Clave, IdLineaServicio, Codigo, Nombre, IdTipoEntregable, NombreActual, Activo, Nuevo)
SELECT CONCAT(t.Linea, '/', t.Codigo), l.IdLineaServicio, t.Codigo, t.Nombre, e.IdTipoEntregable, e.Nombre,
       e.Activo, e.IdTipoEntregable IS NULL
  FROM tmp_l12_entregable t
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Codigo
 WHERE @lote037_aplica;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_entregable_resuelto WHERE IdLineaServicio IS NULL),
  'Lote 12: la línea del tipo de entregable nuevo no existe en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_entregable_resuelto
               WHERE IdTipoEntregable IS NOT NULL AND (Activo <> 1 OR NombreActual <> Nombre COLLATE utf8mb4_bin)),
  'Lote 12: el tipo de entregable nuevo ya existe con otro nombre o inactivo.');

-- 4. Proyectos: por su cliente y su nombre actual o, si ya se aplicó, el oficial; con su línea,
--    sin otros clientes (salvo el que lo deja), sin otra ubicación y sin contratos.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_l12_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL,
  IdProyecto      INT               NOT NULL,
  IdContratante   INT               NOT NULL,
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Caso, IdProyecto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_proyecto_resuelto (Caso, IdProyecto, IdContratante, NombreOficial, LineaActual, IdLineaServicio, Neto)
SELECT t.Caso, p.IdProyecto, k.IdContratante, t.NombreOficial, p.IdLineaServicio, l.IdLineaServicio, t.Neto
  FROM tmp_l12_proyecto t
  JOIN tmp_l12_cliente k ON k.Clave = t.Cliente
  JOIN proyectoxcontratante x ON x.IdContratante = k.IdContratante
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea;

SET @lote037_casos = (SELECT COUNT(*) FROM tmp_l12_proyecto);

CALL sis_exigir(
  NOT @lote037_aplica
  OR (SELECT COUNT(*) = @lote037_casos AND COUNT(DISTINCT Caso) = @lote037_casos
           AND COUNT(DISTINCT IdProyecto) = @lote037_casos
        FROM tmp_l12_proyecto_resuelto),
  'Lote 12: algún proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_proyecto_resuelto
               WHERE IdLineaServicio IS NULL OR NOT (LineaActual <=> IdLineaServicio)),
  'Lote 12: un proyecto no tiene la línea de servicio indicada.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyectoxcontratante x
      JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
     WHERE x.IdContratante <> r.IdContratante
       AND NOT EXISTS (SELECT 1 FROM tmp_l12_desvincular d JOIN tmp_l12_cliente k ON k.Clave = d.Cliente
                        WHERE d.Caso = r.Caso AND k.IdContratante = x.IdContratante)),
  'Lote 12: un proyecto del lote está vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_l12_ubicacion u WHERE u.Caso = r.Caso AND u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 12: un proyecto del lote ya tiene otra ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = k.IdProyecto),
  'Lote 12: un proyecto del lote tiene contratos (el lote no los registra).');

-- 5. Fusión: el proyecto de origen, del mismo cliente y por su nombre, a lo sumo uno; si
--    existe, con la línea del destino, sin otros clientes, ubicaciones, contratos, estudios ni
--    borradores. Si ya no existe, sus comprobantes deben estar ya en el destino (punto 6).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_fusion_resuelta;
CREATE TEMPORARY TABLE tmp_l12_fusion_resuelta (
  Caso            TINYINT UNSIGNED  NOT NULL PRIMARY KEY,
  IdDestino       INT               NOT NULL,
  IdContratante   INT               NOT NULL,
  LineaDestino    SMALLINT UNSIGNED NULL,
  Coincidencias   INT               NOT NULL,
  IdOrigen        INT               NULL,
  Nombre          VARCHAR(5000)     NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_fusion_resuelta (Caso, IdDestino, IdContratante, LineaDestino, Coincidencias, IdOrigen)
SELECT f.Caso, r.IdProyecto, r.IdContratante, r.IdLineaServicio,
       (SELECT COUNT(*) FROM proyectoxcontratante x JOIN proyectos p ON p.IdProyecto = x.IdProyecto
         WHERE x.IdContratante = r.IdContratante AND TRIM(p.Nombre) = f.NombreOrigen),
       (SELECT MIN(p.IdProyecto) FROM proyectoxcontratante x JOIN proyectos p ON p.IdProyecto = x.IdProyecto
         WHERE x.IdContratante = r.IdContratante AND TRIM(p.Nombre) = f.NombreOrigen)
  FROM tmp_l12_fusion f
  JOIN tmp_l12_proyecto_resuelto r ON r.Caso = f.Caso;

UPDATE tmp_l12_fusion_resuelta z
  JOIN proyectos p ON p.IdProyecto = z.IdOrigen
   SET z.Nombre = p.Nombre,
       z.IdLineaServicio = p.IdLineaServicio;

SET @lote037_fusiones = (SELECT COUNT(*) FROM tmp_l12_fusion);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_fusiones FROM tmp_l12_fusion_resuelta),
  'Lote 12: una fusión no tiene su proyecto de destino entre los del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_fusion_resuelta
               WHERE Coincidencias > 1 OR IdOrigen <=> IdDestino
                  OR (IdOrigen IS NOT NULL AND NOT (IdLineaServicio <=> LineaDestino))),
  'Lote 12: el proyecto por fusionar es ambiguo, es el destino o tiene otra línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_fusion_resuelta z
     WHERE EXISTS (SELECT 1 FROM proyectoxcontratante x
                    WHERE x.IdProyecto = z.IdOrigen AND x.IdContratante <> z.IdContratante)
        OR EXISTS (SELECT 1 FROM proyecto_ubicacion u WHERE u.IdProyecto = z.IdOrigen)
        OR EXISTS (SELECT 1 FROM contratosdeproyectos k WHERE k.IdProyecto = z.IdOrigen)
        OR EXISTS (SELECT 1 FROM proyectoxobjetoestudio o WHERE o.IdProyecto = z.IdOrigen)
        OR EXISTS (SELECT 1 FROM fac_borrador b WHERE b.IdProyecto = z.IdOrigen)),
  'Lote 12: el proyecto por fusionar tiene otros clientes, ubicaciones, contratos, estudios o borradores.');

-- 6. Comprobantes del lote: existen, son de su cliente final (o del anterior, si se
--    reasignan), están en el proyecto de su caso (o en el que se fusiona en él), sin contrato;
--    los clientes y los proyectos del lote no tienen otros; cada línea tiene el entregable
--    anterior o el nuevo. Sin los clientes no se resuelve ninguno (los mismos números pueden
--    ser de otro cliente en otra base).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_l12_comprobante_resuelto (
  IdComprobante     INT               NOT NULL PRIMARY KEY,
  CodigoSunat       CHAR(2)           NOT NULL,
  Serie             CHAR(4)           NOT NULL,
  Correlativo       INT               NOT NULL,
  Registro          VARCHAR(100)      NOT NULL,
  Caso              TINYINT UNSIGNED  NOT NULL,
  IdContratante     INT               NOT NULL,
  ClienteFinal      INT               NOT NULL,
  IdProyecto        INT               NULL,
  ProyectoCaso      INT               NOT NULL,
  ProyectoOrigen    INT               NULL,
  IdDireccion       INT               NULL,
  DireccionEsperada INT               NULL,
  IdContrato        INT               NULL,
  FechaEmision      DATE              NOT NULL,
  Total             DECIMAL(18,2)     NOT NULL,
  IdAnterior        SMALLINT UNSIGNED NULL,
  IdNuevo           SMALLINT UNSIGNED NULL,
  PorCrear          TINYINT UNSIGNED  NOT NULL DEFAULT 0,
  CodigoAnterior    VARCHAR(60)       NOT NULL,
  CodigoNuevo       VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, Caso, IdContratante, ClienteFinal, IdProyecto,
   ProyectoCaso, ProyectoOrigen, IdDireccion, DireccionEsperada, IdContrato, FechaEmision, Total, IdAnterior,
   IdNuevo, PorCrear, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso, cp.IdContratante, k.IdContratante,
       cp.IdProyecto, r.IdProyecto, z.IdOrigen, cp.IdDireccion, cp.IdDireccion, cp.IdContratoProyecto,
       cp.FechaEmision, cp.Total, ea.IdTipoEntregable, en.IdTipoEntregable,
       en.IdTipoEntregable IS NULL
         AND EXISTS (SELECT 1 FROM tmp_l12_entregable x WHERE x.Linea = t.Linea AND x.Codigo = t.Entregable),
       CONCAT(t.LineaAnterior, '/', t.EntregableAnterior), CONCAT(t.Linea, '/', t.Entregable)
  FROM tmp_l12_comprobante t
  JOIN tmp_l12_cliente k ON k.Clave = t.Cliente
  JOIN tmp_l12_proyecto_resuelto r ON r.Caso = t.Caso
  LEFT JOIN tmp_l12_fusion_resuelta z ON z.Caso = t.Caso
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio la ON la.Codigo = t.LineaAnterior
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = la.IdLineaServicio AND ea.Codigo = t.EntregableAnterior
  LEFT JOIN cat_linea_servicio ln ON ln.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable en ON en.IdLineaServicio = ln.IdLineaServicio AND en.Codigo = t.Entregable
 WHERE @lote037_aplica;

SET @lote037_comprobantes = (SELECT COUNT(*) FROM tmp_l12_comprobante);

CALL sis_exigir(
  NOT @lote037_aplica
  OR (SELECT COUNT(*) = @lote037_comprobantes FROM tmp_l12_comprobante_resuelto),
  'Lote 12: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_comprobante_resuelto
     WHERE NOT (IdProyecto <=> ProyectoCaso) AND NOT (ProyectoOrigen IS NOT NULL AND IdProyecto <=> ProyectoOrigen)),
  'Lote 12: algún comprobante del lote no está en el proyecto de su caso.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdContratante IN (SELECT k.IdContratante FROM tmp_l12_cliente k WHERE k.IdContratante IS NOT NULL)
            OR cp.IdProyecto IN (SELECT r.IdProyecto FROM tmp_l12_proyecto_resuelto r)
            OR cp.IdProyecto IN (SELECT z.IdOrigen FROM tmp_l12_fusion_resuelta z WHERE z.IdOrigen IS NOT NULL))
       AND NOT EXISTS (SELECT 1 FROM tmp_l12_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 12: los clientes o los proyectos del lote tienen comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_comprobante_resuelto WHERE IdContrato IS NOT NULL),
  'Lote 12: un comprobante del lote está vinculado a un contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_comprobante_resuelto
               WHERE IdAnterior IS NULL OR (IdNuevo IS NULL AND PorCrear = 0)),
  'Lote 12: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdAnterior)
                      AND NOT (cc.IdTipoEntregable <=> c.IdNuevo))),
  'Lote 12: una línea de un comprobante del lote no tiene el entregable indicado.');

-- Copia con el cliente final de cada comprobante del lote (MySQL no admite usar dos veces la
-- misma tabla temporal en una consulta).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_documento;
CREATE TEMPORARY TABLE tmp_l12_documento (
  IdComprobante INT NOT NULL PRIMARY KEY,
  ClienteFinal  INT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_documento (IdComprobante, ClienteFinal)
SELECT IdComprobante, ClienteFinal FROM tmp_l12_comprobante_resuelto;

-- Las NC del lote modifican solo facturas del lote del mismo cliente final, y las facturas del
-- lote no tienen NC fuera del lote.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      LEFT JOIN tmp_l12_comprobante_resuelto n ON n.IdComprobante = x.IdComprobanteNC
      LEFT JOIN tmp_l12_documento f ON f.IdComprobante = x.IdComprobanteFactura
     WHERE (n.IdComprobante IS NOT NULL OR f.IdComprobante IS NOT NULL)
       AND (n.IdComprobante IS NULL OR f.IdComprobante IS NULL OR n.ClienteFinal <> f.ClienteFinal)),
  'Lote 12: una nota de crédito del lote no es de una factura del lote del mismo cliente.');

-- Huella de lo que determina el saldo de cada comprobante (total, pagos y sus depósitos,
-- detracción, notas de crédito y ajustes): al final debe ser la misma.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_huella;
CREATE TEMPORARY TABLE tmp_l12_huella (
  IdComprobante INT  NOT NULL PRIMARY KEY,
  Huella        TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_huella (IdComprobante, Huella)
SELECT cp.IdComprobante,
       CONCAT_WS('|', cp.ValorVenta, cp.Total, cp.Moneda,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), d.MontoTotalDepositado,
                                                 d.Estado, COALESCE(d.DepositadoPor, ''), COALESCE(d.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', d.Estado, COALESCE(d.MontoDetraccion, ''), COALESCE(d.MontoDepositado, ''),
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.FechaDetraccion, ''),
                                    COALESCE(d.PorcentajeDetraccion, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.IdComprobanteFactura, x.MontoAfectado)
                                       ORDER BY x.IdComprobanteNC, x.IdComprobanteFactura)
                     FROM notacredito_referencia x
                    WHERE cp.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''))
  FROM tmp_l12_comprobante_resuelto c
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

-- 7. Reasignación (H-32): el cliente y la dirección son los anteriores o ya los nuevos; el
--    cliente nuevo está vinculado al proyecto. Nada de lo que cuelga del comprobante depende
--    de su cliente: sin contrato, adquirente copiado, NC, ajustes, cuotas, relaciones ni
--    borradores; sus depósitos solo pagan comprobantes que quedan del cliente nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_reasignacion_resuelta;
CREATE TEMPORARY TABLE tmp_l12_reasignacion_resuelta (
  IdComprobante     INT          NOT NULL PRIMARY KEY,
  Registro          VARCHAR(100) NOT NULL,
  IdProyecto        INT          NULL,
  ClienteActual     INT          NOT NULL,
  DireccionActual   INT          NULL,
  ClienteAnterior   INT          NULL,
  DireccionAnterior INT          NULL,
  ClienteNuevo      INT          NOT NULL,
  DireccionNueva    INT          NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_reasignacion_resuelta
  (IdComprobante, Registro, IdProyecto, ClienteActual, DireccionActual, ClienteAnterior, DireccionAnterior,
   ClienteNuevo, DireccionNueva)
SELECT c.IdComprobante, c.Registro, c.IdProyecto, c.IdContratante, c.IdDireccion, k.IdContratante,
       (SELECT d.IdDireccion FROM contratantedirecciones d
         WHERE d.IdContratante = k.IdContratante AND d.Direccion = a.DireccionAnterior COLLATE utf8mb4_bin),
       c.ClienteFinal,
       (SELECT d.IdDireccion FROM contratantedirecciones d
         WHERE d.IdContratante = c.ClienteFinal AND d.Direccion = a.DireccionNueva COLLATE utf8mb4_bin
           AND d.Activa = 1)
  FROM tmp_l12_reasignacion a
  JOIN tmp_l12_cliente k ON k.Clave = a.ClienteAnterior
  JOIN tmp_l12_comprobante_resuelto c
    ON c.CodigoSunat = a.CodigoSunat AND c.Serie = a.Serie AND c.Correlativo = a.Correlativo;

SET @lote037_reasignaciones = (SELECT COUNT(*) FROM tmp_l12_reasignacion);

CALL sis_exigir(
  NOT @lote037_aplica
  OR (SELECT COUNT(*) = @lote037_reasignaciones FROM tmp_l12_reasignacion_resuelta),
  'Lote 12: algún comprobante por reasignar no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_reasignacion_resuelta
     WHERE DireccionAnterior IS NULL OR DireccionNueva IS NULL OR ClienteAnterior <=> ClienteNuevo),
  'Lote 12: falta la dirección anterior o la nueva de un comprobante por reasignar, o su cliente no cambia.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_reasignacion_resuelta
     WHERE NOT ((ClienteActual = ClienteAnterior AND DireccionActual <=> DireccionAnterior)
                OR (ClienteActual = ClienteNuevo AND DireccionActual <=> DireccionNueva))),
  'Lote 12: un comprobante por reasignar no tiene el cliente y la dirección anteriores ni los nuevos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_comprobante_resuelto c
     WHERE NOT (c.IdContratante <=> c.ClienteFinal)
       AND NOT EXISTS (SELECT 1 FROM tmp_l12_reasignacion_resuelta r WHERE r.IdComprobante = c.IdComprobante)),
  'Lote 12: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_reasignacion_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
                        WHERE x.IdContratante = r.ClienteNuevo AND x.IdProyecto <=> r.IdProyecto)),
  'Lote 12: el cliente nuevo de un comprobante por reasignar no está vinculado a su proyecto.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_reasignacion_resuelta r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
     WHERE cp.IdContratoProyecto IS NOT NULL
        OR cp.ClienteNumeroDocumento IS NOT NULL OR cp.ClienteRazonSocial IS NOT NULL OR cp.ClienteDireccion IS NOT NULL
        OR EXISTS (SELECT 1 FROM notacredito_referencia x
                    WHERE r.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura))
        OR EXISTS (SELECT 1 FROM regularizacionesfactura g WHERE g.IdComprobante = r.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = r.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobantesrelacionados x
                    WHERE r.IdComprobante IN (x.IdComprobanteOrigen, x.IdComprobanteRelacionado))
        OR EXISTS (SELECT 1 FROM fac_borrador b
                    WHERE r.IdComprobante IN (b.IdComprobante, b.IdComprobanteCorregido))),
  'Lote 12: un comprobante por reasignar tiene contrato, adquirente, NC, ajustes, cuotas, relaciones o borradores.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_reasignacion_resuelta r
      JOIN pagosfactura p ON p.IdComprobante = r.IdComprobante
      JOIN pagosfactura o ON o.IdDepositoBancario = p.IdDepositoBancario AND o.IdComprobante <> r.IdComprobante
      JOIN comprobantespago cp ON cp.IdComprobante = o.IdComprobante
      LEFT JOIN tmp_l12_documento k ON k.IdComprobante = o.IdComprobante
     WHERE COALESCE(k.ClienteFinal, cp.IdContratante) <> r.ClienteNuevo),
  'Lote 12: un depósito de un comprobante por reasignar paga comprobantes de otro cliente.');

UPDATE tmp_l12_comprobante_resuelto c
  JOIN tmp_l12_reasignacion_resuelta r ON r.IdComprobante = c.IdComprobante
   SET c.DireccionEsperada = r.DireccionNueva;

-- 8. Clientes que dejan un proyecto del lote: no son su cliente y, fuera de los comprobantes
--    que se reasignan, no tienen comprobantes ni borradores en él (contratos no tiene ninguno).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_desvincular_resuelto;
CREATE TEMPORARY TABLE tmp_l12_desvincular_resuelto (
  IdProyecto    INT NOT NULL,
  IdContratante INT NOT NULL,
  ClienteCaso   INT NOT NULL,
  PRIMARY KEY (IdProyecto, IdContratante)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_desvincular_resuelto (IdProyecto, IdContratante, ClienteCaso)
SELECT r.IdProyecto, k.IdContratante, r.IdContratante
  FROM tmp_l12_desvincular d
  JOIN tmp_l12_proyecto_resuelto r ON r.Caso = d.Caso
  JOIN tmp_l12_cliente k ON k.Clave = d.Cliente
 WHERE @lote037_aplica;

SET @lote037_desvinculos = (SELECT COUNT(*) FROM tmp_l12_desvincular);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_desvinculos FROM tmp_l12_desvincular_resuelto),
  'Lote 12: un vínculo por quitar no tiene su proyecto entre los del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_desvincular_resuelto WHERE IdContratante = ClienteCaso),
  'Lote 12: el cliente que deja un proyecto es el cliente del proyecto.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_desvincular_resuelto d
     WHERE EXISTS (SELECT 1 FROM comprobantespago cp
                    WHERE cp.IdProyecto = d.IdProyecto AND cp.IdContratante = d.IdContratante
                      AND NOT EXISTS (SELECT 1 FROM tmp_l12_reasignacion_resuelta r
                                       WHERE r.IdComprobante = cp.IdComprobante
                                         AND r.ClienteNuevo <> d.IdContratante))
        OR EXISTS (SELECT 1 FROM fac_borrador b
                    WHERE b.IdProyecto = d.IdProyecto AND b.IdContratante = d.IdContratante)),
  'Lote 12: el cliente que deja un proyecto tiene en él comprobantes que no se reasignan o borradores.');

-- 9. Dirección por desactivar: del cliente, no es la principal y, fuera de los comprobantes que
--    se reasignan, ningún comprobante ni borrador la usa.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_direccion_inactiva_resuelta;
CREATE TEMPORARY TABLE tmp_l12_direccion_inactiva_resuelta (
  IdDireccion   INT          NOT NULL PRIMARY KEY,
  IdContratante INT          NOT NULL,
  Registro      VARCHAR(100) NOT NULL,
  Activa        TINYINT      NOT NULL,
  EsPrincipal   TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_direccion_inactiva_resuelta (IdDireccion, IdContratante, Registro, Activa, EsPrincipal)
SELECT d.IdDireccion, d.IdContratante, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'),
       d.Activa, d.EsPrincipal
  FROM tmp_l12_direccion_inactiva t
  JOIN tmp_l12_cliente k ON k.Clave = t.Cliente
  JOIN contratantedirecciones d ON d.IdContratante = k.IdContratante AND d.Direccion = t.Direccion COLLATE utf8mb4_bin;

SET @lote037_inactivas = (SELECT COUNT(*) FROM tmp_l12_direccion_inactiva);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_inactivas FROM tmp_l12_direccion_inactiva_resuelta),
  'Lote 12: alguna dirección por desactivar no existe.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_direccion_inactiva_resuelta WHERE EsPrincipal <> 0),
  'Lote 12: una dirección por desactivar es la principal del cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_direccion_inactiva_resuelta d
      JOIN comprobantespago cp ON cp.IdContratante = d.IdContratante AND cp.IdDireccion = d.IdDireccion
     WHERE NOT EXISTS (SELECT 1 FROM tmp_l12_reasignacion_resuelta r
                        WHERE r.IdComprobante = cp.IdComprobante AND r.DireccionAnterior = d.IdDireccion)),
  'Lote 12: una dirección por desactivar la usan comprobantes que no se reasignan.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_direccion_inactiva_resuelta d
      JOIN fac_borrador b ON b.IdContratante = d.IdContratante AND b.IdDireccion = d.IdDireccion),
  'Lote 12: una dirección por desactivar la usa un borrador.');

-- 10. Fechas de emisión: la anterior o, si ya se aplicó, la nueva. Con la nueva, nada de lo
--     que depende de la factura (detracción, cuotas, NC, ajustes) queda antes de la emisión.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_fecha_resuelta;
CREATE TEMPORARY TABLE tmp_l12_fecha_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Actual        DATE         NOT NULL,
  Anterior      DATE         NOT NULL,
  Nueva         DATE         NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_fecha_resuelta (IdComprobante, Registro, Actual, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, c.FechaEmision, t.FechaAnterior, t.FechaNueva
  FROM tmp_l12_fecha t
  JOIN tmp_l12_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote037_fechas = (SELECT COUNT(*) FROM tmp_l12_fecha);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_fechas FROM tmp_l12_fecha_resuelta),
  'Lote 12: alguna factura con fecha de emisión por corregir no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_fecha_resuelta WHERE Actual <> Anterior AND Actual <> Nueva),
  'Lote 12: la fecha de emisión de una factura no es la esperada.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_fecha_resuelta r
     WHERE EXISTS (SELECT 1 FROM detracciones d
                    WHERE d.IdComprobante = r.IdComprobante AND d.FechaDetraccion < r.Nueva)
        OR EXISTS (SELECT 1 FROM comprobante_cuota q
                    WHERE q.IdComprobante = r.IdComprobante AND q.FechaVencimiento <= r.Nueva)
        OR EXISTS (SELECT 1 FROM notacredito_referencia x
                     JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
                    WHERE x.IdComprobanteFactura = r.IdComprobante AND nc.FechaEmision < r.Nueva)
        OR EXISTS (SELECT 1 FROM regularizacionesfactura a
                    WHERE a.IdComprobante = r.IdComprobante AND a.FechaRegularizacion < r.Nueva)),
  'Lote 12: con la nueva fecha de emisión, una detracción, cuota, NC o ajuste quedaría antes de la emisión.');

-- 11. Tipo de operación: el anterior o ya el nuevo. Pasar a 0101 solo si la factura no supera
--     el monto mínimo de la detracción y su detracción no está registrada (sigue pendiente).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_tipo_operacion_resuelto;
CREATE TEMPORARY TABLE tmp_l12_tipo_operacion_resuelto (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Actual        VARCHAR(4)    NULL,
  Anterior      VARCHAR(4)    NOT NULL,
  Nuevo         VARCHAR(4)    NOT NULL,
  Total         DECIMAL(18,2) NOT NULL,
  Detraccion    VARCHAR(20)   NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_tipo_operacion_resuelto (IdComprobante, Registro, Actual, Anterior, Nuevo, Total, Detraccion)
SELECT c.IdComprobante, c.Registro, cp.TipoOperacion, t.Anterior, t.Nuevo, cp.Total, d.Estado
  FROM tmp_l12_tipo_operacion t
  JOIN tmp_l12_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
  LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote037_tipos = (SELECT COUNT(*) FROM tmp_l12_tipo_operacion);
SET @lote037_minimo = (SELECT p.Valor FROM par_parametro p WHERE p.Codigo = 'DETRACCION_MONTO_MINIMO');

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_tipos FROM tmp_l12_tipo_operacion_resuelto),
  'Lote 12: alguna factura con tipo de operación por corregir no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_tipo_operacion_resuelto
               WHERE NOT (Actual <=> Anterior OR Actual <=> Nuevo)),
  'Lote 12: una factura del lote no tiene el tipo de operación anterior ni el nuevo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_tipo_operacion_resuelto
               WHERE Nuevo = '0101'
                 AND (NOT (Total <= COALESCE(@lote037_minimo, 0)) OR Detraccion <=> 'REGISTRADA')),
  'Lote 12: una factura por pasar a 0101 supera el mínimo de la detracción o la tiene registrada.');

-- 12. Motivo de las NC (H-19): en la nota y en su primera línea, el anterior o ya el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_motivo_resuelto;
CREATE TEMPORARY TABLE tmp_l12_motivo_resuelto (
  IdNC                  INT           NOT NULL PRIMARY KEY,
  IdComprobanteConcepto INT           NULL,
  Registro              VARCHAR(100)  NOT NULL,
  MotivoActual          VARCHAR(1000) NULL,
  LineaActual           VARCHAR(2000) NULL,
  Anterior              VARCHAR(1000) NOT NULL,
  Nuevo                 VARCHAR(1000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_motivo_resuelto (IdNC, IdComprobanteConcepto, Registro, MotivoActual, LineaActual, Anterior, Nuevo)
SELECT c.IdComprobante, cc.IdComprobanteConcepto, c.Registro, n.Motivo, cc.Descripcion, t.Anterior, t.Nuevo
  FROM tmp_l12_motivo t
  JOIN tmp_l12_comprobante_resuelto c ON c.CodigoSunat = '07' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN notascredito n ON n.IdComprobanteNC = c.IdComprobante
  LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.OrdenDetalle = 1;

SET @lote037_motivos = (SELECT COUNT(*) FROM tmp_l12_motivo);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_motivos FROM tmp_l12_motivo_resuelto),
  'Lote 12: una NC con motivo por corregir no figura entre las notas del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_motivo_resuelto
     WHERE NOT (MotivoActual = Anterior COLLATE utf8mb4_bin OR MotivoActual = Nuevo COLLATE utf8mb4_bin)
        OR NOT (LineaActual = Anterior COLLATE utf8mb4_bin OR LineaActual = Nuevo COLLATE utf8mb4_bin)),
  'Lote 12: una NC del lote no tiene el motivo anterior ni el nuevo (en la nota o en su línea).');

-- 13. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_l12_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_l12_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_l12_descripcion t
  JOIN tmp_l12_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote037_descripciones = (SELECT COUNT(*) FROM tmp_l12_descripcion);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_descripciones FROM tmp_l12_descripcion_resuelta),
  'Lote 12: alguna línea con descripción no existe o su comprobante no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 12: una línea del lote no tiene la descripción anterior ni la nueva.');

-- 14. Condición de pago: todas las facturas del lote la tienen en el lote; vacía o ya la
--     nueva; una factura al contado no tiene cuotas.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_l12_condicion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Anterior      VARCHAR(10)   NULL,
  Nueva         VARCHAR(10)   NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_condicion_resuelta (IdComprobante, Registro, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, cp.CondicionPago, t.Condicion
  FROM tmp_l12_condicion t
  JOIN tmp_l12_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote037_condiciones = (SELECT COUNT(*) FROM tmp_l12_condicion);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_condiciones FROM tmp_l12_condicion_resuelta),
  'Lote 12: alguna factura con condición de pago no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_comprobante_resuelto c
               WHERE c.CodigoSunat = '01'
                 AND NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta r WHERE r.IdComprobante = c.IdComprobante)),
  'Lote 12: una factura del lote no tiene su condición de pago en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 12: una factura del lote ya tiene otra condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta c
               WHERE c.Nueva = 'CONTADO'
                 AND EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)),
  'Lote 12: una factura al contado del lote tiene cuotas.');

-- 15. Cuotas (literales del PDF): de facturas que quedan al crédito o de una NC tipo 13 cuyas
--     facturas quedan al crédito; sin superar el total de la factura; vencen después de la
--     emisión; el comprobante no tiene ninguna o ya tiene exactamente las del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_l12_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  CodigoSunat      CHAR(2)          NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_cuota_resuelta (IdComprobante, CodigoSunat, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT c.IdComprobante, c.CodigoSunat, c.Registro, t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_l12_cuota t
  JOIN tmp_l12_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote037_cuotas = (SELECT COUNT(*) FROM tmp_l12_cuota);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_cuotas FROM tmp_l12_cuota_resuelta),
  'Lote 12: algún comprobante con cuotas no figura en el lote.');

DROP TEMPORARY TABLE IF EXISTS tmp_l12_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_l12_cuota_comprobante (
  IdComprobante INT NOT NULL PRIMARY KEY,
  Cuotas        INT NOT NULL,
  Existentes    INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_cuota_comprobante (IdComprobante, Cuotas)
SELECT r.IdComprobante, COUNT(*) FROM tmp_l12_cuota_resuelta r GROUP BY r.IdComprobante;

UPDATE tmp_l12_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cuota_resuelta r
     WHERE r.CodigoSunat = '01'
       AND NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta c
                        WHERE c.IdComprobante = r.IdComprobante AND c.Nueva = 'CREDITO')),
  'Lote 12: una factura con cuotas no queda al crédito.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cuota_resuelta r
     WHERE r.CodigoSunat = '07'
       AND (NOT EXISTS (SELECT 1 FROM notascredito n WHERE n.IdComprobanteNC = r.IdComprobante AND n.CodigoTipoNota = '13')
            OR NOT EXISTS (SELECT 1 FROM notacredito_referencia x WHERE x.IdComprobanteNC = r.IdComprobante)
            OR EXISTS (SELECT 1 FROM notacredito_referencia x
                        WHERE x.IdComprobanteNC = r.IdComprobante
                          AND NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta c
                                           WHERE c.IdComprobante = x.IdComprobanteFactura AND c.Nueva = 'CREDITO')))),
  'Lote 12: una NC con cuotas no es de tipo 13 o su factura no queda al crédito.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cuota_resuelta r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
     WHERE r.FechaVencimiento <= COALESCE((SELECT f.Nueva FROM tmp_l12_fecha_resuelta f
                                            WHERE f.IdComprobante = r.IdComprobante), cp.FechaEmision)
        OR r.Monto > IF(r.CodigoSunat = '01', cp.Total,
                        (SELECT COALESCE(MAX(f.Total), 0) FROM notacredito_referencia x
                           JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                          WHERE x.IdComprobanteNC = r.IdComprobante))),
  'Lote 12: una cuota vence antes de la emisión o supera el total de su factura.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_l12_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_l12_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 12: un comprobante del lote ya tiene otras cuotas.');

-- 16. Observación: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_l12_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_l12_observacion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Actual        VARCHAR(1000) NULL,
  Nueva         VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_observacion_resuelta (IdComprobante, Registro, Actual, Nueva)
SELECT c.IdComprobante, c.Registro, cp.Observacion, t.Observacion
  FROM tmp_l12_observacion t
  JOIN tmp_l12_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote037_observaciones = (SELECT COUNT(*) FROM tmp_l12_observacion);

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_observaciones FROM tmp_l12_observacion_resuelta),
  'Lote 12: algún comprobante con observación no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_observacion_resuelta
               WHERE NOT (COALESCE(TRIM(Actual), '') = '' OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 12: un comprobante del lote ya tiene otra observación.');

-- ----------------------------------------------------------------------------- 1. razón social (H-33)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-33', 'contratantes', CONCAT('cliente ', IdContratante), 'NombreEmpresa', Actual, Nueva
  FROM tmp_l12_razon_social_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdContratante;

-- Mismo formato que la API (actualizar un cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'cliente', CAST(IdContratante AS CHAR),
       JSON_OBJECT('nombre_empresa', Actual), JSON_OBJECT('nombre_empresa', Nueva), 'migracion-037'
  FROM tmp_l12_razon_social_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdContratante;

UPDATE contratantes c
  JOIN tmp_l12_razon_social_resuelta r ON r.IdContratante = c.IdContratante
   SET c.NombreEmpresa = r.Nueva
 WHERE NOT (c.NombreEmpresa = r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 2. texto de las direcciones (H-12)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-12', 'contratantedirecciones', Registro, 'Direccion', Actual, Nueva
  FROM tmp_l12_direccion_texto_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('direccion', Actual), JSON_OBJECT('direccion', Nueva), 'migracion-037'
  FROM tmp_l12_direccion_texto_resuelta
 WHERE Actual <> Nueva COLLATE utf8mb4_bin
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_l12_direccion_texto_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Direccion = r.Nueva
 WHERE d.Direccion <> r.Nueva COLLATE utf8mb4_bin;

-- ----------------------------------------------------------------------------- 3. catálogo

INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre, Activo)
SELECT IdLineaServicio, Codigo, Nombre, 1
  FROM tmp_l12_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_l12_entregable_resuelto r
  JOIN cat_tipo_entregable e ON e.IdLineaServicio = r.IdLineaServicio AND e.Codigo = r.Codigo
   SET r.IdTipoEntregable = e.IdTipoEntregable
 WHERE r.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_entregable_resuelto WHERE IdTipoEntregable IS NULL),
  'Lote 12: no se pudo crear el tipo de entregable nuevo.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'CATALOGO', 'cat_tipo_entregable', Clave, 'Nombre', NULL, Nombre
  FROM tmp_l12_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

-- Mismo contenido que registra la API al crear un tipo de entregable.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'CREAR', 'tipo_entregable', CAST(IdTipoEntregable AS CHAR), NULL,
       JSON_OBJECT('id_linea_servicio', IdLineaServicio, 'codigo', Codigo, 'nombre', Nombre),
       'migracion-037'
  FROM tmp_l12_entregable_resuelto
 WHERE Nuevo = 1
 ORDER BY Clave;

UPDATE tmp_l12_comprobante_resuelto c
  JOIN tmp_l12_entregable_resuelto r ON r.Clave = c.CodigoNuevo
   SET c.IdNuevo = r.IdTipoEntregable
 WHERE c.IdNuevo IS NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_comprobante_resuelto WHERE IdNuevo IS NULL),
  'Lote 12: un comprobante del lote quedó sin su tipo de entregable nuevo.');

-- ----------------------------------------------------------------------------- 4. proyectos: nombre y ámbito (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_l12_auditoria;
CREATE TEMPORARY TABLE tmp_l12_auditoria (
  IdProyecto         INT              NOT NULL PRIMARY KEY,
  Caso               TINYINT UNSIGNED NOT NULL,
  NombreAntes        VARCHAR(5000)    NOT NULL,
  NombreDespues      VARCHAR(5000)    NULL,
  UbicacionesAntes   VARCHAR(1000)    NOT NULL,
  UbicacionesDespues VARCHAR(1000)    NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_auditoria (IdProyecto, Caso, NombreAntes, UbicacionesAntes)
SELECT p.IdProyecto, r.Caso, p.Nombre,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY r.Caso;

UPDATE proyectos p
  JOIN tmp_l12_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial
 WHERE p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_l12_ubicacion u
  JOIN tmp_l12_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_l12_ubicacion u
  JOIN tmp_l12_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

UPDATE tmp_l12_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreAntes), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesAntes = '', '[]',
              CONCAT('["', REPLACE(UbicacionesAntes, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreDespues), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesDespues = '', '[]',
              CONCAT('["', REPLACE(UbicacionesDespues, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       'migracion-037'
  FROM tmp_l12_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY Caso;

-- ----------------------------------------------------------------------------- 5. fusión de proyectos (H-13)

-- Los comprobantes del proyecto que se fusiona pasan al de su caso (mismo cliente).
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(IdProyecto AS CHAR), CAST(ProyectoCaso AS CHAR)
  FROM tmp_l12_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoCaso)
 ORDER BY IdComprobante;

-- Mismo formato que la API (corregir el proyecto de un comprobante).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_proyecto', IdProyecto), JSON_OBJECT('id_proyecto', ProyectoCaso), 'migracion-037'
  FROM tmp_l12_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoCaso)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l12_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoCaso
 WHERE NOT (cp.IdProyecto <=> c.ProyectoCaso);

-- El proyecto fusionado queda vacío y se elimina, con su único cliente.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_l12_fusion_resuelta z ON z.IdOrigen = cp.IdProyecto),
  'Lote 12: el proyecto fusionado aún tiene comprobantes.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
  JOIN tmp_l12_fusion_resuelta z ON z.IdOrigen = x.IdProyecto
 ORDER BY x.IdProyecto;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'proyectos', CONCAT('proyecto ', z.IdOrigen), 'Nombre', z.Nombre, NULL
  FROM tmp_l12_fusion_resuelta z
 WHERE z.IdOrigen IS NOT NULL
 ORDER BY z.IdOrigen;

-- Mismo contenido que registra la API al eliminar un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ELIMINAR', 'proyecto', CAST(z.IdOrigen AS CHAR),
       JSON_OBJECT('nombre', z.Nombre, 'id_linea_servicio', z.IdLineaServicio,
                   'clientes', JSON_ARRAY(z.IdContratante), 'ubicaciones', JSON_ARRAY()),
       NULL, 'migracion-037'
  FROM tmp_l12_fusion_resuelta z
 WHERE z.IdOrigen IS NOT NULL
 ORDER BY z.IdOrigen;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_l12_fusion_resuelta z ON z.IdOrigen = x.IdProyecto;

DELETE p FROM proyectos p
  JOIN tmp_l12_fusion_resuelta z ON z.IdOrigen = p.IdProyecto;

-- ----------------------------------------------------------------------------- 6. reasignación (H-32)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-32', 'comprobantespago', Registro, 'IdContratante',
       CAST(ClienteActual AS CHAR), CAST(ClienteNuevo AS CHAR)
  FROM tmp_l12_reasignacion_resuelta
 WHERE ClienteActual <> ClienteNuevo
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-32', 'comprobantespago', Registro, 'IdDireccion',
       CAST(DireccionActual AS CHAR), CAST(DireccionNueva AS CHAR)
  FROM tmp_l12_reasignacion_resuelta
 WHERE NOT (DireccionActual <=> DireccionNueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(ClienteActual <> ClienteNuevo, JSON_OBJECT('id_cliente', ClienteActual), JSON_OBJECT()),
         IF(NOT (DireccionActual <=> DireccionNueva), JSON_OBJECT('id_direccion', DireccionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(ClienteActual <> ClienteNuevo, JSON_OBJECT('id_cliente', ClienteNuevo), JSON_OBJECT()),
         IF(NOT (DireccionActual <=> DireccionNueva), JSON_OBJECT('id_direccion', DireccionNueva), JSON_OBJECT())),
       'migracion-037'
  FROM tmp_l12_reasignacion_resuelta
 WHERE ClienteActual <> ClienteNuevo OR NOT (DireccionActual <=> DireccionNueva)
 ORDER BY IdComprobante;

-- Cliente y dirección a la vez: las claves foráneas exigen la dirección del mismo cliente y
-- su vínculo con el proyecto.
UPDATE comprobantespago cp
  JOIN tmp_l12_reasignacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.IdContratante = r.ClienteNuevo,
       cp.IdDireccion = r.DireccionNueva
 WHERE cp.IdContratante <> r.ClienteNuevo OR NOT (cp.IdDireccion <=> r.DireccionNueva);

-- ----------------------------------------------------------------------------- 7. vínculos por quitar (H-13)

-- El cliente ya no tiene comprobantes en el proyecto: deja de estar vinculado. El proyecto
-- sigue con su cliente.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp
                JOIN tmp_l12_desvincular_resuelto d
                  ON d.IdProyecto = cp.IdProyecto AND d.IdContratante = cp.IdContratante),
  'Lote 12: el cliente que deja un proyecto aún tiene comprobantes en él.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
  JOIN tmp_l12_desvincular_resuelto d ON d.IdProyecto = x.IdProyecto AND d.IdContratante = x.IdContratante
 ORDER BY x.IdProyecto, x.IdContratante;

-- Mismo contenido que registra la API al desvincular un cliente de un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'DESASOCIAR', 'proyecto', CAST(x.IdProyecto AS CHAR),
       JSON_OBJECT('id_cliente', x.IdContratante), NULL, 'migracion-037'
  FROM proyectoxcontratante x
  JOIN tmp_l12_desvincular_resuelto d ON d.IdProyecto = x.IdProyecto AND d.IdContratante = x.IdContratante
 ORDER BY x.IdProyecto, x.IdContratante;

DELETE x FROM proyectoxcontratante x
  JOIN tmp_l12_desvincular_resuelto d ON d.IdProyecto = x.IdProyecto AND d.IdContratante = x.IdContratante;

-- ----------------------------------------------------------------------------- 8. dirección que deja de usarse (H-32)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-32', 'contratantedirecciones', Registro, 'Activa', '1', '0'
  FROM tmp_l12_direccion_inactiva_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('activa', TRUE), JSON_OBJECT('activa', FALSE), 'migracion-037'
  FROM tmp_l12_direccion_inactiva_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_l12_direccion_inactiva_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Activa = 0
 WHERE d.Activa <> 0;

-- ----------------------------------------------------------------------------- 9. entregables (catálogo)

DROP TEMPORARY TABLE IF EXISTS tmp_l12_linea;
CREATE TEMPORARY TABLE tmp_l12_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l12_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdAnterior, c.IdNuevo, c.CodigoAnterior, c.CodigoNuevo
  FROM tmp_l12_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdAnterior
 WHERE c.IdAnterior <> c.IdNuevo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_l12_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-037'
  FROM tmp_l12_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_l12_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 10. fecha de emisión (H-30)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-30', 'comprobantespago', Registro, 'FechaEmision',
       DATE_FORMAT(Actual, '%Y-%m-%d'), DATE_FORMAT(Nueva, '%Y-%m-%d')
  FROM tmp_l12_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Actual, '%Y-%m-%d')),
       JSON_OBJECT('fecha_emision', DATE_FORMAT(Nueva, '%Y-%m-%d')),
       'migracion-037'
  FROM tmp_l12_fecha_resuelta
 WHERE Actual <> Nueva
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l12_fecha_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.FechaEmision = r.Nueva
 WHERE cp.FechaEmision <> r.Nueva;

-- ----------------------------------------------------------------------------- 11. tipo de operación (H-03)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-03', 'comprobantespago', Registro, 'TipoOperacion', Actual, Nuevo
  FROM tmp_l12_tipo_operacion_resuelto
 WHERE NOT (Actual <=> Nuevo)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('tipo_operacion', Actual), JSON_OBJECT('tipo_operacion', Nuevo), 'migracion-037'
  FROM tmp_l12_tipo_operacion_resuelto
 WHERE NOT (Actual <=> Nuevo)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l12_tipo_operacion_resuelto r ON r.IdComprobante = cp.IdComprobante
   SET cp.TipoOperacion = r.Nuevo
 WHERE NOT (cp.TipoOperacion <=> r.Nuevo);

-- ----------------------------------------------------------------------------- 12. motivo de las NC (H-19)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-19', 'notascredito', Registro, 'Motivo', MotivoActual, Nuevo
  FROM tmp_l12_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-19', 'comprobanteconceptos', CONCAT(Registro, ' #1'), 'Descripcion', LineaActual, Nuevo
  FROM tmp_l12_motivo_resuelto
 WHERE NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdNC AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', MotivoActual), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', LineaActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', Nuevo), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', Nuevo), JSON_OBJECT())),
       'migracion-037'
  FROM tmp_l12_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin) OR NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

UPDATE notascredito n
  JOIN tmp_l12_motivo_resuelto r ON r.IdNC = n.IdComprobanteNC
   SET n.Motivo = r.Nuevo
 WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin);

UPDATE comprobanteconceptos cc
  JOIN tmp_l12_motivo_resuelto r ON r.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = r.Nuevo
 WHERE NOT (cc.Descripcion = r.Nuevo COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 13. descripciones (H-29)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_l12_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-037'
  FROM tmp_l12_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_l12_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 14. condición y cuotas (H-18)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_l12_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-037'
  FROM tmp_l12_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l12_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_l12_cuota_resuelta r
  JOIN tmp_l12_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-037'
  FROM tmp_l12_cuota_resuelta r
  JOIN tmp_l12_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito (o NC tipo 13) y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_l12_cuota_resuelta r
  JOIN tmp_l12_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 15. observación (H-31)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '037', 'H-31', 'comprobantespago', Registro, 'Observacion', Actual, Nueva
  FROM tmp_l12_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_037', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Actual), JSON_OBJECT('observacion', Nueva), 'migracion-037'
  FROM tmp_l12_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_l12_observacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.Observacion = r.Nueva
 WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_razon_social_resuelta r JOIN contratantes c ON c.IdContratante = r.IdContratante
               WHERE NOT (c.NombreEmpresa = r.Nueva COLLATE utf8mb4_bin)),
  'Lote 12: un cliente no quedó con la razón social de SUNAT.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_direccion_texto_resuelta r
                JOIN contratantedirecciones d ON d.IdDireccion = r.IdDireccion
               WHERE NOT (d.Direccion = r.Nueva COLLATE utf8mb4_bin) OR d.Activa <> 1 OR d.EsPrincipal <> 1),
  'Lote 12: una dirección no quedó con el texto de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_entregable_resuelto r
                LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = r.IdTipoEntregable
               WHERE NOT (e.IdLineaServicio <=> r.IdLineaServicio) OR NOT (e.Codigo <=> r.Codigo)
                  OR NOT (e.Nombre <=> r.Nombre COLLATE utf8mb4_bin) OR NOT (e.Activo <=> 1)),
  'Lote 12: el tipo de entregable nuevo no quedó en el catálogo.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_proyecto_resuelto r
                LEFT JOIN proyectos p ON p.IdProyecto = r.IdProyecto
               WHERE NOT (p.Nombre <=> r.NombreOficial COLLATE utf8mb4_bin)
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 12: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                             FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                 FROM tmp_l12_ubicacion u WHERE u.Caso = r.Caso))),
  'Lote 12: un proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
                             FROM proyectoxcontratante x WHERE x.IdProyecto = r.IdProyecto)
                          <=> CAST(r.IdContratante AS CHAR))),
  'Lote 12: un proyecto del lote no quedó vinculado solo a su cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_fusion_resuelta z JOIN proyectos p ON p.IdProyecto = z.IdOrigen),
  'Lote 12: el proyecto fusionado no se eliminó.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_l12_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> c.ClienteFinal OR NOT (cp.IdProyecto <=> c.ProyectoCaso)
                  OR NOT (cp.IdDireccion <=> c.DireccionEsperada) OR cp.IdContratoProyecto IS NOT NULL
                  OR cp.Total <> c.Total),
  'Lote 12: un comprobante no quedó con su cliente, proyecto, dirección o total.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_l12_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdNuevo)),
  'Lote 12: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_fecha_resuelta r JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE cp.FechaEmision <> r.Nueva),
  'Lote 12: una factura no quedó con la fecha de emisión de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_tipo_operacion_resuelto r JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT (cp.TipoOperacion <=> r.Nuevo)),
  'Lote 12: una factura no quedó con el tipo de operación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_motivo_resuelto r
                JOIN notascredito n ON n.IdComprobanteNC = r.IdNC
                LEFT JOIN comprobanteconceptos cc ON cc.IdComprobanteConcepto = r.IdComprobanteConcepto
               WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin) OR NOT (cc.Descripcion <=> r.Nuevo COLLATE utf8mb4_bin)),
  'Lote 12: una NC no quedó con el motivo de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN tmp_l12_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 12: una línea no quedó con la descripción de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_condicion_resuelta c JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 12: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cuota_comprobante k
     WHERE k.Cuotas <> (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante))
  AND NOT EXISTS (
    SELECT 1 FROM tmp_l12_cuota_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                        WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                          AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 12: un comprobante no quedó con las cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_observacion_resuelta r JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 12: un comprobante no quedó con la observación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_direccion_inactiva_resuelta r
                JOIN contratantedirecciones d ON d.IdDireccion = r.IdDireccion
               WHERE d.Activa <> 0
                  OR EXISTS (SELECT 1 FROM comprobantespago cp WHERE cp.IdDireccion = r.IdDireccion)),
  'Lote 12: la dirección que deja de usarse no quedó inactiva y sin comprobantes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l12_desvincular_resuelto d
                JOIN proyectoxcontratante x ON x.IdProyecto = d.IdProyecto AND x.IdContratante = d.IdContratante),
  'Lote 12: un cliente no dejó el proyecto indicado.');

-- Cada depósito que paga comprobantes del lote queda aplicado a un solo cliente.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM pagosfactura p
      JOIN tmp_l12_comprobante_resuelto c ON c.IdComprobante = p.IdComprobante
      JOIN pagosfactura o ON o.IdDepositoBancario = p.IdDepositoBancario
      JOIN comprobantespago cp ON cp.IdComprobante = o.IdComprobante
     WHERE cp.IdContratante <> c.ClienteFinal),
  'Lote 12: un depósito quedó aplicado a comprobantes de dos clientes.');

-- Lo que determina el saldo de cada comprobante no cambió; el facturado neto de cada proyecto
-- es el de sus documentos, y el de cada cliente es el nuevo.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_huella h
      JOIN comprobantespago cp ON cp.IdComprobante = h.IdComprobante
     WHERE NOT (h.Huella <=>
       CONCAT_WS('|', cp.ValorVenta, cp.Total, cp.Moneda,
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), d.MontoTotalDepositado,
                                                 d.Estado, COALESCE(d.DepositadoPor, ''), COALESCE(d.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT CONCAT_WS(':', d.Estado, COALESCE(d.MontoDetraccion, ''), COALESCE(d.MontoDepositado, ''),
                                    COALESCE(d.DepositadoPor, ''), COALESCE(d.FechaDetraccion, ''),
                                    COALESCE(d.PorcentajeDetraccion, ''))
                     FROM detracciones d WHERE d.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.IdComprobanteFactura, x.MontoAfectado)
                                       ORDER BY x.IdComprobanteNC, x.IdComprobanteFactura)
                     FROM notacredito_referencia x
                    WHERE cp.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), '')))),
  'Lote 12: cambió el total, un pago, un depósito, la detracción, una NC o un ajuste de un comprobante.');

CALL sis_exigir(
  NOT @lote037_aplica OR (SELECT COUNT(*) = @lote037_comprobantes FROM tmp_l12_huella),
  'Lote 12: falta la huella de saldo de algún comprobante del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 12: el facturado neto de un proyecto no es el de sus documentos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l12_cliente k
     WHERE k.IdContratante IS NOT NULL
       AND k.NetoNuevo <> (SELECT COALESCE(SUM(cp.Total), 0)
                             FROM comprobantespago cp
                             JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                            WHERE cp.IdContratante = k.IdContratante)
                        - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                             FROM notacredito_referencia x
                             JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                            WHERE f.IdContratante = k.IdContratante)),
  'Lote 12: el facturado neto de un cliente no quedó en el de sus PDF.');

DROP TEMPORARY TABLE tmp_l12_linea;
DROP TEMPORARY TABLE tmp_l12_auditoria;
DROP TEMPORARY TABLE tmp_l12_observacion_resuelta;
DROP TEMPORARY TABLE tmp_l12_cuota_comprobante;
DROP TEMPORARY TABLE tmp_l12_cuota_resuelta;
DROP TEMPORARY TABLE tmp_l12_condicion_resuelta;
DROP TEMPORARY TABLE tmp_l12_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_l12_motivo_resuelto;
DROP TEMPORARY TABLE tmp_l12_tipo_operacion_resuelto;
DROP TEMPORARY TABLE tmp_l12_fecha_resuelta;
DROP TEMPORARY TABLE tmp_l12_direccion_inactiva_resuelta;
DROP TEMPORARY TABLE tmp_l12_desvincular_resuelto;
DROP TEMPORARY TABLE tmp_l12_reasignacion_resuelta;
DROP TEMPORARY TABLE tmp_l12_huella;
DROP TEMPORARY TABLE tmp_l12_documento;
DROP TEMPORARY TABLE tmp_l12_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_l12_fusion_resuelta;
DROP TEMPORARY TABLE tmp_l12_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_l12_entregable_resuelto;
DROP TEMPORARY TABLE tmp_l12_direccion_texto_resuelta;
DROP TEMPORARY TABLE tmp_l12_razon_social_resuelta;
DROP TEMPORARY TABLE tmp_l12_observacion;
DROP TEMPORARY TABLE tmp_l12_cuota;
DROP TEMPORARY TABLE tmp_l12_condicion;
DROP TEMPORARY TABLE tmp_l12_descripcion;
DROP TEMPORARY TABLE tmp_l12_motivo;
DROP TEMPORARY TABLE tmp_l12_tipo_operacion;
DROP TEMPORARY TABLE tmp_l12_fecha;
DROP TEMPORARY TABLE tmp_l12_direccion_inactiva;
DROP TEMPORARY TABLE tmp_l12_reasignacion;
DROP TEMPORARY TABLE tmp_l12_comprobante;
DROP TEMPORARY TABLE tmp_l12_desvincular;
DROP TEMPORARY TABLE tmp_l12_ubicacion;
DROP TEMPORARY TABLE tmp_l12_fusion;
DROP TEMPORARY TABLE tmp_l12_proyecto;
DROP TEMPORARY TABLE tmp_l12_entregable;
DROP TEMPORARY TABLE tmp_l12_direccion_texto;
DROP TEMPORARY TABLE tmp_l12_razon_social;
DROP TEMPORARY TABLE tmp_l12_cliente;

COMMIT;
