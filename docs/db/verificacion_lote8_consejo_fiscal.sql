-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 8: carpeta CONTRATOS/MONITOREO DE VENTILACION.
--   Caso único: SECRETARIA TECNICA DEL CONSEJO FISCAL (MEF, RUC 20601644691), OS-0000101
-- Diagnóstico previo a la migración 033. Ejecutar en el Docker local (127.0.0.1:3308, base
-- gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Caso (número E001 según el PDF de SUNAT; sin NC)
--   F 210 (28/09/2022)  VV 4,800.00 + IGV 864.00 = S/ 5,664.00 = O/S 0000101 (100 %)
--   Crédito, 1 cuota al 13/10/2022 por S/ 4,984.00 (total − detracción S/ 680.00)
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_cf := '20601644691';
SET @cf := NULL;

SELECT IdContratante INTO @cf FROM contratantes WHERE NroDocumento = @ruc_cf;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados) y sus direcciones
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo,
       (k.NombreEmpresa = 'SECRETARIA TECNICA DEL CONSEJO FISCAL' COLLATE utf8mb4_bin) AS IgualAlPdf
FROM contratantes k
WHERE k.NroDocumento = @ruc_cf
   OR k.NombreEmpresa LIKE '%CONSEJO FISCAL%' OR k.NombreEmpresa LIKE '%SECRETARIA TECNICA%'
   OR k.NombreEmpresa LIKE '%ECONOMIA Y FINANZAS%' OR k.NombreEmpresa LIKE 'MEF%'
   OR k.NombreEmpresa LIKE '% MEF%'
ORDER BY k.IdContratante;

SELECT d.IdContratante, d.IdDireccion, d.Direccion, d.EsPrincipal, d.Activa, d.PrincipalDe,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE d.IdContratante = @cf
ORDER BY d.IdDireccion;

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
WHERE px.IdContratante = @cf
ORDER BY p.IdProyecto;

-- Comprobantes de OTROS clientes en sus proyectos (esperado: ninguno)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @cf)
  AND c.IdContratante <> @cf
ORDER BY c.FechaEmision, c.Correlativo;

-- Proyectos de cualquier cliente con nombre de ventilación / Consejo Fiscal / MEF (¿el
-- mismo servicio registrado en otro proyecto?) y su línea
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%VENTILACION%' OR p.Nombre LIKE '%VENTILACIÓN%' OR p.Nombre LIKE '%CONSEJO%'
   OR p.Nombre LIKE '%FISCAL%' OR p.Nombre LIKE '%MEF%' OR p.Nombre LIKE '%TECNICO%'
   OR p.Servicio LIKE '%VENTILACION%' OR p.Servicio LIKE '%CONSEJO%'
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
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @cf)
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes del cliente (por cliente o por RUC copiado en el comprobante) y su
--    facturado neto
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdDireccion, c.ClienteNumeroDocumento, c.ClienteRazonSocial,
       c.IdProyecto, c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total,
       c.CondicionPago, c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @cf OR c.ClienteNumeroDocumento = @ruc_cf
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
         WHERE f.IdContratante = k.IdContratante) AS NotasAfectan
FROM contratantes k
WHERE k.IdContratante = @cf;

-- -------------------------------------------------------------------------------------
-- 5. E001-210 contra su PDF (cliente, proyecto, fecha y montos), esté donde esté
-- -------------------------------------------------------------------------------------
SELECT CONCAT('01-E001-', 210) AS Citado, c.IdComprobante, c.FechaEmision, '2022-09-28' AS FechaPdf,
       c.IdContratante, k.NroDocumento AS RucCliente, c.ClienteNumeroDocumento AS RucCopiado,
       c.IdProyecto, c.Moneda, c.ValorVenta, 4800.00 AS VVPdf, c.IGV, 864.00 AS IGVPdf,
       c.Total, 5664.00 AS TotalPdf,
       (c.FechaEmision = '2022-09-28' AND c.Moneda = 'PEN' AND c.ValorVenta = 4800.00
        AND c.IGV = 864.00 AND c.Total = 5664.00) AS IgualAlPdf
FROM tiposcomprobante t
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = 210
LEFT JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE t.CodigoSunat = '01';

