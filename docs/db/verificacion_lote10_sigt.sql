-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 10: carpeta CONTRATOS/SIGT. Cliente SIGT S.A.
-- INGENIEROS CONSULTORES (RUC 20294921312). Diagnóstico previo a la migración 035.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Contrato de Locación de Servicios sin número, suscrito el 24/05/2018 por la razón social
-- anterior (Geogismap Proyectos S.A.C.); la Cláusula Tercera remite a la Propuesta
-- Técnico-Económica. Liquidación N° 001 (30/11/2020): monto inicial T1 + T2 S/ 420,247.85
-- (186,383.54 + 233,864.31) menos Componente Social S/ 61,516.49 (37,183.30 + 24,333.19)
-- = S/ 358,731.35 inc. IGV.
-- Comprobantes según sus PDF de SUNAT (9 facturas y 3 NC; facturado neto S/ 358,172.44):
--   F 30, 31 y 33: anuladas por las NC 3, 4 y 5 del 06/07/2018 (tipo 01, «ERROR EN EL
--   IMPORTE TOTAL DE LA FACTURA»)
--   F 34, 35, 47, 48, 147 y 150: vigentes. Ningún PDF consigna forma de pago ni observación.
-- Constancias SPOT (todas código 022, depositadas por el cliente):
--   E001-34   181871901937700  19/07/2018   4,304.78
--   E001-35   181871901936521  19/07/2018   8,609.55
--   E001-47   181910302236018  03/01/2019   7,740.00
--   E001-48   181910302239825  03/01/2019  12,000.00
--   E001-147  132663774        02/02/2021   5,163.00  operación 1473293132
--   E001-150  137796588        20/04/2021   5,163.00  operación 1488492868
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_sigt := '20294921312';
SET @sigt := NULL;

SELECT IdContratante INTO @sigt FROM contratantes WHERE NroDocumento = @ruc_sigt;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados) y sus direcciones contra
--    el PDF: «CAL. MACHU PICCHU 376 URB. SN JUAN BAUTISTA DE VILLA CERCA UNIV SN JUAN
--    BAUTISTA LIMA- LIMA-CHORRILLOS» (el espacio tras «LIMA-» puede ser un salto de línea
--    del PDF: se compara también sin espacios)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo,
       (k.NombreEmpresa = 'SIGT S.A. INGENIEROS CONSULTORES' COLLATE utf8mb4_bin) AS IgualAlPdf
FROM contratantes k
WHERE k.NroDocumento = @ruc_sigt
   OR k.NombreEmpresa LIKE '%SIGT%'
ORDER BY k.IdContratante;

SELECT d.IdContratante, d.IdDireccion, d.Direccion, d.EsPrincipal, d.Activa, d.PrincipalDe,
       (d.Direccion = 'CAL. MACHU PICCHU 376 URB. SN JUAN BAUTISTA DE VILLA CERCA UNIV SN JUAN BAUTISTA LIMA- LIMA-CHORRILLOS'
        COLLATE utf8mb4_bin) AS IgualAlPdfLiteral,
       (REPLACE(d.Direccion, ' ', '')
        = REPLACE('CAL. MACHU PICCHU 376 URB. SN JUAN BAUTISTA DE VILLA CERCA UNIV SN JUAN BAUTISTA LIMA- LIMA-CHORRILLOS', ' ', '')
        COLLATE utf8mb4_bin) AS IgualSinEspacios,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE d.IdContratante = @sigt
ORDER BY d.IdDireccion;

-- Dirección y adquirente copiados en cada comprobante del cliente
SELECT c.IdDireccion, c.ClienteRazonSocial, c.ClienteNumeroDocumento, COUNT(*) AS Comprobantes,
       GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY t.CodigoSunat, c.Correlativo) AS Lista
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @sigt
GROUP BY c.IdDireccion, c.ClienteRazonSocial, c.ClienteNumeroDocumento;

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
WHERE px.IdContratante = @sigt
ORDER BY p.IdProyecto;

