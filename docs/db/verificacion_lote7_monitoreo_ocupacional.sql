-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 7: carpeta CONTRATOS/MONITOREO OCUPACIONAL.
--   Caso 1: EMPRESA DE SERVICIOS MULTIPLES SAN ANTONIO S.A.C. (RUC 20467491467), OS-00000592
--   Caso 2: PACIFIC PERU CARGO S.A.C.                         (RUC 20514527475), OS-00001705
-- Diagnóstico previo a la migración 032. Ejecutar en el Docker local (127.0.0.1:3308, base
-- gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Casos (números E001 según los PDF de SUNAT; ninguno tiene NC)
--   1 SAN ANTONIO   F 51 (30 %) y 55 (70 %)   neto S/ 2,784.80 = O/S 00000592
--   2 PACIFIC       F 52 (30 %) y 56 (70 %)   neto S/ 2,773.00 = O/S 00001705
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_sa := '20467491467';
SET @ruc_pc := '20514527475';

SELECT IdContratante INTO @sa FROM contratantes WHERE NroDocumento = @ruc_sa;
SELECT IdContratante INTO @pc FROM contratantes WHERE NroDocumento = @ruc_pc;

-- -------------------------------------------------------------------------------------
-- 1. Clientes (por RUC y por nombre, para descartar duplicados) y sus direcciones
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento IN (@ruc_sa, @ruc_pc)
   OR k.NombreEmpresa LIKE '%SAN ANTONIO%' OR k.NombreEmpresa LIKE '%PACIFIC%'
ORDER BY k.IdContratante;

SELECT d.IdContratante, d.IdDireccion, d.Direccion, d.EsPrincipal, d.Activa, d.PrincipalDe,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE d.IdContratante IN (@sa, @pc)
ORDER BY d.IdContratante, d.IdDireccion;

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de los 2 clientes: línea, ubigeos, comprobantes, contratos y otros clientes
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
WHERE px.IdContratante IN (@sa, @pc)
ORDER BY px.IdContratante, p.IdProyecto;

-- Comprobantes de OTROS clientes en esos proyectos (servicios distintos que comparten
-- el proyecto genérico), con su detracción y su descripción
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto,
       c.ValorVenta, c.Total, d.Estado AS EstadoDetraccion, d.NumeroConstancia,
       (SELECT LEFT(cc.Descripcion, 120) FROM comprobanteconceptos cc
         WHERE cc.IdComprobante = c.IdComprobante ORDER BY cc.OrdenDetalle LIMIT 1) AS Descripcion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante IN (@sa, @pc))
  AND c.IdContratante NOT IN (@sa, @pc)
ORDER BY c.FechaEmision, c.Correlativo;

-- Proyectos de cualquier cliente con nombre de monitoreo / SSOMA / ambiental (¿el mismo
-- servicio registrado en otro proyecto?) y su línea
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%MONITOREO%' OR p.Nombre LIKE '%OCUPACIONAL%' OR p.Nombre LIKE '%SSOMA%'
   OR p.Nombre LIKE '%AMBIENTAL%' OR p.Nombre LIKE '%SAN ANTONIO%' OR p.Nombre LIKE '%PACIFIC%'
   OR p.Servicio LIKE '%MONITOREO%' OR p.Servicio LIKE '%OCUPACIONAL%'
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto en TODAS las tablas con IdProyecto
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
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x
                        WHERE x.IdContratante IN (@sa, @pc))
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de los 2 clientes (por cliente o por RUC copiado en el comprobante)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdDireccion, c.ClienteNumeroDocumento, c.ClienteRazonSocial,
       c.IdProyecto, c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total,
       c.CondicionPago, c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante IN (@sa, @pc)
   OR c.ClienteNumeroDocumento IN (@ruc_sa, @ruc_pc)
ORDER BY c.IdContratante, t.CodigoSunat, c.Correlativo;

-- Facturado neto por cliente (facturas − Σ MontoAfectado de sus NC)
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
WHERE k.IdContratante IN (@sa, @pc)
ORDER BY k.IdContratante;

