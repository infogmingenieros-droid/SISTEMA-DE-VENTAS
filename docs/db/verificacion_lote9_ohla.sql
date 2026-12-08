-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 9: carpeta CONTRATOS/OHLA (vacía en Drive: sin
-- contrato firmado). Cliente OBRASCON HUARTE LAIN S.A.SUC.DEL PERU (RUC 20425123115).
-- Diagnóstico previo a la migración 034. Ejecutar en el Docker local (127.0.0.1:3308, base
-- gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Comprobantes según sus PDF de SUNAT (11 facturas y 3 NC; facturado neto S/ 369,970.12)
--   F 192 (22/02/2022) S/ 43,837.47 contado      -> anulada por NC 51 (tipo 01, forma de pago)
--   F 193 (23/02/2022) S/ 43,837.47 crédito 7 d  -> anulada por NC 52 (tipo 01, monto neto)
--   F 194, 198, 200, 204, 205, 208, 213, 215 y 226: vigentes, al crédito con 1 cuota
--   NC 57 (07/07/2023, tipo 13, S/ 0.00): nueva cuota de E001-226 al 18/07/2023 por
--   S/ 27,458.74 (la original de S/ 26,443.00 era el valor de venta)
-- Abonos: estados de cuenta del BCP (cta. 191-2408553-0-17), todos por Telecrédito.
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_ohla := '20425123115';
SET @ohla := NULL;

SELECT IdContratante INTO @ohla FROM contratantes WHERE NroDocumento = @ruc_ohla;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados) y sus direcciones contra
--    el PDF: «AV. 28 DE JULIO 150 URB. MIRAFLORES DPTO. 7MO LIMA-LIMA-MIRAFLORES»
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo,
       (k.NombreEmpresa = 'OBRASCON HUARTE LAIN S.A.SUC.DEL PERU' COLLATE utf8mb4_bin) AS IgualAlPdf
FROM contratantes k
WHERE k.NroDocumento = @ruc_ohla
   OR k.NombreEmpresa LIKE '%OBRASCON%' OR k.NombreEmpresa LIKE '%OHLA%'
   OR k.NombreEmpresa LIKE '%HUARTE%'
ORDER BY k.IdContratante;

SELECT d.IdContratante, d.IdDireccion, d.Direccion, d.EsPrincipal, d.Activa, d.PrincipalDe,
       (d.Direccion = 'AV. 28 DE JULIO 150 URB. MIRAFLORES DPTO. 7MO LIMA-LIMA-MIRAFLORES'
        COLLATE utf8mb4_bin) AS IgualAlPdf,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE d.IdContratante = @ohla
ORDER BY d.IdDireccion;

-- Dirección de cada comprobante del cliente (¿alguno sin dirección o con otra?)
SELECT c.IdDireccion, COUNT(*) AS Comprobantes,
       GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY t.CodigoSunat, c.Correlativo) AS Lista
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @ohla
GROUP BY c.IdDireccion;

-- -------------------------------------------------------------------------------------
-- 2. Proyectos del cliente: línea, ubigeos, comprobantes, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT px.IdContratante, p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo, ' (', c.IdContratante, ')')
                            ORDER BY t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> px.IdContratante) AS OtrosClientes
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE px.IdContratante = @ohla
ORDER BY p.IdProyecto;

-- Proyectos en que están sus comprobantes (pueden no estar vinculados al cliente)
SELECT c.IdProyecto, p.Nombre, COUNT(*) AS Comprobantes,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = c.IdProyecto) AS ClientesDelProyecto
FROM comprobantespago c
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
WHERE c.IdContratante = @ohla
GROUP BY c.IdProyecto, p.Nombre;

-- Comprobantes de OTROS clientes en sus proyectos (esperado: ninguno)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @ohla)
  AND c.IdContratante <> @ohla
ORDER BY c.FechaEmision, c.Correlativo;

