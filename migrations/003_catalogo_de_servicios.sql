-- =============================================================================
-- 003_catalogo_de_servicios.sql
--
-- Objetivo : Catálogo de servicios en dos niveles (aprobado 2026-11-20):
--              cat_linea_servicio   Línea de servicio (PAC, SST, Ambiental, ...)
--              cat_tipo_entregable  Tipo de entregable dentro de cada línea
--            Cada concepto (línea de detalle) de un comprobante apunta a un tipo de
--            entregable. Reemplaza al texto libre `ClasificacionServicio` (49 variantes
--            escritas a mano), que se conserva solo hasta reclasificar el histórico en
--            la fase de migración histórica y luego se retira.
--            Además, cada comprobante registra su tipo de operación SUNAT (catálogo 51):
--            una venta de activo fijo no es un servicio ni está sujeta a detracción.
-- Semilla  : derivada de las clasificaciones reales del histórico; se administra desde
--            la API (alta, edición y desactivación), nunca se borra un elemento usado.
-- Fecha    : 2026-11-20
-- Reversión: ALTER TABLE comprobanteconceptos DROP FOREIGN KEY fk_concepto_tipo_entregable,
--            DROP COLUMN IdTipoEntregable; ALTER TABLE comprobantespago DROP CHECK
--            chk_comprobante_tipo_operacion, DROP COLUMN TipoOperacion;
--            DROP TABLE cat_tipo_entregable; DROP TABLE cat_linea_servicio;
-- =============================================================================

