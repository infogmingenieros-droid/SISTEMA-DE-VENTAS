-- =====================================================================================
-- Verificación de SOLO LECTURA — Bloque 1: diagnóstico global para sanear el 100 % de los
-- datos (comprobantes fuera de los lotes 1–14, descripciones, condiciones de pago, NC,
-- detracciones, pagos y depósitos) antes del rediseño de la interfaz web.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión a
-- READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Lo que depende de las reglas de la API (saldo de cada factura, estado de cobranza,
-- plazo de la detracción, cartera del tablero) NO se recalcula aquí: se obtiene con los
-- servicios de la API (`saldos.cobranzas`, `detracciones.resumen/detalle`, `cxc.cartera`)
-- en la misma base. Aquí van los datos crudos que lo explican.
--
-- Criterio de «cubierto por los lotes 1–14» (migraciones 025–039): el comprobante está en
-- un proyecto normalizado por esas migraciones (nombre, ubicación o contrato en su
-- bitácora; quitarle un cliente no cuenta, como al 53 en la 036, que la 037 sí normaliza)
-- o figura él mismo en esa bitácora (en la 038, el que no tenía nada que corregir figura
-- como REVISION: revisado contra su PDF, sin valores).
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

SET @tol_pen = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_PEN');
SET @tol_usd = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_USD');
SET @hoy = CURDATE();

-- -------------------------------------------------------------------------------------
-- 1. UNIVERSO PENDIENTE FUERA DE LOS LOTES 1–14
-- -------------------------------------------------------------------------------------

-- 1.1 Proyectos normalizados por las migraciones 025–039
SELECT b.Migracion,
       GROUP_CONCAT(DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(b.Registro, ' ', 2), ' ', -1) AS UNSIGNED)
                    ORDER BY CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(b.Registro, ' ', 2), ' ', -1) AS UNSIGNED)) AS Proyectos
FROM sis_correccion_historica b
WHERE b.Migracion BETWEEN '025' AND '039' AND b.Registro LIKE 'proyecto %'
  AND b.Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
GROUP BY b.Migracion
ORDER BY b.Migracion;

-- 1.2 Comprobantes: total, cubiertos por 025–039 y pendientes, por tipo
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
), reg_lote AS (
  SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' #', 1), ' cuota', 1) AS Registro
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro REGEXP '^0[17]-'
), c AS (
  SELECT cp.IdComprobante, t.CodigoSunat,
         (cp.IdProyecto IN (SELECT IdProyecto FROM proy_lote)
          OR CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) IN (SELECT Registro FROM reg_lote)) AS Cubierto
  FROM comprobantespago cp JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
)
SELECT CodigoSunat, COUNT(*) AS Total, SUM(Cubierto) AS Cubiertos_025_039, SUM(NOT Cubierto) AS Pendientes
FROM c GROUP BY CodigoSunat WITH ROLLUP;

