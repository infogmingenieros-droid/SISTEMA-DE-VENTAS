-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 6: grupo GEOCONSULT (2 consorcios).
--   Caso 1: CONSORCIO GEOCONSULT - PM PERU (RUC 20602039723) — Huancayo - Izcuchaca
--   Caso 2: CONSORCIO EPCM - GEOCONSULT   (RUC 20602039448) — Evitamiento de Huancayo
-- Se inspecciona también EPCM CONSULTING S.A.C. (RUC 20546233481: E001-49/NC E001-6 y
-- E001-175/NC E001-46) y se confirma que GEOMETRICA INGENIERIA DE PROYECTOS (RUC
-- 20563186314) es otra empresa, fuera del lote.
-- Diagnóstico previo a la migración 031. Ejecutar en el Docker local (127.0.0.1:3308, base
-- gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Casos (números E001 según los PDF de SUNAT)
--   1 HYO-IZCUCHACA   F 13 14 59 60, NC 8 (anula E001-59)        neto S/ 13,463.16
--   2 Ev. HUANCAYO    F 37 50 72 73 76 83 90 91 176 207, NC 14     neto S/ 89,940.70 (o .71)
--   EPCM CONSULTING   F 49 + NC 6, F 175 + NC 46 (solo inspección)
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_pm := '20602039723';
SET @ruc_ev := '20602039448';
SET @ruc_epcm := '20546233481';
SET @ruc_geometrica := '20563186314';

SELECT IdContratante INTO @pm FROM contratantes WHERE NroDocumento = @ruc_pm;
SELECT IdContratante INTO @ev FROM contratantes WHERE NroDocumento = @ruc_ev;
SELECT IdContratante INTO @epcm FROM contratantes WHERE NroDocumento = @ruc_epcm;
SELECT IdContratante INTO @geometrica FROM contratantes WHERE NroDocumento = @ruc_geometrica;

-- -------------------------------------------------------------------------------------
-- 1. Clientes (por RUC y por nombre, para descartar duplicados)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento IN (@ruc_pm, @ruc_ev, @ruc_epcm, @ruc_geometrica)
   OR k.NombreEmpresa LIKE '%GEOCONSULT%' OR k.NombreEmpresa LIKE '%EPCM%'
   OR k.NombreEmpresa LIKE '%PM PERU%' OR k.NombreEmpresa LIKE '%GEOMETRICA%'
ORDER BY k.IdContratante;

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de los 2 consorcios y de EPCM CONSULTING: línea, ubigeos, comprobantes,
--    contratos y otros clientes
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
WHERE px.IdContratante IN (@pm, @ev, @epcm)
ORDER BY px.IdContratante, p.IdProyecto;

-- Proyectos de cualquier cliente con nombre parecido (¿el mismo servicio registrado dos veces?)
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%IZCUCHACA%' OR p.Nombre LIKE '%HYO%' OR p.Nombre LIKE '%HUANCAYO%'
   OR p.Nombre LIKE '%EVITAMIENTO%' OR p.Nombre LIKE '%GE-006%' OR p.Nombre LIKE '%GE\_006%'
   OR p.Nombre LIKE '%GEOCONSULT%' OR p.Nombre LIKE '%EPCM%'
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
                        WHERE x.IdContratante IN (@pm, @ev, @epcm))
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de los 2 consorcios y de EPCM CONSULTING (por cliente o por RUC copiado
--    en el comprobante), con la razón social copiada
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.ClienteNumeroDocumento, c.ClienteRazonSocial,
       c.IdProyecto, c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total,
       c.CondicionPago, c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante IN (@pm, @ev, @epcm)
   OR c.ClienteNumeroDocumento IN (@ruc_pm, @ruc_ev, @ruc_epcm)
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
WHERE k.IdContratante IN (@pm, @ev, @epcm)
ORDER BY k.IdContratante;

