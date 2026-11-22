-- =============================================================================
-- 011_facturacion.sql
--
-- Objetivo : Emisión de facturas (01) y notas de crédito (07).
--
--   Borradores (fac_borrador y detalle)
--   - Ventas prepara el comprobante como borrador; Contabilidad lo emite. Un borrador
--     no tiene número: el comprobante existe en `comprobantespago` solo desde su
--     emisión, cuando recibe serie y correlativo. Así el registro de comprobantes
--     contiene únicamente documentos emitidos, igual que en SUNAT.
--   - Estados: BORRADOR -> EMITIDO (con su comprobante) o DESCARTADO (con motivo).
--
--   Comprobante emitido (comprobantespago)
--   - Copia de los datos del adquirente al emitir (tipo y número de documento, razón
--     social y dirección): el comprobante conserva los datos con que se emitió aunque
--     el maestro de clientes cambie después.
--   - Enlaces al XML y al CDR de SUNAT, además del PDF, siempre por https.
--   - Quién y cuándo registró la emisión.
--   - Tipo de cambio obligatorio en dólares y ausente en soles.
--
--   Cuotas (comprobante_cuota)
--   - Forma de pago al crédito (R.S. 193-2020/SUNAT): cada cuota con su vencimiento y
--     monto. Solo para facturas al crédito y con vencimiento posterior a la emisión.
--
--   Notas de crédito
--   - Código del tipo de nota según el catálogo SUNAT 09 (`CodigoTipoNota`).
--
-- Histórico: los 402 comprobantes quedan con los datos del adquirente, XML, CDR y
--            emisor en NULL (se muestran los del maestro). Todos sus enlaces son https
--            y la única factura en dólares tiene tipo de cambio (verificado).
-- Fecha    : 2026-11-23
-- Reversión: borrar triggers, tablas nuevas y las columnas y restricciones agregadas.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Comprobantes emitidos
-- -----------------------------------------------------------------------------
ALTER TABLE comprobantespago
  ADD COLUMN ClienteTipoDocumento CHAR(1) NULL
    COMMENT 'Copia al emitir: tipo de documento del adquirente (cat. SUNAT 06)' AFTER IdContratante,
  ADD COLUMN ClienteNumeroDocumento VARCHAR(20) NULL
    COMMENT 'Copia al emitir: número de documento del adquirente' AFTER ClienteTipoDocumento,
  ADD COLUMN ClienteRazonSocial VARCHAR(200) NULL
    COMMENT 'Copia al emitir: razón social o nombre del adquirente' AFTER ClienteNumeroDocumento,
  ADD COLUMN ClienteDireccion VARCHAR(300) NULL
    COMMENT 'Copia al emitir: dirección del adquirente consignada' AFTER ClienteRazonSocial,
  ADD COLUMN HipervinculoXml VARCHAR(1000) NULL COMMENT 'Enlace al XML firmado' AFTER HipervinculoComprobante,
  ADD COLUMN HipervinculoCdr VARCHAR(1000) NULL COMMENT 'Enlace a la constancia de recepción de SUNAT' AFTER HipervinculoXml,
  ADD COLUMN EmitidoPor INT UNSIGNED NULL COMMENT 'Usuario que registró la emisión',
  ADD COLUMN EmitidoEn DATETIME(6) NULL COMMENT 'Momento del registro de la emisión (UTC)',
  ADD KEY ix_comprobante_emitido_por (EmitidoPor),
  ADD KEY ix_comprobante_fecha (FechaEmision),
  ADD CONSTRAINT fk_comprobante_emitido_por FOREIGN KEY (EmitidoPor) REFERENCES iam_usuario (IdUsuario),
  ADD CONSTRAINT chk_comprobante_cliente_tipo_documento
    CHECK (ClienteTipoDocumento IS NULL OR ClienteTipoDocumento IN ('0', '1', '4', '6', '7')),
  ADD CONSTRAINT chk_comprobante_cliente_completo
    CHECK ((ClienteTipoDocumento IS NULL) = (ClienteNumeroDocumento IS NULL)
           AND (ClienteNumeroDocumento IS NULL) = (ClienteRazonSocial IS NULL)),
  ADD CONSTRAINT chk_comprobante_enlace_pdf
    CHECK (HipervinculoComprobante IS NULL OR REGEXP_LIKE(HipervinculoComprobante, '^https://[^ ]+$', 'c')),
  ADD CONSTRAINT chk_comprobante_enlace_xml
    CHECK (HipervinculoXml IS NULL OR REGEXP_LIKE(HipervinculoXml, '^https://[^ ]+$', 'c')),
  ADD CONSTRAINT chk_comprobante_enlace_cdr
    CHECK (HipervinculoCdr IS NULL OR REGEXP_LIKE(HipervinculoCdr, '^https://[^ ]+$', 'c')),
  ADD CONSTRAINT chk_comprobante_tipocambio_moneda
    CHECK ((Moneda = 'PEN' AND TipoCambio IS NULL) OR (Moneda <> 'PEN' AND TipoCambio IS NOT NULL));