-- 1.3 Clientes con comprobantes pendientes de revisar (fuera de 025–039), por facturado neto.
--     Neto = facturas − importe de las NC que las modifican (por moneda). «Parcial» = el
--     cliente tiene además comprobantes ya cubiertos por algún lote.
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
), reg_lote AS (
  SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' #', 1), ' cuota', 1) AS Registro
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro REGEXP '^0[17]-'
), c AS (
  SELECT cp.*, t.CodigoSunat,
         (cp.IdProyecto IN (SELECT IdProyecto FROM proy_lote)
          OR CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) IN (SELECT Registro FROM reg_lote)) AS Cubierto,
         EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                  WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION') AS Anulada,
         (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
           WHERE x.IdComprobanteFactura = cp.IdComprobante) AS Creditos
  FROM comprobantespago cp JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
)
SELECT k.IdContratante, k.NroDocumento AS RUC, k.NombreEmpresa AS RazonSocial,
       IF(SUM(c.Cubierto) > 0, 'PARCIAL', 'NO') AS EnLotes,
       SUM(NOT c.Cubierto) AS Pendientes,
       SUM(c.CodigoSunat = '01' AND NOT c.Cubierto AND NOT c.Anulada) AS FactVigentes,
       SUM(c.CodigoSunat = '01' AND NOT c.Cubierto AND c.Anulada) AS FactAnuladas,
       SUM(c.CodigoSunat = '07' AND NOT c.Cubierto) AS NC,
       GROUP_CONCAT(DISTINCT c.Moneda) AS Moneda,
       SUM(IF(c.CodigoSunat = '01' AND NOT c.Cubierto, c.Total - c.Creditos, 0)) AS FacturadoNeto,
       MIN(IF(NOT c.Cubierto, c.FechaEmision, NULL)) AS Desde,
       MAX(IF(NOT c.Cubierto, c.FechaEmision, NULL)) AS Hasta,
       GROUP_CONCAT(DISTINCT IF(NOT c.Cubierto, CONCAT(COALESCE(c.IdProyecto, 'sin'), ':', LEFT(COALESCE(p.Nombre, '—'), 40)), NULL)
                    ORDER BY c.IdProyecto SEPARATOR ' | ') AS Proyectos
FROM c
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
GROUP BY k.IdContratante, k.NroDocumento, k.NombreEmpresa
HAVING Pendientes > 0
ORDER BY FacturadoNeto DESC;

-- -------------------------------------------------------------------------------------
-- 2. DESCRIPCIONES (H-29), CONDICIÓN DE PAGO (H-18) Y NC (TODA LA BASE)
-- -------------------------------------------------------------------------------------

-- 2.1 Líneas con «?» (caracter perdido), vacías o muy cortas, en toda la base
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
)
SELECT CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) AS Comprobante, cp.FechaEmision,
       k.NombreEmpresa AS Cliente, cc.OrdenDetalle AS Linea,
       IF(cp.IdProyecto IN (SELECT IdProyecto FROM proy_lote), 'SI', 'NO') AS EnLote,
       CASE WHEN cc.Descripcion IS NULL OR TRIM(cc.Descripcion) = '' THEN 'VACIA'
            WHEN CHAR_LENGTH(TRIM(cc.Descripcion)) < 15 THEN 'CORTA'
            ELSE 'CON ?' END AS Problema,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE cc.Descripcion IS NULL OR TRIM(cc.Descripcion) = '' OR CHAR_LENGTH(TRIM(cc.Descripcion)) < 15
   OR cc.Descripcion LIKE '%?%'
ORDER BY cp.FechaEmision, cp.Correlativo;

-- 2.2 Comprobantes sin ninguna línea de detalle
SELECT CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) AS Comprobante, cp.FechaEmision, k.NombreEmpresa
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = cp.IdComprobante);

-- 2.3 Descripciones de factura repetidas textualmente en varias facturas (posible texto
--     genérico del Excel). Toda la base; «FueraDeLote» cuenta las que ningún lote revisó.
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
)
SELECT COUNT(DISTINCT cp.IdComprobante) AS Facturas,
       COUNT(DISTINCT CASE WHEN cp.IdProyecto IS NULL OR cp.IdProyecto NOT IN (SELECT IdProyecto FROM proy_lote)
                           THEN cp.IdComprobante END) AS FueraDeLote,
       COUNT(DISTINCT cp.IdContratante) AS Clientes,
       GROUP_CONCAT(DISTINCT cp.Correlativo ORDER BY cp.Correlativo) AS Correlativos,
       GROUP_CONCAT(DISTINCT LEFT(k.NombreEmpresa, 30) SEPARATOR ' | ') AS NombresClientes,
       LEFT(cc.Descripcion, 160) AS Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
GROUP BY cc.Descripcion
HAVING Facturas > 1
ORDER BY Facturas DESC, Descripcion;

