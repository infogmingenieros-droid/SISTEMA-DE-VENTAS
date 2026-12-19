-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 13: resto de comprobantes pendientes (fuera de los
-- lotes 1–12) y correcciones generales. Diagnóstico previo a la migración 038.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Universo: comprobantes NO cubiertos por las migraciones 025–037 (mismo criterio que
-- docs/db/verificacion_bloque1_global.sql, 1.2). Esperado al 2026-12-19: 144
-- (111 F + 33 NC) de 71 clientes, todos con enlace al PDF en Drive.
--
-- Dos grupos, por el proyecto del comprobante:
--   B  cursos y servicios SST menores: P131 (cursos 2020–2021), P20 (curso del Colegio
--      de Contadores de Piura), P27 (homologación SST 2017), P31 (inscripción de
--      HIDELEMIN) y P64 (pausas activas 2019) = 52 clientes, 100 comprobantes.
--   A  todo lo demás (ingeniería, monitoreo ocupacional P40, ventas de activo P68/P72)
--      = 19 clientes, 44 comprobantes.
--   El «52 clientes / 99 comprobantes» del diagnóstico global agrupaba por neto pequeño:
--   incluía ANDES EXPRESS (P30, informe de efluentes, ahora en A) y dejaba fuera a
--   MARAN JALPA (P131, 2 facturas, ahora en B).
--
-- Reglas fijas: NO tocar los «?» de E001-30 (SIGT, lote 10): el PDF de SUNAT los imprime.
-- Fuera de alcance (lotes 14 y 15): estado, depositante y código de las detracciones;
-- fechas, montos y vouchers de depósitos; saldos. Aquí solo se muestran como contexto.
-- Los saldos de la API se obtienen con `saldos.cobranzas` (no se recalculan en SQL).
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

SET SESSION group_concat_max_len = 1000000;

SET @t01 := (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01');
SET @t07 := (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '07');
SET @proyectos_b := '131,20,27,31,64';

-- Proyectos normalizados y comprobantes revisados por las migraciones 025–037
SET @proy_lote := (
  SELECT GROUP_CONCAT(DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED))
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '037' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos'));

SET @pend := (
  SELECT GROUP_CONCAT(cp.IdComprobante ORDER BY cp.IdComprobante)
  FROM comprobantespago cp JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  WHERE NOT FIND_IN_SET(cp.IdProyecto, @proy_lote)
    AND CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) NOT IN (
          SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' #', 1), ' cuota', 1)
          FROM sis_correccion_historica
          WHERE Migracion BETWEEN '025' AND '037' AND Registro REGEXP '^0[17]-'));

SET @pend_a := (SELECT GROUP_CONCAT(IdComprobante) FROM comprobantespago
                 WHERE FIND_IN_SET(IdComprobante, @pend) AND NOT FIND_IN_SET(IdProyecto, @proyectos_b));
SET @pend_b := (SELECT GROUP_CONCAT(IdComprobante) FROM comprobantespago
                 WHERE FIND_IN_SET(IdComprobante, @pend) AND FIND_IN_SET(IdProyecto, @proyectos_b));
SET @clientes_a := (SELECT GROUP_CONCAT(DISTINCT IdContratante) FROM comprobantespago WHERE FIND_IN_SET(IdComprobante, @pend_a));
SET @clientes_b := (SELECT GROUP_CONCAT(DISTINCT IdContratante) FROM comprobantespago WHERE FIND_IN_SET(IdComprobante, @pend_b));

-- -------------------------------------------------------------------------------------
-- 0. Universo y control: A + B = pendientes; ningún cliente en los dos grupos
-- -------------------------------------------------------------------------------------
SELECT g.Grupo, COUNT(DISTINCT c.IdContratante) AS Clientes, COUNT(*) AS Comprobantes,
       SUM(t.CodigoSunat = '01') AS Facturas, SUM(t.CodigoSunat = '07') AS NotasCredito,
       SUM(COALESCE(TRIM(c.HipervinculoComprobante), '') = '') AS SinPdf,
       MIN(c.FechaEmision) AS Desde, MAX(c.FechaEmision) AS Hasta
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN (SELECT 'A' AS Grupo UNION ALL SELECT 'B') g
  ON (g.Grupo = 'A' AND FIND_IN_SET(c.IdComprobante, @pend_a)) OR (g.Grupo = 'B' AND FIND_IN_SET(c.IdComprobante, @pend_b))
GROUP BY g.Grupo WITH ROLLUP;

