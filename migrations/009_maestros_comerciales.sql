-- =============================================================================
-- 009_maestros_comerciales.sql
--
-- Objetivo : Maestros comerciales consistentes para facturar y para acreditar
--            experiencia en licitaciones.
--
--   Clientes (contratantes)
--   - Tipo de documento según el catálogo SUNAT 06 (`TipoDocumento`), en lugar de la
--     columna libre `Tipo` (vacía en todos los registros y sin uso en procedimientos).
--   - El RUC se valida en la base: formato y dígito verificador (módulo 11).
--   - Unicidad por (tipo, número) y bandera `Activo` (un cliente no se borra).
--
--   Direcciones (contratantedirecciones)
--   - Una sola dirección principal por cliente, garantizada por índice único.
--   - Bandera `Activa` (una dirección usada en comprobantes no se borra).
--
--   Proyectos
--   - Línea de servicio principal (`IdLineaServicio`, catálogo de la migración 003).
--   - Ámbito geográfico en `proyecto_ubicacion`: departamento (2 dígitos), provincia
--     (4) o distrito (6) del ubigeo INEI; un proyecto vial puede abarcar varios.
--   - `Servicio` (texto libre, vacío) queda obsoleta; se conserva porque la usan
--     procedimientos heredados de consulta de proyectos.
--
--   Contratos (contratosdeproyectos) y documentos
--   - Datos exigidos para acreditar experiencia: objeto del contrato, fecha de
--     suscripción y, si GM participó en consorcio, su nombre y el % de participación.
--   - Los enlaces a documentos deben ser https.
--
-- Histórico: los 93 clientes tienen RUC válido (verificado: 80 con prefijo 20 y 13 con
--            prefijo 10), por lo que quedan con TipoDocumento = '6'. Si en el entorno de
--            destino hubiera documentos que no son RUC ni DNI válidos, la migración se
--            detiene antes de modificar nada.
-- Fecha    : 2026-11-22
-- Reversión: borrar restricciones, columnas y la tabla proyecto_ubicacion agregadas;
--            recrear contratantes.Tipo (VARCHAR(10) NULL) y el índice único original.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Salvaguarda: todo documento debe ser un RUC o DNI válido para clasificarlo.
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS mig009_verificar_documentos;

DELIMITER ;;
CREATE PROCEDURE mig009_verificar_documentos()
BEGIN
  IF EXISTS (
       SELECT 1 FROM contratantes
       WHERE NroDocumento IS NULL
          OR NOT (
               REGEXP_LIKE(NroDocumento, '^[0-9]{8}$')
               OR (REGEXP_LIKE(NroDocumento, '^(10|15|16|17|20)[0-9]{9}$')
                   AND MOD(11 - MOD(
                         5 * CAST(SUBSTRING(NroDocumento, 1, 1) AS UNSIGNED)
                       + 4 * CAST(SUBSTRING(NroDocumento, 2, 1) AS UNSIGNED)
                       + 3 * CAST(SUBSTRING(NroDocumento, 3, 1) AS UNSIGNED)
                       + 2 * CAST(SUBSTRING(NroDocumento, 4, 1) AS UNSIGNED)
                       + 7 * CAST(SUBSTRING(NroDocumento, 5, 1) AS UNSIGNED)
                       + 6 * CAST(SUBSTRING(NroDocumento, 6, 1) AS UNSIGNED)
                       + 5 * CAST(SUBSTRING(NroDocumento, 7, 1) AS UNSIGNED)
                       + 4 * CAST(SUBSTRING(NroDocumento, 8, 1) AS UNSIGNED)
                       + 3 * CAST(SUBSTRING(NroDocumento, 9, 1) AS UNSIGNED)
                       + 2 * CAST(SUBSTRING(NroDocumento, 10, 1) AS UNSIGNED), 11), 10)
                       = CAST(SUBSTRING(NroDocumento, 11, 1) AS UNSIGNED)))) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Hay clientes cuyo documento no es un RUC ni un DNI válido: corregir antes de migrar.';
  END IF;
END;;
DELIMITER ;

CALL mig009_verificar_documentos();
DROP PROCEDURE mig009_verificar_documentos;

