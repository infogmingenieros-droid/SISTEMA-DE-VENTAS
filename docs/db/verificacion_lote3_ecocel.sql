-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 3: ECOCEL SOLUCIONES AMBIENTALES SAC (RUC 20570763564)
-- Diagnóstico previo a la migración 028 (proyectos, contrato, fechas de emisión, condición
-- de pago, cuotas y detracciones de ECOCEL). Ejecutar en el Docker local (127.0.0.1:3308,
-- base gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Casos (números de factura E001 / NC E001 según los PDF de SUNAT)
--   0 Control: Monitoreo Pte. Fortaleza (proyecto 43, lote 1)  F 29 41 42  (no se toca)
--   1 Monitoreo ambiental Cerro Blanco                          F 23 28 39 40
--   2 Chachapoyas - Rodríguez de Mendoza (anuladas)             F 243 244 · NC 64 65
--   3 Caminos vecinales Cajamarca (dos proyectos hoy)           F 245 246 247 248
--   4 Vía de Evitamiento Jaén                                   F 250 255 260 261 263 264 265
--                                                                 266 270 293 305 306 307 310
--   5 Faucett transitabilidad PE-20B y PE-20K                   F 254 259 269
--   6 Afectaciones puentes Huánuco - Ucayali                    F 268 303
--   7 Corredor vial alimentador                                 F 296
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc := '20570763564';

SELECT IdContratante INTO @ecocel FROM contratantes WHERE NroDocumento = @ruc;

-- -------------------------------------------------------------------------------------
-- 1. Cliente, y los RUC del recibo por honorarios E001-88 (tercero y consorcio)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento IN (@ruc, '20606737093', '10449259446');

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de ECOCEL: línea, ubigeos, comprobantes, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM comprobantespago c
         WHERE c.IdProyecto = p.IdProyecto AND c.IdContratante <> @ecocel) AS ComprobantesDeOtros,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @ecocel) AS OtrosClientes
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE px.IdContratante = @ecocel
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto de ECOCEL en TODAS las tablas con IdProyecto
--    (decide qué proyecto de Cajamarca se conserva y si el otro se elimina sin huérfanos)
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto,
       (SELECT COUNT(*) FROM comprobantespago t WHERE t.IdProyecto = p.IdProyecto) AS comprobantespago,
       (SELECT COUNT(*) FROM contratosdeproyectos t WHERE t.IdProyecto = p.IdProyecto) AS contratosdeproyectos,
       (SELECT COUNT(*) FROM fac_borrador t WHERE t.IdProyecto = p.IdProyecto) AS fac_borrador,
       (SELECT COUNT(*) FROM proyecto_ubicacion t WHERE t.IdProyecto = p.IdProyecto) AS proyecto_ubicacion,
       (SELECT COUNT(*) FROM proyectoxcontratante t WHERE t.IdProyecto = p.IdProyecto) AS proyectoxcontratante,
       (SELECT COUNT(*) FROM proyectoxobjetoestudio t WHERE t.IdProyecto = p.IdProyecto) AS proyectoxobjetoestudio,
       (SELECT COUNT(*) FROM bkproyectoxobjetoestudio t WHERE t.IdProyecto = p.IdProyecto) AS bkproyectoxobjetoestudio,
       (SELECT COUNT(*) FROM proyectos_c t WHERE t.id_proyecto = p.IdProyecto) AS proyectos_c,
       (SELECT COUNT(*) FROM sis_correccion_historica h
         WHERE h.Registro = CONCAT('proyecto ', p.IdProyecto)) AS bitacora,
       (SELECT COUNT(*) FROM aud_evento a
         WHERE a.Entidad = 'proyecto' AND a.IdEntidad = p.IdProyecto) AS auditoria
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
WHERE px.IdContratante = @ecocel
ORDER BY p.IdProyecto;

-- Filas de la tabla heredada bkproyectoxobjetoestudio (sin llave foránea) de los proyectos
-- de Cajamarca: la 027 no elimina un proyecto que tenga objetos de estudio
SELECT o.IdProyectoxObjectoEstudio, o.IdProyecto, o.IdObjetoEstudio, o.Estado
FROM bkproyectoxobjetoestudio o
WHERE o.IdProyecto IN (22, 25)
ORDER BY o.IdProyecto, o.IdObjetoEstudio;

