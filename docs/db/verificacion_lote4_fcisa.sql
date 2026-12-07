-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 4: FC INGENIERIA Y SERVICIOS AMBIENTALES S.A.C.
-- (FCISA, RUC 20543616967). Diagnóstico previo a la migración 029 (proyectos, contrato,
-- condición de pago, cuotas y detracciones de FCISA). Ejecutar en el Docker local
-- (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench: cada SELECT devuelve una
-- pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Casos (números de factura E001 según los PDF de SUNAT; neto esperado S/ 82,501.12)
--   1 Vía Expresa Santa Rosa (contrato firmado)   F 189 212   neto S/ 80,813.72
--   2 Quebrada León (sin contrato)                F 195       neto S/  1,687.40
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc := '20543616967';

SELECT IdContratante INTO @fcisa FROM contratantes WHERE NroDocumento = @ruc;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento = @ruc
   OR k.NombreEmpresa LIKE '%FC INGENIER%'
   OR k.NombreEmpresa LIKE '%FCISA%';

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de FCISA: línea, ubigeos, comprobantes, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM comprobantespago c
         WHERE c.IdProyecto = p.IdProyecto AND c.IdContratante <> @fcisa) AS ComprobantesDeOtros,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @fcisa) AS OtrosClientes
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE px.IdContratante = @fcisa
ORDER BY p.IdProyecto;

-- Proyectos de cualquier cliente con nombre parecido (¿el mismo servicio registrado dos veces?)
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%SANTA ROSA%' OR p.Nombre LIKE '%LEON%' OR p.Nombre LIKE '%LEÓN%'
   OR p.Nombre LIKE '%BESALCO%' OR p.Nombre LIKE '%PE-20I%' OR p.Nombre LIKE '%FCISA%'
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto de FCISA en TODAS las tablas con IdProyecto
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
WHERE px.IdContratante = @fcisa
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de FCISA (por cliente o por RUC copiado en el comprobante)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.ClienteNumeroDocumento, c.IdProyecto,
       c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total, c.CondicionPago,
       c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @fcisa OR c.ClienteNumeroDocumento = @ruc
ORDER BY t.CodigoSunat, c.Serie, c.Correlativo;

-- Facturado neto de GM a FCISA (facturas − Σ MontoAfectado de sus NC); esperado 82,501.12
SELECT SUM(t.CodigoSunat = '01') AS Facturas, SUM(t.CodigoSunat = '07') AS NotasCredito,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END) AS Facturado,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = @fcisa) AS NotasAfectan,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END)
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = @fcisa) AS FacturadoNeto
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @fcisa;

-- -------------------------------------------------------------------------------------
-- 5. Líneas de detalle de los comprobantes de FCISA con su entregable y línea
--    (E001-212 menciona «ADENDA» en su descripción según el PDF)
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
WHERE c.IdContratante = @fcisa
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito de FCISA y las que afectan sus facturas (esperado: ninguna)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, r.IdComprobanteFactura,
       CONCAT(f.Serie, '-', f.Correlativo) AS Factura, f.IdContratante AS ClienteFactura,
       r.MontoAfectado
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @fcisa
   OR f.IdContratante = @fcisa
ORDER BY nc.Correlativo, r.IdComprobanteFactura;

-- -------------------------------------------------------------------------------------
-- 7. Contratos de FCISA o de sus proyectos, y cualquier contrato que cite el principal
--    003-SE8326-004 o la Vía Expresa Santa Rosa
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.VariacionImporte, k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @fcisa
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @fcisa)
   OR REPLACE(k.NroDocumentoProyecto, '-', '') LIKE '%SE8326%'
   OR k.Observacion LIKE '%SE8326%'
   OR k.ObjetoContrato LIKE '%SANTA ROSA%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- Documentos adjuntos a esos contratos (¿hay alguna adenda archivada?)
SELECT d.*
FROM contratodocumentos d
JOIN contratosdeproyectos k ON k.IdContratoProyecto = d.IdContratoProyecto
WHERE k.IdContratante1 = @fcisa
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @fcisa);

