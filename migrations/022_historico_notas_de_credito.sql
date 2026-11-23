-- =============================================================================
-- 022_historico_notas_de_credito.sql
--
-- Objetivo : H-19. Completar las 78 notas de crédito históricas:
--
--   1. Tipo de nota SUNAT (catálogo 09). Los motivos registrados empiezan con la
--      descripción del catálogo, así que el código sale de ese prefijo:
--        «ANULACIÓN POR ERROR EN EL RUC»         -> 02
--        «ANULACIÓN DE LA OPERACIÓN» (y variantes) -> 01
--        «CORRIGE: ERROR EN LA DESCRIPCIÓN»      -> 03
--        «DESCUENTO GLOBAL»                      -> 04
--        «DESCUENTO POR ÍTEM»                    -> 05
--        «AJUSTES - MONTOS Y/O FECHAS DE PAGO»   -> 13
--      El tipo de afectación interno (que ya determinó los saldos) no se cambia.
--   2. Una línea de detalle por nota: su motivo, por el valor de venta de la nota, con la
--      unidad ZZ y el entregable de la factura que modifica (las históricas no tenían
--      líneas).
--
-- Cada código y cada línea quedan en sis_correccion_historica.
-- Fecha    : 2026-11-23
-- Reversión: devolver CodigoTipoNota a NULL y borrar las líneas de la bitácora
--            (Migracion = '022').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_nota;
CREATE TEMPORARY TABLE tmp_nota (
  IdComprobanteNC INT           NOT NULL PRIMARY KEY,
  Registro        VARCHAR(100)  NOT NULL,
  Codigo          CHAR(2)       NULL,
  Motivo          VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_nota (IdComprobanteNC, Registro, Codigo, Motivo)
SELECT n.IdComprobanteNC,
       CONCAT('07-', cp.Serie, '-', cp.Correlativo),
       CASE
         WHEN TRIM(n.Motivo) LIKE 'ANULACION POR ERROR EN EL RUC%' THEN '02'
         WHEN TRIM(n.Motivo) LIKE 'ANULA%' THEN '01'
         WHEN TRIM(n.Motivo) LIKE 'CORRIGE%' THEN '03'
         WHEN TRIM(n.Motivo) LIKE 'DESCUENTO GLOBAL%' THEN '04'
         WHEN TRIM(n.Motivo) LIKE 'DESCUENTO POR ITEM%' THEN '05'
         WHEN TRIM(n.Motivo) LIKE 'AJUSTES - MONTOS Y/O FECHAS DE PAGO%' THEN '13'
       END,
       TRIM(n.Motivo)
  FROM notascredito n
  JOIN comprobantespago cp ON cp.IdComprobante = n.IdComprobanteNC
 WHERE n.CodigoTipoNota IS NULL;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_nota WHERE Codigo IS NULL),
  'H-19: hay notas de crédito cuyo motivo no indica el tipo de nota.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '022', 'H-19', 'notascredito', Registro, 'CodigoTipoNota', NULL, Codigo FROM tmp_nota;

UPDATE notascredito n
  JOIN tmp_nota t ON t.IdComprobanteNC = n.IdComprobanteNC
   SET n.CodigoTipoNota = t.Codigo;

-- Una línea por nota sin detalle: el motivo, por su valor de venta.
DROP TEMPORARY TABLE IF EXISTS tmp_linea;
CREATE TEMPORARY TABLE tmp_linea (
  IdComprobante    INT           NOT NULL PRIMARY KEY,
  Registro         VARCHAR(100)  NOT NULL,
  Descripcion      VARCHAR(1000) NOT NULL,
  ValorVenta       DECIMAL(18,2) NOT NULL,
  IdTipoEntregable INT           NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_linea (IdComprobante, Registro, Descripcion, ValorVenta, IdTipoEntregable)
SELECT cp.IdComprobante,
       CONCAT('07-', cp.Serie, '-', cp.Correlativo, '#1'),
       COALESCE(NULLIF(TRIM(n.Motivo), ''), 'Nota de crédito'),
       cp.ValorVenta,
       (SELECT cc.IdTipoEntregable
          FROM notacredito_referencia r
          JOIN comprobanteconceptos cc ON cc.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante
           AND cc.IdTipoEntregable IS NOT NULL
         ORDER BY r.IdComprobanteFactura, cc.OrdenDetalle
         LIMIT 1)
  FROM notascredito n
  JOIN comprobantespago cp ON cp.IdComprobante = n.IdComprobanteNC
 WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos x WHERE x.IdComprobante = cp.IdComprobante);

INSERT INTO comprobanteconceptos
  (IdComprobante, OrdenDetalle, IdTipoEntregable, Descripcion, Cantidad, UnidadMedida, ValorUnitario)
SELECT IdComprobante, 1, IdTipoEntregable, Descripcion, 1, 'ZZ', ValorVenta FROM tmp_linea;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '022', 'H-19', 'comprobanteconceptos', Registro, 'Descripcion', NULL, LEFT(Descripcion, 1000)
  FROM tmp_linea;

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM notascredito n
     WHERE n.CodigoTipoNota IS NULL
        OR NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = n.IdComprobanteNC)),
  'H-19: quedan notas de crédito sin tipo de nota o sin detalle.');

DROP TEMPORARY TABLE tmp_linea;
DROP TEMPORARY TABLE tmp_nota;

COMMIT;