-- Proyectos en que están sus comprobantes (pueden no estar vinculados al cliente)
SELECT c.IdProyecto, p.Nombre, COUNT(*) AS Comprobantes,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = c.IdProyecto) AS ClientesDelProyecto
FROM comprobantespago c
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
WHERE c.IdContratante = @sigt
GROUP BY c.IdProyecto, p.Nombre;

-- Comprobantes de OTROS clientes en sus proyectos (esperado: ninguno)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @sigt)
  AND c.IdContratante <> @sigt
ORDER BY c.FechaEmision, c.Correlativo;

-- Otros proyectos del corredor Apurímac - Cusco (¿el mismo servicio en otro proyecto?) y el
-- ámbito ya registrado para CESEL en el lote 2 (P21 y P49)
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.IdProyecto IN (21, 49)
   OR p.Nombre LIKE '%APURIMAC%' OR p.Nombre LIKE '%APURÍMAC%' OR p.Nombre LIKE '%PAMPUTA%'
   OR p.Nombre LIKE '%ICHURAY%' OR p.Nombre LIKE '%PROGRESO%' OR p.Nombre LIKE '%SIGT%'
ORDER BY p.IdProyecto;

-- Cómo registró el lote 2 (027) ese ámbito
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'proyecto_ubicacion' AND h.Registro IN ('proyecto 21', 'proyecto 49')
ORDER BY h.Migracion, h.Registro;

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
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @sigt)
   OR p.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @sigt)
ORDER BY p.IdProyecto;

-- Largo del nombre propuesto contra la columna proyectos.Nombre
SELECT CHAR_LENGTH('Estudios del Componente de Afectaciones Prediales, Monitoreo Ambiental y Biológico - Corredor Vial Apurímac - Cusco (Tramo 1: Progreso - Dv. Pamputa y Tramo 2: Dv. Pamputa - Puente Ichuray)') AS LargoNombre,
       (SELECT c.CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS c
         WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'proyectos' AND c.COLUMN_NAME = 'Nombre') AS MaximoColumna;

-- -------------------------------------------------------------------------------------
-- 4. Comprobantes del cliente (por cliente o por RUC copiado en el comprobante) y su
--    facturado neto (esperado: 9 facturas, 3 NC, S/ 358,172.44)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdDireccion, c.ClienteNumeroDocumento, c.ClienteRazonSocial,
       c.IdProyecto, c.IdContratoProyecto, c.Moneda, c.ValorVenta, c.IGV, c.Total,
       c.CondicionPago, c.TipoOperacion, c.Observacion,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @sigt OR c.ClienteNumeroDocumento = @ruc_sigt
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
       358172.44 AS NetoEsperado
FROM contratantes k
WHERE k.IdContratante = @sigt;

-- -------------------------------------------------------------------------------------
-- 5. Cada comprobante contra su PDF de SUNAT (fecha, valor de venta, IGV y total), esté
--    donde esté (también si fuera de otro cliente)
-- -------------------------------------------------------------------------------------
SELECT pdf.Tipo, CONCAT('E001-', pdf.Numero) AS Citado, c.IdComprobante, c.IdContratante,
       c.FechaEmision, pdf.Fecha AS FechaPdf, c.ValorVenta, pdf.ValorVenta AS VVPdf,
       c.IGV, pdf.Igv AS IgvPdf, c.Total, pdf.Total AS TotalPdf,
       (c.FechaEmision = pdf.Fecha AND c.Moneda = 'PEN' AND c.ValorVenta = pdf.ValorVenta
        AND c.IGV = pdf.Igv AND c.Total = pdf.Total AND c.IdContratante = @sigt) AS IgualAlPdf