CREATE TABLE cat_linea_servicio (
  IdLineaServicio SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  Codigo          VARCHAR(20)  NOT NULL COMMENT 'Identificador estable en mayúsculas (p. ej. PAC)',
  Nombre          VARCHAR(100) NOT NULL,
  Descripcion     VARCHAR(255) NULL,
  Activo          TINYINT(1)   NOT NULL DEFAULT 1,
  CreadoEn        DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdLineaServicio),
  UNIQUE KEY uq_cat_linea_servicio_codigo (Codigo),
  CONSTRAINT ck_cat_linea_servicio_codigo CHECK (REGEXP_LIKE(Codigo, '^[A-Z][A-Z0-9_]{1,19}$', 'c')),
  CONSTRAINT ck_cat_linea_servicio_activo CHECK (Activo IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Líneas de servicio de la empresa (nivel 1 del catálogo)';

CREATE TABLE cat_tipo_entregable (
  IdTipoEntregable SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  IdLineaServicio  SMALLINT UNSIGNED NOT NULL,
  Codigo           VARCHAR(30)  NOT NULL COMMENT 'Único dentro de la línea (p. ej. PROPUESTA_TECNICA)',
  Nombre           VARCHAR(150) NOT NULL,
  Activo           TINYINT(1)   NOT NULL DEFAULT 1,
  CreadoEn         DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdTipoEntregable),
  UNIQUE KEY uq_cat_tipo_entregable_codigo (IdLineaServicio, Codigo),
  CONSTRAINT fk_cat_tipo_entregable_linea FOREIGN KEY (IdLineaServicio)
    REFERENCES cat_linea_servicio (IdLineaServicio),
  CONSTRAINT ck_cat_tipo_entregable_codigo CHECK (REGEXP_LIKE(Codigo, '^[A-Z][A-Z0-9_]{1,29}$', 'c')),
  CONSTRAINT ck_cat_tipo_entregable_activo CHECK (Activo IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Tipos de entregable por línea de servicio (nivel 2 del catálogo)';

ALTER TABLE comprobanteconceptos
  ADD COLUMN IdTipoEntregable SMALLINT UNSIGNED NULL
    COMMENT 'Servicio facturado según el catálogo. Obligatorio en comprobantes nuevos (lo exige la API)'
    AFTER OrdenDetalle,
  ADD KEY ix_concepto_tipo_entregable (IdTipoEntregable),
  ADD CONSTRAINT fk_concepto_tipo_entregable FOREIGN KEY (IdTipoEntregable)
    REFERENCES cat_tipo_entregable (IdTipoEntregable),
  MODIFY COLUMN ClasificacionServicio VARCHAR(150) NULL
    COMMENT 'OBSOLETA: texto libre histórico. Se reclasifica a IdTipoEntregable y se retira';

ALTER TABLE comprobantespago
  ADD COLUMN TipoOperacion CHAR(4) NULL
    COMMENT 'Catálogo SUNAT 51 (0101 venta interna, 1001 sujeta a detracción). NULL solo en histórico'
    AFTER IdTipoComprobante,
  ADD CONSTRAINT chk_comprobante_tipo_operacion
    CHECK (TipoOperacion IS NULL OR REGEXP_LIKE(TipoOperacion, '^[0-9]{4}$'));

-- -----------------------------------------------------------------------------
-- Semilla: líneas de servicio
-- -----------------------------------------------------------------------------
INSERT INTO cat_linea_servicio (IdLineaServicio, Codigo, Nombre, Descripcion) VALUES
  (1, 'PAC',          'Plan de Afectaciones y Compensaciones', 'Liberación de predios e interferencias para obras de infraestructura.'),
  (2, 'SST',          'Seguridad y Salud en el Trabajo', NULL),
  (3, 'AMBIENTAL',    'Gestión Ambiental', 'Instrumentos de gestión ambiental, monitoreos y planes de cierre.'),
  (4, 'SOCIAL',       'Gestión Social', NULL),
  (5, 'PREDIAL',      'Saneamiento Predial', NULL),
  (6, 'VIAL',         'Ingeniería Vial', 'Conservación vial, estudios de impacto vial e interferencias.'),
  (7, 'SUPERVISION',  'Supervisión', NULL),
  (8, 'CAPACITACION', 'Capacitación', NULL);

-- -----------------------------------------------------------------------------
-- Semilla: tipos de entregable (GENERAL en cada línea para servicios sin detalle)
-- -----------------------------------------------------------------------------
INSERT INTO cat_tipo_entregable (IdLineaServicio, Codigo, Nombre) VALUES
  (1, 'GENERAL',                 'Servicio PAC'),
  (1, 'PROPUESTA_TECNICA',       'Propuesta técnica'),
  (1, 'INFORME_CAMPO',           'Informe de campo'),
  (1, 'TRABAJO_CAMPO',           'Trabajo de campo'),
  (1, 'EXPEDIENTE_INDIVIDUAL',   'Expedientes individuales'),
  (1, 'ESTUDIO_SOCIAL',          'Estudio social'),
  (1, 'SOCIOAMBIENTAL',          'Componente socioambiental'),
  (1, 'LOCALIZACION_SERVICIOS',  'Localización de servicios afectados'),
  (2, 'GENERAL',                 'Servicio SST'),
  (2, 'SISTEMA_CONTRA_INCENDIOS','Sistema contra incendios'),
  (2, 'MONITOREO',               'Monitoreo ocupacional'),
  (2, 'IPERC',                   'Matriz IPERC'),
  (2, 'EPP',                     'Equipos de protección personal'),
  (2, 'HOMOLOGACION',            'Homologación'),
  (3, 'GENERAL',                 'Servicio ambiental'),
  (3, 'EIA_SD',                  'Estudio de impacto ambiental semidetallado'),
  (3, 'IGA',                     'Instrumento de gestión ambiental'),
  (3, 'EVAP',                    'Evaluación ambiental preliminar'),
  (3, 'PLAN_CIERRE',             'Plan de cierre'),
  (3, 'MONITOREO',               'Monitoreo ambiental'),
  (3, 'PROPUESTA_TECNICA',       'Propuesta técnica'),
  (3, 'EXPEDIENTE_INDIVIDUAL',   'Expedientes individuales'),
  (3, 'PERMISOLOGIA',            'Permisos y autorizaciones'),
  (4, 'GENERAL',                 'Servicio social'),
  (4, 'ESTUDIO_SOCIAL',          'Estudio social'),
  (4, 'GESTION_SOCIAL',          'Gestión social'),
  (4, 'MONITOREO',               'Monitoreo socioambiental'),
  (5, 'GENERAL',                 'Saneamiento predial'),
  (6, 'GENERAL',                 'Servicio vial'),
  (6, 'CONSERVACION',            'Conservación vial'),
  (6, 'EIV',                     'Estudio de impacto vial'),
  (6, 'INTERFERENCIAS',          'Estudio de interferencias'),
  (6, 'EVALUACION_DISENO',       'Evaluación de diseño'),
  (7, 'GENERAL',                 'Supervisión'),
  (7, 'AMBIENTAL',               'Supervisión ambiental'),
  (7, 'TECNICA',                 'Supervisión técnica'),
  (8, 'CURSO',                   'Curso o taller');
