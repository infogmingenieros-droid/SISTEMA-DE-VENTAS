-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 2: CESEL S.A. (RUC 20101064191)
-- Diagnóstico previo a la migración 027 (proyectos, contratos, entregables y notas de
-- crédito de CESEL). Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros)
-- desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Casos (números de factura E001 / NC E001 según el diagnóstico del lote 2)
--   1 Corredor Vial Apurímac–Cusco T3 ST3 (PAC)  F 64 65 69 71 78 84 86 92 144 · NC 13
--   2 EIA-SD Apurímac–Cusco T3 y T5 (AMBIENTAL)  F 148 149
--   3 Cerro Negro / Andahuaylas–Pampachiri       F 228 229 230 231 · NC 58 59 60
--   4 AIJCH gestión socioambiental               F 234 236 237 238 · NC 61
--   5 Eje Vial 4 Amazonas Tramo 3 (PAC)          F 274-281 · NC 68 69 70
--   6 Eje Vial 4 Amazonas Tramo 2 (PAC)          F 282 283
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc := '20101064191';

SELECT IdContratante INTO @cesel FROM contratantes WHERE NroDocumento = @ruc;

-- -------------------------------------------------------------------------------------
-- 1. Cliente
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento = @ruc;

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de CESEL: línea, ubigeos, comprobantes, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM comprobantespago c
         WHERE c.IdProyecto = p.IdProyecto AND c.IdContratante <> @cesel) AS ComprobantesDeOtros,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @cesel) AS OtrosClientes
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE px.IdContratante = @cesel
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto de CESEL en TODAS las tablas con IdProyecto
--    (decide si un proyecto que quede vacío puede eliminarse sin dejar huérfanos)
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
WHERE px.IdContratante = @cesel
ORDER BY p.IdProyecto;

-- Llaves foráneas que apuntan a proyectos / proyectoxcontratante (referencia)
SELECT TABLE_NAME, COLUMN_NAME, CONSTRAINT_NAME, REFERENCED_TABLE_NAME, REFERENCED_COLUMN_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
  AND REFERENCED_TABLE_NAME IN ('proyectos', 'proyectoxcontratante')
ORDER BY TABLE_NAME, CONSTRAINT_NAME;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de CESEL (por cliente o por RUC copiado en el comprobante)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.ClienteNumeroDocumento, c.IdProyecto,
       c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total, c.CondicionPago, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @cesel OR c.ClienteNumeroDocumento = @ruc
ORDER BY t.CodigoSunat, c.Serie, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 5. Líneas de detalle de los comprobantes de CESEL con su entregable y línea
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante,
       cc.OrdenDetalle, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre AS NombreEntregable,
       cc.ClasificacionServicio, cc.Descripcion, cc.Importe
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @cesel
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito: de CESEL, las que afectan facturas de CESEL y las NC del lote
--    (incluye E001-59 y E001-60, hallazgo H-04)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, n.SustentoMultiple,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, f.IdProyecto AS ProyectoFactura, r.MontoAfectado
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @cesel
   OR f.IdContratante = @cesel
   OR (nc.Serie = 'E001' AND nc.Correlativo IN (13, 58, 59, 60, 61, 68, 69, 70))
ORDER BY nc.Correlativo, r.IdComprobanteFactura;

-- -------------------------------------------------------------------------------------
-- 7. Facturas E001-231 (CESEL) y E001-321 (a la que hoy apuntan las NC 59 y 60)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision,
       c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto, p.Nombre AS Proyecto,
       c.Total, c.CondicionPago,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo) ORDER BY x.Correlativo)
          FROM notacredito_referencia r JOIN comprobantespago x ON x.IdComprobante = r.IdComprobanteNC
         WHERE r.IdComprobanteFactura = c.IdComprobante) AS NotasQueLaAfectan
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
WHERE c.Serie = 'E001' AND c.Correlativo IN (231, 321);

-- -------------------------------------------------------------------------------------
-- 8. Cuotas (cronogramas) de CESEL, de las NC 59/60 y de las facturas 231/321
-- -------------------------------------------------------------------------------------
SELECT q.IdComprobante, CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante,
       c.IdContratante, q.NumeroCuota, q.FechaVencimiento, q.Monto
FROM comprobante_cuota q
JOIN comprobantespago c ON c.IdComprobante = q.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @cesel
   OR (c.Serie = 'E001' AND t.CodigoSunat = '07' AND c.Correlativo IN (59, 60))
   OR (c.Serie = 'E001' AND t.CodigoSunat = '01' AND c.Correlativo IN (231, 321))
ORDER BY t.CodigoSunat, c.Correlativo, q.NumeroCuota;

-- -------------------------------------------------------------------------------------
-- 9. Contratos existentes de los proyectos de CESEL
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.VariacionImporte, k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @cesel
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @cesel)
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 10. Facturas y NC de cada caso: existencia, cliente, proyecto y neto
--     (neto = Σ total de facturas − Σ MontoAfectado de las NC que las afectan)
-- -------------------------------------------------------------------------------------
SELECT x.Caso, CONCAT('E001-', x.Numero) AS Factura, f.IdComprobante, f.FechaEmision,
       f.IdContratante, f.IdProyecto, f.IdContratoProyecto, f.Total,
       COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                  WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS NotasAfectan,
       f.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                            WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS Neto
