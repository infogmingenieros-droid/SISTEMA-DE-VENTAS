-- =============================================================================
-- 014_cobranzas.sql
--
-- Objetivo : Cobranzas: depósitos, aplicación de pagos, ajustes de saldo con aprobación
--            y conciliación con los estados de cuenta de las cuentas de GM (BCP, BBVA).
--
--   Depósitos (depositosbanco)
--   - Banco y fecha de abono obligatorios (verificado: ninguno de los 283 está vacío).
--   - Estado VIGENTE o ANULADO. Un depósito registrado por error se anula con su motivo,
--     no se borra. Solo se anula si no tiene pagos aplicados ni está conciliado, y un
--     depósito anulado ya no se modifica.
--   - El número de operación no se repite por banco y fecha entre los depósitos vigentes.
--   - La fecha de abono no puede ser futura (en datos nuevos o modificados: el histórico
--     tiene una fecha en 2028, H-07). El enlace al voucher es https.
--
--   Aplicaciones de pago (pagosfactura)
--   - Quién y cuándo aplicó cada pago. Solo se aplican depósitos vigentes y a facturas
--     que no estén anuladas.
--
--   Ajustes de saldo (regularizacionesfactura)
--   - Tipos: REDONDEO, COMISION_BANCARIA, DIFERENCIA_CAMBIO, PENALIDAD, COMPENSACION,
--     LIQUIDACION y OTRO.
--   - Naturaleza: FALTANTE (el cliente pagó de menos y el ajuste reduce el saldo) o
--     EXCEDENTE (pagó de más y el ajuste reconoce la diferencia).
--   - Aprobación: PENDIENTE pasa a APROBADA o RECHAZADA, y una APROBADA puede pasar a
--     ANULADA. Solo los ajustes aprobados afectan el saldo. Se registra quién solicitó,
--     resolvió y anuló. La factura, el tipo, la naturaleza y el importe no cambian
--     después del registro.
--
--   Estados de cuenta bancarios (tes_movimiento_bancario)
--   - Abonos del estado de cuenta de las cuentas corrientes o de ahorros de GM, para
--     conciliarlos con los depósitos registrados: cada abono concilia a lo sumo un
--     depósito.
--   - Un abono que no es una cobranza (p. ej., una transferencia entre cuentas propias)
--     se marca NO_COBRANZA con su motivo.
--
-- Histórico: la única regularización existente (LIQUIDACION, que ya reducía el saldo) pasa
--            de REGISTRADA a APROBADA, con naturaleza FALTANTE.
-- Fecha    : 2026-11-22
-- Reversión: borrar triggers, procedimientos, la tabla nueva y las columnas y restricciones
--            agregadas; devolver APROBADA a REGISTRADA y restaurar los CHECK anteriores.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Depósitos
-- -----------------------------------------------------------------------------
ALTER TABLE depositosbanco
  MODIFY COLUMN IdBanco INT NOT NULL,
  MODIFY COLUMN FechaAbono DATE NOT NULL,
  ADD COLUMN Estado VARCHAR(10) NOT NULL DEFAULT 'VIGENTE' COMMENT 'VIGENTE o ANULADO' AFTER Observacion,
  ADD COLUMN MotivoAnulacion VARCHAR(500) NULL AFTER Estado,
  ADD COLUMN AnuladoPor INT UNSIGNED NULL COMMENT 'Usuario que anuló el depósito',
  ADD COLUMN AnuladoEn DATETIME(6) NULL;

