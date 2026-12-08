-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 11: carpeta CONTRATOS/PM PERU. Cliente PROJECT
-- MANAGEMENT PERU S.A.C. (RUC 20506559201). Diagnóstico previo a la migración 036.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Cuatro Órdenes de Servicio (formato F-CO-004), todas con importe que incluye IGV y sin
-- fecha de inicio:
--   Caso 1  OS-061-2017   19/10/2017   S/  15,388.12  Lircay - Lagunillas (Huancavelica);
--           suscrita como Geogismap Proyectos S.A.C. F 12, 15, 53, 54 y 128; NC 9 y 10
--           anulan F 53 y 54 («PM PERU NO TIENE APROBACION DE FONDOS…», 31/01/2019).
--   Caso 2  OS-016-2020   01/12/2020   S/  39,918.17  Pte. Pallar - Pte. Chagual (La Libertad).
--           F 141, 174 y 201.
--   Caso 3  OS-0022-2021  10/06/2021   S/ 355,000.00  Llata (Áncash y Huánuco); 8 hitos,
--           proyecto pospuesto. F 177, 180, 181, 196, 222 y 223; NC 47 (11/08/2021, «ERROR EN
--           DIRECCION»), 54 (03/05/2023, «ERROR EN EL MONTO CONSIGANDO») y 55 (31/05/2023,
--           «CLIENTE POSPUSO EL INICIO DE PROYECTO…») anulan F 180, 222 y 223.
--   Caso 4  OS-040-2021   16/11/2021   S/  40,710.00  Nuevo Siasme - Saramiriza (Amazonas y
--           Loreto). F 186, 214, 218 y 219.
-- Esperado: 18 facturas (13 vigentes y 5 anuladas) y 5 NC tipo 01; facturado neto
-- S/ 202,316.26. Forma de pago en los PDF: CONTADO en F 186 y 196; CRÉDITO con una cuota en
-- F 201, 214, 218, 219, 222 y 223; las anteriores a agosto de 2021 no la consignan.
-- Constancias SPOT (código 022): 13, todas del cliente salvo F 15 (autodetracción de GM en
-- 2021, al 12 %). F 12 se depositó con céntimos (S/ 461.64).
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;

SET @ruc_pm := '20506559201';
SET @pm := NULL;

SELECT IdContratante INTO @pm FROM contratantes WHERE NroDocumento = @ruc_pm;

-- -------------------------------------------------------------------------------------
-- 1. Cliente (por RUC y por nombre, para descartar duplicados) y razón social de los PDF:
--    «PROJECT MANAGEMENT PERU S.A.C.» (con punto final)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.NombreEmpresa, k.TipoDocumento, k.NroDocumento, k.Activo,
       (k.NombreEmpresa = 'PROJECT MANAGEMENT PERU S.A.C.' COLLATE utf8mb4_bin) AS IgualAlPdf,
       CHAR_LENGTH(k.NombreEmpresa) AS Largo
FROM contratantes k
WHERE k.NroDocumento = @ruc_pm
   OR k.NombreEmpresa LIKE '%PROJECT MANAGEMENT%'
   OR k.NombreEmpresa LIKE '%PM PERU%'
ORDER BY k.IdContratante;

-- Precedente de razón social corregida (H-33, lote 7)
SELECT h.Migracion, h.Hallazgo, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'contratantes'
ORDER BY h.Migracion, h.Registro;

-- Direcciones del cliente (4 domicilios cronológicos: San Isidro, Ate, Miraflores y Surco)
-- y qué comprobantes usa cada una
SELECT d.IdDireccion, d.Direccion, d.EsPrincipal, d.Activa, d.PrincipalDe,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo, ' (', c.FechaEmision, ')')
                            ORDER BY c.FechaEmision, t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE d.IdContratante = @pm
ORDER BY d.IdDireccion;

-- Direcciones que solo difieren en guiones o espacios (¿duplicadas?)
SELECT a.IdDireccion AS Direccion1, b.IdDireccion AS Direccion2, a.Direccion AS Texto1, b.Direccion AS Texto2
FROM contratantedirecciones a
JOIN contratantedirecciones b
  ON b.IdContratante = a.IdContratante AND b.IdDireccion > a.IdDireccion
 AND REPLACE(REPLACE(a.Direccion, '-', ''), ' ', '') = REPLACE(REPLACE(b.Direccion, '-', ''), ' ', '')
WHERE a.IdContratante = @pm;

-- Dirección y adquirente de cada comprobante, en orden cronológico
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdDireccion, d.Direccion, c.ClienteRazonSocial, c.ClienteNumeroDocumento,
       c.ClienteDireccion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN contratantedirecciones d ON d.IdDireccion = c.IdDireccion
WHERE c.IdContratante = @pm
ORDER BY c.FechaEmision, t.CodigoSunat, c.Correlativo;

-- Cómo quedaron sus direcciones en la entrega 2 (023: principal y direcciones de comprobantes)
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE (h.Tabla = 'contratantedirecciones' AND h.Registro IN
        (SELECT CONCAT('direccion ', d.IdDireccion) FROM contratantedirecciones d WHERE d.IdContratante = @pm))
   OR h.Registro IN (CONCAT('cliente ', @pm))
   OR (h.Tabla = 'comprobantespago' AND h.Columna = 'IdDireccion' AND h.Registro IN
        (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) FROM comprobantespago c
           JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
          WHERE c.IdContratante = @pm))
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 2. Proyectos: los del cliente y aquellos en que están sus comprobantes; línea (esperado
--    PAC), ubigeos, contratos y otros clientes
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS ClientesVinculados,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo, ' (', c.IdContratante, ')')
                            ORDER BY t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @pm)
   OR p.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @pm)
ORDER BY p.IdProyecto;

-- Comprobantes de OTROS clientes en esos proyectos (esperado: ninguno)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, k.NombreEmpresa, k.NroDocumento, c.IdProyecto,
       c.IdContratoProyecto, c.Total,
       (SELECT GROUP_CONCAT(cc.Descripcion SEPARATOR ' | ') FROM comprobanteconceptos cc
         WHERE cc.IdComprobante = c.IdComprobante) AS Descripcion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE c.IdContratante <> @pm
  AND (c.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE x.IdContratante = @pm)
       OR c.IdProyecto IN (SELECT c2.IdProyecto FROM comprobantespago c2 WHERE c2.IdContratante = @pm))
ORDER BY c.IdProyecto, c.FechaEmision, c.Correlativo;