SELECT IdContratante AS ClienteEnAmbosGrupos FROM contratantes
WHERE FIND_IN_SET(IdContratante, @clientes_a) AND FIND_IN_SET(IdContratante, @clientes_b);

-- =====================================================================================
-- 1. GRUPO A — CLIENTES QUE NO SON DE CURSOS
-- =====================================================================================

-- 1.1 Clientes: RUC, razón social (a contrastar con el PDF, H-33), comprobantes pendientes
--     y si tienen además comprobantes ya revisados por un lote («PARCIAL»)
SELECT k.IdContratante, k.NroDocumento AS RUC, k.NombreEmpresa AS RazonSocial, k.Activo,
       IF(EXISTS (SELECT 1 FROM comprobantespago x WHERE x.IdContratante = k.IdContratante
                                                     AND NOT FIND_IN_SET(x.IdComprobante, @pend)), 'PARCIAL', 'NO') AS EnLotes,
       COUNT(*) AS Pendientes,
       SUM(c.IdTipoComprobante = @t01) AS Facturas, SUM(c.IdTipoComprobante = @t07) AS NC,
       GROUP_CONCAT(DISTINCT c.Moneda) AS Moneda,
       SUM(IF(c.IdTipoComprobante = @t01, c.Total - (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                                                     WHERE x.IdComprobanteFactura = c.IdComprobante), 0)) AS FacturadoNeto,
       MIN(c.FechaEmision) AS Desde, MAX(c.FechaEmision) AS Hasta,
       GROUP_CONCAT(DISTINCT c.IdProyecto ORDER BY c.IdProyecto) AS Proyectos
FROM comprobantespago c JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE FIND_IN_SET(c.IdComprobante, @pend_a)
GROUP BY k.IdContratante, k.NroDocumento, k.NombreEmpresa, k.Activo
ORDER BY FacturadoNeto DESC;

-- 1.2 Proyectos de esos clientes (con comprobantes pendientes o vinculados): línea,
--     ubigeos, clientes vinculados, comprobantes, contratos y objetos de estudio heredados
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
          FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto) AS ClientesVinculados,
       (SELECT GROUP_CONCAT(CONCAT(IF(c.IdTipoComprobante = @t07, 'NC ', ''), c.Correlativo, ' cl', c.IdContratante)
                            ORDER BY c.FechaEmision, c.IdTipoComprobante, c.Correlativo)
          FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       FIND_IN_SET(p.IdProyecto, @proy_lote) > 0 AS NormalizadoPorLote,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT COUNT(*) FROM bkproyectoxobjetoestudio b WHERE b.IdProyecto = p.IdProyecto) AS ObjetosEstudioHeredados
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.IdProyecto IN (SELECT IdProyecto FROM comprobantespago WHERE FIND_IN_SET(IdComprobante, @pend_a))
   OR p.IdProyecto IN (SELECT IdProyecto FROM proyectoxcontratante WHERE FIND_IN_SET(IdContratante, @clientes_a))
ORDER BY p.IdProyecto;