-- Proyectos de cualquier cliente de la Red Vial 4, de cierre o de topografía (¿el mismo
-- servicio en otro proyecto?) y el P43, cuyo ámbito (02, 13 y 15) se propone repetir
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.IdProyecto = 43
   OR p.Nombre LIKE '%RV4%' OR p.Nombre LIKE '%RV 4%' OR p.Nombre LIKE '%RED VIAL%'
   OR p.Nombre LIKE '%CIERRE%' OR p.Nombre LIKE '%INSTACION%' OR p.Nombre LIKE '%INSTALACION%'
   OR p.Nombre LIKE '%TOPOGRAF%' OR p.Nombre LIKE '%PATIVILCA%' OR p.Nombre LIKE '%SALAVERRY%'
   OR p.Nombre LIKE '%OHLA%' OR p.Nombre LIKE '%OBRASCON%'
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto del cliente en TODAS las tablas con IdProyecto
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
FROM proyectos p
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @ohla)
   OR p.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @ohla)
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes del cliente (por cliente o por RUC copiado en el comprobante) y su
--    facturado neto (esperado: 11 facturas, 3 NC, S/ 369,970.12)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdDireccion, c.ClienteNumeroDocumento, c.ClienteRazonSocial,
       c.IdProyecto, c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total,
       c.CondicionPago, c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @ohla OR c.ClienteNumeroDocumento = @ruc_ohla
ORDER BY t.CodigoSunat, c.Correlativo;

SELECT k.IdContratante, k.NroDocumento,
       (SELECT COUNT(*) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01') AS Facturas,
       (SELECT COUNT(*) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '07') AS NotasCredito,
       (SELECT COALESCE(SUM(c.Total), 0) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01') AS Facturado,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = k.IdContratante) AS NotasAfectan,
       (SELECT COALESCE(SUM(c.Total), 0) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01')
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = k.IdContratante) AS FacturadoNeto,
       369970.12 AS NetoEsperado
FROM contratantes k
WHERE k.IdContratante = @ohla;

-- -------------------------------------------------------------------------------------
-- 5. Cada comprobante contra su PDF de SUNAT (fecha, valor de venta, total), esté donde
--    esté (también si fuera de otro cliente)
-- -------------------------------------------------------------------------------------
SELECT pdf.Tipo, CONCAT('E001-', pdf.Numero) AS Citado, c.IdComprobante, c.IdContratante,
       c.FechaEmision, pdf.Fecha AS FechaPdf, c.ValorVenta, pdf.ValorVenta AS VVPdf,
       c.Total, pdf.Total AS TotalPdf,
       (c.FechaEmision = pdf.Fecha AND c.Moneda = 'PEN' AND c.ValorVenta = pdf.ValorVenta
        AND c.Total = pdf.Total AND c.IdContratante = @ohla) AS IgualAlPdf
FROM (
  SELECT '01' AS Tipo, 192 AS Numero, DATE '2022-02-22' AS Fecha, 37150.40 AS ValorVenta, 43837.47 AS Total
  UNION ALL SELECT '01', 193, DATE '2022-02-23', 37150.40, 43837.47
  UNION ALL SELECT '01', 194, DATE '2022-02-23', 37150.40, 43837.47
  UNION ALL SELECT '01', 198, DATE '2022-04-04',  9287.60, 10959.37
  UNION ALL SELECT '01', 200, DATE '2022-05-26', 24552.00, 28971.36
  UNION ALL SELECT '01', 204, DATE '2022-06-23', 24552.00, 28971.36
  UNION ALL SELECT '01', 205, DATE '2022-07-18', 68621.60, 80973.49
  UNION ALL SELECT '01', 208, DATE '2022-08-29', 17155.40, 20243.37
  UNION ALL SELECT '01', 213, DATE '2022-10-31', 68621.60, 80973.49
  UNION ALL SELECT '01', 215, DATE '2022-12-19', 37150.40, 43837.47
  UNION ALL SELECT '01', 226, DATE '2023-07-03', 26443.00, 31202.74
  UNION ALL SELECT '07',  51, DATE '2022-02-23', 37150.40, 43837.47
  UNION ALL SELECT '07',  52, DATE '2022-02-23', 37150.40, 43837.47
  UNION ALL SELECT '07',  57, DATE '2023-07-07',     0.00,     0.00
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = pdf.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
ORDER BY pdf.Tipo, pdf.Numero;

-- Comprobantes del RUC fuera de los 14 citados (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante = @ohla OR c.ClienteNumeroDocumento = @ruc_ohla)
  AND NOT (t.CodigoSunat = '01' AND c.Serie = 'E001'
           AND c.Correlativo IN (192, 193, 194, 198, 200, 204, 205, 208, 213, 215, 226))
  AND NOT (t.CodigoSunat = '07' AND c.Serie = 'E001' AND c.Correlativo IN (51, 52, 57))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito: tipo, motivo, facturas que modifican, importe afectado y cuotas
--    (NC 51 y 52: tipo 01 sobre E001-192 y E001-193; NC 57: tipo 13 sobre E001-226, por
--    S/ 0.00, con su cuota al 18/07/2023 por S/ 27,458.74)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, n.SustentoMultiple,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, f.Total AS TotalFactura, r.MontoAfectado,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = nc.IdComprobante) AS CuotasNC
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @ohla
   OR f.IdContratante = @ohla
   OR (nc.Serie = 'E001' AND nc.Correlativo IN (51, 52, 57))
ORDER BY nc.Correlativo;

-- Las NC tipo 13 de toda la base (pendientes globales de H-04 reportados en el lote 2):
-- su factura, la condición de pago de la factura y las cuotas de ambas
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante, r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, f.CondicionPago, r.MontoAfectado,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto))
          FROM comprobante_cuota q WHERE q.IdComprobante = f.IdComprobante) AS CuotasFactura,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto))
          FROM comprobante_cuota q WHERE q.IdComprobante = nc.IdComprobante) AS CuotasNC