FROM (
  SELECT '01' AS Tipo, 30 AS Numero, DATE '2018-06-22' AS Fecha,
         35614.22 AS ValorVenta, 6410.56 AS Igv, 42024.78 AS Total
  UNION ALL SELECT '01',  31, DATE '2018-06-22',  71228.45, 12821.12,  84049.57
  UNION ALL SELECT '01',  33, DATE '2018-07-06',  12644.09,  2275.94,  14920.03
  UNION ALL SELECT '01',  34, DATE '2018-07-06',  30400.96,  5472.17,  35873.13
  UNION ALL SELECT '01',  35, DATE '2018-07-06',  60801.92, 10944.35,  71746.27
  UNION ALL SELECT '01',  47, DATE '2018-11-20',  54661.02,  9838.98,  64500.00
  UNION ALL SELECT '01',  48, DATE '2018-11-20',  84745.76, 15254.24, 100000.00
  UNION ALL SELECT '01', 147, DATE '2021-01-29',  36463.15,  6563.37,  43026.52
  UNION ALL SELECT '01', 150, DATE '2021-03-16',  36463.15,  6563.37,  43026.52
  UNION ALL SELECT '07',   3, DATE '2018-07-06',  35614.22,  6410.56,  42024.78
  UNION ALL SELECT '07',   4, DATE '2018-07-06',  71228.45, 12821.12,  84049.57
  UNION ALL SELECT '07',   5, DATE '2018-07-06',  12644.09,  2275.94,  14920.03
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = pdf.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
ORDER BY pdf.Tipo, pdf.Numero;

-- Comprobantes del RUC fuera de los 12 citados (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante = @sigt OR c.ClienteNumeroDocumento = @ruc_sigt)
  AND NOT (t.CodigoSunat = '01' AND c.Serie = 'E001'
           AND c.Correlativo IN (30, 31, 33, 34, 35, 47, 48, 147, 150))
  AND NOT (t.CodigoSunat = '07' AND c.Serie = 'E001' AND c.Correlativo IN (3, 4, 5))
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 6. Notas de crédito: tipo, motivo, facturas que modifican e importe afectado
--    (NC 3, 4 y 5: tipo 01 sobre E001-30, 31 y 33 por su total)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, n.SustentoMultiple,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.IdContratante AS ClienteFactura, f.Total AS TotalFactura, r.MontoAfectado,
       (r.MontoAfectado = f.Total) AS AnulaTotal,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = nc.IdComprobante) AS CuotasNC
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE nc.IdContratante = @sigt
   OR f.IdContratante = @sigt
   OR (nc.Serie = 'E001' AND nc.Correlativo IN (3, 4, 5))
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 7. Condición de pago, cuotas y observación (H-18 y H-31): ningún PDF consigna forma de
--    pago ni observación, así que NO se completan. Esperado: todo NULL y sin cuotas.
-- -------------------------------------------------------------------------------------
SELECT t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero, c.IdComprobante,
       c.CondicionPago, c.Observacion,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @sigt
ORDER BY t.CodigoSunat, c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 8. Líneas de detalle: entregable, clasificación histórica y descripción completa contra
--    el literal del PDF (H-29). E001-30 trae «?» en el propio PDF de SUNAT; E001-35 dice
--    «APURIMACCUSCO» y E001-150 «APURIMAC-CUSCO,MONITOREO», tal como están impresos.
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdProyecto,
       cc.OrdenDetalle, l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Cantidad, cc.UnidadMedida, cc.ValorUnitario, cc.Importe,
       (cc.Descripcion LIKE '%?%') AS ConInterrogacion, CHAR_LENGTH(cc.Descripcion) AS Largo,
       CHAR_LENGTH(pdf.Descripcion) AS LargoPdf,
       (cc.Descripcion = pdf.Descripcion COLLATE utf8mb4_bin) AS IgualAlPdf,
       cc.Descripcion, pdf.Descripcion AS DescripcionPdf
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
LEFT JOIN (
  SELECT 30 AS Numero, 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APUR?MAC- CUSCO ? MONITOREO Y EVALUACI?N BIOL?GICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL. TRAMO 1 Y TRAMO 2' AS Descripcion
  UNION ALL SELECT 31, 'PAGO DEL 20% POR ENTREGA DEL BORRADOR DEL INFORME FINAL DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC-CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 33, 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 34, 'PAGO DEL 10% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 35, 'PAGO DEL 20% POR ENTREGA DEL BORRADOR DEL INFORME FINAL DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMACCUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 47, 'PAGO DEL 20% POR ENTREGA DEL BIF, TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 48, 'PAGO DEL 50% POR ADELANTO DEL TRAMO 1 Y 2 DEL PROYECTO MEJORAMIENTO DEL CORREDOR APURIMAC- CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES Y COMPONENTE SOCIO AMBIENTAL.'
  UNION ALL SELECT 147, 'PAGO POR APROBACION DE LOS SERVICIOS DE ESTUDIOS EN EL PROYECTO CORREDOR VIAL APURIMAC-CUSCO, MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES - TRAMO 1 Y 2 - A CUENTA 50%'
  UNION ALL SELECT 150, 'SERVICIO DE ESTUDIOS EN EL PROYECTO CORREDOR VIAL APURIMAC-CUSCO,MONITOREO Y EVALUACION BIOLOGICA, MONITOREO AMBIENTAL, COMPONENTE DE AFECTACIONES PREDIALES TRAMO 1 Y 2- APROBACION FINAL'
) pdf ON t.CodigoSunat = '01' AND pdf.Numero = c.Correlativo
WHERE c.IdContratante = @sigt
ORDER BY t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Cómo se clasificaron sus textos históricos (migración 018) y la línea del proyecto (019)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Migracion IN ('018', '019')
  AND (h.Registro IN (SELECT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
                       WHERE c.IdContratante = @sigt)
       OR h.Registro IN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo, ' #', cc.OrdenDetalle)
                           FROM comprobanteconceptos cc
                           JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
                           JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
                          WHERE c.IdContratante = @sigt))