-- Llaves foráneas que apuntan a proyectos / proyectoxcontratante (referencia)
SELECT TABLE_NAME, COLUMN_NAME, CONSTRAINT_NAME, REFERENCED_TABLE_NAME, REFERENCED_COLUMN_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
  AND REFERENCED_TABLE_NAME IN ('proyectos', 'proyectoxcontratante')
ORDER BY TABLE_NAME, CONSTRAINT_NAME;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de ECOCEL (por cliente o por RUC copiado en el comprobante)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.ClienteNumeroDocumento, c.IdProyecto,
       c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total, c.CondicionPago, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @ecocel OR c.ClienteNumeroDocumento = @ruc
ORDER BY t.CodigoSunat, c.Serie, c.Correlativo;

-- E001-88 en comprobantespago (cualquier tipo y cliente): el recibo por honorarios
-- de un tercero a Consorcio Puentes Ucayali no debe figurar como comprobante de ECOCEL
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.ClienteNumeroDocumento,
       c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE c.Correlativo = 88;

-- Facturado neto de GM a ECOCEL (facturas − Σ MontoAfectado de sus NC)
SELECT SUM(t.CodigoSunat = '01') AS Facturas, SUM(t.CodigoSunat = '07') AS NotasCredito,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END) AS Facturado,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = @ecocel) AS NotasAfectan,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END)
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = @ecocel) AS FacturadoNeto
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @ecocel;

-- -------------------------------------------------------------------------------------
-- 5. Líneas de detalle de los comprobantes de ECOCEL con su entregable y línea
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdProyecto,
       cc.OrdenDetalle, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre AS NombreEntregable,
       cc.ClasificacionServicio, cc.Descripcion, cc.Importe
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @ecocel
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito de ECOCEL y las que afectan sus facturas (E001-64 y E001-65)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, n.SustentoMultiple,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura, f.FechaEmision AS FechaFactura,
       f.IdContratante AS ClienteFactura, f.IdProyecto AS ProyectoFactura, r.MontoAfectado
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @ecocel
   OR f.IdContratante = @ecocel
ORDER BY nc.Correlativo, r.IdComprobanteFactura;

-- -------------------------------------------------------------------------------------
-- 7. Contratos de los proyectos de ECOCEL y número ECO-GG-CPS-18-001 en toda la base
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.VariacionImporte, k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @ecocel
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @ecocel)
   OR REPLACE(k.NroDocumentoProyecto, '-', '') LIKE 'ECOGGCPS18%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 8. Facturas de cada caso: existencia, cliente, proyecto, contrato y neto
--    (neto = total − Σ MontoAfectado de las NC que la afectan)
-- -------------------------------------------------------------------------------------
WITH lote AS (
  SELECT * FROM (VALUES ROW(0, 29), ROW(0, 41), ROW(0, 42),
                        ROW(1, 23), ROW(1, 28), ROW(1, 39), ROW(1, 40),
                        ROW(2, 243), ROW(2, 244),
                        ROW(3, 245), ROW(3, 246), ROW(3, 247), ROW(3, 248),
                        ROW(4, 250), ROW(4, 255), ROW(4, 260), ROW(4, 261), ROW(4, 263), ROW(4, 264),
                        ROW(4, 265), ROW(4, 266), ROW(4, 270), ROW(4, 293), ROW(4, 305), ROW(4, 306),
                        ROW(4, 307), ROW(4, 310),
                        ROW(5, 254), ROW(5, 259), ROW(5, 269),
                        ROW(6, 268), ROW(6, 303),
                        ROW(7, 296)) AS x (Caso, Numero)
)
SELECT x.Caso, CONCAT('E001-', x.Numero) AS Factura, f.IdComprobante, f.FechaEmision,
       f.IdContratante, f.IdProyecto, f.IdContratoProyecto, f.CondicionPago, f.Total,
       COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                  WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS NotasAfectan,
       f.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                            WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS Neto
FROM lote x
LEFT JOIN comprobantespago f
       ON f.Serie = 'E001' AND f.Correlativo = x.Numero
      AND f.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')
ORDER BY x.Caso, x.Numero;