-- 1.3 Direcciones de esos clientes y qué comprobantes usan cada una
SELECT d.IdContratante, d.IdDireccion, d.EsPrincipal, d.Activa, d.Direccion,
       (SELECT GROUP_CONCAT(CONCAT(IF(c.IdTipoComprobante = @t07, 'NC ', ''), c.Correlativo, ' (', c.FechaEmision, ')')
                            ORDER BY c.FechaEmision, c.IdTipoComprobante, c.Correlativo)
          FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE FIND_IN_SET(d.IdContratante, @clientes_a)
ORDER BY d.IdContratante, d.IdDireccion;

-- Comprobantes pendientes sin dirección o con dirección de otro cliente
SELECT CONCAT(IF(c.IdTipoComprobante = @t07, '07-', '01-'), c.Serie, '-', c.Correlativo) AS Comprobante,
       c.IdContratante, c.IdDireccion, d.IdContratante AS ClienteDeLaDireccion
FROM comprobantespago c
LEFT JOIN contratantedirecciones d ON d.IdDireccion = c.IdDireccion
WHERE FIND_IN_SET(c.IdComprobante, @pend)
  AND (d.IdDireccion IS NULL OR d.IdContratante <> c.IdContratante);

-- 1.4 LISTADO COMPLETO DEL GRUPO A (una fila por línea de detalle; descripción literal).
--     Estado: V vigente / A anulada (por NC de anulación) / NC + tipo SUNAT.
SELECT LEFT(k.NombreEmpresa, 30) AS Cliente, c.IdContratante, c.IdComprobante,
       CONCAT(c.Serie, '-', c.Correlativo) AS Numero, t.CodigoSunat AS Tipo, c.FechaEmision,
       CASE WHEN t.CodigoSunat = '07' THEN CONCAT('NC ', COALESCE(n.CodigoTipoNota, '?'))
            WHEN EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n2 ON n2.IdComprobanteNC = x.IdComprobanteNC
                          WHERE x.IdComprobanteFactura = c.IdComprobante AND n2.TipoAfectacion = 'ANULACION') THEN 'A'
            ELSE 'V' END AS Estado,
       c.IdProyecto, LEFT(p.Nombre, 45) AS Proyecto, cc.OrdenDetalle AS Linea,
       CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN')) AS Entregable,
       cc.Descripcion, CHAR_LENGTH(cc.Descripcion) AS Largo,
       c.CondicionPago,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ':', q.FechaVencimiento, ':', q.Monto) ORDER BY q.NumeroCuota)
          FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas,
       c.Observacion, c.Moneda, c.ValorVenta, c.IGV, c.Total, c.TipoOperacion, c.IdContratoProyecto,
       (SELECT GROUP_CONCAT(CONCAT('NC ', nc.Correlativo, ' (', nn.CodigoTipoNota, ') ', x.MontoAfectado) ORDER BY nc.Correlativo)
          FROM notacredito_referencia x JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
          JOIN notascredito nn ON nn.IdComprobanteNC = x.IdComprobanteNC
         WHERE x.IdComprobanteFactura = c.IdComprobante) AS NotasQueLaModifican,
       (SELECT GROUP_CONCAT(CONCAT('F ', f.Correlativo, ' ', x.MontoAfectado) ORDER BY f.Correlativo)
          FROM notacredito_referencia x JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE x.IdComprobanteNC = c.IdComprobante) AS FacturasQueModifica,
       n.Motivo AS MotivoNC,
       COALESCE(TRIM(c.HipervinculoComprobante), '') <> '' AS PdfDrive,
       c.HipervinculoComprobante
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN notascredito n ON n.IdComprobanteNC = c.IdComprobante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdComprobante, @pend_a)
ORDER BY c.IdProyecto, c.IdContratante, c.FechaEmision, t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- 1.5 Clientes «a medias» (EPCM, SAN ANTONIO, PACIFIC): qué comprobantes ya revisó un lote
--     y cuáles faltan, con el proyecto de cada uno
SELECT c.IdContratante, LEFT(k.NombreEmpresa, 35) AS Cliente,
       CONCAT(IF(c.IdTipoComprobante = @t07, 'NC ', ''), c.Serie, '-', c.Correlativo) AS Comprobante,
       c.FechaEmision, c.IdProyecto, LEFT(p.Nombre, 60) AS Proyecto,
       IF(FIND_IN_SET(c.IdComprobante, @pend), 'PENDIENTE',
          (SELECT GROUP_CONCAT(DISTINCT h.Migracion) FROM sis_correccion_historica h
            WHERE h.Migracion BETWEEN '025' AND '037'
              AND (SUBSTRING_INDEX(SUBSTRING_INDEX(h.Registro, ' #', 1), '#', 1)
                     = CONCAT(IF(c.IdTipoComprobante = @t07, '07-', '01-'), c.Serie, '-', c.Correlativo)
                   OR h.Registro LIKE CONCAT('proyecto ', c.IdProyecto, '%')))) AS RevisadoPor
FROM comprobantespago c
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
WHERE k.NroDocumento IN ('20546233481', '20467491467', '20514527475')
ORDER BY c.IdContratante, c.FechaEmision, c.IdTipoComprobante, c.Correlativo;

-- 1.6 CROVISA E001-80 frente a E001-81: ¿dos facturas reales o un duplicado?
SET @crovisa := (SELECT IdContratante FROM contratantes WHERE NroDocumento = '20507667300');

SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.IdProyecto, c.IdDireccion,
       c.ValorVenta, c.IGV, c.Total, c.TipoOperacion, c.CondicionPago, c.Observacion,
       cc.Descripcion, c.HipervinculoComprobante, c.HipervinculoXml, c.HipervinculoCdr
FROM comprobantespago c
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @crovisa AND c.IdTipoComprobante = @t01
ORDER BY c.Correlativo;

-- Detracción de cada una: constancias distintas y consecutivas = dos depósitos SPOT reales
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, dt.Estado, dt.PorcentajeDetraccion, dt.MontoDetraccion,
       dt.MontoDepositado, dt.FechaDetraccion, dt.NumeroConstancia, dt.DepositadoPor, dt.CodigoBienServicio,
       dt.HipervinculoDetraccion
