-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 5: GBO INGENIEROS S.A.C. (RUC 20601176298).
-- Diagnóstico previo a la migración 030 (proyecto, entregables, condición de pago,
-- detracciones y depósitos de GBO). Ejecutar en el Docker local (127.0.0.1:3308, base
-- gmingenieros) desde MySQL Workbench: cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Caso único (números de factura E001 según los PDF de SUNAT; neto esperado S/ 17,620.00)
--   Carretera Longitudinal de la Sierra PE-3N (Cajamarca), sin contrato ni orden de servicio
--     F 187 (2021-12-01) S/ 10,620.00  contado, sin leyenda SPOT
--     F 257 (2024-10-05) S/  4,000.00  contado, SPOT 022 12 % S/ 480.00
--     F 258 (2024-10-11) S/  3,000.00  contado, SPOT 022 12 % S/ 360.00
-- Estado de cuenta BBVA de octubre de 2024: 06/10 op. 1682 S/ 3,520.00 (E001-257) y
-- 15/10 op. 1696 S/ 2,640.00 (E001-258), ambos por Banca por Internet.
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc := '20601176298';

SELECT IdContratante INTO @gbo FROM contratantes WHERE NroDocumento = @ruc;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo
FROM contratantes k
WHERE k.NroDocumento = @ruc
   OR k.NombreEmpresa LIKE '%GBO%';

-- -------------------------------------------------------------------------------------
-- 2. Proyectos de GBO: línea, ubigeos, comprobantes, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM comprobantespago c
         WHERE c.IdProyecto = p.IdProyecto AND c.IdContratante <> @gbo) AS ComprobantesDeOtros,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @gbo) AS OtrosClientes
FROM proyectoxcontratante px
JOIN proyectos p ON p.IdProyecto = px.IdProyecto
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE px.IdContratante = @gbo
ORDER BY p.IdProyecto;

-- Proyectos de cualquier cliente con nombre parecido (¿el mismo servicio registrado dos veces?)
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%LONGITUDINAL%' OR p.Nombre LIKE '%SIERRA%' OR p.Nombre LIKE '%PE-3N%'
   OR p.Nombre LIKE '%PE3N%' OR p.Nombre LIKE '%GBO%'
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 3. Referencias de cada proyecto de GBO en TODAS las tablas con IdProyecto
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
WHERE px.IdContratante = @gbo
ORDER BY p.IdProyecto;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes de GBO (por cliente o por RUC copiado en el comprobante)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.ClienteNumeroDocumento, c.IdProyecto,
       c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total, c.CondicionPago,
       c.TipoOperacion, c.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @gbo OR c.ClienteNumeroDocumento = @ruc
ORDER BY t.CodigoSunat, c.Serie, c.Correlativo;

-- Facturado neto de GM a GBO (facturas − Σ MontoAfectado de sus NC); esperado 17,620.00
SELECT SUM(t.CodigoSunat = '01') AS Facturas, SUM(t.CodigoSunat = '07') AS NotasCredito,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END) AS Facturado,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = @gbo) AS NotasAfectan,
       SUM(CASE WHEN t.CodigoSunat = '01' THEN c.Total ELSE 0 END)
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = @gbo) AS FacturadoNeto
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @gbo;

-- -------------------------------------------------------------------------------------
-- 5. Líneas de detalle de los comprobantes de GBO con su entregable y línea
--    (el PDF de E001-258 dice «LA ARRETERA»: solo se reporta, no se corrige)
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdProyecto,
       cc.OrdenDetalle, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre AS NombreEntregable,
       cc.ClasificacionServicio, cc.Importe,
       LOCATE('ARRETERA', cc.Descripcion) > 0 AND LOCATE('CARRETERA', cc.Descripcion) = 0 AS TextoArretera,
       LOCATE('?', cc.Descripcion) > 0 AS TieneSignoInterrogacion,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @gbo
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito de GBO y las que afectan sus facturas (esperado: ninguna)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, r.IdComprobanteFactura,
       CONCAT(f.Serie, '-', f.Correlativo) AS Factura, f.IdContratante AS ClienteFactura,
       r.MontoAfectado
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @gbo
   OR f.IdContratante = @gbo
ORDER BY nc.Correlativo, r.IdComprobanteFactura;