-- -----------------------------------------------------------------------------
-- Clientes
-- -----------------------------------------------------------------------------
ALTER TABLE contratantes
  ADD COLUMN TipoDocumento CHAR(1) NULL
    COMMENT 'Catálogo SUNAT 06: 6 RUC, 1 DNI, 4 carné de extranjería, 7 pasaporte, 0 no domiciliado'
    AFTER NombreEmpresa,
  ADD COLUMN Activo TINYINT(1) NOT NULL DEFAULT 1 COMMENT '0 = no se le emiten comprobantes nuevos';

UPDATE contratantes
   SET TipoDocumento = CASE WHEN LENGTH(NroDocumento) = 11 THEN '6' ELSE '1' END;

ALTER TABLE contratantes
  DROP INDEX uq_contratantes_nrodocumento,
  DROP COLUMN Tipo,
  MODIFY COLUMN NombreEmpresa VARCHAR(200) NOT NULL COMMENT 'Razón social o nombre completo',
  MODIFY COLUMN TipoDocumento CHAR(1) NOT NULL
    COMMENT 'Catálogo SUNAT 06: 6 RUC, 1 DNI, 4 carné de extranjería, 7 pasaporte, 0 no domiciliado',
  MODIFY COLUMN NroDocumento VARCHAR(20) NOT NULL,
  ADD UNIQUE KEY uq_contratantes_documento (TipoDocumento, NroDocumento),
  ADD CONSTRAINT chk_contratantes_nombre CHECK (TRIM(NombreEmpresa) <> ''),
  ADD CONSTRAINT chk_contratantes_activo CHECK (Activo IN (0, 1)),
  ADD CONSTRAINT chk_contratantes_tipo_documento CHECK (TipoDocumento IN ('0', '1', '4', '6', '7')),
  ADD CONSTRAINT chk_contratantes_dni
    CHECK (TipoDocumento <> '1' OR REGEXP_LIKE(NroDocumento, '^[0-9]{8}$')),
  ADD CONSTRAINT chk_contratantes_otros_documentos
    CHECK (TipoDocumento IN ('1', '6') OR REGEXP_LIKE(NroDocumento, '^[A-Z0-9-]{4,15}$', 'c')),
  ADD CONSTRAINT chk_contratantes_ruc CHECK (
    TipoDocumento <> '6' OR (
      REGEXP_LIKE(NroDocumento, '^(10|15|16|17|20)[0-9]{9}$')
      AND MOD(11 - MOD(
            5 * CAST(SUBSTRING(NroDocumento, 1, 1) AS UNSIGNED)
          + 4 * CAST(SUBSTRING(NroDocumento, 2, 1) AS UNSIGNED)
          + 3 * CAST(SUBSTRING(NroDocumento, 3, 1) AS UNSIGNED)
          + 2 * CAST(SUBSTRING(NroDocumento, 4, 1) AS UNSIGNED)
          + 7 * CAST(SUBSTRING(NroDocumento, 5, 1) AS UNSIGNED)
          + 6 * CAST(SUBSTRING(NroDocumento, 6, 1) AS UNSIGNED)
          + 5 * CAST(SUBSTRING(NroDocumento, 7, 1) AS UNSIGNED)
          + 4 * CAST(SUBSTRING(NroDocumento, 8, 1) AS UNSIGNED)
          + 3 * CAST(SUBSTRING(NroDocumento, 9, 1) AS UNSIGNED)
          + 2 * CAST(SUBSTRING(NroDocumento, 10, 1) AS UNSIGNED), 11), 10)
          = CAST(SUBSTRING(NroDocumento, 11, 1) AS UNSIGNED)));

-- -----------------------------------------------------------------------------
-- Direcciones. La FK hacia el cliente pasa de ON UPDATE CASCADE a RESTRICT (el Id de un
-- cliente nunca cambia): MySQL no admite CASCADE sobre la columna base de la columna
-- generada que garantiza una única dirección principal.
-- -----------------------------------------------------------------------------
ALTER TABLE contratantedirecciones
  DROP FOREIGN KEY fk_contratantedirecciones_contratante;