-- -------------------------------------------------------------------------------------
-- 5. Cada número citado en los PDF, busque donde esté (cliente, proyecto, montos)
-- -------------------------------------------------------------------------------------
WITH citados AS (
  SELECT * FROM (VALUES
    ROW('PM', '01', 13), ROW('PM', '01', 14), ROW('PM', '01', 59), ROW('PM', '01', 60), ROW('PM', '07', 8),
    ROW('EV', '01', 37), ROW('EV', '01', 50), ROW('EV', '01', 72), ROW('EV', '01', 73), ROW('EV', '01', 76),
    ROW('EV', '01', 83), ROW('EV', '01', 90), ROW('EV', '01', 91), ROW('EV', '01', 176), ROW('EV', '01', 207),
    ROW('EV', '07', 14),
    ROW('EPCM', '01', 49), ROW('EPCM', '07', 6), ROW('EPCM', '01', 175), ROW('EPCM', '07', 46)
  ) AS x (Grupo, Tipo, Numero)
)
SELECT x.Grupo, CONCAT(x.Tipo, '-E001-', x.Numero) AS Citado, c.IdComprobante, c.FechaEmision,
       c.IdContratante, k.NroDocumento AS RucCliente, c.ClienteNumeroDocumento AS RucCopiado,
       c.ClienteRazonSocial, c.IdProyecto, c.ValorVenta, c.IGV, c.Total,
       ROUND(c.ValorVenta * 1.18, 2) AS VVxIGV
FROM citados x
LEFT JOIN tiposcomprobante t ON t.CodigoSunat = x.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = x.Numero
LEFT JOIN contratantes k ON k.IdContratante = c.IdContratante
ORDER BY x.Grupo, x.Tipo, x.Numero;

-- -------------------------------------------------------------------------------------
-- 6. Líneas de detalle con su entregable (el Excel decía «PAC - PROPT.TECNICA» en
--    Ev. Huancayo)
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       c.IdProyecto, cc.OrdenDetalle, l.Codigo AS Linea, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Importe, cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.IdContratante, t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- -------------------------------------------------------------------------------------
-- 7. Notas de crédito: tipo, motivo y facturas que afectan (de cualquier cliente)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, f.IdProyecto AS ProyectoFactura, f.Total AS TotalFactura,
       r.MontoAfectado
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante IN (@pm, @ev, @epcm)
   OR f.IdContratante IN (@pm, @ev, @epcm)
ORDER BY nc.Correlativo, r.IdComprobanteFactura;

-- -------------------------------------------------------------------------------------
-- 8. Contratos de estos clientes o de sus proyectos (esperado: ninguno) y criterio de
--    los lotes 1–4 con las facturas anuladas: ¿quedaron vinculadas a su contrato?
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.VariacionImporte, k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 IN (@pm, @ev, @epcm)
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x
                        WHERE x.IdContratante IN (@pm, @ev, @epcm))
   OR k.ObjetoContrato LIKE '%IZCUCHACA%' OR k.ObjetoContrato LIKE '%HUANCAYO%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- Facturas totalmente acreditadas por NC (anuladas) en proyectos con contrato: si están
-- vinculadas o no a él, y si las NC lo están
SELECT k.IdContratoProyecto, k.IdProyecto, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.Total, (SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                  WHERE r.IdComprobanteFactura = f.IdComprobante) AS Acreditado,
       f.IdContratoProyecto AS ContratoDeLaFactura,
       (SELECT GROUP_CONCAT(CONCAT(nc.Serie, '-', nc.Correlativo, ':', COALESCE(nc.IdContratoProyecto, '-')))
          FROM notacredito_referencia r JOIN comprobantespago nc ON nc.IdComprobante = r.IdComprobanteNC
         WHERE r.IdComprobanteFactura = f.IdComprobante) AS NotasYSuContrato