FROM detracciones dt JOIN comprobantespago c ON c.IdComprobante = dt.IdComprobante
WHERE c.IdContratante = @crovisa
ORDER BY c.Correlativo;

-- Pagos: E001-80 cobrada por el depósito 52; E001-81 sin pago registrado
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       pg.IdPagoFactura, pg.MontoAplicado, d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado,
       d.IdBanco, d.NumeroOperacion, d.HipervinculoVoucher
FROM comprobantespago c
LEFT JOIN pagosfactura pg ON pg.IdComprobante = c.IdComprobante
LEFT JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE c.IdContratante = @crovisa AND c.IdTipoComprobante = @t01
ORDER BY c.Correlativo;

-- Depósitos que podrían ser el cobro de E001-81 (mismo neto 3,577.69 o los dos juntos),
-- y los que comparten el voucher del depósito 52 (estado de cuenta BBVA de agosto 2019)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.IdBanco, d.Estado,
       d.MontoTotalDepositado - (SELECT COALESCE(SUM(p.MontoConsumidoDeposito), 0) FROM pagosfactura p
                                  WHERE p.IdDepositoBancario = d.IdDepositoBancario) AS SinAplicar,
       (SELECT GROUP_CONCAT(CONCAT(c.Serie, '-', c.Correlativo, ' cliente ', c.IdContratante))
          FROM pagosfactura p JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
         WHERE p.IdDepositoBancario = d.IdDepositoBancario) AS Facturas,
       d.HipervinculoVoucher
FROM depositosbanco d
WHERE d.MontoTotalDepositado IN (3577.69, 4065.69, 7155.38, 8131.38)
   OR d.HipervinculoVoucher = (SELECT d2.HipervinculoVoucher FROM depositosbanco d2
                                JOIN pagosfactura p2 ON p2.IdDepositoBancario = d2.IdDepositoBancario
                                JOIN comprobantespago c2 ON c2.IdComprobante = p2.IdComprobante
                               WHERE c2.IdContratante = @crovisa LIMIT 1)
ORDER BY d.FechaAbono;

-- =====================================================================================
-- 2. GRUPO B — CURSOS Y SERVICIOS SST MENORES (52 CLIENTES)
-- =====================================================================================

-- 2.1 Resumen por proyecto y entregable
SELECT c.IdProyecto,
       CASE WHEN GROUPING(c.IdProyecto) THEN 'TOTAL DEL GRUPO B'
            WHEN GROUPING(CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN'))) THEN 'SUBTOTAL DEL PROYECTO'
            ELSE (SELECT LEFT(p.Nombre, 55) FROM proyectos p WHERE p.IdProyecto = c.IdProyecto) END AS Proyecto,
       IF(GROUPING(c.IdProyecto), NULL,
          (SELECT pl.Codigo FROM proyectos p JOIN cat_linea_servicio pl ON pl.IdLineaServicio = p.IdLineaServicio
            WHERE p.IdProyecto = c.IdProyecto)) AS LineaProyecto,
       CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN')) AS Entregable,
       COUNT(DISTINCT c.IdContratante) AS Clientes, COUNT(DISTINCT c.IdComprobante) AS Comprobantes,
       COUNT(DISTINCT IF(c.IdTipoComprobante = @t01, c.IdComprobante, NULL)) AS Facturas,
       COUNT(DISTINCT IF(c.IdTipoComprobante = @t07, c.IdComprobante, NULL)) AS NC,
       MIN(c.FechaEmision) AS Desde, MAX(c.FechaEmision) AS Hasta,
       SUM(COALESCE(TRIM(c.HipervinculoComprobante), '') = '') AS SinPdf
FROM comprobantespago c
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdComprobante, @pend_b)
GROUP BY c.IdProyecto, Entregable WITH ROLLUP;

-- 2.2 Por cliente: facturas vigentes/anuladas, NC y neto (15 quedan en 0 por anulación)
SELECT k.IdContratante, k.NroDocumento AS RUC, LEFT(k.NombreEmpresa, 45) AS RazonSocial,
       COUNT(*) AS Comprobantes,
       SUM(c.IdTipoComprobante = @t01 AND NOT EXISTS (
             SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
              WHERE x.IdComprobanteFactura = c.IdComprobante AND n.TipoAfectacion = 'ANULACION')) AS FactVigentes,
       SUM(c.IdTipoComprobante = @t01 AND EXISTS (
             SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
              WHERE x.IdComprobanteFactura = c.IdComprobante AND n.TipoAfectacion = 'ANULACION')) AS FactAnuladas,
       SUM(c.IdTipoComprobante = @t07) AS NC,
       SUM(IF(c.IdTipoComprobante = @t01, c.Total - (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                                                     WHERE x.IdComprobanteFactura = c.IdComprobante), 0)) AS FacturadoNeto,
       GROUP_CONCAT(DISTINCT c.IdProyecto) AS Proyectos,
       SUM(c.IdDireccion IS NULL) AS SinDireccion