FROM notascredito n
JOIN comprobantespago nc ON nc.IdComprobante = n.IdComprobanteNC
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = n.IdComprobanteNC
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE n.CodigoTipoNota = '13'
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 7. Condición de pago, cuotas y observación de las 11 facturas contra su PDF (H-18 y
--    H-31). E001-192 al contado; las demás al crédito con 1 cuota; observación «CREDITO A
--    7 DIAS» en E001-193, E001-194 y E001-200 (las demás, vacía). La cuota original de
--    E001-226 (S/ 26,443.00) es la del PDF; la NC 57 la corrige.
-- -------------------------------------------------------------------------------------
SELECT pdf.Numero, c.IdComprobante, c.FechaEmision, c.Total, d.MontoDetraccion,
       c.Total - COALESCE(d.MontoDetraccion, 0) AS TotalMenosDetraccion,
       c.CondicionPago, pdf.Condicion AS CondicionPdf,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS CuotasBase,
       pdf.Vencimiento AS VencimientoPdf, pdf.Cuota AS CuotaPdf,
       c.Observacion, pdf.Observacion AS ObservacionPdf
FROM (
  SELECT 192 AS Numero, 'CONTADO' AS Condicion, CAST(NULL AS DATE) AS Vencimiento,
         CAST(NULL AS DECIMAL(18,2)) AS Cuota, CAST(NULL AS CHAR(50)) AS Observacion
  UNION ALL SELECT 193, 'CREDITO', DATE '2022-03-04', 43837.47, 'CREDITO A 7 DIAS'
  UNION ALL SELECT 194, 'CREDITO', DATE '2022-03-04', 38577.47, 'CREDITO A 7 DIAS'
  UNION ALL SELECT 198, 'CREDITO', DATE '2022-04-20',  9644.37, NULL
  UNION ALL SELECT 200, 'CREDITO', DATE '2022-06-02', 25494.36, 'CREDITO A 7 DIAS'
  UNION ALL SELECT 204, 'CREDITO', DATE '2022-07-08', 25494.36, NULL
  UNION ALL SELECT 205, 'CREDITO', DATE '2022-07-27', 71256.49, NULL
  UNION ALL SELECT 208, 'CREDITO', DATE '2022-09-15', 17814.37, NULL
  UNION ALL SELECT 213, 'CREDITO', DATE '2022-11-15', 71256.49, NULL
  UNION ALL SELECT 215, 'CREDITO', DATE '2023-01-03', 38577.47, NULL
  UNION ALL SELECT 226, 'CREDITO', DATE '2023-07-18', 26443.00, NULL
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = '01'
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
ORDER BY pdf.Numero;

-- Precedente: observaciones ya registradas (H-31) y facturas anuladas al crédito con cuotas
SELECT h.Migracion, h.Hallazgo, h.Registro, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'comprobantespago' AND h.Columna IN ('Observacion', 'CondicionPago')
ORDER BY h.Migracion, h.Registro;

SELECT CONCAT(f.Serie, '-', f.Correlativo) AS FacturaAnulada, f.CondicionPago,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = f.IdComprobante) AS Cuotas,
       CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, n.CodigoTipoNota, r.MontoAfectado, f.Total