FROM (VALUES ROW(1, 64), ROW(1, 65), ROW(1, 69), ROW(1, 71), ROW(1, 78), ROW(1, 84),
             ROW(1, 86), ROW(1, 92), ROW(1, 144),
             ROW(2, 148), ROW(2, 149),
             ROW(3, 228), ROW(3, 229), ROW(3, 230), ROW(3, 231),
             ROW(4, 234), ROW(4, 236), ROW(4, 237), ROW(4, 238),
             ROW(5, 274), ROW(5, 275), ROW(5, 276), ROW(5, 277), ROW(5, 278), ROW(5, 279),
             ROW(5, 280), ROW(5, 281),
             ROW(6, 282), ROW(6, 283)) AS x (Caso, Numero)
LEFT JOIN comprobantespago f
       ON f.Serie = 'E001' AND f.Correlativo = x.Numero
      AND f.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')
ORDER BY x.Caso, x.Numero;

-- Neto por caso
SELECT x.Caso, COUNT(f.IdComprobante) AS Facturas, SUM(f.Total) AS Facturado,
       SUM(COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                      WHERE r.IdComprobanteFactura = f.IdComprobante), 0)) AS NotasAfectan,
       SUM(f.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                                WHERE r.IdComprobanteFactura = f.IdComprobante), 0)) AS Neto
FROM (VALUES ROW(1, 64), ROW(1, 65), ROW(1, 69), ROW(1, 71), ROW(1, 78), ROW(1, 84),
             ROW(1, 86), ROW(1, 92), ROW(1, 144),
             ROW(2, 148), ROW(2, 149),
             ROW(3, 228), ROW(3, 229), ROW(3, 230), ROW(3, 231),
             ROW(4, 234), ROW(4, 236), ROW(4, 237), ROW(4, 238),
             ROW(5, 274), ROW(5, 275), ROW(5, 276), ROW(5, 277), ROW(5, 278), ROW(5, 279),
             ROW(5, 280), ROW(5, 281),
             ROW(6, 282), ROW(6, 283)) AS x (Caso, Numero)
LEFT JOIN comprobantespago f
       ON f.Serie = 'E001' AND f.Correlativo = x.Numero
      AND f.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')
GROUP BY x.Caso
ORDER BY x.Caso;

-- Comprobantes de CESEL que NO están en ningún caso del lote (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @cesel
  AND NOT (t.CodigoSunat = '01' AND c.Correlativo IN (64, 65, 69, 71, 78, 84, 86, 92, 144, 148, 149,
                                                      228, 229, 230, 231, 234, 236, 237, 238,
                                                      274, 275, 276, 277, 278, 279, 280, 281, 282, 283))
  AND NOT (t.CodigoSunat = '07' AND c.Correlativo IN (13, 58, 59, 60, 61, 68, 69, 70))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 11. Cobranza registrada de las facturas de CESEL (pagos, ajustes y detracción)
--     El saldo oficial lo calcula la API (services/saldos.py); aquí solo los datos.
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante AND d.Estado <> 'ANULADO') AS Pagado,
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante AND a.Estado = 'APROBADA') AS Ajustes,
       d.Estado AS EstadoDetraccion, d.MontoDetraccion, d.MontoDepositado, d.FechaDetraccion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @cesel
ORDER BY c.Correlativo;

-- Pagos de E001-144 (saldo en el Excel: S/ 15,768.00)
SELECT pg.IdPagoFactura, pg.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.Moneda,
       d.NumeroOperacion, d.Estado, pg.MontoAplicado
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE c.Serie = 'E001' AND c.Correlativo = 144
ORDER BY d.FechaAbono;

-- -------------------------------------------------------------------------------------
-- 12. Otros vínculos de los comprobantes de CESEL que bloquearían cambios
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @cesel
UNION ALL
SELECT 'fac_borrador abiertos', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @cesel AND b.Estado = 'BORRADOR';

-- Correcciones previas en la bitácora sobre comprobantes de CESEL
--   (Registro = «01-E001-64», «01-E001-64#1», «01-E001-64 #1» o «deposito N (01-E001-64)»)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @cesel) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 13. Ubigeos (INEI) de los ámbitos del lote
-- -------------------------------------------------------------------------------------
SELECT DISTINCT LEFT(u.idubigeo, 2) AS Codigo, u.nomdep AS Departamento
FROM ubigeo u
WHERE u.nomdep IN ('APURIMAC', 'CUSCO', 'CALLAO', 'AMAZONAS', 'LORETO')
ORDER BY Codigo;

SELECT DISTINCT LEFT(u.idubigeo, 4) AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia
FROM ubigeo u
WHERE u.nomprov IN ('CHUMBIVILCAS', 'ANDAHUAYLAS', 'CALLAO', 'BAGUA', 'CONDORCANQUI')
   OR u.nomprov LIKE 'DATEM%'
ORDER BY Codigo;

SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito,
       u.nomcapital AS Capital
FROM ubigeo u
WHERE u.nomdist IN ('ANDAHUAYLAS', 'PAMPACHIRI', 'CALLAO', 'IMAZA', 'NIEVA', 'MANSERICHE')
   OR u.nomcapital LIKE '%NIEVA%' OR u.nomcapital LIKE '%SARAMIRIZA%'
ORDER BY Codigo;

-- -------------------------------------------------------------------------------------
-- 14. Catálogo de entregables por línea (PAC, AMBIENTAL, VIAL, SUPERVISION)
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo IN ('PAC', 'AMBIENTAL', 'VIAL', 'SUPERVISION')
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