-- -------------------------------------------------------------------------------------
-- 7. Contratos de GBO o de sus proyectos (esperado: ninguno; la carpeta CONTRATOS/GBO
--    está vacía y no se crea ninguno)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.IdContratoPadre,
       k.NroDocumentoProyecto, k.FechaSuscripcion, k.FechaInicio, k.FechaFin, k.ImporteTotal,
       k.VariacionImporte, k.Moneda, k.Estado, k.ObjetoContrato, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @gbo
   OR k.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @gbo)
   OR k.ObjetoContrato LIKE '%LONGITUDINAL%'
ORDER BY k.IdProyecto, k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 8. Facturas del lote: existencia, cliente, proyecto, contrato y neto
-- -------------------------------------------------------------------------------------
WITH lote AS (
  SELECT * FROM (VALUES ROW(187), ROW(257), ROW(258)) AS x (Numero)
)
SELECT CONCAT('E001-', x.Numero) AS Factura, f.IdComprobante, f.FechaEmision,
       f.IdContratante, f.IdProyecto, f.IdContratoProyecto, f.CondicionPago,
       f.ValorVenta, f.IGV, f.Total,
       COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                  WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS NotasAfectan,
       f.Total - COALESCE((SELECT SUM(r.MontoAfectado) FROM notacredito_referencia r
                            WHERE r.IdComprobanteFactura = f.IdComprobante), 0) AS Neto
FROM lote x
LEFT JOIN comprobantespago f
       ON f.Serie = 'E001' AND f.Correlativo = x.Numero
      AND f.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')
ORDER BY x.Numero;