-- -------------------------------------------------------------------------------------
-- 5. Cada número citado en los PDF, esté donde esté (cliente, proyecto, montos contra
--    el PDF)
-- -------------------------------------------------------------------------------------
WITH citados AS (
  SELECT * FROM (VALUES
    ROW(1, '01', 51, '2018-12-10', 708.00, 835.44), ROW(1, '01', 55, '2019-01-11', 1652.00, 1949.36),
    ROW(2, '01', 52, '2018-12-10', 705.00, 831.90), ROW(2, '01', 56, '2019-01-11', 1645.00, 1941.10)
  ) AS x (Caso, Tipo, Numero, FechaPdf, VVPdf, TotalPdf)
)
SELECT x.Caso, CONCAT(x.Tipo, '-E001-', x.Numero) AS Citado, c.IdComprobante,
       c.FechaEmision, x.FechaPdf, c.IdContratante, k.NroDocumento AS RucCliente,
       c.ClienteNumeroDocumento AS RucCopiado, c.ClienteRazonSocial, c.IdProyecto,
       c.ValorVenta, x.VVPdf, c.IGV, c.Total, x.TotalPdf,
       (c.FechaEmision = x.FechaPdf AND c.ValorVenta = x.VVPdf AND c.Total = x.TotalPdf) AS IgualAlPdf
FROM citados x
LEFT JOIN tiposcomprobante t ON t.CodigoSunat = x.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = x.Numero
LEFT JOIN contratantes k ON k.IdContratante = c.IdContratante
ORDER BY x.Caso, x.Numero;

-- -------------------------------------------------------------------------------------
-- 6. Líneas de detalle: entregable, cantidades y descripción contra el texto literal del
--    PDF de SUNAT (el Excel pegó textos de Ev. Huancayo en E001-51 y E001-52) — H-29
-- -------------------------------------------------------------------------------------
WITH pdf AS (
  SELECT * FROM (VALUES
    ROW(51, 'PAGO DEL 30% POR INICIO DE SERVICIO SEGUN OS-00000592, MONITOREO OCUPACIONAL: SONOMETRIA (1), ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2)'),
    ROW(55, 'PAGO DEL 70% COMO TERMINO DE SERVICIO SEGUN OS-00000592, MONITOREO OCUPACIONAL: SONOMETRIA (1), ILUMINACION (3), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).'),
    ROW(52, 'PAGO DEL 30% POR INICIO DE SERVICIO SEGUN OS-00001705, MONITOREO OCUPACIONAL: SONOMETRIA (2), ILIMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2)'),
    ROW(56, 'PAGO DEL 70% COMO TERMINO DE SERVICIO SEGUN OS-00001705, MONITOREO OCUPACIONAL: SONOMETRIA (2), ILUMINACION (2), VIBRACION CUERPO, MANO, BRAZO (1), POLVO RESPIRABLE (1), ERGONOMIA (3), AGENTE PSICOLOGICO (2).')
  ) AS x (Numero, Texto)
)
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       c.IdProyecto, cc.OrdenDetalle, l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Cantidad, cc.UnidadMedida, cc.ValorUnitario, cc.Importe,
       (cc.Descripcion = pdf.Texto COLLATE utf8mb4_bin) AS IgualAlPdf,
       CHAR_LENGTH(cc.Descripcion) AS Largo, cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
LEFT JOIN pdf ON pdf.Numero = c.Correlativo AND t.CodigoSunat = '01' AND c.Serie = 'E001'
WHERE c.IdContratante IN (@sa, @pc)
   OR (t.CodigoSunat = '01' AND c.Serie = 'E001' AND c.Correlativo IN (51, 52, 55, 56))
ORDER BY c.IdContratante, t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Otros comprobantes que citan estas O/S o el servicio de monitoreo (¿alguno fuera del lote?)
SELECT cc.IdComprobante, CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante,
       c.IdContratante, c.IdProyecto, cc.OrdenDetalle, LEFT(cc.Descripcion, 160) AS Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (cc.Descripcion LIKE '%MONITOREO%' OR cc.Descripcion LIKE '%OCUPACIONAL%'
       OR cc.Descripcion LIKE '%00000592%' OR cc.Descripcion LIKE '%00001705%'
       OR cc.Descripcion LIKE '%SONOMETR%')
  AND c.IdContratante NOT IN (@sa, @pc)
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
WHERE nc.IdContratante IN (@sa, @pc) OR f.IdContratante IN (@sa, @pc)
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 8. Contratos de estos clientes, de sus proyectos o con estas O/S (esperado: ninguno)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 IN (@sa, @pc)
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x
                        WHERE x.IdContratante IN (@sa, @pc))
   OR k.NroDocumentoProyecto LIKE '%592%' OR k.NroDocumentoProyecto LIKE '%1705%'
   OR k.ObjetoContrato LIKE '%MONITOREO%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- Formato del número de documento en los contratos ya cargados (lotes 1–6)