-- -------------------------------------------------------------------------------------
-- 6. Líneas de detalle: entregable, cantidades y descripción contra el texto literal del
--    PDF de SUNAT (H-29)
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       c.IdProyecto, cc.OrdenDetalle, l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Cantidad, cc.UnidadMedida, cc.ValorUnitario, cc.Importe,
       (cc.Descripcion = 'SERVICIO DE ESTUDIO DEL SISTEMA DE VENTILACION MECANICA Y NATURAL PARA LAS OFICINAS DE LA SECRETARIA TECNICA DEL CONSEJO FISCAL' COLLATE utf8mb4_bin) AS IgualAlPdf,
       CHAR_LENGTH(cc.Descripcion) AS Largo, cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @cf
   OR (t.CodigoSunat = '01' AND c.Serie = 'E001' AND c.Correlativo = 210)
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Otros comprobantes que citan la O/S o el servicio de ventilación (¿alguno fuera del lote?)
SELECT cc.IdComprobante, CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante,
       c.IdContratante, c.IdProyecto, cc.OrdenDetalle, LEFT(cc.Descripcion, 160) AS Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (cc.Descripcion LIKE '%VENTILACI%' OR cc.Descripcion LIKE '%CONSEJO FISCAL%'
       OR cc.Descripcion LIKE '%0000101%' OR cc.Descripcion LIKE '%OS-00101%'
       OR cc.Descripcion LIKE '%CO2%')
  AND c.IdContratante <> @cf
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 7. Notas de crédito que afecten a sus facturas (esperado: ninguna)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, r.MontoAfectado
FROM notacredito_referencia r
JOIN comprobantespago nc ON nc.IdComprobante = r.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @cf OR f.IdContratante = @cf
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 8. Contratos del cliente, de sus proyectos o con esta O/S (esperado: ninguno)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @cf
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @cf)
   OR k.NroDocumentoProyecto LIKE '%0000101%' OR k.NroDocumentoProyecto LIKE '%00101%'
   OR k.ObjetoContrato LIKE '%VENTILACI%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- Contratos ya cargados sin fecha de inicio o de fin (precedente para FechaInicio/FechaFin NULL)
SELECT k.IdContratoProyecto, k.IdProyecto, k.TipoContrato, k.NroDocumentoProyecto, k.FechaSuscripcion,
       k.FechaInicio, k.FechaFin, k.ImporteTotal
FROM contratosdeproyectos k
WHERE k.FechaInicio IS NULL OR k.FechaFin IS NULL
ORDER BY k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 9. Comprobantes del RUC fuera de E001-210 (deben salir 0 filas)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante = @cf OR c.ClienteNumeroDocumento = @ruc_cf)
  AND NOT (t.CodigoSunat = '01' AND c.Serie = 'E001' AND c.Correlativo = 210)
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 10. Condición de pago y cuotas (H-18): el PDF dice crédito, 1 cuota al 13/10/2022 por
--     S/ 4,984.00. Precedente: las facturas al crédito de los lotes 2 a 4 (cuota = total −
--     detracción)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, c.CondicionPago,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS DetalleCuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.IdContratante = @cf
ORDER BY c.Correlativo;

SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.Total, d.MontoDetraccion,
       c.Total - COALESCE(d.MontoDetraccion, 0) AS TotalMenosDetraccion,
       q.NumeroCuota, q.FechaVencimiento, q.Monto
FROM comprobante_cuota q
JOIN comprobantespago c ON c.IdComprobante = q.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
ORDER BY c.Correlativo, q.NumeroCuota;

-- -------------------------------------------------------------------------------------
-- 11. Detracción (H-21). Constancia SPOT en Drive: 181757744 del 18/10/2022, S/ 680.00
--     (12 %), código 022, depositada por el cliente (usuario SOL SIAF), operación
--     1689956504, N° de pago de detracciones 0001849407950, periodo 202209.
-- -------------------------------------------------------------------------------------
SELECT d.IdDetraccion, c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, ROUND(c.Total * 0.12, 2) AS Total12, d.Estado,
       d.NumeroConstancia, '181757744' AS ConstanciaDrive,
       d.PorcentajeDetraccion, d.MontoDetraccion, 680.00 AS MontoDrive, d.MontoDepositado,
       d.FechaDetraccion, '2022-10-18' AS FechaDrive, d.CodigoBienServicio, d.DepositadoPor,
       d.HipervinculoDetraccion, d.Observacion, d.RegistradoPor, d.RegistradoEn,
       (TRIM(d.NumeroConstancia) = '181757744' AND d.FechaDetraccion = '2022-10-18'
        AND d.MontoDetraccion = 680.00 AND d.MontoDepositado = 680.00
        AND d.PorcentajeDetraccion = 12.00) AS IgualADrive
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @cf OR (c.Serie = 'E001' AND c.Correlativo = 210)
ORDER BY c.Correlativo;

-- La constancia: ¿la usa otra detracción? ¿está en el extracto de la cuenta de
-- detracciones del BN?
SELECT '181757744' AS Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = '181757744') AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = '181757744'
            OR m.RucDepositante = @ruc_cf
            OR (m.SerieComprobante = 'E001' AND m.NumeroComprobante = 210)) AS EnExtractoBN;