-- Otros clientes vinculados a esos proyectos: sus otros proyectos y contratos
SELECT x.IdContratante, k.NombreEmpresa, k.NroDocumento, x.IdProyecto, p.Nombre,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdContratante = x.IdContratante) AS ComprobantesDelCliente,
       (SELECT GROUP_CONCAT(DISTINCT c.IdProyecto ORDER BY c.IdProyecto) FROM comprobantespago c
         WHERE c.IdContratante = x.IdContratante) AS ProyectosDeSusComprobantes,
       (SELECT GROUP_CONCAT(CONCAT(kk.IdContratoProyecto, ' ', kk.TipoContrato, ' ', COALESCE(kk.NroDocumentoProyecto, 's/n'),
                                   ' P', kk.IdProyecto))
          FROM contratosdeproyectos kk WHERE kk.IdContratante1 = x.IdContratante) AS ContratosDelCliente
FROM proyectoxcontratante x
JOIN contratantes k ON k.IdContratante = x.IdContratante
JOIN proyectos p ON p.IdProyecto = x.IdProyecto
WHERE x.IdContratante <> @pm
  AND x.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @pm)
ORDER BY x.IdProyecto, x.IdContratante;

-- Otros proyectos con nombres parecidos (¿el mismo servicio partido en otro proyecto?)
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante) FROM proyectoxcontratante x
         WHERE x.IdProyecto = p.IdProyecto) AS Clientes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.Nombre LIKE '%LIRCAY%' OR p.Nombre LIKE '%LAGUNILLAS%' OR p.Nombre LIKE '%LLATA%'
   OR p.Nombre LIKE '%TANTAMAYO%' OR p.Nombre LIKE '%HUAMANIN%' OR p.Nombre LIKE '%SIASME%'
   OR p.Nombre LIKE '%SARAMIRIZA%' OR p.Nombre LIKE '%PALLAR%' OR p.Nombre LIKE '%CHAGUAL%'
   OR p.Nombre LIKE '%PM PERU%' OR p.Nombre LIKE '%PROJECT MANAGEMENT%'
ORDER BY p.IdProyecto;

-- Referencias de cada proyecto en TODAS las tablas con IdProyecto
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
WHERE p.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @pm)
ORDER BY p.IdProyecto;

-- Nombres propuestos: largo frente a la columna
SELECT n.Caso, CHAR_LENGTH(n.Nombre) AS Largo,
       (SELECT c.CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS c
         WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'proyectos' AND c.COLUMN_NAME = 'Nombre') AS MaximoColumna,
       (SELECT COUNT(*) FROM proyectos p WHERE p.Nombre = n.Nombre) AS YaUsado
FROM (
  SELECT 1 AS Caso, 'Elaboración del Plan de Compensación y Reasentamiento Involuntario (PACRI) - Estudio de Preinversión a Nivel de Perfil de la Carretera Huancavelica - Emp. PE-3S, Tramo: Lircay - Lagunillas - Emp. Ruta PE-3S' AS Nombre
  UNION ALL SELECT 2, 'Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Pte. Pallar - Pte. Chagual'
  UNION ALL SELECT 3, 'Estudio de Afectaciones Prediales - Estudio Definitivo: Rehabilitación y Mejoramiento de la Carretera Emp. Ruta AN-111 - Huamanín - Progreso - Poque - Llata - Cochapata (Túnel Tantamayo) - Nuevas Flores - Quivilla - Tingo Chico'
  UNION ALL SELECT 4, 'Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Nuevo Siasme - Saramiriza'
) n
ORDER BY n.Caso;

-- -------------------------------------------------------------------------------------
-- 3. Comprobantes del cliente (por cliente o por RUC copiado) y facturado neto
--    (esperado: 18 facturas, 5 NC, S/ 202,316.26)
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdDireccion, c.IdProyecto, c.IdContratoProyecto, c.Moneda,
       c.TipoCambio, c.ValorVenta, c.IGV, c.Total, c.CondicionPago, c.TipoOperacion, c.Observacion,
       c.HipervinculoComprobante IS NOT NULL AS ConPdf,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE c.IdContratante = @pm OR c.ClienteNumeroDocumento = @ruc_pm
ORDER BY t.CodigoSunat, c.Correlativo;

SELECT k.IdContratante, k.NroDocumento,
       (SELECT COUNT(*) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01') AS Facturas,
       (SELECT COUNT(*) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '07') AS NotasCredito,
       (SELECT COALESCE(SUM(c.Total), 0) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01') AS Facturado,
       (SELECT COALESCE(SUM(c.Total), 0) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '07') AS TotalNotas,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = k.IdContratante) AS NotasAfectan,
       (SELECT COALESCE(SUM(c.Total), 0) FROM comprobantespago c JOIN tiposcomprobante t USING (IdTipoComprobante)
         WHERE c.IdContratante = k.IdContratante AND t.CodigoSunat = '01')
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = k.IdContratante) AS FacturadoNeto,
       202316.26 AS NetoEsperado
FROM contratantes k
WHERE k.IdContratante = @pm;

-- Cada comprobante contra su PDF de SUNAT. En las NC, el importe esperado es el total de la
-- factura que anulan (confirmar con el PDF de cada NC). E001-223: el PDF imprime S/ 23,000.00
-- (valor unitario de 3 decimales, 19,491.529), pero la base calcula IGV y total desde el valor
-- de venta de 2 decimales (H-27, como E001-73).
SELECT pdf.Tipo, CONCAT('E001-', pdf.Numero) AS Citado, pdf.Caso, c.IdComprobante, c.IdContratante,
       c.FechaEmision, pdf.Fecha AS FechaPdf, c.ValorVenta, pdf.ValorVenta AS VVPdf,
       c.IGV, pdf.Igv AS IgvPdf, c.Total, pdf.Total AS TotalPdf, c.Total - pdf.Total AS DiferenciaTotal,
       (c.FechaEmision = pdf.Fecha) AS FechaIgual,
       (c.Moneda = 'PEN' AND c.ValorVenta = pdf.ValorVenta AND c.IGV = pdf.Igv AND c.Total = pdf.Total) AS ImportesIguales,
       (c.IdContratante <=> @pm) AS DelCliente