FROM comprobantespago c JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE FIND_IN_SET(c.IdComprobante, @pend_b)
GROUP BY k.IdContratante, k.NroDocumento, k.NombreEmpresa
ORDER BY FacturadoNeto DESC, k.IdContratante;

-- 2.3 Anomalías de texto
-- (a) Caracter perdido «?» en toda la base (líneas y motivos de NC). E001-30 (SIGT) se
--     lista solo como control: regla fija, NO se toca (el PDF de SUNAT lo imprime así).
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante, c.IdProyecto,
       cc.OrdenDetalle AS Linea, cc.Descripcion,
       IF(c.IdContratante = (SELECT IdContratante FROM contratantes WHERE NroDocumento = '20294921312')
          AND c.Correlativo = 30, 'NO TOCAR (literal del PDF)', 'contrastar con el PDF') AS Regla
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE cc.Descripcion LIKE '%?%';

SELECT CONCAT('07-', c.Serie, '-', c.Correlativo) AS NC, n.Motivo
FROM notascredito n JOIN comprobantespago c ON c.IdComprobante = n.IdComprobanteNC
WHERE n.Motivo LIKE '%?%';

-- (b) Descripciones genéricas o muy cortas (< 25 caracteres) del grupo B
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       LEFT(k.NombreEmpresa, 35) AS Cliente, c.IdProyecto, cc.Descripcion, CHAR_LENGTH(cc.Descripcion) AS Largo,
       c.Total, c.HipervinculoComprobante
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE FIND_IN_SET(c.IdComprobante, @pend_b) AND t.CodigoSunat = '01' AND CHAR_LENGTH(cc.Descripcion) < 25;

-- (c) Posibles erratas o textos cortados (contrastar con el PDF; si el PDF lo imprime
--     así, se queda literal): INSCRPCION, LEY 29786 (la ley SST es la 29783), «AMBIENTA»
--     al final, BASADOEN, MATPE. (por MATPEL), «COVID 1,»
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante, c.IdProyecto,
       CASE WHEN t.CodigoSunat = '07' THEN 'NC'
            WHEN EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                          WHERE x.IdComprobanteFactura = c.IdComprobante AND n.TipoAfectacion = 'ANULACION') THEN 'A'
            ELSE 'V' END AS Estado,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE FIND_IN_SET(c.IdComprobante, @pend)
  AND (cc.Descripcion REGEXP 'INSCRPCION|29786|AMBIENTA$|BASADOEN|MATPE[.]|COVID 1,'
       OR cc.Descripcion REGEXP 'EMITA POR ERROR');

-- (d) Texto repetido dentro de la misma línea (el mismo curso dos o más veces para la
--     misma persona): NETAFIM E001-121…126
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.IdContratante, c.Total,
       (CHAR_LENGTH(cc.Descripcion) - CHAR_LENGTH(REPLACE(cc.Descripcion, 'CURSO', ''))) / 5 AS VecesCurso,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
WHERE FIND_IN_SET(c.IdComprobante, @pend_b) AND cc.Descripcion LIKE '%CURSO%CURSO%';

-- (e) Clasificación: cursos con línea SST (o SST/MONITOREO, que es «monitoreo ocupacional»)
--     frente al único con CAPACITACION/CURSO (E001-135). Para decidir si los cursos van a
--     CAPACITACION/CURSO o se quedan en SST (afecta el anexo de experiencia por especialidad)
SELECT CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN')) AS Entregable,
       SUM(cc.Descripcion LIKE '%CURSO%') AS LineasDeCurso,
       SUM(cc.Descripcion NOT LIKE '%CURSO%') AS LineasSinPalabraCurso,
       GROUP_CONCAT(DISTINCT IF(cc.Descripcion NOT LIKE '%CURSO%', CONCAT(c.Serie, '-', c.Correlativo), NULL)) AS ComprobantesSinCurso,
       GROUP_CONCAT(DISTINCT IF(cc.Descripcion REGEXP 'AMBIENTAL|AMBIENTA$', CONCAT(c.Serie, '-', c.Correlativo), NULL)) AS CursosDeTemaAmbiental
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdComprobante, @pend_b) AND c.IdTipoComprobante = @t01
GROUP BY Entregable;