-- Neto por caso (el caso 0 es el control de Fortaleza, que no se modifica)
WITH lote AS (
  SELECT * FROM (VALUES ROW(0, 29), ROW(0, 41), ROW(0, 42),
                        ROW(1, 23), ROW(1, 28), ROW(1, 39), ROW(1, 40),
                        ROW(2, 243), ROW(2, 244),
                        ROW(3, 245), ROW(3, 246), ROW(3, 247), ROW(3, 248),
                        ROW(4, 250), ROW(4, 255), ROW(4, 260), ROW(4, 261), ROW(4, 263), ROW(4, 264),
                        ROW(4, 265), ROW(4, 266), ROW(4, 270), ROW(4, 293), ROW(4, 305), ROW(4, 306),
                        ROW(4, 307), ROW(4, 310),
                        ROW(5, 254), ROW(5, 259), ROW(5, 269),
                        ROW(6, 268), ROW(6, 303),
                        ROW(7, 296)) AS x (Caso, Numero)
)
SELECT x.Caso, COUNT(f.IdComprobante) AS Facturas, SUM(f.Total) AS Facturado,
       SUM(COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                      WHERE r.IdComprobanteFactura = f.IdComprobante), 0)) AS NotasAfectan,
       SUM(f.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                                WHERE r.IdComprobanteFactura = f.IdComprobante), 0)) AS Neto,
       GROUP_CONCAT(DISTINCT f.IdProyecto ORDER BY f.IdProyecto) AS ProyectosHoy
FROM lote x
LEFT JOIN comprobantespago f
       ON f.Serie = 'E001' AND f.Correlativo = x.Numero
      AND f.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')
GROUP BY x.Caso WITH ROLLUP;

-- Comprobantes de ECOCEL que NO están en ningún caso del lote (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @ecocel
  AND NOT (t.CodigoSunat = '01' AND c.Correlativo IN (29, 41, 42, 23, 28, 39, 40, 243, 244,
                                                      245, 246, 247, 248, 250, 255, 260, 261, 263,
                                                      264, 265, 266, 270, 293, 305, 306, 307, 310,
                                                      254, 259, 269, 268, 303, 296))
  AND NOT (t.CodigoSunat = '07' AND c.Correlativo IN (64, 65))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 9. Fechas de emisión de E001-250, E001-255 y E001-296 (PDF: 2024-08-16, 2024-09-13 y
--    2025-09-22) y las fechas que dependen de ellas: nada puede quedar antes de la emisión
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision,
       (SELECT MIN(d.FechaAbono) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante) AS PrimerAbono,
       (SELECT d.FechaDetraccion FROM detracciones d WHERE d.IdComprobante = c.IdComprobante) AS FechaDetraccion,
       (SELECT MIN(a.FechaRegularizacion) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante) AS PrimerAjuste,
       (SELECT MIN(q.FechaVencimiento) FROM comprobante_cuota q
         WHERE q.IdComprobante = c.IdComprobante) AS PrimeraCuota,
       (SELECT MIN(nc.FechaEmision) FROM notacredito_referencia r
          JOIN comprobantespago nc ON nc.IdComprobante = r.IdComprobanteNC
         WHERE r.IdComprobanteFactura = c.IdComprobante) AS PrimeraNC
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.Serie = 'E001' AND c.Correlativo IN (250, 255, 296);

-- Facturas vecinas (orden de numeración frente a la fecha, solo informativo)
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.IdContratante
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.Serie = 'E001' AND (c.Correlativo BETWEEN 247 AND 257 OR c.Correlativo BETWEEN 293 AND 299)
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 10. Condición de pago y cuotas de ECOCEL (PDF: E001-293 y E001-303 al crédito, H-18)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante,
       c.FechaEmision, c.Total, c.CondicionPago, d.MontoDetraccion,
       c.Total - COALESCE(d.MontoDetraccion, 0) AS NetoDeDetraccion,
       q.NumeroCuota, q.FechaVencimiento, q.Monto AS MontoCuota
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
LEFT JOIN comprobante_cuota q ON q.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @ecocel
  AND (c.CondicionPago IS NOT NULL OR q.IdComprobante IS NOT NULL
       OR (t.CodigoSunat = '01' AND c.Correlativo IN (293, 303)))
ORDER BY t.CodigoSunat, c.Correlativo, q.NumeroCuota;

-- -------------------------------------------------------------------------------------
-- 11. Detracciones de las facturas de ECOCEL (H-20, H-21, H-22)
-- -------------------------------------------------------------------------------------
SELECT d.IdDetraccion, d.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.CodigoBienServicio, d.MontoDetraccion, d.MontoDepositado, d.FechaDetraccion,
       d.DepositadoPor, d.HipervinculoDetraccion, d.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @ecocel
ORDER BY c.Correlativo;

-- Constancias SPOT del lote: ¿las usa ya otra detracción o figuran en el extracto BN?
SELECT x.Factura, x.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = x.Constancia) AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = x.Constancia) AS EnExtractoBN
FROM (VALUES ROW('E001-263', '282642709'), ROW('E001-264', '282642711'),
             ROW('E001-265', '282642721'), ROW('E001-266', '282642731'),
             ROW('E001-269', '282642735'), ROW('E001-270', '282642737'),
             ROW('E001-293', '303939733'), ROW('E001-306', '303940622'),
             ROW('E001-307', '303941180')) AS x (Factura, Constancia)