ORDER BY h.Migracion, h.Registro;

-- Precedente: descripciones ya corregidas con el literal del PDF (H-29)
SELECT h.Migracion, COUNT(*) AS Lineas
FROM sis_correccion_historica h
WHERE h.Tabla = 'comprobanteconceptos' AND h.Columna = 'Descripcion'
GROUP BY h.Migracion
ORDER BY h.Migracion;

-- -------------------------------------------------------------------------------------
-- 9. Detracciones contra las 6 constancias SPOT de Drive (H-21; todas del cliente, código
--    022). E001-34 y E001-35 se depositaron con decimales (4,304.78 y 8,609.55).
--    E001-30, 31 y 33 (anuladas): NO_APLICA.
-- -------------------------------------------------------------------------------------
SELECT pdf.Numero, d.IdDetraccion, c.IdComprobante, c.Total, d.Estado,
       d.NumeroConstancia, pdf.Constancia AS ConstanciaDrive,
       d.FechaDetraccion, pdf.Fecha AS FechaDrive,
       d.PorcentajeDetraccion, d.MontoDetraccion, d.MontoDepositado, pdf.Monto AS MontoDrive,
       d.MontoDepositado - pdf.Monto AS DiferenciaDepositado,
       d.CodigoBienServicio, pdf.Codigo AS CodigoDrive, d.DepositadoPor, d.Observacion,
       pdf.Operacion AS OperacionDrive, d.HipervinculoDetraccion,
       (TRIM(d.NumeroConstancia) <=> pdf.Constancia AND d.FechaDetraccion <=> pdf.Fecha
        AND d.MontoDepositado <=> pdf.Monto) AS ConstanciaIgual