-- 2.4 LISTADO COMPLETO DEL GRUPO B (una fila por comprobante; todos tienen una línea)
SELECT LEFT(k.NombreEmpresa, 30) AS Cliente, c.IdContratante, c.IdComprobante,
       CONCAT(c.Serie, '-', c.Correlativo) AS Numero, t.CodigoSunat AS Tipo, c.FechaEmision,
       CASE WHEN t.CodigoSunat = '07' THEN CONCAT('NC ', COALESCE(n.CodigoTipoNota, '?'))
            WHEN EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n2 ON n2.IdComprobanteNC = x.IdComprobanteNC
                          WHERE x.IdComprobanteFactura = c.IdComprobante AND n2.TipoAfectacion = 'ANULACION') THEN 'A'
            ELSE 'V' END AS Estado,
       c.IdProyecto, CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN')) AS Entregable,
       cc.Descripcion, c.CondicionPago, c.Observacion, c.Total, c.IdDireccion,
       (SELECT GROUP_CONCAT(CONCAT('NC ', nc.Correlativo, ' ', x.MontoAfectado)) FROM notacredito_referencia x
          JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
         WHERE x.IdComprobanteFactura = c.IdComprobante) AS NotasQueLaModifican,
       (SELECT GROUP_CONCAT(CONCAT('F ', f.Correlativo, ' ', x.MontoAfectado)) FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE x.IdComprobanteNC = c.IdComprobante) AS FacturasQueModifica,
       n.Motivo AS MotivoNC,
       COALESCE(TRIM(c.HipervinculoComprobante), '') <> '' AS PdfDrive, c.HipervinculoComprobante
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN notascredito n ON n.IdComprobanteNC = c.IdComprobante
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdComprobante, @pend_b)
ORDER BY c.IdProyecto, c.IdContratante, c.FechaEmision, t.CodigoSunat, c.Correlativo;

-- =====================================================================================
-- 3. FACTURAS EMITIDAS DESDE EL 01/09/2021 SIN CONDICIÓN DE PAGO (esperado: 69)
--    «Lote» = primera migración 025–037 que revisó la factura o su proyecto; «pend» = de
--    este lote. E001-182 se anuló justamente por «NO SE COLOCO FORMA DE PAGO».
-- =====================================================================================
WITH proy_lote AS (
  SELECT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto, MIN(Migracion) AS Mig
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '037' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
  GROUP BY IdProyecto
), reg_lote AS (
  SELECT SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' #', 1), ' cuota', 1) AS Registro, MIN(Migracion) AS Mig
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '037' AND Registro REGEXP '^0[17]-'
  GROUP BY 1
), f AS (
  SELECT cp.*, k.NombreEmpresa,
         COALESCE((SELECT r.Mig FROM reg_lote r WHERE r.Registro = CONCAT('01-', cp.Serie, '-', cp.Correlativo)),
                  (SELECT p.Mig FROM proy_lote p WHERE p.IdProyecto = cp.IdProyecto), 'pend') AS Lote,
         EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                  WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION') AS Anulada
  FROM comprobantespago cp
  JOIN contratantes k ON k.IdContratante = cp.IdContratante
  WHERE cp.IdTipoComprobante = @t01 AND cp.FechaEmision >= '2021-09-01' AND cp.CondicionPago IS NULL
)
SELECT f.Lote, f.IdContratante,
       CASE WHEN GROUPING(f.Lote) THEN 'TOTAL' WHEN GROUPING(f.IdContratante) THEN 'SUBTOTAL DEL LOTE'
            ELSE (SELECT LEFT(k.NombreEmpresa, 40) FROM contratantes k WHERE k.IdContratante = f.IdContratante) END AS Cliente,
       COUNT(*) AS Facturas,
       SUM(f.Anulada) AS Anuladas, SUM(f.Total) AS Total,
       SUM(COALESCE(TRIM(f.HipervinculoComprobante), '') = '') AS SinPdf,
       GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, IF(f.Anulada, ' (A)', '')) ORDER BY f.FechaEmision, f.Correlativo) AS Lista
FROM f
GROUP BY f.Lote, f.IdContratante WITH ROLLUP;