FROM (
  SELECT '01' AS Tipo, 12 AS Numero, 1 AS Caso, DATE '2017-10-25' AS Fecha,
         3912.23 AS ValorVenta, 704.20 AS Igv, 4616.43 AS Total
  UNION ALL SELECT '01',  15, 1, DATE '2017-12-05',  2608.15,  469.47,  3077.62
  UNION ALL SELECT '01',  53, 1, DATE '2019-01-07',  3912.24,  704.20,  4616.44
  UNION ALL SELECT '01',  54, 1, DATE '2019-01-07',  2608.15,  469.47,  3077.62
  UNION ALL SELECT '01', 128, 1, DATE '2020-09-30',  6520.39, 1173.67,  7694.06
  UNION ALL SELECT '01', 141, 2, DATE '2020-12-02',  6765.79, 1217.84,  7983.63
  UNION ALL SELECT '01', 174, 2, DATE '2021-05-17', 10148.69, 1826.76, 11975.45
  UNION ALL SELECT '01', 201, 2, DATE '2022-06-06', 16914.47, 3044.60, 19959.07
  UNION ALL SELECT '01', 177, 3, DATE '2021-06-11', 30296.61, 5453.39, 35750.00
  UNION ALL SELECT '01', 180, 3, DATE '2021-08-11', 55550.85, 9999.15, 65550.00
  UNION ALL SELECT '01', 181, 3, DATE '2021-08-11', 55550.85, 9999.15, 65550.00
  UNION ALL SELECT '01', 196, 3, DATE '2022-03-21',  4237.29,  762.71,  5000.00
  UNION ALL SELECT '01', 222, 3, DATE '2023-05-03', 23000.00, 4140.00, 27140.00
  UNION ALL SELECT '01', 223, 3, DATE '2023-05-03', 19491.53, 3508.48, 23000.00
  UNION ALL SELECT '01', 186, 4, DATE '2021-11-19',  6900.00, 1242.00,  8142.00
  UNION ALL SELECT '01', 214, 4, DATE '2022-11-07', 10350.00, 1863.00, 12213.00
  UNION ALL SELECT '01', 218, 4, DATE '2023-02-09',  8625.00, 1552.50, 10177.50
  UNION ALL SELECT '01', 219, 4, DATE '2023-03-07',  8625.00, 1552.50, 10177.50
  UNION ALL SELECT '07',   9, 1, DATE '2019-01-31',  3912.24,  704.20,  4616.44
  UNION ALL SELECT '07',  10, 1, DATE '2019-01-31',  2608.15,  469.47,  3077.62
  UNION ALL SELECT '07',  47, 3, DATE '2021-08-11', 55550.85, 9999.15, 65550.00
  UNION ALL SELECT '07',  54, 3, DATE '2023-05-03', 23000.00, 4140.00, 27140.00
  UNION ALL SELECT '07',  55, 3, DATE '2023-05-31', 19491.53, 3508.48, 23000.00
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = pdf.Tipo
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
ORDER BY pdf.Caso, pdf.Tipo, pdf.Fecha, pdf.Numero;

-- Comprobantes del RUC fuera de los 23 citados (deben salir 0 filas)
SELECT c.IdComprobante, t.CodigoSunat AS Tipo, CONCAT(c.Serie, '-', c.Correlativo) AS Numero,
       c.FechaEmision, c.IdContratante, c.IdProyecto, c.Total
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE (c.IdContratante = @pm OR c.ClienteNumeroDocumento = @ruc_pm)
  AND NOT (t.CodigoSunat = '01' AND c.Serie = 'E001'
           AND c.Correlativo IN (12, 15, 53, 54, 128, 141, 174, 201, 177, 180, 181, 196, 222, 223,
                                 186, 214, 218, 219))
  AND NOT (t.CodigoSunat = '07' AND c.Serie = 'E001' AND c.Correlativo IN (9, 10, 47, 54, 55))
ORDER BY t.CodigoSunat, c.Correlativo;

-- Cómo calcula la base IGV y total (columnas generadas) y valor de venta que daría S/ 23,000.00
SELECT c.COLUMN_NAME, c.COLUMN_TYPE, c.GENERATION_EXPRESSION
FROM information_schema.COLUMNS c
WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'comprobantespago'
  AND c.COLUMN_NAME IN ('ValorVenta', 'IGV', 'Total', 'PorcentajeIGV', 'TasaIGV')
ORDER BY c.ORDINAL_POSITION;

SELECT v.ValorVenta, ROUND(v.ValorVenta * 0.18, 2) AS Igv, v.ValorVenta + ROUND(v.ValorVenta * 0.18, 2) AS Total
FROM (SELECT 19491.52 AS ValorVenta UNION ALL SELECT 19491.53 UNION ALL SELECT 19491.54) v;

-- -------------------------------------------------------------------------------------
-- 4. Notas de crédito: tipo, motivo (contra el PDF), facturas que modifican e importe
--    afectado (NC 54 figura por S/ 27,141.18 sobre E001-222 de S/ 27,140.00: H-05)
-- -------------------------------------------------------------------------------------
SELECT nc.IdComprobante AS IdNC, CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision,
       nc.IdContratante AS ClienteNC, nc.IdProyecto AS ProyectoNC, nc.IdDireccion AS DireccionNC,
       nc.ValorVenta AS VVNC, nc.Total AS TotalNC,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo,
       (n.Motivo = pdf.Motivo COLLATE utf8mb4_bin) AS MotivoIgualAlPdf, pdf.Motivo AS MotivoPdf,
       n.SustentoMultiple,
       r.IdComprobanteFactura, CONCAT(f.Serie, '-', f.Correlativo) AS Factura, f.FechaEmision AS FechaFactura,
       f.IdContratante AS ClienteFactura, f.IdDireccion AS DireccionFactura, f.Total AS TotalFactura,
       r.MontoAfectado, r.MontoAfectado - f.Total AS ExcesoSobreLaFactura,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = nc.IdComprobante) AS CuotasNC
FROM comprobantespago nc
JOIN tiposcomprobante t ON t.IdTipoComprobante = nc.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante
LEFT JOIN notacredito_referencia r ON r.IdComprobanteNC = nc.IdComprobante
LEFT JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
LEFT JOIN (
  SELECT 9 AS Numero, 'PM PERU NO TIENE APROBACION DE FONDOS PARA ESTE PAGO' AS Motivo
  UNION ALL SELECT 10, 'PM PERU NO TIENE APROBACION DE FONDOS PARA EFECTUAR ESTE PAGO'
  UNION ALL SELECT 47, 'ERROR EN DIRECCION'
  UNION ALL SELECT 54, 'ERROR EN EL MONTO CONSIGANDO'
  UNION ALL SELECT 55, 'CLIENTE POSPUSO EL INICIO DE PROYECTO Y NO ABONARA ADELANTO PACTADO'
) pdf ON pdf.Numero = nc.Correlativo
WHERE nc.IdContratante = @pm
   OR f.IdContratante = @pm
ORDER BY nc.Correlativo;

-- Línea de detalle de cada NC (la entrega 2, migración 022, copió el motivo como descripción)
SELECT CONCAT('07-', c.Serie, '-', c.Correlativo) AS NC, cc.OrdenDetalle, cc.Descripcion,
       cc.ValorUnitario, cc.Importe, e.Codigo AS Entregable, l.Codigo AS Linea
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante AND t.CodigoSunat = '07'
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdContratante = @pm
ORDER BY c.Correlativo, cc.OrdenDetalle;