FROM (
  SELECT 30 AS Numero, CAST(NULL AS CHAR(20)) AS Constancia, CAST(NULL AS DATE) AS Fecha,
         CAST(NULL AS DECIMAL(18,2)) AS Monto, CAST(NULL AS CHAR(3)) AS Codigo,
         CAST(NULL AS CHAR(20)) AS Operacion
  UNION ALL SELECT 31, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 33, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 34, '181871901937700', DATE '2018-07-19', 4304.78, '022', NULL
  UNION ALL SELECT 35, '181871901936521', DATE '2018-07-19', 8609.55, '022', NULL
  UNION ALL SELECT 47, '181910302236018', DATE '2019-01-03', 7740.00, '022', NULL
  UNION ALL SELECT 48, '181910302239825', DATE '2019-01-03', 12000.00, '022', NULL
  UNION ALL SELECT 147, '132663774', DATE '2021-02-02', 5163.00, '022', '1473293132'
  UNION ALL SELECT 150, '137796588', DATE '2021-04-20', 5163.00, '022', '1488492868'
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
FROM (SELECT '181871901937700' AS Constancia UNION ALL SELECT '181871901936521'
      UNION ALL SELECT '181910302236018' UNION ALL SELECT '181910302239825'
      UNION ALL SELECT '132663774' UNION ALL SELECT '137796588') k;

SELECT COUNT(*) AS MovimientosBNDelCliente
FROM tes_movimiento_detraccion m
WHERE m.RucDepositante = @ruc_sigt;

-- Detracciones de toda la base con céntimos (¿hay precedente de MontoDepositado no entero?)
SELECT COUNT(*) AS ConCentimos,
       SUM(d.MontoDetraccion <> ROUND(d.MontoDetraccion, 0)) AS MontoDetraccionConCentimos,
       SUM(d.MontoDepositado <> ROUND(d.MontoDepositado, 0)) AS MontoDepositadoConCentimos
FROM detracciones d
WHERE d.MontoDetraccion <> ROUND(d.MontoDetraccion, 0)
   OR d.MontoDepositado <> ROUND(d.MontoDepositado, 0);

-- Tasa del 022 vigente en las fechas de emisión (12 % desde 2018-04-01)
SELECT t.Tributo, t.Codigo, t.Descripcion, t.Porcentaje, t.VigenteDesde, t.VigenteHasta
FROM par_tasa t
WHERE t.Tributo = 'DETRACCION' AND t.Codigo = '022'
ORDER BY t.VigenteDesde;

-- Precedente: detracciones completadas en lotes anteriores (H-21)
SELECT h.Migracion, h.Columna, COUNT(*) AS Filas
FROM sis_correccion_historica h
WHERE h.Tabla = 'detracciones'
GROUP BY h.Migracion, h.Columna
ORDER BY h.Migracion, h.Columna;

-- -------------------------------------------------------------------------------------
-- 10. Cobranza (SOLO REPORTE): pagos y ajustes por factura. La detracción se descuenta al
--     cliente según DepositadoPor; con NULL, el servicio decide por cercanía de lo pagado.
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
         WHERE r.IdComprobanteFactura = c.IdComprobante) AS NotasCredito,
       (SELECT COUNT(*) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagos,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
          JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante AND d.Estado <> 'ANULADO') AS Pagado,
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = c.IdComprobante AND a.Estado = 'APROBADA') AS Ajustes,
       d.Estado AS EstadoDetraccion, d.MontoDetraccion, d.MontoDepositado, d.DepositadoPor,
       c.Total - COALESCE(d.MontoDetraccion, 0) AS NetoEsperado
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '01'
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE c.IdContratante = @sigt
ORDER BY c.Correlativo;

-- Ajustes de saldo registrados en sus facturas (H-25: liquidación global)
SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion,
       a.HipervinculoDocumento
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @sigt
ORDER BY c.Correlativo;

-- -------------------------------------------------------------------------------------
-- 11. Depósitos aplicados a sus facturas (SOLO REPORTE): fecha frente a la emisión (H-08),
--     importe sin aplicar (H-24), canal, operación y voucher
-- -------------------------------------------------------------------------------------
SELECT d.IdDepositoBancario, b.descripcion AS Banco, d.IdCuentaEmpresa, d.FechaAbono,
       d.MontoTotalDepositado, d.Moneda, d.NumeroOperacion, d.Canal, d.DepositadoPor, d.Estado,
       d.Observacion, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, ', emitida ',
                                   x.FechaEmision, '): ', p2.MontoAplicado) ORDER BY x.Correlativo)
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones,
       d.MontoTotalDepositado - (SELECT COALESCE(SUM(p2.MontoAplicado), 0) FROM pagosfactura p2
                                  WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS SinAplicar,
       (d.FechaAbono < (SELECT MIN(x.FechaEmision) FROM pagosfactura p2
                          JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
                         WHERE p2.IdDepositoBancario = d.IdDepositoBancario)) AS AntesDeLaEmision
FROM depositosbanco d
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE d.IdDepositoBancario IN (
        SELECT pg.IdDepositoBancario FROM pagosfactura pg
          JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE c.IdContratante = @sigt)
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Depósitos con el mismo voucher o la misma operación que los de SIGT (¿abonos duplicados o
-- de otro cliente con el mismo sustento?)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion, d.Estado,
       d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, ')'))
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
WHERE d.IdDepositoBancario NOT IN (
        SELECT pg.IdDepositoBancario FROM pagosfactura pg
          JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE c.IdContratante = @sigt)
  AND (d.HipervinculoVoucher IN (
         SELECT d2.HipervinculoVoucher FROM depositosbanco d2
           JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
           JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
          WHERE c.IdContratante = @sigt AND d2.HipervinculoVoucher IS NOT NULL)
       OR TRIM(d.NumeroOperacion) IN (
         SELECT TRIM(d2.NumeroOperacion) FROM depositosbanco d2
           JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
           JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
          WHERE c.IdContratante = @sigt AND d2.NumeroOperacion IS NOT NULL))
