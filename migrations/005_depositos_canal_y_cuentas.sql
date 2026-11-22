-- =============================================================================
-- 005_depositos_canal_y_cuentas.sql
--
-- Objetivo : Trazabilidad completa de cada depósito recibido.
--            - tes_cuenta_empresa: cuentas bancarias de GM donde se reciben los cobros
--              (la tabla heredada `cuentasbancarias` es de RRHH y no se toca).
--            - depositosbanco: canal (TRANSFERENCIA, DEPOSITO_VENTANILLA, EFECTIVO,
--              CHEQUE), quién depositó (obligatorio en EFECTIVO: regla aprobada, el pago
--              en efectivo se registra solo como el depósito bancario final), cuenta de
--              destino, enlace al voucher y quién lo registró.
--            - Número de operación sin duplicados por banco y fecha.
-- Histórico: los 283 depósitos quedan con canal, cuenta y voucher en NULL; se completan
--            en la fase de migración histórica desde el Excel. La API los exige en
--            depósitos nuevos.
-- Fecha    : 2026-11-20
-- Reversión: borrar triggers, FKs, columnas nuevas de depositosbanco y tes_cuenta_empresa.
-- =============================================================================

CREATE TABLE tes_cuenta_empresa (
  IdCuentaEmpresa INT UNSIGNED NOT NULL AUTO_INCREMENT,
  IdBanco         INT          NOT NULL,
  Moneda          CHAR(3)      NOT NULL,
  TipoCuenta      VARCHAR(15)  NOT NULL COMMENT 'CORRIENTE, AHORROS, DETRACCIONES (Banco de la Nación)',
  NumeroCuenta    VARCHAR(30)  NOT NULL,
  CCI             CHAR(20)     NULL COMMENT 'Código de cuenta interbancario (20 dígitos)',
  Descripcion     VARCHAR(150) NULL,
  Activa          TINYINT(1)   NOT NULL DEFAULT 1,
  CreadoEn        DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdCuentaEmpresa),
  UNIQUE KEY uq_tes_cuenta_empresa_numero (IdBanco, NumeroCuenta),
  KEY ix_tes_cuenta_empresa_moneda (Moneda),
  CONSTRAINT fk_tes_cuenta_empresa_banco FOREIGN KEY (IdBanco) REFERENCES bancos (IdBanco),
  CONSTRAINT fk_tes_cuenta_empresa_moneda FOREIGN KEY (Moneda) REFERENCES monedas (CodigoMoneda),
  CONSTRAINT ck_tes_cuenta_empresa_tipo CHECK (TipoCuenta IN ('CORRIENTE', 'AHORROS', 'DETRACCIONES')),
  CONSTRAINT ck_tes_cuenta_empresa_numero CHECK (REGEXP_LIKE(NumeroCuenta, '^[0-9-]{6,30}$')),
  CONSTRAINT ck_tes_cuenta_empresa_cci CHECK (CCI IS NULL OR REGEXP_LIKE(CCI, '^[0-9]{20}$')),
  CONSTRAINT ck_tes_cuenta_empresa_activa CHECK (Activa IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Cuentas bancarias de la empresa que reciben cobros';

ALTER TABLE depositosbanco
  ADD COLUMN IdCuentaEmpresa INT UNSIGNED NULL
    COMMENT 'Cuenta de GM que recibió el abono' AFTER IdBanco,
  ADD COLUMN Canal VARCHAR(20) NULL
    COMMENT 'TRANSFERENCIA, DEPOSITO_VENTANILLA, EFECTIVO, CHEQUE. NULL solo en histórico'
    AFTER NumeroOperacion,
  ADD COLUMN DepositadoPor VARCHAR(150) NULL
    COMMENT 'Persona que realizó el depósito (obligatorio si el canal es EFECTIVO)' AFTER Canal,
  ADD COLUMN HipervinculoVoucher VARCHAR(1000) NULL
    COMMENT 'Enlace al voucher o constancia de la operación' AFTER DepositadoPor,
  ADD COLUMN Observacion VARCHAR(500) NULL AFTER HipervinculoVoucher,
  ADD COLUMN RegistradoPor INT UNSIGNED NULL COMMENT 'Usuario del sistema que lo registró',
  ADD COLUMN RegistradoEn DATETIME(6) NULL,
  ADD KEY ix_depositosbanco_cuenta (IdCuentaEmpresa),
  ADD KEY ix_depositosbanco_registrado_por (RegistradoPor),
  ADD UNIQUE KEY uq_depositosbanco_operacion (IdBanco, FechaAbono, NumeroOperacion),
  ADD CONSTRAINT fk_depositosbanco_cuenta FOREIGN KEY (IdCuentaEmpresa)
    REFERENCES tes_cuenta_empresa (IdCuentaEmpresa),
  ADD CONSTRAINT fk_depositosbanco_registrado_por FOREIGN KEY (RegistradoPor)
    REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT chk_depositosbanco_canal
    CHECK (Canal IS NULL OR Canal IN ('TRANSFERENCIA', 'DEPOSITO_VENTANILLA', 'EFECTIVO', 'CHEQUE')),
  ADD CONSTRAINT chk_depositosbanco_efectivo
    CHECK (Canal IS NULL OR Canal <> 'EFECTIVO'
           OR (DepositadoPor IS NOT NULL AND TRIM(DepositadoPor) <> '')),
  ADD CONSTRAINT chk_depositosbanco_operacion
    CHECK (NumeroOperacion IS NULL OR TRIM(NumeroOperacion) <> '');

-- -----------------------------------------------------------------------------
-- La cuenta de destino debe ser del mismo banco y moneda que el depósito.
-- -----------------------------------------------------------------------------
DELIMITER ;;

CREATE PROCEDURE sp_validar_cuenta_deposito(IN pCuenta INT UNSIGNED, IN pBanco INT, IN pMoneda CHAR(3))
BEGIN
  IF pCuenta IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM tes_cuenta_empresa c
       WHERE c.IdCuentaEmpresa = pCuenta AND c.IdBanco = pBanco AND c.Moneda = pMoneda) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La cuenta de destino no corresponde al banco o a la moneda del depósito.';
  END IF;
END;;

CREATE TRIGGER trg_depositosbanco_bi_cuenta BEFORE INSERT ON depositosbanco
FOR EACH ROW
BEGIN
  CALL sp_validar_cuenta_deposito(NEW.IdCuentaEmpresa, NEW.IdBanco, NEW.Moneda);
END;;

CREATE TRIGGER trg_depositosbanco_bu_cuenta BEFORE UPDATE ON depositosbanco
FOR EACH ROW
BEGIN
  CALL sp_validar_cuenta_deposito(NEW.IdCuentaEmpresa, NEW.IdBanco, NEW.Moneda);
END;;

DELIMITER ;