-- 2.4 Resumen por cliente de lo que falta validar contra el PDF: líneas fuera de los lotes
--     (nunca contrastadas), con «?», vacías y repetidas
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '039' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
), rep AS (
  SELECT cc.Descripcion FROM comprobanteconceptos cc
  JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
  GROUP BY cc.Descripcion HAVING COUNT(DISTINCT cp.IdComprobante) > 1
)
SELECT k.IdContratante, LEFT(k.NombreEmpresa, 45) AS Cliente,
       COUNT(*) AS LineasFueraDeLote,
       SUM(cc.Descripcion LIKE '%?%') AS ConInterrogacion,
       SUM(cc.Descripcion IS NULL OR TRIM(cc.Descripcion) = '') AS Vacias,
       SUM(cc.Descripcion IN (SELECT Descripcion FROM rep)) AS Repetidas
FROM comprobanteconceptos cc
JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE cp.IdProyecto IS NULL OR cp.IdProyecto NOT IN (SELECT IdProyecto FROM proy_lote)
GROUP BY k.IdContratante, k.NombreEmpresa
ORDER BY LineasFueraDeLote DESC;

-- 2.5 Facturas emitidas desde el 01/09/2021 sin condición de pago
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante,
       LEFT(k.NombreEmpresa, 40) AS Cliente, cp.Moneda, cp.Total, cp.IdProyecto,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = cp.IdComprobante) AS Cuotas
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE cp.FechaEmision >= '2021-09-01' AND cp.CondicionPago IS NULL
ORDER BY cp.FechaEmision, cp.Correlativo;

-- 2.6 NC E001-48 (sobre E001-182) y NC E001-75 (tipo 13 sobre E001-299): cabecera,
--     referencias, líneas y cuotas
SELECT CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) AS Comprobante, cp.IdComprobante,
       cp.FechaEmision, cp.IdContratante, LEFT(k.NombreEmpresa, 40) AS Cliente, cp.IdProyecto,
       cp.ValorVenta, cp.TasaIGV, cp.IGV, cp.Total, cp.Moneda, cp.CondicionPago, cp.Observacion,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
LEFT JOIN notascredito n ON n.IdComprobanteNC = cp.IdComprobante
WHERE cp.Serie = 'E001' AND ((t.CodigoSunat = '07' AND cp.Correlativo IN (48, 75))
                            OR (t.CodigoSunat = '01' AND cp.Correlativo IN (182, 299)));

SELECT CONCAT('07-', nc.Serie, '-', nc.Correlativo) AS NC, CONCAT('01-', f.Serie, '-', f.Correlativo) AS Factura,
       x.MontoAfectado, nc.Total AS TotalNC, f.Total AS TotalFactura, f.Total - x.MontoAfectado AS DiferenciaConFactura
FROM notacredito_referencia x
JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
WHERE nc.Serie = 'E001' AND nc.Correlativo IN (48, 75)
  AND nc.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '07');

SELECT CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) AS Comprobante, cc.OrdenDetalle, cc.Cantidad,
       cc.ValorUnitario, cc.Importe, cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago cp ON cp.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
WHERE cp.Serie = 'E001' AND ((t.CodigoSunat = '07' AND cp.Correlativo IN (48, 75))
                            OR (t.CodigoSunat = '01' AND cp.Correlativo IN (182, 299)))
ORDER BY t.CodigoSunat, cp.Correlativo, cc.OrdenDetalle;

SELECT CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) AS Comprobante, q.NumeroCuota, q.FechaVencimiento, q.Monto
FROM comprobante_cuota q
JOIN comprobantespago cp ON cp.IdComprobante = q.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
WHERE cp.Serie = 'E001' AND ((t.CodigoSunat = '07' AND cp.Correlativo IN (48, 75))
                            OR (t.CodigoSunat = '01' AND cp.Correlativo IN (182, 299)))
ORDER BY t.CodigoSunat, cp.Correlativo, q.NumeroCuota;