ORDER BY d.FechaAbono;

-- -------------------------------------------------------------------------------------
-- 12. Contrato principal a crear: contratos actuales del cliente o de sus proyectos (esperado:
--     ninguno), columnas del contrato, largos propuestos y facturado si se vinculan las 9
--     facturas (Σ facturas vinculadas − Σ NC sobre ellas, como services/proyectos)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.NroDocumentoProyecto,
       k.FechaSuscripcion, k.ImporteTotal, k.Moneda, k.Estado, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @sigt
   OR k.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @sigt)
ORDER BY k.IdContratoProyecto;

SELECT c.COLUMN_NAME, c.COLUMN_TYPE, c.IS_NULLABLE, c.COLUMN_DEFAULT
FROM information_schema.COLUMNS c
WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'contratosdeproyectos'
ORDER BY c.ORDINAL_POSITION;

SELECT CHAR_LENGTH('Estudios del Componente Socio Ambiental, Componente de Afectaciones Prediales, Monitoreo Ambiental y Monitoreo Biológico para los Estudios Definitivos y EIA-sd del Proyecto Corredor Vial Apurímac - Cusco (Tramos 1 al 6; ejecutado en Tramos 1 y 2)') AS LargoObjeto,
       CHAR_LENGTH('Contrato de Locación de Servicios sin número suscrito el 24/05/2018 (razón social anterior Geogismap Proyectos S.A.C., RUC 20555841095). Cláusula Tercera remite a Propuesta Técnico-Económica; según Liquidación N° 001 (30/11/2020 / archivo 06/01/2021), el monto inicial T1+T2 fue S/ 420,247.85 inc. IGV, menos deducción Componente Social S/ 61,516.49 = S/ 358,731.35 inc. IGV (S/ 558.91 cubiertos en gastos/pagos de liquidación).') AS LargoObservacion,
       186383.54 + 233864.31 AS MontoInicial,
       37183.30 + 24333.19 AS ComponenteSocial,
       (186383.54 + 233864.31) - (37183.30 + 24333.19) AS LiquidadoCalculado,
       358731.35 AS LiquidadoCitado;

SELECT COUNT(*) AS FacturasAVincular, SUM(f.Total) AS Facturado,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago x ON x.IdComprobante = r.IdComprobanteFactura
          JOIN tiposcomprobante tx ON tx.IdTipoComprobante = x.IdTipoComprobante AND tx.CodigoSunat = '01'
         WHERE x.IdContratante = @sigt) AS NotasSobreEllas,
       SUM(f.Total) - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago x ON x.IdComprobante = r.IdComprobanteFactura
          JOIN tiposcomprobante tx ON tx.IdTipoComprobante = x.IdTipoComprobante AND tx.CodigoSunat = '01'
         WHERE x.IdContratante = @sigt) AS FacturadoDelContrato,
       358731.35 - (SUM(f.Total) - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago x ON x.IdComprobante = r.IdComprobanteFactura
          JOIN tiposcomprobante tx ON tx.IdTipoComprobante = x.IdTipoComprobante AND tx.CodigoSunat = '01'
         WHERE x.IdContratante = @sigt)) AS PorFacturar
FROM comprobantespago f
JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
WHERE f.IdContratante = @sigt;