SELECT CONCAT(cp.Serie, '-', cp.Correlativo) AS Factura, cp.FechaEmision, cp.IdContratante,
       LEFT(k.NombreEmpresa, 40) AS Cliente, cp.Moneda, cp.Total, cp.IdProyecto,
       IF(EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                   WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'), 'A', 'V') AS Estado,
       FIND_IN_SET(cp.IdComprobante, @pend) > 0 AS DeEsteLote,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = cp.IdComprobante) AS Cuotas,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante) AS Pagos,
       (SELECT MIN(d.FechaAbono) FROM pagosfactura pg JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = cp.IdComprobante) AS PrimerAbono,
       COALESCE(TRIM(cp.HipervinculoComprobante), '') <> '' AS PdfDrive, cp.HipervinculoComprobante
FROM comprobantespago cp
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE cp.IdTipoComprobante = @t01 AND cp.FechaEmision >= '2021-09-01' AND cp.CondicionPago IS NULL
ORDER BY cp.IdContratante, cp.FechaEmision, cp.Correlativo;

-- =====================================================================================
-- 4. NOTAS DE CRÉDITO CON AJUSTE PENDIENTE
--    NC E001-48 → E001-182 (CONSORCIO PERUANO PUENTES PIURA, RUC 20605135537): anula 1.18 más
--    que la factura (el valor de venta de la NC tiene 1.00 de más).
--    NC E001-32 → E001-159 (BIM MANAGEMENT, cliente 85): anula 350.00 de una factura de 413.00.
--    NC E001-78 (ISE): el «EL» ya lo puso la migración 037 (motivo y línea); se lista
--    como control.
--    Las dos facturas figuran ANULADAS en la API con saldo 0: corregir importes de la NC no
--    mueve saldos; sí cambia el facturado neto del contrato de E001-182.
-- =====================================================================================
SET @f182 := (SELECT IdComprobante FROM comprobantespago WHERE IdTipoComprobante = @t01 AND Serie = 'E001' AND Correlativo = 182
                AND IdContratante = (SELECT IdContratante FROM contratantes WHERE NroDocumento = '20605135537'));
SET @nc48 := (SELECT x.IdComprobanteNC FROM notacredito_referencia x JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
               WHERE x.IdComprobanteFactura = @f182 AND nc.Correlativo = 48);
SET @f159 := (SELECT IdComprobante FROM comprobantespago WHERE IdTipoComprobante = @t01 AND Serie = 'E001' AND Correlativo = 159
                AND IdContratante = (SELECT IdContratante FROM contratantes WHERE NroDocumento = '20605802410'));
SET @nc32 := (SELECT x.IdComprobanteNC FROM notacredito_referencia x JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
               WHERE x.IdComprobanteFactura = @f159 AND nc.Correlativo = 32);
SET @nc78 := (SELECT IdComprobante FROM comprobantespago WHERE IdTipoComprobante = @t07 AND Serie = 'E001' AND Correlativo = 78
                AND IdContratante = (SELECT IdContratante FROM contratantes WHERE NroDocumento = '20521694450'));

SELECT @f182 AS Id_E001_182, @nc48 AS Id_NC_E001_48, @f159 AS Id_E001_159, @nc32 AS Id_NC_E001_32, @nc78 AS Id_NC_E001_78;

-- 4.1 Cabeceras
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdComprobante, c.FechaEmision,
       c.IdContratante, LEFT(k.NombreEmpresa, 40) AS Cliente, c.IdProyecto, c.IdContratoProyecto,
       c.ValorVenta, c.TasaIGV, c.IGV, c.Total, c.Moneda, c.TipoOperacion, c.CondicionPago, c.Observacion,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, n.SustentoMultiple,
       c.HipervinculoComprobante
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN notascredito n ON n.IdComprobanteNC = c.IdComprobante
WHERE c.IdComprobante IN (@f182, @nc48, @f159, @nc32, @nc78);

-- 4.2 Referencias: importe que anula frente al total de la factura
SELECT CONCAT('07-', nc.Serie, '-', nc.Correlativo) AS NC, CONCAT('01-', f.Serie, '-', f.Correlativo) AS Factura,
       x.MontoAfectado, nc.ValorVenta AS ValorVentaNC, nc.IGV AS IGVNC, nc.Total AS TotalNC,
       f.ValorVenta AS ValorVentaFactura, f.IGV AS IGVFactura, f.Total AS TotalFactura,
       x.MontoAfectado - f.Total AS ExcesoSobreFactura, nc.ValorVenta - f.ValorVenta AS DiferenciaValorVenta
FROM notacredito_referencia x
JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
WHERE x.IdComprobanteNC IN (@nc48, @nc32, @nc78);

