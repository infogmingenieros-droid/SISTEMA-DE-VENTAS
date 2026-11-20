-- =============================================================================
-- 004_notas_de_credito_multifactura.sql
--
-- Objetivo : Una nota de crédito (07) puede modificar una o varias facturas (01).
--            Regla SUNAT: por defecto una NC modifica un solo comprobante; si modifica
--            varios, debe consignarse la razón (sustento) de emitir una única NC.
--              notacredito_referencia  NC -> factura, con el importe que afecta a cada una
--              notascredito.SustentoMultiple  obligatorio (lo exige la API) si hay > 1
--            La referencia única `notascredito.IdComprobanteReferencia` se traslada a la
--            tabla nueva y se elimina (sin duplicidad).
-- Histórico: cada NC existente queda con su única factura y MontoAfectado = total de la
--            NC (efecto que ya tenía). Las referencias erróneas conocidas (p. ej. NC
--            E001-59/60 hacia una factura de otro cliente) se copian TAL CUAL y se
--            corrigen en la fase de migración histórica: los triggers de validación se
--            crean después de la copia y solo rigen para datos nuevos o modificados.
-- Fecha    : 2026-11-20
-- Reversión: ALTER TABLE notascredito ADD IdComprobanteReferencia INT NULL; copiar desde
--            notacredito_referencia (una fila por NC); recrear FK/índice/CHECK; borrar
--            triggers, el procedimiento de validación y la tabla nueva.
-- =============================================================================

CREATE TABLE notacredito_referencia (
  IdComprobanteNC      INT NOT NULL,
  IdComprobanteFactura INT NOT NULL,
  MontoAfectado        DECIMAL(18,2) NOT NULL
    COMMENT 'Importe total (con IGV) que la NC descuenta de esta factura, en la moneda de ambas',
  PRIMARY KEY (IdComprobanteNC, IdComprobanteFactura),
  KEY ix_nc_referencia_factura (IdComprobanteFactura),
  CONSTRAINT fk_nc_referencia_nc FOREIGN KEY (IdComprobanteNC)
    REFERENCES notascredito (IdComprobanteNC),
  CONSTRAINT fk_nc_referencia_factura FOREIGN KEY (IdComprobanteFactura)
    REFERENCES comprobantespago (IdComprobante),
  CONSTRAINT chk_nc_referencia_monto CHECK (MontoAfectado >= 0),
  CONSTRAINT chk_nc_referencia_distintos CHECK (IdComprobanteNC <> IdComprobanteFactura)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Facturas que modifica cada nota de crédito y el importe afectado';

-- Traslado del histórico: una referencia por NC con el total de la NC.
INSERT INTO notacredito_referencia (IdComprobanteNC, IdComprobanteFactura, MontoAfectado)
SELECT n.IdComprobanteNC, n.IdComprobanteReferencia, cp.Total
FROM notascredito n
JOIN comprobantespago cp ON cp.IdComprobante = n.IdComprobanteNC;

ALTER TABLE notascredito
  DROP FOREIGN KEY fk_notacredito_comprobante_referencia,
  DROP CHECK chk_notacredito_no_autorreferencia,
  DROP INDEX idx_notacredito_referencia,
  DROP COLUMN IdComprobanteReferencia,
  ADD COLUMN SustentoMultiple VARCHAR(500) NULL
    COMMENT 'Razón de emitir una única NC para varias facturas (exigencia SUNAT)'
    AFTER Motivo;

-- -----------------------------------------------------------------------------
-- Reglas protegidas en la base
-- -----------------------------------------------------------------------------
DELIMITER ;;

-- La cabecera de NC solo puede pertenecer a un comprobante tipo 07.
CREATE TRIGGER trg_notascredito_bi_solo_nc BEFORE INSERT ON notascredito
FOR EACH ROW
BEGIN
  IF (SELECT tc.CodigoSunat FROM comprobantespago cp
      JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante
      WHERE cp.IdComprobante = NEW.IdComprobanteNC) <> '07' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo un comprobante de tipo NOTA DE CREDITO (07) puede registrarse como nota de crédito.';
  END IF;
END;;

CREATE PROCEDURE sp_validar_referencia_nc(IN pNC INT, IN pFactura INT, IN pMonto DECIMAL(18,2))
BEGIN
  DECLARE vTipoFactura VARCHAR(2);
  DECLARE vClienteFactura INT;
  DECLARE vMonedaFactura CHAR(3);
  DECLARE vFechaFactura DATE;
  DECLARE vTotalFactura DECIMAL(18,2);
  DECLARE vClienteNC INT;
  DECLARE vMonedaNC CHAR(3);
  DECLARE vFechaNC DATE;

  SELECT tc.CodigoSunat, cp.IdContratante, cp.Moneda, cp.FechaEmision, cp.Total
    INTO vTipoFactura, vClienteFactura, vMonedaFactura, vFechaFactura, vTotalFactura
    FROM comprobantespago cp
    JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante
   WHERE cp.IdComprobante = pFactura;

  SELECT cp.IdContratante, cp.Moneda, cp.FechaEmision
    INTO vClienteNC, vMonedaNC, vFechaNC
    FROM comprobantespago cp
   WHERE cp.IdComprobante = pNC;

  IF vTipoFactura IS NULL OR vTipoFactura <> '01' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Una nota de crédito solo puede modificar facturas (01).';
  END IF;
  IF vClienteNC <> vClienteFactura THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La nota de crédito y la factura deben ser del mismo cliente.';
  END IF;
  IF vMonedaNC <> vMonedaFactura THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La nota de crédito y la factura deben estar en la misma moneda.';
  END IF;
  IF vFechaNC < vFechaFactura THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La nota de crédito no puede ser anterior a la factura que modifica.';
  END IF;
  -- Lo afectado por todas las NC de la factura no supera su total.
  IF pMonto + (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
               WHERE r.IdComprobanteFactura = pFactura AND r.IdComprobanteNC <> pNC)
     > vTotalFactura THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Las notas de crédito superarían el total de la factura.';
  END IF;
  -- Lo repartido entre las facturas no supera el total de la NC.
  IF pMonto + (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
               WHERE r.IdComprobanteNC = pNC AND r.IdComprobanteFactura <> pFactura)
     > (SELECT cp.Total FROM comprobantespago cp WHERE cp.IdComprobante = pNC) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La suma de importes afectados supera el total de la nota de crédito.';
  END IF;
END;;

CREATE TRIGGER trg_nc_referencia_bi_validar BEFORE INSERT ON notacredito_referencia
FOR EACH ROW
BEGIN
  CALL sp_validar_referencia_nc(NEW.IdComprobanteNC, NEW.IdComprobanteFactura, NEW.MontoAfectado);
END;;

CREATE TRIGGER trg_nc_referencia_bu_validar BEFORE UPDATE ON notacredito_referencia
FOR EACH ROW
BEGIN
  CALL sp_validar_referencia_nc(NEW.IdComprobanteNC, NEW.IdComprobanteFactura, NEW.MontoAfectado);
END;;

DELIMITER ;