-- Comprobantes de GBO que NO están en el lote (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @gbo
  AND NOT (t.CodigoSunat = '01' AND c.Correlativo IN (187, 257, 258))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 9. Condición de pago y cuotas (PDF: las 3 al contado, sin cuotas) — H-18
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.Total,
       c.CondicionPago,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE c.IdContratante = @gbo
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 10. Detracciones de las facturas de GBO (H-02, H-21, H-22, H-23)
--     PDF: E001-187 sin leyenda SPOT; E001-257 022 12 % S/ 480; E001-258 022 12 % S/ 360.
--     No hay constancias en Drive: ninguna debe tener número de constancia inventado.
-- -------------------------------------------------------------------------------------
SELECT d.IdDetraccion, d.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       c.FechaEmision, c.Total, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.CodigoBienServicio, d.MontoDetraccion, d.MontoDepositado, d.FechaDetraccion,
       d.DepositadoPor, d.HipervinculoDetraccion, d.Observacion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @gbo
ORDER BY c.Correlativo;

-- Movimientos del extracto de la cuenta de detracciones (BN) del RUC de GBO o con
-- E001-187/257/258 informado (la conciliación queda pendiente si no hay ninguno)
SELECT m.IdMovimiento, m.NumeroConstancia, m.FechaDeposito, m.Monto, m.RucDepositante,
       m.CodigoBienServicio, m.PeriodoTributario, m.SerieComprobante, m.NumeroComprobante,
       m.IdDetraccion, m.Estado
FROM tes_movimiento_detraccion m
WHERE m.RucDepositante = @ruc
   OR (m.SerieComprobante = 'E001' AND m.NumeroComprobante IN (187, 257, 258));

-- Cuántas filas tiene hoy el extracto BN importado (contexto)
SELECT COUNT(*) AS MovimientosBN FROM tes_movimiento_detraccion;

-- -------------------------------------------------------------------------------------
-- 11. Cobranza registrada de las facturas de GBO (pagos, ajustes y detracción)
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
WHERE c.IdContratante = @gbo
ORDER BY c.Correlativo;

-- Pagos de cada factura con su depósito, voucher y las demás aplicaciones del depósito
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, pg.IdPagoFactura,
       pg.IdDepositoBancario, d.IdBanco, b.descripcion AS Banco, d.FechaAbono,
       d.MontoTotalDepositado, d.Moneda, d.NumeroOperacion, d.Canal, d.DepositadoPor,
       d.IdCuentaEmpresa, d.Estado, d.Observacion, pg.MontoAplicado, pg.MontoConsumidoDeposito,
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
WHERE c.IdContratante = @gbo
ORDER BY c.Correlativo, d.FechaAbono, d.IdDepositoBancario;

-- Depósitos que comparten el voucher de los depósitos de GBO (¿estado de cuenta mensual
-- del BBVA de octubre de 2024 compartido con otros clientes?)
SELECT d2.IdDepositoBancario, d2.IdBanco, d2.FechaAbono, d2.MontoTotalDepositado,
       d2.NumeroOperacion, d2.Canal,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (cliente ', x.IdContratante, '): ',
                                   p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d2.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d2
WHERE d2.HipervinculoVoucher IN (
        SELECT d.HipervinculoVoucher FROM depositosbanco d
          JOIN pagosfactura pg ON pg.IdDepositoBancario = d.IdDepositoBancario
          JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE c.IdContratante = @gbo AND d.HipervinculoVoucher IS NOT NULL)
ORDER BY d2.FechaAbono, d2.IdDepositoBancario;

-- Abonos del 06/10/2024 y 15/10/2024, montos 3,520.00 / 2,640.00 en toda la base, y
-- depósitos que ya usen las operaciones 1682 o 1696 (unicidad por banco y fecha)
SELECT d.IdDepositoBancario, d.IdBanco, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion,
       d.Canal, d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (cliente ', x.IdContratante, '): ',
                                   p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
WHERE d.FechaAbono IN ('2024-10-06', '2024-10-15')
   OR d.MontoTotalDepositado IN (3520.00, 2640.00)
   OR TRIM(d.NumeroOperacion) IN ('1682', '1696')
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Movimientos importados de estados de cuenta en esas fechas o montos (conciliación)
SELECT m.IdMovimiento, m.IdCuentaEmpresa, m.FechaOperacion, m.NumeroOperacion, m.Descripcion,
       m.Referencia, m.Monto, m.IdDepositoBancario, m.Estado
FROM tes_movimiento_bancario m
WHERE m.FechaOperacion IN ('2024-10-06', '2024-10-15')
   OR m.Monto IN (3520.00, 2640.00);

-- Cómo están hoy el canal y el número de operación en todos los depósitos (contexto)
SELECT COALESCE(d.Canal, '(vacío)') AS Canal, d.NumeroOperacion IS NOT NULL AS ConOperacion,
       COUNT(*) AS Depositos
FROM depositosbanco d
GROUP BY 1, 2
ORDER BY 1, 2;

-- Ajustes de saldo registrados en facturas de GBO
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @gbo
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 12. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría de los registros de GBO
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @gbo
UNION ALL
SELECT 'fac_borrador abiertos', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @gbo AND b.Estado = 'BORRADOR';

--   (Registro = «01-E001-187», «01-E001-187#1», «01-E001-187 #1» o «deposito N (01-E001-187)»)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @gbo
      UNION ALL
      SELECT CONCAT('proyecto ', x.IdProyecto) FROM proyectoxcontratante x
       WHERE x.IdContratante = @gbo) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @gbo))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante WHERE c.IdContratante = @gbo))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(x.IdProyecto AS CHAR) FROM proyectoxcontratante x WHERE x.IdContratante = @gbo))
   OR (a.Entidad IN ('deposito', 'aplicacion_pago') AND a.IdEntidad IN
        (SELECT CAST(pg.IdDepositoBancario AS CHAR) FROM pagosfactura pg
           JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante WHERE c.IdContratante = @gbo
         UNION
         SELECT CAST(pg.IdPagoFactura AS CHAR) FROM pagosfactura pg
           JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante WHERE c.IdContratante = @gbo))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 13. Ubigeo (INEI): departamento de Cajamarca (06); las facturas no indican provincia
--     ni distrito
-- -------------------------------------------------------------------------------------
SELECT LEFT(u.idubigeo, 2) AS Departamento, MIN(u.nomdep) AS Nombre, COUNT(*) AS Distritos
FROM ubigeo u
WHERE u.idubigeo LIKE '06%'
GROUP BY LEFT(u.idubigeo, 2);

-- Ámbitos de 2 dígitos ya registrados en otros proyectos (precedente de departamento)
SELECT u.IdProyecto, u.CodigoUbigeo
FROM proyecto_ubicacion u
WHERE CHAR_LENGTH(u.CodigoUbigeo) = 2
ORDER BY u.IdProyecto, u.CodigoUbigeo;

-- -------------------------------------------------------------------------------------
-- 14. Catálogo de entregables de PAC
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo = 'PAC'
ORDER BY e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