-- Precedente H-05: las anulaciones que superan el total de su factura en toda la base
SELECT CONCAT(nc.Serie, '-', nc.Correlativo) AS NC, nc.IdContratante, CONCAT(f.Serie, '-', f.Correlativo) AS Factura,
       f.Total AS TotalFactura, r.MontoAfectado, r.MontoAfectado - f.Total AS Exceso
FROM notacredito_referencia r
JOIN comprobantespago nc ON nc.IdComprobante = r.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
WHERE r.MontoAfectado > f.Total
ORDER BY nc.Correlativo;

-- -------------------------------------------------------------------------------------
-- 5. Condición de pago, cuotas y observación contra el PDF (H-18 y H-31). Solo consignan
--    forma de pago las facturas desde setiembre de 2021; las anteriores NO se completan.
--    Cuota esperada = total − detracción; en E001-218 y E001-219 el PDF imprime 8,956.20
--    (descontó la detracción con céntimos, 1,221.30) y no 8,956.50.
-- -------------------------------------------------------------------------------------
SELECT CONCAT('E001-', pdf.Numero) AS Factura, c.IdComprobante, c.FechaEmision, c.Total,
       c.CondicionPago, pdf.Condicion AS CondicionPdf,
       c.Observacion, pdf.Observacion AS ObservacionPdf,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ' ', q.FechaVencimiento, ' ', q.Monto)) FROM comprobante_cuota q
         WHERE q.IdComprobante = c.IdComprobante) AS Cuotas,
       pdf.Vencimiento AS VencimientoPdf, pdf.Cuota AS CuotaPdf,
       d.MontoDetraccion, c.Total - COALESCE(d.MontoDetraccion, 0) AS TotalMenosDetraccion,
       pdf.Cuota - (c.Total - COALESCE(d.MontoDetraccion, 0)) AS DiferenciaCuota,
       (pdf.Vencimiento > c.FechaEmision) AS VenceDespuesDeEmitir