-- 2.7 Otras NC con diferencias en toda la base: importe que anula distinto del total de la
--     NC, anulación por encima o por debajo del total de su factura, NC 13 sin cuotas o con
--     importe, NC sin tipo SUNAT o sin línea
WITH nc AS (
  SELECT cp.IdComprobante, CONCAT('07-', cp.Serie, '-', cp.Correlativo) AS NC, cp.FechaEmision, cp.IdContratante,
         cp.Total, n.CodigoTipoNota, n.TipoAfectacion,
         (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x WHERE x.IdComprobanteNC = cp.IdComprobante) AS Referido,
         (SELECT COUNT(*) FROM notacredito_referencia x WHERE x.IdComprobanteNC = cp.IdComprobante) AS Facturas,
         (SELECT GROUP_CONCAT(CONCAT(f.Correlativo, ' (total ', f.Total, ', anulado ',
                   (SELECT SUM(y.MontoAfectado) FROM notacredito_referencia y WHERE y.IdComprobanteFactura = f.IdComprobante), ')'))
            FROM notacredito_referencia x JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
           WHERE x.IdComprobanteNC = cp.IdComprobante) AS SobreFacturas,
         (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = cp.IdComprobante) AS Cuotas,
         (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdComprobante = cp.IdComprobante) AS Lineas,
         EXISTS (SELECT 1 FROM notacredito_referencia x JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                  WHERE x.IdComprobanteNC = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'
                    AND (SELECT SUM(y.MontoAfectado) FROM notacredito_referencia y WHERE y.IdComprobanteFactura = f.IdComprobante) <> f.Total) AS AnulacionDistinta
  FROM comprobantespago cp
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '07'
  LEFT JOIN notascredito n ON n.IdComprobanteNC = cp.IdComprobante
)
SELECT NC, FechaEmision, IdContratante, CodigoTipoNota, TipoAfectacion, Total, Referido, Facturas, SobreFacturas, Cuotas, Lineas,
       CONCAT_WS('; ',
         IF(CodigoTipoNota IS NULL, 'sin tipo SUNAT', NULL),
         IF(Lineas = 0, 'sin línea', NULL),
         IF(Facturas = 0, 'sin factura referida', NULL),
         IF(Facturas > 0 AND Referido <> Total, 'importe referido distinto del total de la NC', NULL),
         IF(AnulacionDistinta, 'anulación distinta del total de su factura', NULL),
         IF(CodigoTipoNota = '13' AND Cuotas = 0, 'NC 13 sin cuotas', NULL),
         IF(CodigoTipoNota = '13' AND Total <> 0, 'NC 13 con importe', NULL)) AS Hallazgo
FROM nc
WHERE CodigoTipoNota IS NULL OR Lineas = 0 OR Facturas = 0 OR (Facturas > 0 AND Referido <> Total)
   OR AnulacionDistinta OR (CodigoTipoNota = '13' AND (Cuotas = 0 OR Total <> 0))
ORDER BY FechaEmision;

-- 2.8 Todas las NC tipo 13 con sus cuotas y las de la factura que modifican
SELECT CONCAT('07-', nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision, nc.Total,
       CONCAT('01-', f.Serie, '-', f.Correlativo) AS Factura, f.Total AS TotalFactura, f.CondicionPago,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ':', q.FechaVencimiento, ':', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = nc.IdComprobante) AS CuotasNC,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ':', q.FechaVencimiento, ':', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = f.IdComprobante) AS CuotasFactura
FROM notascredito n
JOIN comprobantespago nc ON nc.IdComprobante = n.IdComprobanteNC
LEFT JOIN notacredito_referencia x ON x.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
WHERE n.CodigoTipoNota = '13'
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 3. ERRORES 2026 DETECTADOS EN LA WEB: E001-313, E001-314 Y E001-262
-- -------------------------------------------------------------------------------------