-- -------------------------------------------------------------------------------------
-- 8. Facturas de cada caso: existencia, cliente, proyecto, contrato y neto
-- -------------------------------------------------------------------------------------
WITH lote AS (
  SELECT * FROM (VALUES ROW(1, 189), ROW(1, 212), ROW(2, 195)) AS x (Caso, Numero)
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

-- Neto por caso (esperado: 1 = 80,813.72; 2 = 1,687.40; total = 82,501.12)
WITH lote AS (
  SELECT * FROM (VALUES ROW(1, 189), ROW(1, 212), ROW(2, 195)) AS x (Caso, Numero)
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

-- Comprobantes de FCISA que NO están en ningún caso del lote (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @fcisa
  AND NOT (t.CodigoSunat = '01' AND c.Correlativo IN (189, 195, 212))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 9. Condición de pago y cuotas (PDF: E001-189 contado; E001-195 crédito, cuota al
--    2022-03-15 por 1,485.40; E001-212 crédito, cuota al 2022-11-24 por 10,586.34) — H-18
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.Total,
       c.CondicionPago, d.MontoDetraccion, c.Total - COALESCE(d.MontoDetraccion, 0) AS NetoDeDetraccion,
       q.NumeroCuota, q.FechaVencimiento, q.Monto AS MontoCuota
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
LEFT JOIN comprobante_cuota q ON q.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @fcisa
ORDER BY c.Correlativo, q.NumeroCuota;

-- -------------------------------------------------------------------------------------
-- 10. Detracciones de las facturas de FCISA (H-02, H-21, H-22)
--     PDF/constancias: E001-189 197194597 2023-04-19 S/ 8,254; E001-195 184681473
--     2022-11-25 S/ 202; E001-212 183930165 2022-11-11 S/ 1,444 (op. 1702054944)
-- -------------------------------------------------------------------------------------
SELECT d.IdDetraccion, d.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.CodigoBienServicio, d.MontoDetraccion, d.MontoDepositado, d.FechaDetraccion,
       d.DepositadoPor, d.HipervinculoDetraccion, d.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @fcisa
ORDER BY c.Correlativo;

-- Constancias SPOT del lote: ¿las usa ya otra detracción o figuran en el extracto BN?
SELECT x.Factura, x.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = x.Constancia) AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = x.Constancia) AS EnExtractoBN
FROM (VALUES ROW('E001-189', '197194597'), ROW('E001-195', '184681473'),
             ROW('E001-212', '183930165')) AS x (Factura, Constancia)
ORDER BY x.Factura;

-- -------------------------------------------------------------------------------------
-- 11. Cobranza registrada de las facturas de FCISA (pagos, ajustes y detracción)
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
WHERE c.IdContratante = @fcisa
ORDER BY c.Correlativo;

-- Pagos de cada factura con su depósito, voucher y las demás aplicaciones del depósito
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, pg.IdPagoFactura,
       pg.IdDepositoBancario, d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.Moneda,
       d.NumeroOperacion, d.Canal, d.Estado, d.Observacion, pg.MontoAplicado,
       pg.MontoConsumidoDeposito, d.HipervinculoVoucher,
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
WHERE c.IdContratante = @fcisa
ORDER BY c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Abonos del 14/02/2022 (BBVA, op. 1061: 30,000 + 20,000 + 10,529.38 según el estado de
-- cuenta) registrados en cualquier factura, y montos parecidos a 10,529.3x en toda la base
SELECT d.IdDepositoBancario, d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion,
       d.Canal, d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (cliente ', x.IdContratante, '): ',
                                   p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
WHERE d.FechaAbono = '2022-02-14'
   OR d.MontoTotalDepositado BETWEEN 10529.30 AND 10529.40
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Movimientos importados de estados de cuenta en esas fechas (conciliación)
SELECT m.IdMovimiento, m.IdCuentaEmpresa, m.FechaOperacion, m.NumeroOperacion, m.Descripcion,
       m.Referencia, m.Monto, m.IdDepositoBancario, m.Estado
FROM tes_movimiento_bancario m
WHERE m.FechaOperacion = '2022-02-14'
   OR m.Monto BETWEEN 10529.30 AND 10529.40;

-- Ajustes de saldo registrados en facturas de FCISA
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @fcisa
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 12. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría de los registros de FCISA
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @fcisa
UNION ALL
SELECT 'fac_borrador abiertos', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @fcisa AND b.Estado = 'BORRADOR';

--   (Registro = «01-E001-189», «01-E001-189#1», «01-E001-189 #1» o «deposito N (01-E001-189)»)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @fcisa
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante = @fcisa) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @fcisa))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante WHERE c.IdContratante = @fcisa))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(x.IdProyecto AS CHAR) FROM proyectoxcontratante x WHERE x.IdContratante = @fcisa))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 13. Ubigeos (INEI): Callao 070101, Bellavista 070102 y La Perla 070104 (Cláusula 4.1.5 c)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.idubigeo LIKE '07%'
ORDER BY u.idubigeo;

-- -------------------------------------------------------------------------------------
-- 14. Catálogo de entregables de PAC
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo = 'PAC'
ORDER BY e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