FROM (
  SELECT 12 AS Numero, CAST(NULL AS CHAR(10)) AS Condicion, CAST(NULL AS DATE) AS Vencimiento,
         CAST(NULL AS DECIMAL(18,2)) AS Cuota, CAST(NULL AS CHAR(100)) AS Observacion
  UNION ALL SELECT  15, NULL, NULL, NULL, NULL
  UNION ALL SELECT  53, NULL, NULL, NULL, NULL
  UNION ALL SELECT  54, NULL, NULL, NULL, NULL
  UNION ALL SELECT 128, NULL, NULL, NULL, NULL
  UNION ALL SELECT 141, NULL, NULL, NULL, NULL
  UNION ALL SELECT 174, NULL, NULL, NULL, NULL
  UNION ALL SELECT 177, NULL, NULL, NULL, NULL
  UNION ALL SELECT 180, NULL, NULL, NULL, NULL
  UNION ALL SELECT 181, NULL, NULL, NULL, NULL
  UNION ALL SELECT 186, 'CONTADO', NULL, NULL, NULL
  UNION ALL SELECT 196, 'CONTADO', NULL, NULL, NULL
  UNION ALL SELECT 201, 'CREDITO', DATE '2022-06-15', 17564.07, NULL
  UNION ALL SELECT 214, 'CREDITO', DATE '2022-11-30', 10747.00, NULL
  UNION ALL SELECT 218, 'CREDITO', DATE '2023-02-15',  8956.20, NULL
  UNION ALL SELECT 219, 'CREDITO', DATE '2023-03-15',  8956.20, 'OPERACION AFECTA AL SPOT 12%'
  UNION ALL SELECT 222, 'CREDITO', DATE '2023-05-10', 23883.00, NULL
  UNION ALL SELECT 223, 'CREDITO', DATE '2023-05-11', 20240.00, NULL
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = '01'
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
ORDER BY c.FechaEmision, pdf.Numero;

-- Precedente: cuotas ya registradas en la base que no suman total − detracción
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Comprobante, t.CodigoSunat AS Tipo, c.Total,
       d.MontoDetraccion, SUM(q.Monto) AS SumaCuotas,
       SUM(q.Monto) - (c.Total - COALESCE(d.MontoDetraccion, 0)) AS Diferencia
FROM comprobante_cuota q
JOIN comprobantespago c ON c.IdComprobante = q.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
WHERE t.CodigoSunat = '01'
GROUP BY c.IdComprobante, c.Serie, c.Correlativo, t.CodigoSunat, c.Total, d.MontoDetraccion
HAVING SUM(q.Monto) <> c.Total - COALESCE(d.MontoDetraccion, 0)
ORDER BY c.Correlativo;

-- Restricciones y trigger de comprobante_cuota (¿admiten 8,956.20 y cuotas en anuladas?)
SELECT tc.CONSTRAINT_NAME, cc.CHECK_CLAUSE
FROM information_schema.TABLE_CONSTRAINTS tc
JOIN information_schema.CHECK_CONSTRAINTS cc
  ON cc.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA AND cc.CONSTRAINT_NAME = tc.CONSTRAINT_NAME
WHERE tc.TABLE_SCHEMA = DATABASE() AND tc.TABLE_NAME = 'comprobante_cuota';

SELECT t.TRIGGER_NAME, t.EVENT_MANIPULATION, t.ACTION_TIMING
FROM information_schema.TRIGGERS t
WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.EVENT_OBJECT_TABLE IN ('comprobante_cuota', 'comprobantespago')
ORDER BY t.EVENT_OBJECT_TABLE, t.TRIGGER_NAME;

-- Precedente: cuotas de facturas anuladas registradas en lotes anteriores (E001-193 en el 9)
SELECT h.Migracion, h.Hallazgo, h.Registro, h.Columna, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'comprobante_cuota' AND h.Registro LIKE '01-E001-193%';

-- -------------------------------------------------------------------------------------
-- 6. Líneas de detalle: entregable, clasificación histórica y descripción completa contra
--    el literal del PDF (H-29). Los PDF traen «PE-38» (por PE-3S), «PRORGESO», «TRAMO_LIRCAY»
--    y «EMP, RUTA»: se registran tal como se emitieron.
-- -------------------------------------------------------------------------------------
SELECT cc.IdComprobanteConcepto, cc.IdComprobante,
       CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdProyecto,
       cc.OrdenDetalle, l.Codigo AS Linea, e.IdTipoEntregable, e.Codigo AS Entregable,
       cc.ClasificacionServicio, cc.Cantidad, cc.UnidadMedida, cc.ValorUnitario, cc.Importe,
       CHAR_LENGTH(cc.Descripcion) AS Largo, CHAR_LENGTH(pdf.Descripcion) AS LargoPdf,
       (cc.Descripcion = pdf.Descripcion COLLATE utf8mb4_bin) AS IgualAlPdf,
       cc.Descripcion, pdf.Descripcion AS DescripcionPdf
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
LEFT JOIN (
  SELECT 12 AS Numero, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY-LAGUNILLAS-EMP. RUTA PE-38.' AS Descripcion
  UNION ALL SELECT 15, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP, RUTA PE - 38'
  UNION ALL SELECT 53, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP. RUTA PE-38 CORRESPONDE AL 3ER. PAGO SEGUN ORDEN DE SERVICIO NUMERO 061-2017.'
  UNION ALL SELECT 54, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP. RUTA PE-38 CORRESPONDE AL 4TO. PAGO SEGUN ORDEN DE SERVICIO NUMERO 061-2017.'
  UNION ALL SELECT 128, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP.PE-38, TRAMO_LIRCAY-LAGUNILLAS-EMP.RUTA PE-38'
  UNION ALL SELECT 141, 'SERVICIO PARA EL ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA PTE PALLAR - PTE CHAGUAL, OS 016-2020 POR 20% INICIO ACTIVIDADES'
  UNION ALL SELECT 174, 'SERVICIO PARA EL ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA PTE PALLAR - PTE CHAGUAL,PRESENTACION AVANCE DE INFORME. OS 16-2020 CORRESPONDE AL 30%'
  UNION ALL SELECT 201, 'SERVICIO DE ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA PTE PALLAR - PTE CHAGUAL,OS 016-2020 - 3ER. Y 4TO. 50% POR HABER SIDO APROBADO EL ESTUDIO'
  UNION ALL SELECT 177, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)-NUEVAS FLORES-QUIVILLA-TINGO CHICO, 11% SEGUN OT 0022-2021'
  UNION ALL SELECT 180, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO,18% SEGUN OT 0022-2021'
  UNION ALL SELECT 181, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO,18% SEGUN OT 0022-2021'
  UNION ALL SELECT 196, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES.QUIVILLA-TINGO CHICO, PAGO A CUENTA'
  UNION ALL SELECT 222, 'ESTUDIO AFECTACIÓN PREDIAL PARA LA REHABILITACIÓN Y MEJORAMIENTO - CARRETERA EMP. RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO) NUEVAS FLORES.QUIVILLA-TINGO CHICO'
  UNION ALL SELECT 223, 'ESTUDIO AFECTACIÓN PREDIAL PARA LA REHABILITACIÓN Y MEJORAMIENTO-CARRETERA EMP. RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES.QUIVILLA-TINGO CHICO'
  UNION ALL SELECT 186, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA, PRIMER PAGO 20%'
  UNION ALL SELECT 214, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA, SEGUNDO PAGO 40%'
  UNION ALL SELECT 218, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME-SARAMIRIZA, 50% DE LOS PAGOS 3ER Y 4TO.'
  UNION ALL SELECT 219, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME - SARAMIRIZA, PAGO FINAL DEL 50% DE LOS PAGOS 3ERO Y 4TO'
) pdf ON t.CodigoSunat = '01' AND pdf.Numero = c.Correlativo
WHERE c.IdContratante = @pm
ORDER BY c.IdProyecto, t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Cómo se clasificaron sus textos históricos (018), la línea de los proyectos (019) y otras
-- correcciones previas de sus líneas
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla IN ('comprobanteconceptos', 'proyectos')
  AND (h.Registro IN (SELECT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
                       WHERE c.IdContratante = @pm)
       OR h.Registro IN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo, ' #', cc.OrdenDetalle)
                           FROM comprobanteconceptos cc
                           JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
                           JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
                          WHERE c.IdContratante = @pm)
       OR h.Registro IN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo, '#', cc.OrdenDetalle)
                           FROM comprobanteconceptos cc
                           JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
                           JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
                          WHERE c.IdContratante = @pm))
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 7. Detracciones contra las 13 constancias SPOT (H-21; código 022). F 12: S/ 461.64 con
--    céntimos (10 %); F 15: autodetracción de GM el 17/01/2021 al 12 % (S/ 369.00, usuario
--    SOL GALENEWA); el resto, depositadas por el cliente (usuario PMRAON10). Las 5 anuladas
--    (F 53, 54, 180, 222 y 223): NO_APLICA.
-- -------------------------------------------------------------------------------------
SELECT pdf.Numero, d.IdDetraccion, c.IdComprobante, c.FechaEmision, c.Total, d.Estado,
       d.NumeroConstancia, pdf.Constancia AS ConstanciaDrive,
       d.FechaDetraccion, pdf.Fecha AS FechaDrive,
       d.PorcentajeDetraccion, pdf.Porcentaje AS PorcentajeDrive,
       d.MontoDetraccion, d.MontoDepositado, pdf.Monto AS MontoDrive,
       d.MontoDepositado - pdf.Monto AS DiferenciaDepositado,
       d.CodigoBienServicio, d.DepositadoPor, pdf.Por AS PorDrive, d.Observacion,
       pdf.Operacion AS OperacionDrive, d.HipervinculoDetraccion IS NOT NULL AS ConEnlace,
       (TRIM(d.NumeroConstancia) <=> pdf.Constancia AND d.FechaDetraccion <=> pdf.Fecha
        AND d.MontoDepositado <=> pdf.Monto) AS ConstanciaIgual
FROM (
  SELECT 12 AS Numero, '1817C0402438897' AS Constancia, DATE '2017-12-04' AS Fecha, 10.00 AS Porcentaje,
         461.64 AS Monto, 'CLIENTE' AS Por, CAST(NULL AS CHAR(20)) AS Operacion
  UNION ALL SELECT  15, '131761184', DATE '2021-01-17', 12.00,  369.00, 'PROVEEDOR', '1470264080'
  UNION ALL SELECT  53, NULL, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT  54, NULL, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 128, '121306716', DATE '2020-10-07', 12.00,  923.00, 'CLIENTE', '1454041203'
  UNION ALL SELECT 141, '130646866', DATE '2021-01-05', 12.00,  958.00, 'CLIENTE', '1468414620'
  UNION ALL SELECT 174, '140691685', DATE '2021-06-03', 12.00, 1437.00, 'CLIENTE', '1501189820'
  UNION ALL SELECT 201, '173712914', DATE '2022-07-27', 12.00, 2395.00, 'CLIENTE', '1647076151'
  UNION ALL SELECT 177, '143101092', DATE '2021-07-05', 12.00, 4290.00, 'CLIENTE', '1508566238'
  UNION ALL SELECT 180, NULL, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 181, '150726427', DATE '2021-10-15', 12.00, 7866.00, 'CLIENTE', '1536709650'
  UNION ALL SELECT 196, '162818985', DATE '2022-03-23', 12.00,  600.00, 'CLIENTE', '1585288144'
  UNION ALL SELECT 222, NULL, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 223, NULL, NULL, NULL, NULL, NULL, NULL
  UNION ALL SELECT 186, '153672949', DATE '2021-11-25', 12.00,  977.00, 'CLIENTE', '1548988212'
  UNION ALL SELECT 214, '184610113', DATE '2022-11-24', 12.00, 1466.00, 'CLIENTE', '1710622036'
  UNION ALL SELECT 218, '192378410', DATE '2023-02-14', 12.00, 1221.00, 'CLIENTE', '1743749549'
  UNION ALL SELECT 219, '194220845', DATE '2023-03-09', 12.00, 1221.00, 'CLIENTE', '1755695060'
) pdf
JOIN tiposcomprobante t ON t.CodigoSunat = '01'
LEFT JOIN comprobantespago c
       ON c.IdTipoComprobante = t.IdTipoComprobante AND c.Serie = 'E001' AND c.Correlativo = pdf.Numero
LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
ORDER BY c.FechaEmision, pdf.Numero;

-- Las constancias: ¿alguna la usa otra detracción? ¿están en el extracto del BN?
SELECT k.Constancia,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDetraccion, ' (', c.Serie, '-', c.Correlativo, ')'))
          FROM detracciones d JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
         WHERE TRIM(d.NumeroConstancia) = k.Constancia) AS EnDetracciones,
       (SELECT COUNT(*) FROM tes_movimiento_detraccion m
         WHERE TRIM(m.NumeroConstancia) = k.Constancia) AS EnExtractoBN
FROM (SELECT '1817C0402438897' AS Constancia UNION ALL SELECT '131761184'
      UNION ALL SELECT '121306716' UNION ALL SELECT '130646866' UNION ALL SELECT '140691685'
      UNION ALL SELECT '173712914' UNION ALL SELECT '143101092' UNION ALL SELECT '150726427'
      UNION ALL SELECT '162818985' UNION ALL SELECT '153672949' UNION ALL SELECT '184610113'
      UNION ALL SELECT '192378410' UNION ALL SELECT '194220845') k;

SELECT COUNT(*) AS MovimientosBNDelCliente
FROM tes_movimiento_detraccion m
WHERE m.RucDepositante = @ruc_pm;

-- Tasa del 022 vigente: 10 % hasta 2018-03-31 y 12 % desde 2018-04-01. F 12 y F 15 se
-- emitieron en 2017 (10 %); la autodetracción de F 15 se pagó en 2021 al 12 %.
SELECT t.Tributo, t.Codigo, t.Descripcion, t.Porcentaje, t.VigenteDesde, t.VigenteHasta
FROM par_tasa t
WHERE t.Tributo = 'DETRACCION' AND t.Codigo = '022'
ORDER BY t.VigenteDesde;

-- Precedentes: autodetracciones (PROVEEDOR) y detracciones con céntimos en la base
SELECT d.DepositadoPor, COUNT(*) AS Detracciones,
       SUM(d.MontoDepositado <> ROUND(d.MontoDepositado, 0)) AS DepositadoConCentimos,
       SUM(d.MontoDetraccion <> ROUND(d.MontoDetraccion, 0)) AS CalculoConCentimos,
       SUM(d.PorcentajeDetraccion = 10) AS AlDiezPorCiento
FROM detracciones d
WHERE d.Estado = 'REGISTRADA'
GROUP BY d.DepositadoPor
ORDER BY d.DepositadoPor;

-- Cómo se calcularon o completaron estas detracciones (017, 021) y precedentes de H-21
SELECT h.Migracion, h.Hallazgo, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
WHERE h.Tabla = 'detracciones'
  AND h.Registro IN (SELECT CONCAT('01-', c.Serie, '-', c.Correlativo) FROM comprobantespago c
                      WHERE c.IdContratante = @pm)
ORDER BY h.Migracion, h.Registro;

-- -------------------------------------------------------------------------------------
-- 8. Cobranza (SOLO REPORTE): pagos y ajustes por factura. La detracción se descuenta al
--    cliente según DepositadoPor; con NULL, el servicio decide por cercanía de lo pagado.
-- -------------------------------------------------------------------------------------
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.IdProyecto,
       c.Total,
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
WHERE c.IdContratante = @pm
ORDER BY c.FechaEmision, c.Correlativo;

SELECT a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, a.TipoRegularizacion,
       a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.Estado, a.Observacion,
       a.HipervinculoDocumento
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
WHERE c.IdContratante = @pm
ORDER BY c.Correlativo;

-- Depósitos aplicados a sus facturas: fecha frente a la emisión, importe sin aplicar, canal,
-- operación y voucher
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
         WHERE c.IdContratante = @pm)
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Abonos citados: E001-141 (BCP, 03/12/2020, operación 078671, S/ 6.19 menos que su neto) y
-- E001-174 (BBVA, 18/05/2021, operación 922). Se buscan por fecha y banco, estén donde estén.
SELECT d.IdDepositoBancario, b.descripcion AS Banco, d.FechaAbono, d.MontoTotalDepositado,
       d.NumeroOperacion, d.Canal, d.Estado, d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, '): ', p2.MontoAplicado))
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
LEFT JOIN bancos b ON b.IdBanco = d.IdBanco
WHERE (d.FechaAbono BETWEEN '2020-12-01' AND '2020-12-05')
   OR (d.FechaAbono BETWEEN '2021-05-17' AND '2021-05-20')
   OR TRIM(LEADING '0' FROM TRIM(d.NumeroOperacion)) IN ('78671', '922')
ORDER BY d.FechaAbono, d.IdDepositoBancario;