FROM notacredito_referencia r
JOIN notascredito n ON n.IdComprobanteNC = r.IdComprobanteNC
JOIN comprobantespago nc ON nc.IdComprobante = r.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE r.MontoAfectado = f.Total AND f.CondicionPago IS NOT NULL
ORDER BY f.Correlativo;

-- -------------------------------------------------------------------------------------
-- 8. Líneas de detalle de los 14 comprobantes: entregable, clasificación histórica y
--    descripción completa (H-29: caracteres perdidos como «?»)
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdProyecto,
       cc.OrdenDetalle, l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Cantidad, cc.UnidadMedida, cc.ValorUnitario, cc.Importe,
       (cc.Descripcion LIKE '%?%') AS ConInterrogacion, CHAR_LENGTH(cc.Descripcion) AS Largo,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @ohla
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Cómo se clasificaron sus textos históricos (migración 018) y la línea del proyecto (019)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Migracion IN ('018', '019')
  AND (h.Registro IN (SELECT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
                       WHERE c.IdContratante = @ohla)
       OR h.Registro IN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo, ' #', cc.OrdenDetalle)
                           FROM comprobanteconceptos cc
                           JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
                           JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
                          WHERE c.IdContratante = @ohla))
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 9. Detracciones contra las 9 constancias SPOT de Drive (H-21; todas del cliente, usuario
--    SOL OBRASCON). E001-215 trae el código 037. E001-204 y E001-205 se pagaron en la misma
--    operación SPOT. E001-192 y E001-193 (anuladas): NO_APLICA.
-- -------------------------------------------------------------------------------------
SELECT pdf.Numero, d.IdDetraccion, c.IdComprobante, c.Total, d.Estado,
       d.NumeroConstancia, pdf.Constancia AS ConstanciaDrive,
       d.FechaDetraccion, pdf.Fecha AS FechaDrive,
       d.PorcentajeDetraccion, d.MontoDetraccion, d.MontoDepositado, pdf.Monto AS MontoDrive,
       d.CodigoBienServicio, pdf.Codigo AS CodigoDrive, d.DepositadoPor, d.Observacion,
       pdf.Operacion AS OperacionDrive, d.HipervinculoDetraccion,
       (TRIM(d.NumeroConstancia) <=> pdf.Constancia AND d.FechaDetraccion <=> pdf.Fecha
        AND d.MontoDetraccion <=> pdf.Monto AND d.MontoDepositado <=> pdf.Monto) AS ConstanciaIgual
FROM (
  SELECT 192 AS Numero, CAST(NULL AS CHAR(20)) AS Constancia, CAST(NULL AS DATE) AS Fecha,
         CAST(NULL AS DECIMAL(18,2)) AS Monto, CAST(NULL AS CHAR(3)) AS Codigo,
         CAST(NULL AS CHAR(20)) AS Operacion
  UNION ALL SELECT 193, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 194, '160966208', DATE '2022-02-28', 5260.00, '022', '1576400492'
  UNION ALL SELECT 198, '165941062', DATE '2022-04-28', 1315.00, '022', '1602231351'
  UNION ALL SELECT 200, '170466289', DATE '2022-06-16', 3477.00, '022', '1625062592'
  UNION ALL SELECT 204, '173761462', DATE '2022-07-27', 3477.00, '022', '1647255570'
  UNION ALL SELECT 205, '173761463', DATE '2022-07-27', 9717.00, '022', '1647255570'
  UNION ALL SELECT 208, '179498900', DATE '2022-09-29', 2429.00, '022', '1680372940'
  UNION ALL SELECT 213, '184268859', DATE '2022-11-18', 9717.00, '022', '1707207165'
  UNION ALL SELECT 215, '189381631', DATE '2023-01-06', 5260.00, '037', '1728189604'
  UNION ALL SELECT 226, '205941012', DATE '2023-07-21', 3744.00, '022', '1825418181'
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = '01'
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
ORDER BY pdf.Numero;

-- Las constancias: ¿alguna la usa otra detracción? ¿están en el extracto del BN?
SELECT k.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = k.Constancia) AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = k.Constancia) AS EnExtractoBN
FROM (SELECT '160966208' AS Constancia UNION ALL SELECT '165941062' UNION ALL SELECT '170466289'
      UNION ALL SELECT '173761462' UNION ALL SELECT '173761463' UNION ALL SELECT '179498900'
      UNION ALL SELECT '184268859' UNION ALL SELECT '189381631' UNION ALL SELECT '205941012') k;