ALTER TABLE contratantedirecciones
  MODIFY COLUMN EsPrincipal TINYINT(1) NOT NULL DEFAULT 0,
  ADD COLUMN Activa TINYINT(1) NOT NULL DEFAULT 1
    COMMENT '0 = no se usa en comprobantes nuevos' AFTER EsPrincipal,
  ADD COLUMN PrincipalDe INT GENERATED ALWAYS AS (CASE WHEN EsPrincipal = 1 THEN IdContratante END) STORED
    COMMENT 'Técnica: hace única la dirección principal de cada cliente',
  ADD UNIQUE KEY uq_contratantedirecciones_principal (PrincipalDe),
  ADD CONSTRAINT fk_contratantedirecciones_contratante FOREIGN KEY (IdContratante)
    REFERENCES contratantes (IdContratante) ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT chk_contratantedirecciones_texto CHECK (TRIM(Direccion) <> ''),
  ADD CONSTRAINT chk_contratantedirecciones_es_principal CHECK (EsPrincipal IN (0, 1)),
  ADD CONSTRAINT chk_contratantedirecciones_activa CHECK (Activa IN (0, 1)),
  ADD CONSTRAINT chk_contratantedirecciones_principal_activa CHECK (EsPrincipal = 0 OR Activa = 1);

-- -----------------------------------------------------------------------------
-- Proyectos
-- -----------------------------------------------------------------------------
ALTER TABLE proyectos
  ADD COLUMN IdLineaServicio SMALLINT UNSIGNED NULL
    COMMENT 'Línea de servicio principal del proyecto' AFTER Nombre,
  MODIFY COLUMN Servicio VARCHAR(5000) NULL
    COMMENT 'OBSOLETA: reemplazada por IdLineaServicio; la usan procedimientos heredados',
  ADD KEY ix_proyectos_linea_servicio (IdLineaServicio),
  ADD CONSTRAINT fk_proyectos_linea_servicio FOREIGN KEY (IdLineaServicio)
    REFERENCES cat_linea_servicio (IdLineaServicio),
  ADD CONSTRAINT chk_proyectos_nombre CHECK (TRIM(Nombre) <> '');

CREATE TABLE proyecto_ubicacion (
  IdProyecto   INT        NOT NULL,
  CodigoUbigeo VARCHAR(6) NOT NULL
    COMMENT 'Ubigeo INEI: 2 dígitos = departamento, 4 = provincia, 6 = distrito',
  PRIMARY KEY (IdProyecto, CodigoUbigeo),
  CONSTRAINT fk_proyecto_ubicacion_proyecto FOREIGN KEY (IdProyecto) REFERENCES proyectos (IdProyecto),
  CONSTRAINT chk_proyecto_ubicacion_codigo
    CHECK (REGEXP_LIKE(CodigoUbigeo, '^([0-9]{2}|[0-9]{4}|[0-9]{6})$'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Ámbito geográfico de ejecución de cada proyecto';

DELIMITER ;;
CREATE TRIGGER trg_proyecto_ubicacion_bi_validar BEFORE INSERT ON proyecto_ubicacion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ubigeo u WHERE u.idubigeo LIKE CONCAT(NEW.CodigoUbigeo, '%')) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El código de ubigeo no existe en el catálogo del INEI.';
  END IF;
END;;
DELIMITER ;

-- -----------------------------------------------------------------------------
-- Contratos y documentos de contrato
-- -----------------------------------------------------------------------------
ALTER TABLE contratosdeproyectos
  ADD COLUMN ObjetoContrato VARCHAR(2000) NULL
    COMMENT 'Objeto del contrato según el documento (experiencia en licitaciones)'
    AFTER NroDocumentoProyecto,
  ADD COLUMN FechaSuscripcion DATE NULL AFTER ObjetoContrato,
  ADD COLUMN NombreConsorcio VARCHAR(200) NULL
    COMMENT 'Consorcio por el que GM contrató, si corresponde' AFTER Moneda,
  ADD COLUMN PorcentajeParticipacion DECIMAL(5,2) NULL
    COMMENT 'Participación de GM en el consorcio (%)' AFTER NombreConsorcio,
  ADD CONSTRAINT chk_contrato_consorcio
    CHECK ((NombreConsorcio IS NULL) = (PorcentajeParticipacion IS NULL)),
  ADD CONSTRAINT chk_contrato_participacion
    CHECK (PorcentajeParticipacion IS NULL OR (PorcentajeParticipacion > 0 AND PorcentajeParticipacion < 100)),
  ADD CONSTRAINT chk_contrato_suscripcion
    CHECK (FechaSuscripcion IS NULL OR FechaFin IS NULL OR FechaSuscripcion <= FechaFin);

ALTER TABLE contratodocumentos
  ADD CONSTRAINT chk_contratodocumentos_enlace
    CHECK (Hipervinculo IS NULL OR REGEXP_LIKE(Hipervinculo, '^https://[^ ]+$', 'c'));