-- 3.1 Cabecera, cliente, proyecto y dirección
SELECT cp.IdComprobante, CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante,
       k.NroDocumento, LEFT(k.NombreEmpresa, 40) AS Cliente, cp.IdProyecto, LEFT(p.Nombre, 60) AS Proyecto,
       cp.IdDireccion, LEFT(d.Direccion, 60) AS Direccion, cp.ValorVenta, cp.IGV, cp.Total, cp.Moneda,
       cp.CondicionPago, cp.Observacion, cp.IdContratoProyecto, cp.EmitidoEn
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
LEFT JOIN proyectos p ON p.IdProyecto = cp.IdProyecto
LEFT JOIN contratantedirecciones d ON d.IdDireccion = cp.IdDireccion
WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314);

-- 3.2 Líneas, cuotas y NC
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cc.OrdenDetalle, cc.Cantidad, cc.ValorUnitario, cc.Importe,
       cc.IdTipoEntregable, cc.Descripcion,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ':', q.FechaVencimiento, ':', q.Monto)) FROM comprobante_cuota q
         WHERE q.IdComprobante = cp.IdComprobante) AS Cuotas,
       (SELECT GROUP_CONCAT(CONCAT(x.IdComprobanteNC, ':', x.MontoAfectado)) FROM notacredito_referencia x
         WHERE x.IdComprobanteFactura = cp.IdComprobante) AS NC
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN comprobanteconceptos cc ON cc.IdComprobante = cp.IdComprobante
WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
ORDER BY cp.Correlativo, cc.OrdenDetalle;

-- 3.3 Pagos y depósitos aplicados (la fecha de abono es la que usa el plazo de la detracción)
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, d.IdDepositoBancario, d.FechaAbono,
       DATEDIFF(d.FechaAbono, cp.FechaEmision) AS DiasDesdeEmision, d.MontoTotalDepositado, pg.MontoAplicado,
       pg.MontoConsumidoDeposito, d.Moneda, d.NumeroOperacion, d.Canal, d.DepositadoPor, d.Estado,
       LEFT(d.HipervinculoVoucher, 60) AS Voucher, d.Observacion, d.RegistradoEn, pg.AplicadoEn,
       (SELECT GROUP_CONCAT(CONCAT(c2.Serie, '-', c2.Correlativo, ' (', c2.FechaEmision, ')'))
          FROM pagosfactura p2 JOIN comprobantespago c2 ON c2.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario AND p2.IdComprobante <> cp.IdComprobante) AS OtrasFacturasDelDeposito
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN pagosfactura pg ON pg.IdComprobante = cp.IdComprobante
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
ORDER BY cp.Correlativo, d.FechaAbono;

-- 3.4 Detracción
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, dt.IdDetraccion, dt.Estado, dt.NumeroConstancia,
       dt.PorcentajeDetraccion, dt.MontoDetraccion, dt.MontoDepositado, dt.FechaDetraccion, dt.DepositadoPor,
       dt.CodigoBienServicio, LEFT(dt.HipervinculoDetraccion, 60) AS Enlace, dt.Observacion, dt.RegistradoEn
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones dt ON dt.IdComprobante = cp.IdComprobante
WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314);

-- 3.5 Auditoría de la web sobre esas facturas y sus depósitos
SELECT e.IdEvento, e.OcurridoEn, e.Usuario, e.Accion, e.Entidad, e.IdEntidad,
       LEFT(CAST(e.Antes AS CHAR), 200) AS Antes, LEFT(CAST(e.Despues AS CHAR), 300) AS Despues