FROM contratosdeproyectos k
JOIN comprobantespago f ON f.IdProyecto = k.IdProyecto
JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE k.TipoContrato = 'PRINCIPAL'
  AND f.Total <= (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
                   WHERE r.IdComprobanteFactura = f.IdComprobante)
ORDER BY k.IdContratoProyecto, f.Correlativo;

-- -------------------------------------------------------------------------------------
-- 9. Comprobantes de cada caso: existencia, cliente, proyecto y neto
-- -------------------------------------------------------------------------------------
WITH lote AS (
  SELECT * FROM (VALUES
    ROW(1, '01', 13), ROW(1, '01', 14), ROW(1, '01', 59), ROW(1, '01', 60), ROW(1, '07', 8),
    ROW(2, '01', 37), ROW(2, '01', 50), ROW(2, '01', 72), ROW(2, '01', 73), ROW(2, '01', 76),
    ROW(2, '01', 83), ROW(2, '01', 90), ROW(2, '01', 91), ROW(2, '01', 176), ROW(2, '01', 207),
    ROW(2, '07', 14)
  ) AS x (Caso, Tipo, Numero)
)
SELECT x.Caso, COUNT(c.IdComprobante) AS Comprobantes,
       SUM(CASE WHEN x.Tipo = '01' THEN c.Total ELSE 0 END) AS Facturado,
       SUM(CASE WHEN x.Tipo = '01' THEN COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                                                   WHERE r.IdComprobanteFactura = c.IdComprobante), 0)
                ELSE 0 END) AS NotasAfectan,
       SUM(CASE WHEN x.Tipo = '01'
                THEN c.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                                          WHERE r.IdComprobanteFactura = c.IdComprobante), 0)
                ELSE 0 END) AS Neto,
       GROUP_CONCAT(DISTINCT c.IdContratante ORDER BY c.IdContratante) AS ClientesHoy,
       GROUP_CONCAT(DISTINCT c.IdProyecto ORDER BY c.IdProyecto) AS ProyectosHoy
FROM lote x
LEFT JOIN tiposcomprobante t ON t.CodigoSunat = x.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = x.Numero
GROUP BY x.Caso WITH ROLLUP;

-- Comprobantes de los 2 consorcios que NO están en ningún caso (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante IN (@pm, @ev) OR c.ClienteNumeroDocumento IN (@ruc_pm, @ruc_ev))
  AND NOT ((t.CodigoSunat = '01' AND c.Correlativo IN (13, 14, 59, 60, 37, 50, 72, 73, 76, 83, 90, 91, 176, 207))
        OR (t.CodigoSunat = '07' AND c.Correlativo IN (8, 14)))
ORDER BY t.CodigoSunat, c.Correlativo;

-- Comprobantes de GEOMETRICA (otra empresa): no deben estar en los proyectos del lote
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Numero, c.IdProyecto
FROM comprobantespago c
WHERE c.IdContratante = @geometrica
  AND c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante IN (@pm, @ev, @epcm));

-- -------------------------------------------------------------------------------------
-- 10. Condición de pago y cuotas (PDF: solo E001-207 dice «Contado»; los de 2017–2021 no
--     indican forma de pago) — H-18
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, c.CondicionPago,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.IdContratante, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 11. Detracciones (H-02, H-21, H-22, H-23). Constancias en Drive: E001-13 1817B2702168045,
--     E001-14 1817C1502184495, E001-60 181970201703221, E001-176 140137822 (autodetracción
--     de GM), E001-207 174760152. Sin constancia: E001-37, 50, 72, 73, 76, 90, 91 y 83.
-- -------------------------------------------------------------------------------------
SELECT d.IdDetraccion, d.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.CodigoBienServicio, d.MontoDetraccion, d.MontoDepositado, d.FechaDetraccion,
       d.DepositadoPor, d.HipervinculoDetraccion, d.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.IdContratante, c.Correlativo;