SELECT COUNT(*) AS MovimientosBNDelCliente
FROM tes_movimiento_detraccion m
WHERE m.RucDepositante = @ruc_ohla;

-- Tasas del 022 y del 037 vigentes en las fechas de emisión
SELECT t.Tributo, t.Codigo, t.Descripcion, t.Porcentaje, t.VigenteDesde, t.VigenteHasta
FROM par_tasa t
WHERE t.Tributo = 'DETRACCION' AND t.Codigo IN ('022', '037')
ORDER BY t.Codigo, t.VigenteDesde;

-- -------------------------------------------------------------------------------------
-- 10. Cobranza: pagos y ajustes por factura (H-28: E001-200 tiene S/ 1,053.00 sin abono)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante AND d.Estado <> 'ANULADO') AS Pagado,
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante AND a.Estado = 'APROBADA') AS Ajustes,
       d.Estado AS EstadoDetraccion, d.MontoDetraccion, d.DepositadoPor,
       c.Total - COALESCE(d.MontoDetraccion, 0) AS NetoEsperado
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @ohla
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 11. Depósitos contra los estados de cuenta del BCP (H-09). Todos por Telecrédito («TLC»):
--   E001-194  25/02/2022  38,577.47  op. 308432
--   E001-198  17/05/2022   9,644.37  op. 613878
--   E001-200  14/06/2022  24,441.36  op. 858772   (faltan S/ 1,053.00: H-28)
--   E001-204 + E001-205  27/07/2022  96,750.85 en UN abono («VARIOS OBRASCON HUARTE»),
--                        op. 132634 = 25,494.36 + 71,256.49
--   E001-208  17/10/2022  17,814.37  op. 117617   (mismo EECC que el Consejo Fiscal)
--   E001-213  10/11/2022  71,256.49  op. 643714
--   E001-215  21/02/2023  38,577.47  op. 279776
--   E001-226  18/08/2023  27,458.74  op. 536445
-- -------------------------------------------------------------------------------------
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, pg.IdPagoFactura, pg.IdDepositoBancario,
       d.IdBanco, b.descripcion AS Banco, d.IdCuentaEmpresa, d.FechaAbono, eecc.Fecha AS FechaEECC,
       d.MontoTotalDepositado, eecc.Monto AS MontoEECC, pg.MontoAplicado, pg.MontoConsumidoDeposito,
       d.Moneda, d.NumeroOperacion, eecc.Operacion AS OperacionEECC, d.Canal, d.DepositadoPor,
       d.Estado, d.Observacion, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ': ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = pg.IdDepositoBancario) AS AplicacionesDelDeposito
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
LEFT JOIN (
  SELECT 194 AS Numero, DATE '2022-02-25' AS Fecha, 38577.47 AS Monto, '308432' AS Operacion
  UNION ALL SELECT 198, DATE '2022-05-17',  9644.37, '613878'
  UNION ALL SELECT 200, DATE '2022-06-14', 24441.36, '858772'
  UNION ALL SELECT 204, DATE '2022-07-27', 96750.85, '132634'
  UNION ALL SELECT 205, DATE '2022-07-27', 96750.85, '132634'
  UNION ALL SELECT 208, DATE '2022-10-17', 17814.37, '117617'
  UNION ALL SELECT 213, DATE '2022-11-10', 71256.49, '643714'
  UNION ALL SELECT 215, DATE '2023-02-21', 38577.47, '279776'
  UNION ALL SELECT 226, DATE '2023-08-18', 27458.74, '536445'
) eecc ON eecc.Numero = c.Correlativo
WHERE c.IdContratante = @ohla
ORDER BY c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Depósitos del BCP en las fechas de los EECC (o en la fecha errada 2023-02-06 del Excel),
-- con las operaciones citadas o con los mismos vouchers: ¿hay abonos sin aplicar o de otro
-- cliente con el mismo voucher?
SELECT d.IdDepositoBancario, b.descripcion AS Banco, d.FechaAbono, d.MontoTotalDepositado,
       d.NumeroOperacion, d.OperacionVigente, d.Canal, d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, '): ', p2.MontoAplicado)
                            ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE d.FechaAbono IN ('2022-02-25', '2022-05-15', '2022-05-17', '2022-06-14', '2022-07-27',
                       '2022-10-17', '2022-11-10', '2023-02-06', '2023-02-21', '2023-08-18')
   OR TRIM(d.NumeroOperacion) IN ('308432', '613878', '858772', '132634', '117617', '643714',
                                  '279776', '536445')
   OR d.HipervinculoVoucher IN (
        SELECT d2.HipervinculoVoucher FROM depositosbanco d2
          JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
          JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
         WHERE c.IdContratante = @ohla AND d2.HipervinculoVoucher IS NOT NULL)
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Precedente: depósitos con número de operación o canal ya registrados (H-09)
SELECT h.Migracion, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'depositosbanco'
ORDER BY h.Migracion, h.Registro, h.Columna;

