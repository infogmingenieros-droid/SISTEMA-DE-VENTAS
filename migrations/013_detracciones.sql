-- =============================================================================
-- 013_detracciones.sql
--
-- Objetivo : Gestión completa de las detracciones (SPOT) de las facturas.
--
--   Constancias (detracciones)
--   - Monto efectivamente depositado (puede diferir del calculado), quién depositó
--     (CLIENTE = usuario del servicio; PROVEEDOR = GM, autodetracción) y quién y cuándo
--     registró la constancia. El número de constancia es único (verificado: los 185
--     existentes son distintos) y su enlace, https.
--   - La fecha de depósito no puede ser anterior a la emisión de la factura (para datos
--     nuevos o modificados; el histórico tiene fechas erróneas que se corrigen en la
--     migración histórica).
--
--   Extracto de la cuenta de detracciones (tes_movimiento_detraccion)
--   - Depósitos informados por el Banco de la Nación / SUNAT para conciliarlos con las
--     detracciones de las facturas: cada depósito concilia a lo sumo una detracción.
--
--   Días hábiles (par_feriado)
--   - Feriados y días no laborables para calcular los vencimientos de depósito
--     (R.S. 183-2004/SUNAT, art. 16): quinto día hábil del mes siguiente (cliente) o
--     quinto día hábil siguiente a recibir el total (proveedor, autodetracción).
--     Semilla: feriados nacionales 2024-2027 (Decreto Legislativo 713 y leyes que lo
--     amplían); el Administrador mantiene la tabla.
--
-- Histórico: las 175 detracciones REGISTRADAS registraron un solo monto, el de su
--            constancia: se copia como monto depositado. Quién depositó queda en NULL
--            (se completa en la migración histórica).
-- Fecha    : 2026-11-23
-- Reversión: borrar triggers, tablas nuevas y columnas y restricciones agregadas.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Constancias de depósito
-- -----------------------------------------------------------------------------
ALTER TABLE detracciones
  ADD COLUMN MontoDepositado DECIMAL(18,2) NULL
    COMMENT 'Importe depositado según la constancia (en soles)' AFTER MontoDetraccion,
  ADD COLUMN DepositadoPor VARCHAR(10) NULL
    COMMENT 'CLIENTE (usuario del servicio) o PROVEEDOR (GM: autodetracción)' AFTER FechaDetraccion,
  ADD COLUMN RegistradoPor INT UNSIGNED NULL COMMENT 'Usuario que registró la constancia',
  ADD COLUMN RegistradoEn DATETIME(6) NULL,
  ADD UNIQUE KEY uq_detracciones_constancia (NumeroConstancia),
  ADD KEY ix_detracciones_estado (Estado),
  ADD KEY ix_detracciones_registrado_por (RegistradoPor),
  ADD CONSTRAINT fk_detracciones_registrado_por FOREIGN KEY (RegistradoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT chk_detraccion_depositado_por
    CHECK (DepositadoPor IS NULL OR DepositadoPor IN ('CLIENTE', 'PROVEEDOR')),
  ADD CONSTRAINT chk_detraccion_monto_depositado
    CHECK (MontoDepositado IS NULL OR MontoDepositado > 0),
  ADD CONSTRAINT chk_detraccion_enlace
    CHECK (HipervinculoDetraccion IS NULL OR REGEXP_LIKE(HipervinculoDetraccion, '^https://[^ ]+$', 'c'));

UPDATE detracciones SET MontoDepositado = MontoDetraccion WHERE Estado = 'REGISTRADA';

ALTER TABLE detracciones
  ADD CONSTRAINT chk_detraccion_deposito_segun_estado
    CHECK ((Estado = 'REGISTRADA' AND MontoDepositado IS NOT NULL)
           OR (Estado <> 'REGISTRADA' AND MontoDepositado IS NULL AND DepositadoPor IS NULL));

DELIMITER ;;

CREATE PROCEDURE sp_validar_fecha_detraccion(IN pComprobante INT, IN pFecha DATE)
BEGIN
  IF pFecha IS NOT NULL
     AND pFecha < (SELECT cp.FechaEmision FROM comprobantespago cp WHERE cp.IdComprobante = pComprobante) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La fecha del depósito de detracción no puede ser anterior a la emisión de la factura.';
  END IF;
  IF pFecha IS NOT NULL AND pFecha > DATE(UTC_TIMESTAMP() - INTERVAL 5 HOUR) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La fecha del depósito de detracción no puede ser futura.';
  END IF;
END;;

CREATE TRIGGER trg_detracciones_bi_fecha BEFORE INSERT ON detracciones
FOR EACH ROW
BEGIN
  CALL sp_validar_fecha_detraccion(NEW.IdComprobante, NEW.FechaDetraccion);
END;;

-- Solo si la fecha cambia: el histórico con fechas erróneas no bloquea otras correcciones.
CREATE TRIGGER trg_detracciones_bu_fecha BEFORE UPDATE ON detracciones
FOR EACH ROW
BEGIN
  IF NOT (NEW.FechaDetraccion <=> OLD.FechaDetraccion) THEN
    CALL sp_validar_fecha_detraccion(NEW.IdComprobante, NEW.FechaDetraccion);
  END IF;
END;;

DELIMITER ;

-- -----------------------------------------------------------------------------
-- Extracto de la cuenta de detracciones
-- -----------------------------------------------------------------------------
CREATE TABLE tes_movimiento_detraccion (
  IdMovimiento       BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  IdCuentaEmpresa    INT UNSIGNED     NULL COMMENT 'Cuenta de detracciones de GM (Banco de la Nación)',
  NumeroConstancia   VARCHAR(100)     NOT NULL,
  FechaDeposito      DATE             NOT NULL,
  Monto              DECIMAL(18,2)    NOT NULL COMMENT 'En soles',
  RucDepositante     CHAR(11)         NULL COMMENT 'RUC de quien depositó (cliente o GM)',
  CodigoBienServicio CHAR(3)          NULL,
  PeriodoTributario  CHAR(6)          NULL COMMENT 'AAAAMM',
  SerieComprobante   VARCHAR(4)       NULL COMMENT 'Comprobante informado en el depósito, si figura',
  NumeroComprobante  INT UNSIGNED     NULL,
  IdDetraccion       INT              NULL COMMENT 'Detracción con la que se concilió',
  Estado             VARCHAR(10)      NOT NULL DEFAULT 'PENDIENTE' COMMENT 'PENDIENTE, CONCILIADO, OBSERVADO',
  Observacion        VARCHAR(500)     NULL,
  ImportadoPor       INT UNSIGNED     NOT NULL,
  ImportadoEn        DATETIME(6)      NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  ConciliadoPor      INT UNSIGNED     NULL,
  ConciliadoEn       DATETIME(6)      NULL,
  PRIMARY KEY (IdMovimiento),
  UNIQUE KEY uq_tes_movimiento_detraccion_constancia (NumeroConstancia),
  UNIQUE KEY uq_tes_movimiento_detraccion_detraccion (IdDetraccion),
  KEY ix_tes_movimiento_detraccion_estado (Estado, FechaDeposito),
  KEY ix_tes_movimiento_detraccion_cuenta (IdCuentaEmpresa),
  KEY ix_tes_movimiento_detraccion_importado_por (ImportadoPor),
  KEY ix_tes_movimiento_detraccion_conciliado_por (ConciliadoPor),
  CONSTRAINT fk_tes_movimiento_detraccion_cuenta FOREIGN KEY (IdCuentaEmpresa)
    REFERENCES tes_cuenta_empresa (IdCuentaEmpresa),
  CONSTRAINT fk_tes_movimiento_detraccion_detraccion FOREIGN KEY (IdDetraccion)
    REFERENCES detracciones (IdDetraccion),
  CONSTRAINT fk_tes_movimiento_detraccion_importado_por FOREIGN KEY (ImportadoPor)
    REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_tes_movimiento_detraccion_conciliado_por FOREIGN KEY (ConciliadoPor)
    REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_tes_movimiento_detraccion_monto CHECK (Monto > 0),
  CONSTRAINT ck_tes_movimiento_detraccion_estado CHECK (Estado IN ('PENDIENTE', 'CONCILIADO', 'OBSERVADO')),
  CONSTRAINT ck_tes_movimiento_detraccion_conciliado
    CHECK ((Estado <> 'CONCILIADO' OR IdDetraccion IS NOT NULL) AND (Estado <> 'PENDIENTE' OR IdDetraccion IS NULL)),
  CONSTRAINT ck_tes_movimiento_detraccion_ruc CHECK (RucDepositante IS NULL OR REGEXP_LIKE(RucDepositante, '^[0-9]{11}$')),
  CONSTRAINT ck_tes_movimiento_detraccion_periodo
    CHECK (PeriodoTributario IS NULL OR REGEXP_LIKE(PeriodoTributario, '^20[0-9]{2}(0[1-9]|1[0-2])$')),
  CONSTRAINT ck_tes_movimiento_detraccion_comprobante
    CHECK ((SerieComprobante IS NULL) = (NumeroComprobante IS NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Depósitos de la cuenta de detracciones para conciliar con las facturas';

-- -----------------------------------------------------------------------------
-- Feriados y días no laborables
-- -----------------------------------------------------------------------------
CREATE TABLE par_feriado (
  Fecha       DATE         NOT NULL,
  Descripcion VARCHAR(100) NOT NULL,
  Tipo        VARCHAR(12)  NOT NULL DEFAULT 'FERIADO' COMMENT 'FERIADO o NO_LABORABLE',
  CreadoEn    DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (Fecha),
  CONSTRAINT ck_par_feriado_tipo CHECK (Tipo IN ('FERIADO', 'NO_LABORABLE'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Días inhábiles para el cálculo de plazos';

INSERT INTO par_feriado (Fecha, Descripcion) VALUES
  ('2024-01-01', 'Año Nuevo'), ('2024-03-28', 'Jueves Santo'), ('2024-03-29', 'Viernes Santo'),
  ('2024-05-01', 'Día del Trabajo'), ('2024-06-07', 'Batalla de Arica y Día de la Bandera'),
  ('2024-06-29', 'San Pedro y San Pablo'), ('2024-07-23', 'Día de la Fuerza Aérea del Perú'),
  ('2024-07-28', 'Fiestas Patrias'), ('2024-07-29', 'Fiestas Patrias'), ('2024-08-06', 'Batalla de Junín'),
  ('2024-08-30', 'Santa Rosa de Lima'), ('2024-10-08', 'Combate de Angamos'), ('2024-11-01', 'Todos los Santos'),
  ('2024-12-08', 'Inmaculada Concepción'), ('2024-12-09', 'Batalla de Ayacucho'), ('2024-12-25', 'Navidad'),
  ('2025-01-01', 'Año Nuevo'), ('2025-04-17', 'Jueves Santo'), ('2025-04-18', 'Viernes Santo'),
  ('2025-05-01', 'Día del Trabajo'), ('2025-06-07', 'Batalla de Arica y Día de la Bandera'),
  ('2025-06-29', 'San Pedro y San Pablo'), ('2025-07-23', 'Día de la Fuerza Aérea del Perú'),
  ('2025-07-28', 'Fiestas Patrias'), ('2025-07-29', 'Fiestas Patrias'), ('2025-08-06', 'Batalla de Junín'),
  ('2025-08-30', 'Santa Rosa de Lima'), ('2025-10-08', 'Combate de Angamos'), ('2025-11-01', 'Todos los Santos'),
  ('2025-12-08', 'Inmaculada Concepción'), ('2025-12-09', 'Batalla de Ayacucho'), ('2025-12-25', 'Navidad'),
  ('2026-01-01', 'Año Nuevo'), ('2026-04-02', 'Jueves Santo'), ('2026-04-03', 'Viernes Santo'),
  ('2026-05-01', 'Día del Trabajo'), ('2026-06-07', 'Batalla de Arica y Día de la Bandera'),
  ('2026-06-29', 'San Pedro y San Pablo'), ('2026-07-23', 'Día de la Fuerza Aérea del Perú'),
  ('2026-07-28', 'Fiestas Patrias'), ('2026-07-29', 'Fiestas Patrias'), ('2026-08-06', 'Batalla de Junín'),
  ('2026-08-30', 'Santa Rosa de Lima'), ('2026-10-08', 'Combate de Angamos'), ('2026-11-01', 'Todos los Santos'),
  ('2026-12-08', 'Inmaculada Concepción'), ('2026-12-09', 'Batalla de Ayacucho'), ('2026-12-25', 'Navidad'),
  ('2027-01-01', 'Año Nuevo'), ('2027-03-25', 'Jueves Santo'), ('2027-03-26', 'Viernes Santo'),
  ('2027-05-01', 'Día del Trabajo'), ('2027-06-07', 'Batalla de Arica y Día de la Bandera'),
  ('2027-06-29', 'San Pedro y San Pablo'), ('2027-07-23', 'Día de la Fuerza Aérea del Perú'),
  ('2027-07-28', 'Fiestas Patrias'), ('2027-07-29', 'Fiestas Patrias'), ('2027-08-06', 'Batalla de Junín'),
  ('2027-08-30', 'Santa Rosa de Lima'), ('2027-10-08', 'Combate de Angamos'), ('2027-11-01', 'Todos los Santos'),
  ('2027-12-08', 'Inmaculada Concepción'), ('2027-12-09', 'Batalla de Ayacucho'), ('2027-12-25', 'Navidad');