-- Depósitos con el mismo voucher o la misma operación que los de PM PERU (¿estado de cuenta
-- mensual compartido con otros clientes?)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion, d.Estado,
       d.HipervinculoVoucher,
       (SELECT GROUP_CONCAT(CONCAT(x.Serie, '-', x.Correlativo, ' (', x.IdContratante, ')'))
          FROM pagosfactura p2 JOIN comprobantespago x ON x.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS Aplicaciones
FROM depositosbanco d
WHERE d.IdDepositoBancario NOT IN (
        SELECT pg.IdDepositoBancario FROM pagosfactura pg
          JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE c.IdContratante = @pm)
  AND (d.HipervinculoVoucher IN (
         SELECT d2.HipervinculoVoucher FROM depositosbanco d2
           JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
           JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
          WHERE c.IdContratante = @pm AND d2.HipervinculoVoucher IS NOT NULL)
       OR TRIM(d.NumeroOperacion) IN (
         SELECT TRIM(d2.NumeroOperacion) FROM depositosbanco d2
           JOIN pagosfactura p ON p.IdDepositoBancario = d2.IdDepositoBancario
           JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
          WHERE c.IdContratante = @pm AND d2.NumeroOperacion IS NOT NULL))
ORDER BY d.FechaAbono;

-- Abonos del estado de cuenta importados (tes_movimiento_bancario) en esas fechas
SELECT m.IdMovimiento, m.IdCuentaEmpresa, m.FechaOperacion, m.NumeroOperacion, m.Monto,
       m.Descripcion, m.Estado, m.IdDepositoBancario
FROM tes_movimiento_bancario m
WHERE m.FechaOperacion BETWEEN '2020-12-01' AND '2020-12-05'
   OR m.FechaOperacion BETWEEN '2021-05-17' AND '2021-05-20'
ORDER BY m.FechaOperacion;

-- -------------------------------------------------------------------------------------
-- 9. Contratos a crear (4 principales): contratos actuales del cliente o de sus proyectos
--    (esperado: ninguno), números ya usados, largos y facturado al vincular las facturas
--    (Σ facturas vinculadas − Σ NC sobre ellas, como services/proyectos)
-- -------------------------------------------------------------------------------------
SELECT k.IdContratoProyecto, k.IdProyecto, k.IdContratante1, k.TipoContrato, k.NroDocumentoProyecto,
       k.FechaSuscripcion, k.ImporteTotal, k.Moneda, k.Estado, k.Observacion
FROM contratosdeproyectos k
WHERE k.IdContratante1 = @pm
   OR k.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE c.IdContratante = @pm)
   OR k.NroDocumentoProyecto IN ('OS-061-2017', 'OS-016-2020', 'OS-0022-2021', 'OS-022-2021', 'OS-040-2021')
ORDER BY k.IdContratoProyecto;

SELECT g.Caso, g.Numero, g.Proyecto, g.Importe, CHAR_LENGTH(g.Numero) AS LargoNumero,
       CHAR_LENGTH(g.Objeto) AS LargoObjeto, CHAR_LENGTH(g.Observacion) AS LargoObservacion,
       (SELECT COUNT(*) FROM comprobantespago f
          JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
         WHERE f.IdContratante = @pm AND f.Correlativo IN (SELECT v.Numero FROM (
           SELECT 1 AS Caso, 12 AS Numero UNION ALL SELECT 1, 15 UNION ALL SELECT 1, 53 UNION ALL SELECT 1, 54
           UNION ALL SELECT 1, 128 UNION ALL SELECT 2, 141 UNION ALL SELECT 2, 174 UNION ALL SELECT 2, 201
           UNION ALL SELECT 3, 177 UNION ALL SELECT 3, 180 UNION ALL SELECT 3, 181 UNION ALL SELECT 3, 196
           UNION ALL SELECT 3, 222 UNION ALL SELECT 3, 223 UNION ALL SELECT 4, 186 UNION ALL SELECT 4, 214
           UNION ALL SELECT 4, 218 UNION ALL SELECT 4, 219) v WHERE v.Caso = g.Caso)) AS FacturasAVincular,
       (SELECT COALESCE(SUM(f.Total), 0) FROM comprobantespago f
          JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
         WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto) AS FacturadoBruto,
       (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
          JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto) AS NotasSobreEllas,
       (SELECT COALESCE(SUM(f.Total), 0) FROM comprobantespago f
          JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
         WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto)
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto) AS FacturadoNeto,
       g.Importe - ((SELECT COALESCE(SUM(f.Total), 0) FROM comprobantespago f
          JOIN tiposcomprobante t ON t.IdTipoComprobante = f.IdTipoComprobante AND t.CodigoSunat = '01'
         WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto)
       - (SELECT COALESCE(SUM(r.MontoAfectado), 0) FROM notacredito_referencia r
            JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
           WHERE f.IdContratante = @pm AND f.IdProyecto = g.Proyecto)) AS PorFacturar,
       g.NetoCitado
FROM (
  SELECT 1 AS Caso, 'OS-061-2017' AS Numero, 34 AS Proyecto, 15388.12 AS Importe, 15388.11 AS NetoCitado,
         'Elaboración del Plan de Compensación y Reasentamiento Involuntario (PACRI) para el Proyecto: Estudio de Preinversión a Nivel de Perfil de la Carretera Huancavelica - Emp. PE-3S, Tramo: Lircay - Lagunillas - Emp. Ruta PE-3S' AS Objeto,
         'Orden de Servicio N° 061-2017 (formato F-CO-004, Propuesta Económica 0101004-PTE-16-007). Plazo: BIF 15 días desde inicio, IF 7 días tras aprobación BIF. Pagos: 30% firma, 20% avance, 30% informe componente, 20% aprobación Provías. Suscrita bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).' AS Observacion
  UNION ALL SELECT 2, 'OS-016-2020', 53, 39918.17, 39918.15,
         'Estudio de Afectaciones Prediales para el Proyecto: Estudio de Pre Inversión a Nivel de Perfil de la Carretera Pte. Pallar - Pte. Chagual',
         'Orden de Servicio N° 016-2020 (formato F-CO-004). Plazo: 40 días calendario. Pagos: 20% inicio (7,983.63), 30% informe de avance a 14 d (11,975.45), 40% informe a presentar a Provías (15,967.27), 10% aprobación final Provías (3,991.82).'
  UNION ALL SELECT 3, 'OS-0022-2021', 35, 355000.00, 106300.00,
         'Estudio de Afectaciones Prediales para el Estudio Definitivo: Rehabilitación y Mejoramiento de la Carretera Emp. Ruta AN-111 - Huamanín - Progreso - Poque - Llata - Cochapata (Túnel Tantamayo) - Nuevas Flores - Quivilla - Tingo Chico',
         'Orden de Servicio N° 0022-2021 (formato F-CO-004; citada como OT 0022-2021 en facturas). Plazo: 210 días calendario. 8 hitos por S/ 355,000.00 inc. IGV. Proyecto inconcluso/pospuesto (ver NC E001-55); facturado neto S/ 106,300.00 (29.94 %).'
  UNION ALL SELECT 4, 'OS-040-2021', 44, 40710.00, 40710.00,
         'Estudio de Afectaciones Prediales para el Proyecto: Estudio de Pre Inversión a Nivel de Perfil de la Carretera Nuevo Siasme - Saramiriza',
         'Orden de Servicio N° 040-2021 (formato F-CO-004). Plazo: 40 días calendario. Pagos: 20% inicio (8,142.00), 30% avance 14 d (12,213.00), 40% entrega informe Provías (16,284.00), 10% aprobación final Provías (4,071.00). El 3er y 4to pago (20,355.00) se facturaron en dos mitades de 10,177.50.'
) g
ORDER BY g.Caso;