ORDER BY x.Factura;

-- Índices de la tabla detracciones (¿constancia única?)
SELECT INDEX_NAME, NON_UNIQUE, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS Columnas
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'detracciones'
GROUP BY INDEX_NAME, NON_UNIQUE;

-- -------------------------------------------------------------------------------------
-- 12. Cobranza registrada de las facturas de ECOCEL (pagos, ajustes y detracción)
--     El saldo oficial lo calcula la API (services/saldos.py); aquí solo los datos.
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante AND d.Estado <> 'ANULADO') AS Pagado,
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante AND a.Estado = 'APROBADA') AS Ajustes,
       d.Estado AS EstadoDetraccion, d.MontoDetraccion, d.MontoDepositado, d.DepositadoPor
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @ecocel
ORDER BY c.Correlativo;

-- Pagos de las facturas a reportar: E001-29, 245, 246, 250, 259, 263-266, 269, 296 y 305
-- (el mismo voucher en varios depósitos indica un solo documento de pago)
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, pg.IdPagoFactura,
       pg.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.Moneda, d.NumeroOperacion,
       d.Canal, d.Estado, d.Observacion, pg.MontoAplicado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ': ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = pg.IdDepositoBancario) AS AplicacionesDelDeposito
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE c.Serie = 'E001' AND c.Correlativo IN (29, 245, 246, 250, 259, 263, 264, 265, 266, 269, 296, 305)
ORDER BY c.Correlativo, d.FechaAbono;

-- Ajustes de saldo registrados en facturas de ECOCEL
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @ecocel
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios y correcciones previas en la bitácora
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @ecocel
UNION ALL
SELECT 'fac_borrador abiertos', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @ecocel AND b.Estado = 'BORRADOR';

--   (Registro = «01-E001-23», «01-E001-23#1», «01-E001-23 #1» o «deposito N (01-E001-23)»)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @ecocel
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante = @ecocel) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeos (INEI) de los ámbitos del lote
-- -------------------------------------------------------------------------------------
SELECT DISTINCT LEFT(u.idubigeo, 2) AS Codigo, u.nomdep AS Departamento
FROM ubigeo u
WHERE u.nomdep IN ('LIMA', 'AMAZONAS', 'CAJAMARCA', 'CALLAO', 'HUANUCO', 'UCAYALI')
ORDER BY Codigo;

SELECT DISTINCT LEFT(u.idubigeo, 4) AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia
FROM ubigeo u
WHERE u.nomprov IN ('BARRANCA', 'CHACHAPOYAS', 'SAN MIGUEL', 'SAN PABLO', 'JAEN', 'CALLAO')
   OR u.nomprov LIKE 'RODRIGUEZ DE MENDOZA%'
ORDER BY Codigo;

SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito,
       u.nomcapital AS Capital
FROM ubigeo u
WHERE u.nomdist IN ('PARAMONGA', 'EL PRADO', 'SAN BERNARDINO', 'JAEN', 'CALLAO', 'CARMEN DE LA LEGUA REYNOSO',
                    'CARMEN DE LA LEGUA', 'CHACHAPOYAS', 'SAN NICOLAS')
   OR (u.nomprov = 'CALLAO')
ORDER BY Codigo;

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de entregables por línea (PAC, AMBIENTAL, SUPERVISION)
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo IN ('PAC', 'AMBIENTAL', 'SUPERVISION')
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