SELECT k.IdContratoProyecto, k.IdProyecto, k.TipoContrato, k.NroDocumentoProyecto, k.FechaSuscripcion,
       k.FechaInicio, k.FechaFin, k.ImporteTotal
FROM contratosdeproyectos k
ORDER BY k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 9. Comprobantes de cada caso: existencia, cliente, proyecto y neto; y comprobantes de
--    los 2 RUC fuera de los casos (deben salir 0 filas)
-- -------------------------------------------------------------------------------------
WITH lote AS (
  SELECT * FROM (VALUES ROW(1, '01', 51), ROW(1, '01', 55), ROW(2, '01', 52), ROW(2, '01', 56))
    AS x (Caso, Tipo, Numero)
)
SELECT x.Caso, COUNT(c.IdComprobante) AS Comprobantes, SUM(c.Total) AS Facturado,
       SUM(COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                      WHERE r.IdComprobanteFactura = c.IdComprobante), 0)) AS NotasAfectan,
       GROUP_CONCAT(DISTINCT c.IdContratante ORDER BY c.IdContratante) AS ClientesHoy,
       GROUP_CONCAT(DISTINCT c.IdProyecto ORDER BY c.IdProyecto) AS ProyectosHoy
FROM lote x
LEFT JOIN tiposcomprobante t ON t.CodigoSunat = x.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = x.Numero
GROUP BY x.Caso WITH ROLLUP;

SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante IN (@sa, @pc) OR c.ClienteNumeroDocumento IN (@ruc_sa, @ruc_pc))
  AND NOT (t.CodigoSunat = '01' AND c.Serie = 'E001' AND c.Correlativo IN (51, 52, 55, 56))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 10. Condición de pago y cuotas (los 4 PDF de 2018–2019 no la indican) — H-18
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, c.CondicionPago,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.IdContratante IN (@sa, @pc)
ORDER BY c.IdContratante, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 11. Detracciones (H-21). Constancias en Drive (código 037, depositadas por el cliente):
--     E001-51 89032979 (11/12/2018, S/ 100, op. 506238389), E001-55 90540568 (12/01/2019,
--     S/ 234, op. 511499558), E001-52 89064971 (11/12/2018, S/ 100, op. 506394283),
--     E001-56 90543183 (12/01/2019, S/ 233, op. 511538240).
-- -------------------------------------------------------------------------------------
WITH drive AS (
  SELECT * FROM (VALUES
    ROW(51, '89032979', '2018-12-11', 100.00, 12.00, '037', 'CLIENTE', '201812', '506238389'),
    ROW(55, '90540568', '2019-01-12', 234.00, 12.00, '037', 'CLIENTE', '201901', '511499558'),
    ROW(52, '89064971', '2018-12-11', 100.00, 12.00, '037', 'CLIENTE', '201812', '506394283'),
    ROW(56, '90543183', '2019-01-12', 233.00, 12.00, '037', 'CLIENTE', '201901', '511538240')
  ) AS x (Numero, Constancia, Fecha, Monto, Porcentaje, Codigo, DepositadoPor, Periodo, Operacion)
)
SELECT d.IdDetraccion, c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, ROUND(c.Total * 0.12, 2) AS Total12, d.Estado,
       d.NumeroConstancia, x.Constancia AS ConstanciaDrive,
       d.PorcentajeDetraccion, d.MontoDetraccion, x.Monto AS MontoDrive, d.MontoDepositado,
       d.FechaDetraccion, x.Fecha AS FechaDrive, d.CodigoBienServicio, d.DepositadoPor,
       d.HipervinculoDetraccion, d.Observacion, d.RegistradoPor, d.RegistradoEn,
       (TRIM(d.NumeroConstancia) = x.Constancia AND d.FechaDetraccion = x.Fecha
        AND d.MontoDetraccion = x.Monto AND d.MontoDepositado = x.Monto
        AND d.PorcentajeDetraccion = x.Porcentaje) AS IgualADrive
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
LEFT JOIN drive x ON x.Numero = c.Correlativo AND c.Serie = 'E001'
WHERE c.IdContratante IN (@sa, @pc)
ORDER BY c.IdContratante, c.Correlativo;