-- -----------------------------------------------------------------------------
-- Cuotas de las facturas al crédito
-- -----------------------------------------------------------------------------
CREATE TABLE comprobante_cuota (
  IdComprobante    INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL COMMENT 'En la moneda del comprobante',
  PRIMARY KEY (IdComprobante, NumeroCuota),
  KEY ix_comprobante_cuota_vencimiento (FechaVencimiento),
  CONSTRAINT fk_comprobante_cuota_comprobante FOREIGN KEY (IdComprobante)
    REFERENCES comprobantespago (IdComprobante),
  CONSTRAINT chk_comprobante_cuota_numero CHECK (NumeroCuota BETWEEN 1 AND 99),
  CONSTRAINT chk_comprobante_cuota_monto CHECK (Monto > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Cuotas de pago de las facturas al crédito (R.S. 193-2020/SUNAT)';

DELIMITER ;;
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

  IF vTipo <> '01' OR vCondicion IS NULL OR vCondicion <> 'CREDITO' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo una factura al crédito puede tener cuotas.';
  END IF;
  IF NEW.FechaVencimiento <= vEmision THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El vencimiento de una cuota debe ser posterior a la fecha de emisión.';
  END IF;
END;;
DELIMITER ;

-- -----------------------------------------------------------------------------
-- Notas de crédito: tipo de nota SUNAT
-- -----------------------------------------------------------------------------
ALTER TABLE notascredito
  ADD COLUMN CodigoTipoNota CHAR(2) NULL
    COMMENT 'Catálogo SUNAT 09 (01 anulación de la operación ... 10 otros conceptos). NULL en histórico'
    AFTER IdComprobanteNC,
  ADD CONSTRAINT chk_notacredito_codigo_tipo_nota
    CHECK (CodigoTipoNota IS NULL OR CodigoTipoNota IN ('01', '02', '03', '04', '05', '06', '07', '08', '09', '10'));

-- -----------------------------------------------------------------------------
-- Borradores
-- -----------------------------------------------------------------------------
CREATE TABLE fac_borrador (
  IdBorrador         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  IdTipoComprobante  INT          NOT NULL,
  Estado             VARCHAR(10)  NOT NULL DEFAULT 'BORRADOR',
  IdContratante      INT          NOT NULL,
  IdDireccion        INT          NULL,
  IdProyecto         INT          NULL,
  IdContratoProyecto INT          NULL,
  Moneda             CHAR(3)      NOT NULL DEFAULT 'PEN',
  TipoCambio         DECIMAL(10,4) NULL,
  CondicionPago      VARCHAR(10)  NULL COMMENT 'Facturas: CONTADO o CREDITO',
  CodigoDetraccion   CHAR(3)      NULL COMMENT 'Bien o servicio sujeto a detracción (p. ej. 022); NULL = no sujeta',
  Observacion        VARCHAR(1000) NULL,
  CodigoTipoNota     CHAR(2)      NULL COMMENT 'Notas de crédito: catálogo SUNAT 09',
  MotivoNota         VARCHAR(1000) NULL,
  SustentoMultiple   VARCHAR(500) NULL,
  IdComprobante      INT          NULL COMMENT 'Comprobante emitido a partir del borrador',
  CreadoPor          INT UNSIGNED NOT NULL,
  CreadoEn           DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  ActualizadoPor     INT UNSIGNED NULL,
  ActualizadoEn      DATETIME(6)  NULL,
  CerradoPor         INT UNSIGNED NULL COMMENT 'Quien lo emitió o descartó',
  CerradoEn          DATETIME(6)  NULL,
  MotivoDescarte     VARCHAR(500) NULL,
  PRIMARY KEY (IdBorrador),
  UNIQUE KEY uq_fac_borrador_comprobante (IdComprobante),
  KEY ix_fac_borrador_estado (Estado, IdTipoComprobante),
  KEY ix_fac_borrador_cliente_direccion (IdContratante, IdDireccion),
  KEY ix_fac_borrador_cliente_proyecto (IdContratante, IdProyecto),
  KEY ix_fac_borrador_contrato (IdContratoProyecto),
  KEY ix_fac_borrador_creado_por (CreadoPor),
  KEY ix_fac_borrador_actualizado_por (ActualizadoPor),
  KEY ix_fac_borrador_cerrado_por (CerradoPor),
  KEY ix_fac_borrador_moneda (Moneda),
  KEY ix_fac_borrador_tipo (IdTipoComprobante),
  CONSTRAINT fk_fac_borrador_tipo FOREIGN KEY (IdTipoComprobante) REFERENCES tiposcomprobante (IdTipoComprobante),
  CONSTRAINT fk_fac_borrador_cliente FOREIGN KEY (IdContratante) REFERENCES contratantes (IdContratante),
  CONSTRAINT fk_fac_borrador_direccion FOREIGN KEY (IdContratante, IdDireccion)
    REFERENCES contratantedirecciones (IdContratante, IdDireccion),
  CONSTRAINT fk_fac_borrador_proyecto FOREIGN KEY (IdContratante, IdProyecto)
    REFERENCES proyectoxcontratante (IdContratante, IdProyecto),
  CONSTRAINT fk_fac_borrador_contrato FOREIGN KEY (IdContratoProyecto)
    REFERENCES contratosdeproyectos (IdContratoProyecto),
  CONSTRAINT fk_fac_borrador_moneda FOREIGN KEY (Moneda) REFERENCES monedas (CodigoMoneda),
  CONSTRAINT fk_fac_borrador_comprobante FOREIGN KEY (IdComprobante) REFERENCES comprobantespago (IdComprobante),
  CONSTRAINT fk_fac_borrador_creado_por FOREIGN KEY (CreadoPor) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_fac_borrador_actualizado_por FOREIGN KEY (ActualizadoPor) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_fac_borrador_cerrado_por FOREIGN KEY (CerradoPor) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_fac_borrador_estado CHECK (Estado IN ('BORRADOR', 'EMITIDO', 'DESCARTADO')),
  CONSTRAINT ck_fac_borrador_emitido CHECK ((Estado = 'EMITIDO') = (IdComprobante IS NOT NULL)),
  CONSTRAINT ck_fac_borrador_descartado
    CHECK (Estado <> 'DESCARTADO' OR (MotivoDescarte IS NOT NULL AND TRIM(MotivoDescarte) <> '')),
  CONSTRAINT ck_fac_borrador_cerrado CHECK ((Estado = 'BORRADOR') = (CerradoEn IS NULL)),
  CONSTRAINT ck_fac_borrador_condicion CHECK (CondicionPago IS NULL OR CondicionPago IN ('CONTADO', 'CREDITO')),
  CONSTRAINT ck_fac_borrador_tipocambio CHECK (TipoCambio IS NULL OR TipoCambio > 0),
  CONSTRAINT ck_fac_borrador_detraccion CHECK (CodigoDetraccion IS NULL OR REGEXP_LIKE(CodigoDetraccion, '^[0-9]{3}$')),
  CONSTRAINT ck_fac_borrador_tipo_nota
    CHECK (CodigoTipoNota IS NULL OR CodigoTipoNota IN ('01', '02', '03', '04', '05', '06', '07', '08', '09', '10'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Comprobantes en preparación (sin número hasta su emisión)';

CREATE TABLE fac_borrador_concepto (
  IdBorrador       INT UNSIGNED      NOT NULL,
  Orden            SMALLINT UNSIGNED NOT NULL,
  IdTipoEntregable SMALLINT UNSIGNED NULL,
  Descripcion      VARCHAR(2000)     NOT NULL,
  Cantidad         DECIMAL(18,6)     NOT NULL,
  UnidadMedida     VARCHAR(3)        NOT NULL DEFAULT 'ZZ' COMMENT 'Catálogo SUNAT 03 (ZZ servicio, NIU bien)',
  ValorUnitario    DECIMAL(18,6)     NOT NULL COMMENT 'Sin IGV',
  PRIMARY KEY (IdBorrador, Orden),
  KEY ix_fac_borrador_concepto_entregable (IdTipoEntregable),
  CONSTRAINT fk_fac_borrador_concepto_borrador FOREIGN KEY (IdBorrador) REFERENCES fac_borrador (IdBorrador),
  CONSTRAINT fk_fac_borrador_concepto_entregable FOREIGN KEY (IdTipoEntregable)
    REFERENCES cat_tipo_entregable (IdTipoEntregable),
  CONSTRAINT ck_fac_borrador_concepto_orden CHECK (Orden > 0),
  CONSTRAINT ck_fac_borrador_concepto_cantidad CHECK (Cantidad > 0),
  CONSTRAINT ck_fac_borrador_concepto_valor CHECK (ValorUnitario >= 0),
  CONSTRAINT ck_fac_borrador_concepto_texto CHECK (TRIM(Descripcion) <> '')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Líneas de detalle de un borrador';

CREATE TABLE fac_borrador_cuota (
  IdBorrador       INT UNSIGNED     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdBorrador, NumeroCuota),
  CONSTRAINT fk_fac_borrador_cuota_borrador FOREIGN KEY (IdBorrador) REFERENCES fac_borrador (IdBorrador),
  CONSTRAINT ck_fac_borrador_cuota_numero CHECK (NumeroCuota BETWEEN 1 AND 99),
  CONSTRAINT ck_fac_borrador_cuota_monto CHECK (Monto > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Cuotas previstas de un borrador de factura al crédito';

CREATE TABLE fac_borrador_referencia (
  IdBorrador           INT UNSIGNED  NOT NULL,
  IdComprobanteFactura INT           NOT NULL,
  MontoAfectado        DECIMAL(18,2) NULL COMMENT 'NULL con una sola factura: se usa el total de la NC',
  PRIMARY KEY (IdBorrador, IdComprobanteFactura),
  KEY ix_fac_borrador_referencia_factura (IdComprobanteFactura),
  CONSTRAINT fk_fac_borrador_referencia_borrador FOREIGN KEY (IdBorrador) REFERENCES fac_borrador (IdBorrador),
  CONSTRAINT fk_fac_borrador_referencia_factura FOREIGN KEY (IdComprobanteFactura)
    REFERENCES comprobantespago (IdComprobante),
  CONSTRAINT ck_fac_borrador_referencia_monto CHECK (MontoAfectado IS NULL OR MontoAfectado >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Facturas que modificará un borrador de nota de crédito';