-- Precedentes: contratos sin número propio, con importe NULL o firmados como Geogismap
SELECT k.IdContratoProyecto, k.IdProyecto, k.TipoContrato, k.NroDocumentoProyecto, k.FechaSuscripcion,
       k.ImporteTotal, LEFT(k.Observacion, 160) AS Observacion
FROM contratosdeproyectos k
WHERE k.NroDocumentoProyecto IS NULL
   OR (k.TipoContrato = 'PRINCIPAL' AND k.ImporteTotal IS NULL)
   OR k.Observacion LIKE '%eogismap%'
ORDER BY k.IdContratoProyecto;

-- -------------------------------------------------------------------------------------
-- 13. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y
--     eventos de auditoría (por la clave natural de SUS comprobantes, no por número solo)
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @sigt
UNION ALL
SELECT 'fac_borrador', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @sigt;

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @sigt
      UNION ALL
      SELECT DISTINCT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
       WHERE c.IdContratante = @sigt
      UNION ALL
      SELECT CONCAT('cliente ', @sigt)) k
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
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @sigt))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante = @sigt))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(c.IdProyecto AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @sigt))
   OR (a.Entidad = 'cliente' AND a.IdEntidad = CAST(@sigt AS CHAR))
   OR (a.Entidad = 'deposito' AND a.IdEntidad IN
        (SELECT CAST(pg.IdDepositoBancario AS CHAR) FROM pagosfactura pg
           JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
          WHERE c.IdContratante = @sigt))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 14. Ubigeo (INEI): Apurímac (03), Cusco (08) y los extremos de los tramos 1 y 2
--     (Progreso, en Grau; Dv. Pamputa y Pte. Ichuray, en Cotabambas / Challhuahuacho)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.idubigeo IN ('03', '08', '030000', '080000', '0307', '030700', '0305', '030500')
   OR (u.idubigeo LIKE '03%' AND u.nomdist IN ('PROGRESO', 'CHALLHUAHUACHO', 'MARA', 'HAQUIRA',
                                                'TAMBOBAMBA', 'COTABAMBAS', 'CHUQUIBAMBILLA'))
ORDER BY u.idubigeo;

SELECT u.IdProyecto, u.CodigoUbigeo, g.nomdep, g.nomprov, g.nomdist
FROM proyecto_ubicacion u
LEFT JOIN ubigeo g ON g.idubigeo = u.CodigoUbigeo OR g.idubigeo = RPAD(u.CodigoUbigeo, 6, '0')
WHERE u.IdProyecto IN (21, 49)
ORDER BY u.IdProyecto, u.CodigoUbigeo;

-- -------------------------------------------------------------------------------------
-- 15. Catálogo de servicios: líneas y entregables (con su uso actual), para decidir si el
--     proyecto sigue en PAC (PAC/GENERAL, «PAC - EIA-SD» del Excel) o pasa a AMBIENTAL/EIA_SD
-- -------------------------------------------------------------------------------------
SELECT l.IdLineaServicio, l.Codigo, l.Nombre, l.Activo,
       (SELECT COUNT(*) FROM proyectos p WHERE p.IdLineaServicio = l.IdLineaServicio) AS Proyectos
FROM cat_linea_servicio l
ORDER BY l.IdLineaServicio;

SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre, e.Activo,
       (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdTipoEntregable = e.IdTipoEntregable) AS Lineas
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo IN ('PAC', 'AMBIENTAL', 'PREDIAL', 'SOCIAL')
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

-- Cómo se clasificó «PAC - EIA-SD» en el resto de la base (decisión del 2026-11-22)
SELECT cc.ClasificacionServicio, l.Codigo AS Linea, e.Codigo AS Entregable, COUNT(*) AS Lineas,
       COUNT(DISTINCT c.IdContratante) AS Clientes
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE cc.ClasificacionServicio LIKE '%EIA%'
GROUP BY cc.ClasificacionServicio, l.Codigo, e.Codigo
ORDER BY cc.ClasificacionServicio, l.Codigo, e.Codigo;

SET SESSION TRANSACTION READ WRITE;