-- Constancias de Drive: ¿las usa otra detracción? ¿están en el extracto de la cuenta de
-- detracciones del BN (con su código, periodo y comprobante)?
SELECT x.Factura, x.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = x.Constancia) AS EnDetracciones,
       m.IdMovimiento, m.FechaDeposito, m.Monto, m.RucDepositante, m.CodigoBienServicio,
       m.PeriodoTributario, m.SerieComprobante, m.NumeroComprobante, m.IdDetraccion, m.Estado
FROM (VALUES ROW('E001-51', '89032979'), ROW('E001-55', '90540568'),
             ROW('E001-52', '89064971'), ROW('E001-56', '90543183')) AS x (Factura, Constancia)
LEFT JOIN tes_movimiento_detraccion m ON TRIM(m.NumeroConstancia) = x.Constancia
ORDER BY x.Factura;

-- Movimientos del extracto BN depositados por estos RUC o que citan sus facturas
SELECT m.IdMovimiento, m.NumeroConstancia, m.FechaDeposito, m.Monto, m.RucDepositante,
       m.CodigoBienServicio, m.PeriodoTributario, m.SerieComprobante, m.NumeroComprobante,
       m.IdDetraccion, m.Estado
FROM tes_movimiento_detraccion m
WHERE m.RucDepositante IN (@ruc_sa, @ruc_pc)
   OR (m.SerieComprobante = 'E001' AND m.NumeroComprobante IN (51, 52, 55, 56))
ORDER BY m.FechaDeposito;

-- Códigos de bien/servicio y depositante ya usados en detracciones registradas (contexto H-21)
SELECT d.CodigoBienServicio, d.DepositadoPor, COUNT(*) AS Detracciones
FROM detracciones d
WHERE d.Estado = 'REGISTRADA'
GROUP BY d.CodigoBienServicio, d.DepositadoPor
ORDER BY d.CodigoBienServicio, d.DepositadoPor;

-- Tasas vigentes del 037 y el 022 en la base (parámetros de la fase 4)
SELECT t.Tributo, t.Codigo, t.Descripcion, t.Porcentaje, t.VigenteDesde, t.VigenteHasta, t.BaseLegal
FROM par_tasa t
WHERE t.Tributo = 'DETRACCION' AND t.Codigo IN ('022', '037')
ORDER BY t.Codigo, t.VigenteDesde;

-- -------------------------------------------------------------------------------------
-- 12. Cobranza: pagos, ajustes y detracción por factura (el saldo oficial lo calcula la
--     API; este bloque solo muestra los datos de origen)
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
WHERE c.IdContratante IN (@sa, @pc)
ORDER BY c.IdContratante, c.Correlativo;

-- Pagos de cada factura con su depósito, voucher y las demás aplicaciones del depósito
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.IdContratante, pg.IdPagoFactura,
       pg.IdDepositoBancario, b.descripcion AS Banco, d.FechaAbono, d.MontoTotalDepositado,
       d.NumeroOperacion, d.Canal, d.Estado, pg.MontoAplicado, pg.MontoConsumidoDeposito,
       d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ': ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = pg.IdDepositoBancario) AS AplicacionesDelDeposito
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE c.IdContratante IN (@sa, @pc)
ORDER BY c.IdContratante, c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Ajustes de saldo registrados en facturas de estos clientes
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante IN (@sa, @pc)
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante IN (@sa, @pc)
UNION ALL
SELECT 'fac_borrador', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante IN (@sa, @pc);

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante IN (@sa, @pc)
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante IN (@sa, @pc)) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante IN (@sa, @pc)))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante IN (@sa, @pc)))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(x.IdProyecto AS CHAR) FROM proyectoxcontratante x
          WHERE x.IdContratante IN (@sa, @pc)))
   OR (a.Entidad = 'cliente' AND a.IdEntidad IN (CAST(@sa AS CHAR), CAST(@pc AS CHAR)))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeo (INEI): distrito de Santa Anita (Lima), donde se ejecutó el servicio
--     (Calle las Hiedras N° 197, Urb. Primavera)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.nomdist LIKE '%SANTA ANITA%' OR u.nomprov LIKE '%SANTA ANITA%'
ORDER BY u.idubigeo;

SELECT LEFT(u.idubigeo, 4) AS Provincia, MIN(u.nomdep) AS Departamento, MIN(u.nomprov) AS Nombre,
       COUNT(*) AS Distritos
FROM ubigeo u
WHERE u.idubigeo LIKE '1501%'
GROUP BY LEFT(u.idubigeo, 4);

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de servicios: líneas y entregables (con su uso actual), para elegir la
--     línea del proyecto y el entregable de las 4 facturas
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