ALTER TABLE depositosbanco
  ADD COLUMN OperacionVigente VARCHAR(100)
    GENERATED ALWAYS AS (CASE WHEN Estado = 'VIGENTE' THEN NumeroOperacion END) STORED
    COMMENT 'Técnica: el número de operación es único entre los depósitos vigentes',
  DROP INDEX uq_depositosbanco_operacion,
  ADD UNIQUE KEY uq_depositosbanco_operacion_vigente (IdBanco, FechaAbono, OperacionVigente),
  ADD KEY ix_depositosbanco_estado (Estado, FechaAbono),
  ADD KEY ix_depositosbanco_anulado_por (AnuladoPor),
  ADD CONSTRAINT fk_depositosbanco_anulado_por FOREIGN KEY (AnuladoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT chk_depositosbanco_estado CHECK (Estado IN ('VIGENTE', 'ANULADO')),
  ADD CONSTRAINT chk_depositosbanco_anulacion
    CHECK ((Estado = 'ANULADO') = (MotivoAnulacion IS NOT NULL AND AnuladoPor IS NOT NULL AND AnuladoEn IS NOT NULL)),
  ADD CONSTRAINT chk_depositosbanco_voucher
    CHECK (HipervinculoVoucher IS NULL OR REGEXP_LIKE(HipervinculoVoucher, '^https://[^ ]+$', 'c'));

-- -----------------------------------------------------------------------------
-- Aplicaciones de pago
-- -----------------------------------------------------------------------------
ALTER TABLE pagosfactura
  ADD COLUMN AplicadoPor INT UNSIGNED NULL COMMENT 'Usuario que aplicó el pago',
  ADD COLUMN AplicadoEn DATETIME(6) NULL,
  ADD KEY ix_pagosfactura_aplicado_por (AplicadoPor),
  ADD CONSTRAINT fk_pagosfactura_aplicado_por FOREIGN KEY (AplicadoPor) REFERENCES iam_usuario (IdUsuario);

-- -----------------------------------------------------------------------------
-- Ajustes de saldo
-- -----------------------------------------------------------------------------
ALTER TABLE regularizacionesfactura
  DROP CHECK chk_regularizacion_estado,
  DROP CHECK chk_regularizacion_tipo;

UPDATE regularizacionesfactura SET Estado = 'APROBADA' WHERE Estado = 'REGISTRADA';

ALTER TABLE regularizacionesfactura
  MODIFY COLUMN TipoRegularizacion VARCHAR(30) NOT NULL
    COMMENT 'REDONDEO, COMISION_BANCARIA, DIFERENCIA_CAMBIO, PENALIDAD, COMPENSACION, LIQUIDACION, OTRO',
  MODIFY COLUMN Estado VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE'
    COMMENT 'PENDIENTE, APROBADA, RECHAZADA, ANULADA (solo APROBADA afecta el saldo)',
  ADD COLUMN Naturaleza VARCHAR(10) NOT NULL DEFAULT 'FALTANTE'
    COMMENT 'FALTANTE: el cliente pagó de menos (reduce el saldo); EXCEDENTE: pagó de más'
    AFTER TipoRegularizacion,
  ADD COLUMN SolicitadoPor INT UNSIGNED NULL COMMENT 'Usuario que registró el ajuste',
  ADD COLUMN SolicitadoEn DATETIME(6) NULL,
  ADD COLUMN ResueltoPor INT UNSIGNED NULL COMMENT 'Usuario que lo aprobó o rechazó',
  ADD COLUMN ResueltoEn DATETIME(6) NULL,
  ADD COLUMN MotivoRechazo VARCHAR(500) NULL,
  ADD COLUMN AnuladoPor INT UNSIGNED NULL,
  ADD COLUMN AnuladoEn DATETIME(6) NULL,
  ADD COLUMN MotivoAnulacion VARCHAR(500) NULL,
  ADD KEY ix_regularizacion_estado (Estado),
  ADD KEY ix_regularizacion_solicitado_por (SolicitadoPor),
  ADD KEY ix_regularizacion_resuelto_por (ResueltoPor),
  ADD KEY ix_regularizacion_anulado_por (AnuladoPor),
  ADD CONSTRAINT fk_regularizacion_solicitado_por FOREIGN KEY (SolicitadoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT fk_regularizacion_resuelto_por FOREIGN KEY (ResueltoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT fk_regularizacion_anulado_por FOREIGN KEY (AnuladoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT chk_regularizacion_estado CHECK (Estado IN ('PENDIENTE', 'APROBADA', 'RECHAZADA', 'ANULADA')),
  ADD CONSTRAINT chk_regularizacion_tipo
    CHECK (TipoRegularizacion IN ('REDONDEO', 'COMISION_BANCARIA', 'DIFERENCIA_CAMBIO', 'PENALIDAD',
                                  'COMPENSACION', 'LIQUIDACION', 'OTRO')),
  ADD CONSTRAINT chk_regularizacion_naturaleza CHECK (Naturaleza IN ('FALTANTE', 'EXCEDENTE')),
  ADD CONSTRAINT chk_regularizacion_pendiente
    CHECK (Estado <> 'PENDIENTE' OR (ResueltoPor IS NULL AND ResueltoEn IS NULL)),
  ADD CONSTRAINT chk_regularizacion_rechazo CHECK ((Estado = 'RECHAZADA') = (MotivoRechazo IS NOT NULL)),
  ADD CONSTRAINT chk_regularizacion_anulacion
    CHECK ((Estado = 'ANULADA') = (MotivoAnulacion IS NOT NULL AND AnuladoEn IS NOT NULL)),
  ADD CONSTRAINT chk_regularizacion_enlace
    CHECK (HipervinculoDocumento IS NULL OR REGEXP_LIKE(HipervinculoDocumento, '^https://[^ ]+$', 'c'));

-- La naturaleza se indica siempre en los ajustes nuevos.
ALTER TABLE regularizacionesfactura ALTER COLUMN Naturaleza DROP DEFAULT;

-- -----------------------------------------------------------------------------
-- Estados de cuenta bancarios
-- -----------------------------------------------------------------------------
CREATE TABLE tes_movimiento_bancario (
  IdMovimiento       BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  IdCuentaEmpresa    INT UNSIGNED     NOT NULL COMMENT 'Cuenta corriente o de ahorros de GM',
  FechaOperacion     DATE             NOT NULL,
  NumeroOperacion    VARCHAR(100)     NOT NULL COMMENT 'Número de operación del banco',
  Descripcion        VARCHAR(250)     NOT NULL COMMENT 'Concepto del estado de cuenta',
  Referencia         VARCHAR(150)     NULL COMMENT 'Ordenante u otra referencia del banco',
  Monto              DECIMAL(18,2)    NOT NULL COMMENT 'Abono, en la moneda de la cuenta',
  IdDepositoBancario INT              NULL COMMENT 'Depósito registrado con el que se concilió',
  Estado             VARCHAR(12)      NOT NULL DEFAULT 'PENDIENTE'
    COMMENT 'PENDIENTE, CONCILIADO, OBSERVADO, NO_COBRANZA',
  Observacion        VARCHAR(500)     NULL,
  ImportadoPor       INT UNSIGNED     NOT NULL,
  ImportadoEn        DATETIME(6)      NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  ConciliadoPor      INT UNSIGNED     NULL,
  ConciliadoEn       DATETIME(6)      NULL,
  PRIMARY KEY (IdMovimiento),
  UNIQUE KEY uq_tes_movimiento_bancario_operacion (IdCuentaEmpresa, FechaOperacion, NumeroOperacion, Monto),
  UNIQUE KEY uq_tes_movimiento_bancario_deposito (IdDepositoBancario),
  KEY ix_tes_movimiento_bancario_estado (Estado, FechaOperacion),
  KEY ix_tes_movimiento_bancario_importado_por (ImportadoPor),
  KEY ix_tes_movimiento_bancario_conciliado_por (ConciliadoPor),
  CONSTRAINT fk_tes_movimiento_bancario_cuenta FOREIGN KEY (IdCuentaEmpresa)
    REFERENCES tes_cuenta_empresa (IdCuentaEmpresa),
  CONSTRAINT fk_tes_movimiento_bancario_deposito FOREIGN KEY (IdDepositoBancario)
    REFERENCES depositosbanco (IdDepositoBancario),
  CONSTRAINT fk_tes_movimiento_bancario_importado_por FOREIGN KEY (ImportadoPor)
    REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_tes_movimiento_bancario_conciliado_por FOREIGN KEY (ConciliadoPor)
    REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_tes_movimiento_bancario_monto CHECK (Monto > 0),
  CONSTRAINT ck_tes_movimiento_bancario_textos
    CHECK (TRIM(NumeroOperacion) <> '' AND TRIM(Descripcion) <> ''),
  CONSTRAINT ck_tes_movimiento_bancario_estado
    CHECK (Estado IN ('PENDIENTE', 'CONCILIADO', 'OBSERVADO', 'NO_COBRANZA')),
  CONSTRAINT ck_tes_movimiento_bancario_conciliado
    CHECK ((Estado = 'CONCILIADO') = (IdDepositoBancario IS NOT NULL)),
  CONSTRAINT ck_tes_movimiento_bancario_no_cobranza
    CHECK (Estado <> 'NO_COBRANZA' OR Observacion IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Abonos de los estados de cuenta bancarios para conciliar con los depósitos';

-- -----------------------------------------------------------------------------
-- Reglas de integridad
-- -----------------------------------------------------------------------------
DELIMITER ;;

CREATE PROCEDURE sp_validar_fecha_abono(IN pFecha DATE)
BEGIN
  IF pFecha > DATE(UTC_TIMESTAMP() - INTERVAL 5 HOUR) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La fecha de abono del depósito no puede ser futura.';
  END IF;
END;;

CREATE TRIGGER trg_depositosbanco_bi_reglas BEFORE INSERT ON depositosbanco
FOR EACH ROW
BEGIN
  IF NEW.Estado <> 'VIGENTE' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un depósito se registra vigente.';
  END IF;
  CALL sp_validar_fecha_abono(NEW.FechaAbono);
END;;

-- La fecha solo se valida si cambia: el histórico con fechas erróneas no bloquea otras
-- correcciones.
CREATE TRIGGER trg_depositosbanco_bu_reglas BEFORE UPDATE ON depositosbanco
FOR EACH ROW
BEGIN
  IF OLD.Estado = 'ANULADO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un depósito anulado no se modifica.';
  END IF;
  IF NEW.Estado = 'ANULADO' AND EXISTS (
       SELECT 1 FROM pagosfactura pf WHERE pf.IdDepositoBancario = OLD.IdDepositoBancario) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'No se puede anular un depósito con pagos aplicados: reviértalos primero.';
  END IF;
  IF NEW.Estado = 'ANULADO' AND EXISTS (
       SELECT 1 FROM tes_movimiento_bancario m WHERE m.IdDepositoBancario = OLD.IdDepositoBancario) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'No se puede anular un depósito conciliado con el estado de cuenta.';
  END IF;
  IF NOT (NEW.FechaAbono <=> OLD.FechaAbono) THEN
    CALL sp_validar_fecha_abono(NEW.FechaAbono);
  END IF;
END;;

CREATE TRIGGER trg_pagosfactura_bi_reglas BEFORE INSERT ON pagosfactura
FOR EACH ROW
BEGIN
  IF (SELECT d.Estado FROM depositosbanco d
       WHERE d.IdDepositoBancario = NEW.IdDepositoBancario) = 'ANULADO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se aplican pagos con un depósito anulado.';
  END IF;
  IF EXISTS (
       SELECT 1
         FROM notacredito_referencia r
         JOIN notascredito n ON n.IdComprobanteNC = r.IdComprobanteNC
        WHERE r.IdComprobanteFactura = NEW.IdComprobante
          AND n.TipoAfectacion = 'ANULACION') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se aplican pagos a una factura anulada.';
  END IF;
END;;

CREATE PROCEDURE sp_validar_ajuste_saldo(IN pComprobante INT, IN pFecha DATE)
BEGIN
  DECLARE vTipo VARCHAR(10);
  DECLARE vEmision DATE;

  SELECT tc.CodigoSunat, cp.FechaEmision
    INTO vTipo, vEmision
    FROM comprobantespago cp
    JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante
   WHERE cp.IdComprobante = pComprobante;

  IF vTipo IS NULL OR vTipo <> '01' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo una factura puede tener ajustes de saldo.';
  END IF;
  IF pFecha IS NOT NULL AND pFecha < vEmision THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La fecha del ajuste no puede ser anterior a la emisión de la factura.';
  END IF;
  IF pFecha IS NOT NULL AND pFecha > DATE(UTC_TIMESTAMP() - INTERVAL 5 HOUR) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La fecha del ajuste no puede ser futura.';
  END IF;
END;;

CREATE TRIGGER trg_regularizacion_bi_reglas BEFORE INSERT ON regularizacionesfactura
FOR EACH ROW
BEGIN
  IF NEW.Estado NOT IN ('PENDIENTE', 'APROBADA') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un ajuste se registra pendiente o aprobado.';
  END IF;
  CALL sp_validar_ajuste_saldo(NEW.IdComprobante, NEW.FechaRegularizacion);
END;;

CREATE TRIGGER trg_regularizacion_bu_reglas BEFORE UPDATE ON regularizacionesfactura
FOR EACH ROW
BEGIN
  IF OLD.Estado IN ('RECHAZADA', 'ANULADA') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Un ajuste rechazado o anulado no se modifica.';
  END IF;
  IF NEW.IdComprobante <> OLD.IdComprobante
     OR NEW.MontoRegularizado <> OLD.MontoRegularizado
     OR NEW.TipoRegularizacion <> OLD.TipoRegularizacion
     OR NEW.Naturaleza <> OLD.Naturaleza THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La factura, el tipo, la naturaleza y el importe de un ajuste no se modifican.';
  END IF;
  IF NEW.Estado <> OLD.Estado
     AND NOT ((OLD.Estado = 'PENDIENTE' AND NEW.Estado IN ('APROBADA', 'RECHAZADA'))
              OR (OLD.Estado = 'APROBADA' AND NEW.Estado = 'ANULADA')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cambio de estado del ajuste no permitido.';
  END IF;
  IF NOT (NEW.FechaRegularizacion <=> OLD.FechaRegularizacion) THEN
    CALL sp_validar_ajuste_saldo(NEW.IdComprobante, NEW.FechaRegularizacion);
  END IF;
END;;

DELIMITER ;
