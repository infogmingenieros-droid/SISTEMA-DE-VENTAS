-- =============================================================================
-- 024_correccion_de_comprobantes.sql
--
-- Objetivo : Permitir corregir el REGISTRO de un comprobante. El sistema registra los
--            comprobantes que GM emite en el portal de SUNAT; si un registro tiene un
--            error de digitación (cliente, fecha, importes, líneas, cuotas), se corrige
--            con un borrador que lo reemplaza conservando su serie y número:
--            - IdComprobanteCorregido: el comprobante que el borrador reemplazará al
--              emitirse. Al emitirse, el original se elimina y la columna queda en NULL;
--              el cambio completo (antes y después) queda en aud_evento.
--            - MotivoCorreccion: por qué se corrige (obligatorio en una corrección).
--            Esta corrección no reemplaza a la nota de crédito: corrige el registro
--            interno cuando no coincide con el comprobante emitido en SUNAT.
-- Fecha    : 2026-11-30
-- Reversión: ALTER TABLE fac_borrador DROP CHECK ck_fac_borrador_correccion,
--            DROP FOREIGN KEY fk_fac_borrador_corregido, DROP COLUMN MotivoCorreccion,
--            DROP COLUMN IdComprobanteCorregido;
-- =============================================================================

ALTER TABLE fac_borrador
  ADD COLUMN IdComprobanteCorregido INT NULL
    COMMENT 'Comprobante registrado que este borrador reemplaza al emitirse'
    AFTER IdComprobante,
  ADD COLUMN MotivoCorreccion VARCHAR(500) NULL
    COMMENT 'Motivo de la corrección del registro'
    AFTER IdComprobanteCorregido,
  ADD KEY ix_fac_borrador_corregido (IdComprobanteCorregido),
  ADD CONSTRAINT fk_fac_borrador_corregido FOREIGN KEY (IdComprobanteCorregido)
    REFERENCES comprobantespago (IdComprobante),
  ADD CONSTRAINT ck_fac_borrador_correccion
    CHECK (IdComprobanteCorregido IS NULL
           OR (MotivoCorreccion IS NOT NULL AND TRIM(MotivoCorreccion) <> ''));