-- Tasa del 022 vigente en la fecha de emisión (parámetros de la fase 4)
SELECT t.Tributo, t.Codigo, t.Descripcion, t.Porcentaje, t.VigenteDesde, t.VigenteHasta, t.BaseLegal
FROM par_tasa t
WHERE t.Tributo = 'DETRACCION' AND t.Codigo = '022'
ORDER BY t.VigenteDesde;

-- Formato de la observación de las detracciones completadas en lotes anteriores (H-21)
SELECT h.Migracion, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'detracciones' AND h.Columna = 'Observacion'
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 12. Cobranza: pagos, ajustes y depósito (H-09). Estado de cuenta BCP de octubre de 2022
--     (cta. 191-2408553-0-17): abono del 18/10/2022 por S/ 4,984.00, «NACION 0000»,
--     «VEN SUC LIMA», operación 985153. El mismo estado de cuenta trae el abono de
--     E001-208 (OHLA) del 17/10/2022.
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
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
WHERE c.IdContratante = @cf
ORDER BY c.Correlativo;

-- Pagos de la factura con su depósito, voucher y las demás aplicaciones del depósito
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.IdContratante, pg.IdPagoFactura,
       pg.IdDepositoBancario, d.IdBanco, b.descripcion AS Banco, d.IdCuentaEmpresa, d.FechaAbono,
       d.MontoTotalDepositado, d.Moneda, d.NumeroOperacion, d.Canal, d.DepositadoPor, d.Estado,
       d.Observacion, pg.MontoAplicado, pg.MontoConsumidoDeposito, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ': ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = pg.IdDepositoBancario) AS AplicacionesDelDeposito
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE c.IdContratante = @cf
ORDER BY c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Depósitos con el mismo voucher que el de E001-210, o del BCP en octubre de 2022 (el estado
-- de cuenta mensual también trae E001-208 de OHLA), o con la operación 985153
SELECT d.IdDepositoBancario, b.descripcion AS Banco, d.FechaAbono, d.MontoTotalDepositado,
       d.NumeroOperacion, d.Canal, d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, '): ', p2.MontoAplicado)
                            ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE d.HipervinculoVoucher IN (
        SELECT d2.HipervinculoVoucher FROM depositosbanco d2
          JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
          JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
         WHERE c.IdContratante = @cf AND d2.HipervinculoVoucher IS NOT NULL)
   OR (d.FechaAbono BETWEEN '2022-10-01' AND '2022-10-31')
   OR TRIM(d.NumeroOperacion) = '985153'
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Cuentas de la empresa y movimientos bancarios importados (H-26): ¿está la cuenta BCP
-- 191-2408553-0-17 o la operación 985153?
SELECT 'tes_cuenta_empresa' AS Tabla, COUNT(*) AS Filas,
       SUM(REPLACE(e.NumeroCuenta, '-', '') = '1912408553017') AS CuentaBcpDelEECC
FROM tes_cuenta_empresa e
UNION ALL
SELECT 'tes_movimiento_bancario', COUNT(*), SUM(TRIM(m.NumeroOperacion) = '985153')
FROM tes_movimiento_bancario m;

-- Ajustes de saldo registrados en sus facturas
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @cf
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @cf
UNION ALL
SELECT 'fac_borrador', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @cf;

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @cf
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante = @cf
      UNION ALL
      SELECT CONCAT('cliente ', @cf)) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT(k.Clave, ' %')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @cf))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante = @cf))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(x.IdProyecto AS CHAR) FROM proyectoxcontratante x WHERE x.IdContratante = @cf))
   OR (a.Entidad = 'cliente' AND a.IdEntidad = CAST(@cf AS CHAR))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeo (INEI): distrito de Magdalena del Mar (Lima), donde están las oficinas
--     (Calle Contralmirante Montero N° 411, Of. 1402)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.nomdist LIKE '%MAGDALENA%'
ORDER BY u.idubigeo;

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de servicios: líneas y entregables (con su uso actual), para elegir la
--     línea del proyecto y el entregable de E001-210
-- -------------------------------------------------------------------------------------
SELECT l.IdLineaServicio, l.Codigo, l.Nombre, l.Descripcion, l.Activo,
       (SELECT COUNT(*) FROM proyectos p WHERE p.IdLineaServicio = l.IdLineaServicio) AS Proyectos
FROM cat_linea_servicio l
ORDER BY l.IdLineaServicio;

SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre, e.Activo,
       (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdTipoEntregable = e.IdTipoEntregable) AS Lineas
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