-- Cuentas de la empresa y movimientos bancarios importados (H-26)
SELECT 'tes_cuenta_empresa' AS Tabla, COUNT(*) AS Filas,
       SUM(REPLACE(e.NumeroCuenta, '-', '') = '1912408553017') AS CuentaBcpDelEECC
FROM tes_cuenta_empresa e
UNION ALL
SELECT 'tes_movimiento_bancario', COUNT(*),
       SUM(TRIM(m.NumeroOperacion) IN ('308432', '613878', '858772', '132634', '117617', '643714',
                                       '279776', '536445'))
FROM tes_movimiento_bancario m;

-- Ajustes de saldo registrados en sus facturas
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @ohla
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 12. Contratos del cliente o de sus proyectos (la carpeta está vacía: no se crea ninguno,
--     y «CT-004» del Excel no es un documento)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.NroDocumentoProyecto,
       k.FechaSuscripcion, k.ImporteTotal, k.Moneda, k.Estado
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @ohla
   OR k.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @ohla)
   OR k.NroDocumentoProyecto LIKE '%CT-004%'
ORDER BY k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @ohla
UNION ALL
SELECT 'fac_borrador', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @ohla;

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @ohla
      UNION ALL
      SELECT DISTINCT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
       WHERE c.IdContratante = @ohla
      UNION ALL
      SELECT CONCAT('cliente ', @ohla)) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT(k.Clave, ' %')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
WHERE h.Migracion NOT IN ('016')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @ohla))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante = @ohla))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(c.IdProyecto AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @ohla))
   OR (a.Entidad = 'cliente' AND a.IdEntidad = CAST(@ohla AS CHAR))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeo (INEI): departamentos de la Red Vial N° 4 (Pativilca - Puerto Salaverry)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.idubigeo IN ('02', '13', '15')
   OR (CHAR_LENGTH(u.idubigeo) = 6 AND u.idubigeo IN ('020000', '130000', '150000'))
   OR u.nomdist IN ('PATIVILCA', 'SALAVERRY')
ORDER BY u.idubigeo;

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de servicios: líneas y entregables (con su uso actual), para elegir la
--     línea del proyecto y el entregable de cada factura (plan de cierre, acompañamiento,
--     levantamiento topográfico)
-- -------------------------------------------------------------------------------------
SELECT l.IdLineaServicio, l.Codigo, l.Nombre, l.Activo,
       (SELECT COUNT(*) FROM proyectos p WHERE p.IdLineaServicio = l.IdLineaServicio) AS Proyectos
FROM cat_linea_servicio l
ORDER BY l.IdLineaServicio;

SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre, e.Activo,
       (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdTipoEntregable = e.IdTipoEntregable) AS Lineas
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