-- Hitos de pago de las O/S frente a lo facturado (Caso 2: 20/30/40/10 %; Caso 4: idem)
SELECT 'OS-016-2020' AS Orden, 39918.17 * 0.20 AS Hito20, 39918.17 * 0.30 AS Hito30,
       39918.17 * 0.40 AS Hito40, 39918.17 * 0.10 AS Hito10,
       7983.63 + 11975.45 + 15967.27 + 3991.82 AS SumaHitosCitados
UNION ALL
SELECT 'OS-040-2021', 40710.00 * 0.20, 40710.00 * 0.30, 40710.00 * 0.40, 40710.00 * 0.10,
       8142.00 + 12213.00 + 16284.00 + 4071.00;

-- -------------------------------------------------------------------------------------
-- 10. Otros vínculos que bloquearían cambios, correcciones previas en la bitácora y eventos
--     de auditoría (por la clave natural de SUS comprobantes)
-- -------------------------------------------------------------------------------------
SELECT 'comprobantesrelacionados' AS Tabla, COUNT(*) AS Filas
FROM comprobantesrelacionados r
JOIN comprobantespago c ON c.IdComprobante IN (r.IdComprobanteOrigen, r.IdComprobanteRelacionado)
WHERE c.IdContratante = @pm
UNION ALL
SELECT 'fac_borrador', COUNT(*) FROM fac_borrador b
WHERE b.IdContratante = @pm;

SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Registro, h.Columna, h.ValorAnterior, h.ValorNuevo
FROM sis_correccion_historica h
JOIN (SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Clave
        FROM comprobantespago c
        JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
       WHERE c.IdContratante = @pm
      UNION ALL
      SELECT DISTINCT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c
       WHERE c.IdContratante = @pm
      UNION ALL
      SELECT CONCAT('cliente ', @pm)) k
  ON h.Registro = k.Clave
  OR h.Registro LIKE CONCAT(k.Clave, '#%')
  OR h.Registro LIKE CONCAT(k.Clave, ' #%')
  OR h.Registro LIKE CONCAT(k.Clave, ' %')
  OR h.Registro LIKE CONCAT('%(', k.Clave, ')')
WHERE h.Migracion NOT IN ('016', '018')
ORDER BY h.Migracion, h.Registro;

SELECT a.IdEvento, a.Usuario, a.Accion, a.Entidad, a.IdEntidad, a.OcurridoEn
FROM aud_evento a
WHERE (a.Entidad = 'comprobante' AND a.IdEntidad IN
        (SELECT CAST(c.IdComprobante AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @pm))
   OR (a.Entidad = 'detraccion' AND a.IdEntidad IN
        (SELECT CAST(d.IdDetraccion AS CHAR) FROM detracciones d
           JOIN comprobantespago c ON c.IdComprobante = d.IdComprobante
          WHERE c.IdContratante = @pm))
   OR (a.Entidad = 'proyecto' AND a.IdEntidad IN
        (SELECT CAST(c.IdProyecto AS CHAR) FROM comprobantespago c WHERE c.IdContratante = @pm))
   OR (a.Entidad IN ('cliente', 'direccion') AND a.IdEntidad = CAST(@pm AS CHAR))
   OR (a.Entidad = 'deposito' AND a.IdEntidad IN
        (SELECT CAST(pg.IdDepositoBancario AS CHAR) FROM pagosfactura pg
           JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
          WHERE c.IdContratante = @pm))
ORDER BY a.IdEvento;

-- -------------------------------------------------------------------------------------
-- 11. Ubigeo (INEI) para el ámbito: departamentos 09 (Huancavelica), 13 (La Libertad),
--     02 (Áncash), 10 (Huánuco), 01 (Amazonas) y 16 (Loreto), y los distritos de los tramos
--     (Lircay; Llata, Tantamayo, Quivilla; Nieva, Río Santiago; Manseriche; Pataz)
-- -------------------------------------------------------------------------------------
SELECT u.idubigeo AS Codigo, u.nomdep AS Departamento, u.nomprov AS Provincia, u.nomdist AS Distrito
FROM ubigeo u
WHERE u.nomdist IN ('LIRCAY', 'LLATA', 'TANTAMAYO', 'QUIVILLA', 'NIEVA', 'RIO SANTIAGO',
                    'MANSERICHE', 'PATAZ', 'HUAMACHUCO', 'HUARI')
   OR u.idubigeo IN ('010000', '020000', '090000', '100000', '130000', '160000')
ORDER BY u.idubigeo;

-- Ámbitos ya registrados a nivel departamento (precedente: '03', '06', '02', '13', '15')
SELECT u.CodigoUbigeo, COUNT(*) AS Proyectos
FROM proyecto_ubicacion u
WHERE CHAR_LENGTH(u.CodigoUbigeo) = 2
GROUP BY u.CodigoUbigeo
ORDER BY u.CodigoUbigeo;

-- Precedente del caso 4: los Ejes Viales 4 Amazonas de CESEL (proyectos 69 y 70; el 70 es
-- la misma carretera Nuevo Siasme - Saramiriza) ya tienen ámbito registrado en el lote 2
SELECT u.IdProyecto, u.CodigoUbigeo, g.nomdep AS Departamento,
       IF(CHAR_LENGTH(u.CodigoUbigeo) >= 4, g.nomprov, NULL) AS Provincia,
       IF(CHAR_LENGTH(u.CodigoUbigeo) = 6, g.nomdist, NULL) AS Distrito
FROM proyecto_ubicacion u
LEFT JOIN ubigeo g
  ON g.idubigeo = IF(CHAR_LENGTH(u.CodigoUbigeo) = 6, u.CodigoUbigeo,
                     CONCAT(RPAD(u.CodigoUbigeo, 4, '0'), '01'))
WHERE u.IdProyecto IN (69, 70)
ORDER BY u.IdProyecto, u.CodigoUbigeo;

-- -------------------------------------------------------------------------------------
-- 12. Catálogo: líneas y entregables de PAC y PREDIAL (con su uso), para confirmar que los
--     4 servicios siguen en PAC / «Servicio PAC»
-- -------------------------------------------------------------------------------------
SELECT e.IdTipoEntregable, l.Codigo AS Linea, e.Codigo AS Entregable, e.Nombre, e.Activo,
       (SELECT COUNT(*) FROM comprobanteconceptos cc WHERE cc.IdTipoEntregable = e.IdTipoEntregable) AS Lineas
FROM cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE l.Codigo IN ('PAC', 'PREDIAL')
ORDER BY l.IdLineaServicio, e.IdTipoEntregable;

SET SESSION TRANSACTION READ WRITE;