-- Constancias de Drive: ¿las usa ya alguna detracción (de cualquier factura) o el extracto BN?
SELECT x.Factura, x.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = x.Constancia) AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = x.Constancia) AS EnExtractoBN
FROM (VALUES ROW('E001-13', '1817B2702168045'), ROW('E001-14', '1817C1502184495'),
             ROW('E001-60', '181970201703221'), ROW('E001-176', '140137822'),
             ROW('E001-207', '174760152')) AS x (Factura, Constancia)
ORDER BY x.Factura;

-- -------------------------------------------------------------------------------------
-- 12. Cobranza: pagos, ajustes y detracción por factura (el saldo oficial lo calcula la API)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                  WHERE r.IdComprobanteFactura = c.IdComprobante), 0) AS NotasAfectan,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante AND d.Estado <> 'ANULADO') AS Pagado,
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante AND a.Estado = 'APROBADA') AS Ajustes,
       d.Estado AS EstadoDetraccion, d.MontoDetraccion, d.DepositadoPor
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.IdContratante, c.Correlativo;

-- Pagos de cada factura con su depósito, voucher y las demás aplicaciones del depósito
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.IdContratante, pg.IdPagoFactura,
       pg.IdDepositoBancario, b.descripcion AS Banco, d.FechaAbono, d.MontoTotalDepositado,
       d.NumeroOperacion, d.Canal, d.Estado, pg.MontoAplicado, pg.MontoConsumidoDeposito,
       d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ': ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = pg.IdDepositoBancario) AS AplicacionesDelDeposito,
       (SELECT GROUP_CONCAT(d2.IdDepositoBancario ORDER BY d2.IdDepositoBancario)
          FROM depositosbanco d2
         WHERE d2.HipervinculoVoucher = d.HipervinculoVoucher
           AND d2.IdDepositoBancario <> d.IdDepositoBancario) AS MismoVoucherQue
FROM pagosfactura pg
JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.IdContratante, c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Abonos del 10/10/2019 (BBVA OCT19: un solo depósito de S/ 3,811.95) y montos 3,811.95 /
-- 901.95 / 2,910.00 en toda la base; abono de E001-176 (25/05/2021, S/ 2,273.00) y de
-- E001-207 (S/ 6,160.00)
SELECT d.IdDepositoBancario, d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion,
       d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (cliente ', x.IdContratante, '): ',
                                   p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
WHERE d.FechaAbono IN ('2019-10-10', '2021-05-25')
   OR d.MontoTotalDepositado IN (3811.95, 901.95, 2910.00, 2273.00, 6160.00)
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Ajustes de saldo registrados en facturas de estos clientes
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante IN (@pm, @ev, @epcm)
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante IN (@pm, @ev, @epcm)
UNION ALL
SELECT 'fac_borrador abiertos', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante IN (@pm, @ev, @epcm) AND b.Estado = 'BORRADOR';

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante IN (@pm, @ev, @epcm)
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante IN (@pm, @ev, @epcm)) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante IN (@pm, @ev, @epcm)))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante IN (@pm, @ev, @epcm)))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(x.IdProyecto AS CHAR) FROM proyectoxcontratante x
          WHERE x.IdContratante IN (@pm, @ev, @epcm)))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeos (INEI): provincia de Huancayo (1201) y el distrito de Izcuchaca
-- -------------------------------------------------------------------------------------
SELECT LEFT(u.idubigeo, 4) AS Provincia, MIN(u.nomdep) AS Departamento, MIN(u.nomprov) AS Nombre,
       COUNT(*) AS Distritos
FROM ubigeo u
WHERE u.idubigeo LIKE '1201%'
GROUP BY LEFT(u.idubigeo, 4);

SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.nomdist LIKE '%IZCUCHACA%' OR u.nomprov LIKE '%IZCUCHACA%'
ORDER BY u.idubigeo;

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de entregables de PAC
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo = 'PAC'
ORDER BY e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