FROM aud_evento e
WHERE (e.Entidad = 'comprobante' AND e.IdEntidad IN (
         SELECT CAST(cp.IdComprobante AS CHAR) FROM comprobantespago cp
          WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
            AND cp.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')))
   OR (e.Entidad = 'deposito' AND e.IdEntidad IN (
         SELECT CAST(pg.IdDepositoBancario AS CHAR) FROM pagosfactura pg JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
          WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
            AND cp.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')))
   OR (e.Entidad = 'aplicacion_pago' AND e.IdEntidad IN (
         SELECT CAST(pg.IdPagoFactura AS CHAR) FROM pagosfactura pg JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
          WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
            AND cp.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')))
   OR (e.Entidad = 'detraccion' AND e.IdEntidad IN (
         SELECT CAST(dt.IdDetraccion AS CHAR) FROM detracciones dt JOIN comprobantespago cp ON cp.IdComprobante = dt.IdComprobante
          WHERE cp.Serie = 'E001' AND cp.Correlativo IN (262, 313, 314)
            AND cp.IdTipoComprobante = (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01')))
ORDER BY e.IdEvento;

-- -------------------------------------------------------------------------------------
-- 4. DETRACCIONES (H-21 / H-22 / H-23)
-- -------------------------------------------------------------------------------------

-- 4.1 Detracciones por estado
SELECT dt.Estado, COUNT(*) AS Cantidad, SUM(dt.MontoDetraccion) AS Monto,
       SUM(dt.DepositadoPor IS NULL) AS SinDepositante, SUM(dt.CodigoBienServicio IS NULL) AS SinCodigo,
       SUM(COALESCE(TRIM(dt.HipervinculoDetraccion), '') <> '') AS ConEnlace
FROM detracciones dt GROUP BY dt.Estado WITH ROLLUP;

-- 4.2 NO_UBICADA: factura, cliente, cálculo, pagos con su fecha y depósitos vinculados
SELECT dt.IdDetraccion, CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante,
       LEFT(k.NombreEmpresa, 40) AS Cliente, cp.Total, cp.Moneda, dt.PorcentajeDetraccion, dt.MontoDetraccion,
       dt.DepositadoPor, dt.CodigoBienServicio, dt.Observacion,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante) AS Pagado,
       (SELECT GROUP_CONCAT(CONCAT('dep ', d.IdDepositoBancario, ' ', d.FechaAbono, ' ', pg.MontoAplicado) ORDER BY d.FechaAbono SEPARATOR ' | ')
          FROM pagosfactura pg JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = cp.IdComprobante) AS Depositos,
       EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION') AS Anulada
FROM detracciones dt
JOIN comprobantespago cp ON cp.IdComprobante = dt.IdComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE dt.Estado = 'NO_UBICADA'
ORDER BY cp.FechaEmision, cp.Correlativo;

-- 4.3 PENDIENTE: el mismo detalle
SELECT dt.IdDetraccion, CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante,
       LEFT(k.NombreEmpresa, 40) AS Cliente, cp.Total, dt.PorcentajeDetraccion, dt.MontoDetraccion, dt.NumeroConstancia,
       dt.FechaDetraccion, dt.Observacion,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante) AS Pagado,
       (SELECT GROUP_CONCAT(CONCAT('dep ', d.IdDepositoBancario, ' ', d.FechaAbono, ' ', pg.MontoAplicado) ORDER BY d.FechaAbono SEPARATOR ' | ')
          FROM pagosfactura pg JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = cp.IdComprobante) AS Depositos
FROM detracciones dt
JOIN comprobantespago cp ON cp.IdComprobante = dt.IdComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE dt.Estado = 'PENDIENTE'
ORDER BY cp.FechaEmision, cp.Correlativo;

-- 4.4 REGISTRADA sin depositante o sin código, por cliente (con o sin enlace a la constancia)
SELECT cp.IdContratante, LEFT(k.NombreEmpresa, 45) AS Cliente, COUNT(*) AS Registradas,
       SUM(dt.DepositadoPor IS NULL) AS SinDepositante, SUM(dt.CodigoBienServicio IS NULL) AS SinCodigo,
       SUM(COALESCE(TRIM(dt.HipervinculoDetraccion), '') <> '') AS ConEnlace,
       SUM((dt.DepositadoPor IS NULL OR dt.CodigoBienServicio IS NULL) AND COALESCE(TRIM(dt.HipervinculoDetraccion), '') <> '') AS IncompletasConEnlace,
       SUM(dt.MontoDepositado IS NULL) AS SinMontoDepositado,
       GROUP_CONCAT(IF(dt.DepositadoPor IS NULL OR dt.CodigoBienServicio IS NULL, cp.Correlativo, NULL) ORDER BY cp.Correlativo) AS Facturas
FROM detracciones dt
JOIN comprobantespago cp ON cp.IdComprobante = dt.IdComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE dt.Estado = 'REGISTRADA' AND (dt.DepositadoPor IS NULL OR dt.CodigoBienServicio IS NULL)
GROUP BY cp.IdContratante, k.NombreEmpresa
ORDER BY COUNT(*) DESC;

-- 4.5 ECOCEL E001-39, -40, -41 y -42: monto registrado frente a las constancias (390.36 / 933.42)
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante, cp.Total,
       dt.Estado, dt.NumeroConstancia, dt.PorcentajeDetraccion, dt.MontoDetraccion, dt.MontoDepositado,
       dt.FechaDetraccion, dt.DepositadoPor, dt.CodigoBienServicio, dt.Observacion,
       ROUND(cp.Total * dt.PorcentajeDetraccion / 100, 2) AS CalculoConCentimos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante) AS Pagado
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones dt ON dt.IdComprobante = cp.IdComprobante
WHERE cp.Serie = 'E001' AND cp.Correlativo IN (39, 40, 41, 42);

-- 4.6 Detracciones registradas cuyo monto depositado tiene céntimos o difiere del calculado
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.IdContratante, cp.Total, dt.PorcentajeDetraccion,
       dt.MontoDetraccion, dt.MontoDepositado, dt.Observacion
FROM detracciones dt
JOIN comprobantespago cp ON cp.IdComprobante = dt.IdComprobante
WHERE dt.Estado = 'REGISTRADA'
  AND (dt.MontoDepositado <> ROUND(dt.MontoDepositado, 0) OR dt.MontoDepositado <> dt.MontoDetraccion)
ORDER BY cp.Correlativo;

-- -------------------------------------------------------------------------------------
-- 5. PAGOS, DEPÓSITOS Y CARTERA
-- -------------------------------------------------------------------------------------

-- 5.1 Depósitos por estado y datos que faltan
SELECT d.Estado, COUNT(*) AS Depositos, SUM(d.MontoTotalDepositado) AS Monto,
       SUM(d.NumeroOperacion IS NULL OR TRIM(d.NumeroOperacion) = '') AS SinNumeroOperacion,
       SUM(d.Canal IS NULL) AS SinCanal, SUM(d.DepositadoPor IS NULL) AS SinDepositante,
       SUM(d.HipervinculoVoucher IS NULL OR TRIM(d.HipervinculoVoucher) = '') AS SinVoucher,
       SUM(d.IdCuentaEmpresa IS NULL) AS SinCuenta
FROM depositosbanco d GROUP BY d.Estado WITH ROLLUP;

-- 5.2 (a) Depósitos con fecha futura
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.Moneda, d.Estado, d.NumeroOperacion,
       (SELECT GROUP_CONCAT(CONCAT(cp.Serie, '-', cp.Correlativo, ' (', cp.FechaEmision, ')'))
          FROM pagosfactura pg JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
         WHERE pg.IdDepositoBancario = d.IdDepositoBancario) AS Facturas
FROM depositosbanco d WHERE d.FechaAbono > @hoy;

-- 5.3 Pagos de E001-44 (se reportó un depósito del 2028)
SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.Total, d.IdDepositoBancario, d.FechaAbono,
       d.MontoTotalDepositado, pg.MontoAplicado, d.NumeroOperacion, d.Estado, LEFT(d.HipervinculoVoucher, 70) AS Voucher
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN pagosfactura pg ON pg.IdComprobante = cp.IdComprobante
LEFT JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE cp.Serie = 'E001' AND cp.Correlativo = 44;

-- 5.4 (b) Depósitos con fecha anterior a la emisión de una factura a la que se aplican (H-08)
SELECT d.IdDepositoBancario, d.FechaAbono, CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision,
       DATEDIFF(cp.FechaEmision, d.FechaAbono) AS DiasAntes, cp.IdContratante, LEFT(k.NombreEmpresa, 35) AS Cliente,
       d.MontoTotalDepositado, pg.MontoAplicado, d.NumeroOperacion, d.Estado,
       (SELECT dt.Estado FROM detracciones dt WHERE dt.IdComprobante = cp.IdComprobante) AS EstadoDetraccion
FROM pagosfactura pg
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE d.FechaAbono < cp.FechaEmision
ORDER BY DiasAntes DESC;

-- 5.5 (c) Depósitos vigentes con monto sin aplicar (total − lo consumido por sus pagos)
SELECT d.IdDepositoBancario, d.FechaAbono, d.Moneda, d.MontoTotalDepositado,
       COALESCE(SUM(pg.MontoConsumidoDeposito), 0) AS Consumido,
       d.MontoTotalDepositado - COALESCE(SUM(pg.MontoConsumidoDeposito), 0) AS SinAplicar,
       GROUP_CONCAT(CONCAT(cp.Serie, '-', cp.Correlativo)) AS Facturas, d.NumeroOperacion, d.Observacion
FROM depositosbanco d
LEFT JOIN pagosfactura pg ON pg.IdDepositoBancario = d.IdDepositoBancario
LEFT JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
WHERE d.Estado = 'VIGENTE'
GROUP BY d.IdDepositoBancario
HAVING SinAplicar <> 0
ORDER BY SinAplicar DESC;

-- 5.6 (d) Depósitos vigentes sin voucher, por año de abono
SELECT YEAR(d.FechaAbono) AS Anio, COUNT(*) AS SinVoucher, SUM(d.MontoTotalDepositado) AS Monto,
       GROUP_CONCAT(d.IdDepositoBancario ORDER BY d.IdDepositoBancario) AS Depositos
FROM depositosbanco d
WHERE d.Estado = 'VIGENTE' AND (d.HipervinculoVoucher IS NULL OR TRIM(d.HipervinculoVoucher) = '')
GROUP BY YEAR(d.FechaAbono) WITH ROLLUP;

-- 5.7 Vouchers compartidos por varios depósitos (estados de cuenta mensuales o errores)
SELECT LEFT(d.HipervinculoVoucher, 90) AS Voucher, COUNT(*) AS Depositos,
       GROUP_CONCAT(CONCAT(d.IdDepositoBancario, ' ', d.FechaAbono, ' ', d.MontoTotalDepositado) ORDER BY d.FechaAbono SEPARATOR ' | ') AS Detalle,
       COUNT(DISTINCT cp.IdContratante) AS Clientes
FROM depositosbanco d
LEFT JOIN pagosfactura pg ON pg.IdDepositoBancario = d.IdDepositoBancario
LEFT JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
WHERE d.Estado = 'VIGENTE' AND COALESCE(TRIM(d.HipervinculoVoucher), '') <> ''
GROUP BY d.HipervinculoVoucher
HAVING COUNT(DISTINCT d.IdDepositoBancario) > 1
ORDER BY Depositos DESC;

-- 5.8 Depósitos que pagan facturas de más de un cliente (un depósito = un cliente)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado,
       GROUP_CONCAT(DISTINCT cp.IdContratante) AS Clientes,
       GROUP_CONCAT(CONCAT(cp.Serie, '-', cp.Correlativo)) AS Facturas
FROM depositosbanco d
JOIN pagosfactura pg ON pg.IdDepositoBancario = d.IdDepositoBancario
JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
GROUP BY d.IdDepositoBancario
HAVING COUNT(DISTINCT cp.IdContratante) > 1;

-- 5.9 Ajustes de saldo registrados
SELECT a.IdRegularizacion, CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.IdContratante, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.Estado, a.FechaRegularizacion, LEFT(a.Observacion, 80) AS Observacion
FROM regularizacionesfactura a JOIN comprobantespago cp ON cp.IdComprobante = a.IdComprobante
ORDER BY a.IdRegularizacion;

ROLLBACK;
SET SESSION TRANSACTION READ WRITE;