-- 4.3 Líneas de detalle de las cinco
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, cc.OrdenDetalle, cc.Cantidad,
       cc.UnidadMedida, cc.ValorUnitario, cc.Importe, cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdComprobante IN (@f182, @nc48, @f159, @nc32, @nc78)
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- 4.4 Pagos, cuotas y detracción de las dos facturas (esperado: sin pagos ni cuotas; NO_APLICA)
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas,
       (SELECT COUNT(*) FROM regularizacionesfactura r WHERE r.IdComprobante = c.IdComprobante) AS Ajustes,
       dt.Estado AS Detraccion, dt.MontoDetraccion
FROM comprobantespago c
LEFT JOIN detracciones dt ON dt.IdComprobante = c.IdComprobante
WHERE c.IdComprobante IN (@f182, @f159);

-- 4.5 Contrato de E001-182: facturas vinculadas y lo que restan sus NC (el exceso de 1.18
--     baja el facturado neto del contrato)
SELECT k.IdContratoProyecto, k.TipoContrato, k.NroDocumentoProyecto, k.ImporteTotal,
       CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x WHERE x.IdComprobanteFactura = c.IdComprobante) AS NC,
       c.Total - (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                   WHERE x.IdComprobanteFactura = c.IdComprobante) AS Neto
FROM comprobantespago c
JOIN contratosdeproyectos k ON k.IdContratoProyecto = c.IdContratoProyecto
WHERE c.IdContratoProyecto = (SELECT IdContratoProyecto FROM comprobantespago WHERE IdComprobante = @f182)
ORDER BY c.FechaEmision, c.Correlativo;

-- 4.6 Correcciones previas sobre las cinco (bitácora) y cambios hechos desde la web
SELECT h.Migracion, h.Hallazgo, h.Registro, h.Tabla, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE SUBSTRING_INDEX(SUBSTRING_INDEX(h.Registro, ' #', 1), '#', 1) IN (
        SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo)
        FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
        WHERE c.IdComprobante IN (@f182, @nc48, @f159, @nc32, @nc78))
ORDER BY h.Migracion, h.Registro, h.Tabla, h.Columna;

SELECT e.IdEvento, e.OcurridoEn, e.Usuario, e.Accion, e.Entidad, e.IdEntidad,
       LEFT(CAST(e.Antes AS CHAR), 150) AS Antes, LEFT(CAST(e.Despues AS CHAR), 250) AS Despues
FROM aud_evento e
WHERE e.Entidad = 'comprobante'
  AND e.IdEntidad IN (CAST(@f182 AS CHAR), CAST(@nc48 AS CHAR), CAST(@f159 AS CHAR), CAST(@nc32 AS CHAR), CAST(@nc78 AS CHAR))
ORDER BY e.IdEvento;

-- =====================================================================================
-- 5. CATÁLOGO: PAC / LEVANTAMIENTO_TOPOGRAFICO (Id 44 en desarrollo) único en la línea PAC
-- =====================================================================================

-- 5.1 Tipos de la línea PAC y los «levantamiento topográfico» de cualquier línea, con uso
SELECT l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo, e.Nombre, e.Activo,
       (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdTipoEntregable = e.IdTipoEntregable) AS LineasDeDetalle,
       (SELECT GROUP_CONCAT(DISTINCT CONCAT(c.Serie, '-', c.Correlativo))
          FROM comprobanteconceptos cc JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
         WHERE cc.IdTipoEntregable = e.IdTipoEntregable AND e.Codigo = 'LEVANTAMIENTO_TOPOGRAFICO') AS ComprobantesTopografia
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo = 'PAC' OR e.Codigo LIKE '%TOPOGRAF%' OR e.Nombre LIKE '%topogr%'
ORDER BY l.Codigo, e.Codigo;

-- 5.2 Duplicados dentro de una línea por código o por nombre normalizado (esperado: ninguno;
--     el código ya es único por línea con uq_cat_tipo_entregable_codigo)
SELECT l.Codigo AS Linea, UPPER(TRIM(e.Nombre)) AS NombreNormalizado, COUNT(*) AS Veces,
       GROUP_CONCAT(e.IdTipoEntregable) AS Ids
FROM cat_tipo_entregable e JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
GROUP BY l.Codigo, NombreNormalizado
HAVING Veces > 1;

SELECT l.Codigo AS Linea, e.Codigo, COUNT(*) AS Veces
FROM cat_tipo_entregable e JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
GROUP BY l.Codigo, e.Codigo
HAVING Veces > 1;

-- 5.3 Índice único que lo garantiza
SELECT INDEX_NAME, NON_UNIQUE, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS Columnas
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'cat_tipo_entregable'
GROUP BY INDEX_NAME, NON_UNIQUE;

COMMIT;
SET SESSION TRANSACTION READ WRITE;
