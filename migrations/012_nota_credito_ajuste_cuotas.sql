-- =============================================================================
-- 012_nota_credito_ajuste_cuotas.sql
--
-- Objetivo : Habilitar la nota de crédito tipo 13 del catálogo SUNAT 09, "ajustes de
--            montos y/o fechas de pago" (aprobado por Contabilidad, 2026-11-23):
--            - Solo modifica facturas emitidas al crédito.
--            - No altera el valor de venta ni el IGV: su importe es 0.00.
--            - Reprograma el cronograma de cuotas pendientes. Las cuotas nuevas se
--              registran en la propia nota (comprobante_cuota): la factura conserva las
--              cuotas con que se emitió y el cronograma vigente es el de su última nota 13.
-- Fecha    : 2026-11-23
-- Reversión: restituir las restricciones sin '13', el trigger de cuotas y el procedimiento
--            sp_validar_referencia_nc de las migraciones 004 y 011.
-- =============================================================================

ALTER TABLE notascredito
  DROP CHECK chk_notacredito_codigo_tipo_nota,
  ADD CONSTRAINT chk_notacredito_codigo_tipo_nota
    CHECK (CodigoTipoNota IS NULL
           OR CodigoTipoNota IN ('01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '13'));

ALTER TABLE fac_borrador
  DROP CHECK ck_fac_borrador_tipo_nota,
  ADD CONSTRAINT ck_fac_borrador_tipo_nota
    CHECK (CodigoTipoNota IS NULL
           OR CodigoTipoNota IN ('01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '13'));

DROP TRIGGER IF EXISTS trg_comprobante_cuota_bi_validar;
DROP PROCEDURE IF EXISTS sp_validar_referencia_nc;

DELIMITER ;;

-- Cuotas: de una factura al crédito o, como nuevo cronograma, de una nota tipo 13.
CREATE TRIGGER trg_comprobante_cuota_bi_validar BEFORE INSERT ON comprobante_cuota
FOR EACH ROW
BEGIN
  DECLARE vTipo VARCHAR(2);
  DECLARE vCondicion VARCHAR(10);
  DECLARE vEmision DATE;

  SELECT tc.CodigoSunat, cp.CondicionPago, cp.FechaEmision
    INTO vTipo, vCondicion, vEmision
    FROM comprobantespago cp
    JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante
   WHERE cp.IdComprobante = NEW.IdComprobante;

  IF vTipo = '01' THEN
    IF vCondicion IS NULL OR vCondicion <> 'CREDITO' THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Solo una factura al crédito puede tener cuotas.';
    END IF;
  ELSEIF vTipo = '07' THEN
    IF NOT EXISTS (SELECT 1 FROM notascredito n
                   WHERE n.IdComprobanteNC = NEW.IdComprobante AND n.CodigoTipoNota = '13') THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Solo una nota de crédito tipo 13 puede registrar un nuevo cronograma de cuotas.';
    END IF;
  ELSE
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo una factura al crédito puede tener cuotas.';
  END IF;
  IF NEW.FechaVencimiento <= vEmision THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El vencimiento de una cuota debe ser posterior a la fecha de emisión.';
  END IF;
END;;

-- Igual que en la migración 004, más las reglas de la nota tipo 13.
CREATE PROCEDURE sp_validar_referencia_nc(IN pNC INT, IN pFactura INT, IN pMonto DECIMAL(18,2))
BEGIN
  DECLARE vTipoFactura VARCHAR(2);
  DECLARE vClienteFactura INT;
  DECLARE vMonedaFactura CHAR(3);
  DECLARE vFechaFactura DATE;
  DECLARE vTotalFactura DECIMAL(18,2);
  DECLARE vCondicionFactura VARCHAR(10);
  DECLARE vClienteNC INT;
  DECLARE vMonedaNC CHAR(3);
  DECLARE vFechaNC DATE;
  DECLARE vCodigoNota CHAR(2);

  SELECT tc.CodigoSunat, cp.IdContratante, cp.Moneda, cp.FechaEmision, cp.Total, cp.CondicionPago
    INTO vTipoFactura, vClienteFactura, vMonedaFactura, vFechaFactura, vTotalFactura, vCondicionFactura
    FROM comprobantespago cp
    JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante
   WHERE cp.IdComprobante = pFactura;

  SELECT cp.IdContratante, cp.Moneda, cp.FechaEmision
    INTO vClienteNC, vMonedaNC, vFechaNC
    FROM comprobantespago cp
   WHERE cp.IdComprobante = pNC;

  SELECT n.CodigoTipoNota INTO vCodigoNota FROM notascredito n WHERE n.IdComprobanteNC = pNC;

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
  IF vCodigoNota = '13' THEN
    IF vCondicionFactura IS NULL OR vCondicionFactura <> 'CREDITO' THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Una nota tipo 13 solo modifica facturas emitidas al crédito.';
    END IF;
    IF pMonto <> 0 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Una nota tipo 13 no altera importes: su monto afectado es 0.00.';
    END IF;
  END IF;
  IF pMonto + (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
               WHERE r.IdComprobanteFactura = pFactura AND r.IdComprobanteNC <> pNC)
     > vTotalFactura THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Las notas de crédito superarían el total de la factura.';
  END IF;
  IF pMonto + (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
               WHERE r.IdComprobanteNC = pNC AND r.IdComprobanteFactura <> pFactura)
     > (SELECT cp.Total FROM comprobantespago cp WHERE cp.IdComprobante = pNC) THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'La suma de importes afectados supera el total de la nota de crédito.';
  END IF;
END;;

DELIMITER ;
