-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 12: comprobantes 2023–2026 fuera de lote de ocho
-- clientes. Diagnóstico previo a la migración 037.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la sesión se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- fallaría) y solo se asignan variables de usuario. Al final se devuelve la sesión
-- a READ WRITE para no afectar el resto de la sesión de Workbench.
--
-- Clientes (resueltos por RUC, nunca por Id):
--   INGENIERIA SONDEOS Y EXPLORACIONES (ISE)     20521694450
--   CONSORCIO VIAL LA LIBERTAD (CVLL)            20613596721
--   ZANELLI CONSULTORES E.I.R.L.                 20608898019
--   CONSORCIO VIAL ENVIRONMENTAL (CVE)           20611950161
--   LIZANA AGUILAR SEVERINO FRANCISCO            10105011399
--   TECNICA Y PROYECTOS S.A SUCURSAL DEL PERU    20503028655
--   CONSORCIO VIAL SSM (CVSSM)                   20613101226
--   CONS. VIAL OVENTENI                          20612049069
-- Esperado al 2026-12-11: 57 comprobantes, todos de 2023 en adelante y ninguno cubierto
-- por las migraciones 025–036 = 44 facturas (36 vigentes y 8 anuladas) + 13 NC (8 tipo
-- 01, 4 tipo 05 y 1 tipo 13). Ningún proyecto con contrato ni ubigeo.
--
-- Casos ya identificados:
--   E001-313  registrada en CVLL; el PDF de SUNAT la emite a CVSSM → mover al cliente
--             CVSSM (revisar dirección, proyecto y depósitos 182/208).
--   E001-299 y NC E001-75 (ZANELLI): NC tipo 13 sin cuotas; la factura sin condición.
--
-- Fuera de alcance (lotes 14 y 15): estado, depositante y código de las detracciones;
-- fechas, montos y vouchers de depósitos; saldos. Aquí solo se muestran como contexto.
-- =====================================================================================

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

SET @rucs := '20521694450,20613596721,20608898019,20611950161,10105011399,20503028655,20613101226,20612049069';
SET @clientes := NULL;
SET @cvll := NULL;
SET @cvssm := NULL;
SET @zanelli := NULL;

SELECT GROUP_CONCAT(IdContratante ORDER BY IdContratante) INTO @clientes
FROM contratantes WHERE FIND_IN_SET(NroDocumento, @rucs);
SELECT IdContratante INTO @cvll FROM contratantes WHERE NroDocumento = '20613596721';
SELECT IdContratante INTO @cvssm FROM contratantes WHERE NroDocumento = '20613101226';
SELECT IdContratante INTO @zanelli FROM contratantes WHERE NroDocumento = '20608898019';

SET @t01 := (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '01');
SET @t07 := (SELECT IdTipoComprobante FROM tiposcomprobante WHERE CodigoSunat = '07');
SET @umbral := (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'DETRACCION_MONTO_MINIMO');

-- E001-313 se resuelve con sus dos posibles clientes (antes y después de la migración)
SET @f313 := (SELECT IdComprobante FROM comprobantespago
               WHERE IdTipoComprobante = @t01 AND Serie = 'E001' AND Correlativo = 313
                 AND IdContratante IN (@cvll, @cvssm));
SET @f314 := (SELECT IdComprobante FROM comprobantespago
               WHERE IdTipoComprobante = @t01 AND Serie = 'E001' AND Correlativo = 314
                 AND IdContratante = @cvssm);
SET @f299 := (SELECT IdComprobante FROM comprobantespago
               WHERE IdTipoComprobante = @t01 AND Serie = 'E001' AND Correlativo = 299
                 AND IdContratante = @zanelli);
SET @nc75 := (SELECT IdComprobante FROM comprobantespago
               WHERE IdTipoComprobante = @t07 AND Serie = 'E001' AND Correlativo = 75
                 AND IdContratante = @zanelli);

SELECT @clientes AS Clientes, @cvll AS CVLL, @cvssm AS CVSSM, @zanelli AS ZANELLI,
       @f313 AS Id_E001_313, @f314 AS Id_E001_314, @f299 AS Id_E001_299, @nc75 AS Id_NC_E001_75;

-- -------------------------------------------------------------------------------------
-- 0. Universo: los comprobantes de los 8 clientes son exactamente los pendientes del
--    criterio global (docs/db/verificacion_bloque1_global.sql, 1.2) y todos de 2023+
-- -------------------------------------------------------------------------------------
WITH proy_lote AS (
  SELECT DISTINCT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' ', 2), ' ', -1) AS UNSIGNED) AS IdProyecto
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '036' AND Registro LIKE 'proyecto %'
    AND Tabla IN ('proyectos', 'proyecto_ubicacion', 'contratosdeproyectos')
), reg_lote AS (
  SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(Registro, ' #', 1), ' cuota', 1) AS Registro
  FROM sis_correccion_historica
  WHERE Migracion BETWEEN '025' AND '036' AND Registro REGEXP '^0[17]-'
)
SELECT COUNT(*) AS Comprobantes,
       SUM(cp.IdProyecto IN (SELECT IdProyecto FROM proy_lote)
           OR CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo) IN (SELECT Registro FROM reg_lote)) AS YaCubiertos,
       SUM(cp.FechaEmision < '2023-01-01') AS Anteriores2023,
       SUM(t.CodigoSunat = '01') AS Facturas, SUM(t.CodigoSunat = '07') AS NotasCredito,
       MIN(cp.FechaEmision) AS Desde, MAX(cp.FechaEmision) AS Hasta
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
WHERE FIND_IN_SET(cp.IdContratante, @clientes);

-- -------------------------------------------------------------------------------------
-- 1. Clientes: razón social (a contrastar con el PDF, H-33), RUC y duplicados por nombre
-- -------------------------------------------------------------------------------------
SELECT k.IdContratante, k.TipoDocumento, k.NroDocumento, k.NombreEmpresa, k.Activo,
       CHAR_LENGTH(k.NombreEmpresa) AS Largo
FROM contratantes k
WHERE FIND_IN_SET(k.IdContratante, @clientes)
   OR k.NombreEmpresa LIKE '%SONDEOS%' OR k.NombreEmpresa LIKE '%LA LIBERTAD%'
   OR k.NombreEmpresa LIKE '%ZANELLI%' OR k.NombreEmpresa LIKE '%ENVIRONMENTAL%'
   OR k.NombreEmpresa LIKE '%LIZANA%' OR k.NombreEmpresa LIKE '%TECNICA Y PROYECTOS%'
   OR k.NombreEmpresa LIKE '%VIAL SSM%' OR k.NombreEmpresa LIKE '%OVENTENI%'
ORDER BY k.IdContratante;

-- -------------------------------------------------------------------------------------
-- 2. Resumen de control por cliente
-- -------------------------------------------------------------------------------------
WITH c AS (
  SELECT cp.*, t.CodigoSunat,
         EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                  WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION') AS Anulada,
         (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
           WHERE x.IdComprobanteFactura = cp.IdComprobante) AS Creditos,
         (SELECT n.CodigoTipoNota FROM notascredito n WHERE n.IdComprobanteNC = cp.IdComprobante) AS TipoNota
  FROM comprobantespago cp JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
  WHERE FIND_IN_SET(cp.IdContratante, @clientes)
)
SELECT c.IdContratante, LEFT(ANY_VALUE(k.NombreEmpresa), 40) AS Cliente, COUNT(*) AS Comprobantes,
       SUM(c.CodigoSunat = '01' AND NOT c.Anulada) AS FactVigentes,
       SUM(c.CodigoSunat = '01' AND c.Anulada) AS FactAnuladas,
       SUM(c.TipoNota <=> '01') AS NC01, SUM(c.TipoNota <=> '05') AS NC05, SUM(c.TipoNota <=> '13') AS NC13,
       SUM(IF(c.CodigoSunat = '01', c.Total, 0)) AS Facturado,
       SUM(IF(c.CodigoSunat = '01', c.Total - c.Creditos, 0)) AS FacturadoNeto,
       SUM(c.CodigoSunat = '01' AND c.CondicionPago IS NULL) AS FactSinCondicion,
       SUM(c.CodigoSunat = '01' AND NOT EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)) AS FactSinCuotas,
       SUM(COALESCE(TRIM(c.HipervinculoComprobante), '') <> '') AS ConPdf,
       SUM(COALESCE(TRIM(c.HipervinculoXml), '') <> '') AS ConXml,
       SUM(COALESCE(TRIM(c.HipervinculoCdr), '') <> '') AS ConCdr,
       SUM(c.Observacion IS NOT NULL) AS ConObservacion,
       SUM(c.ClienteRazonSocial IS NOT NULL) AS ConCopiaAdquirente,
       COUNT(DISTINCT c.IdProyecto) AS Proyectos, COUNT(DISTINCT c.IdDireccion) AS Direcciones
FROM c JOIN contratantes k ON k.IdContratante = c.IdContratante
GROUP BY c.IdContratante WITH ROLLUP;

-- -------------------------------------------------------------------------------------
-- 3. Proyectos de los 8 clientes (vinculados o con sus comprobantes): línea, ubigeos,
--    clientes vinculados, contratos y filas de la tabla heredada de objetos de estudio
-- -------------------------------------------------------------------------------------
SELECT p.IdProyecto, p.Nombre, l.Codigo AS Linea, p.Servicio,
       (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto) AS Ubigeos,
       (SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
          FROM proyectoxcontratante x WHERE x.IdProyecto = p.IdProyecto) AS ClientesVinculados,
       (SELECT GROUP_CONCAT(DISTINCT c.IdContratante ORDER BY c.IdContratante)
          FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto) AS ClientesConComprobantes,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY c.FechaEmision, t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdProyecto = p.IdProyecto) AS Comprobantes,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto) AS Contratos,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = p.IdProyecto AND c.IdContratoProyecto IS NOT NULL) AS ComprobantesConContrato,
       (SELECT COUNT(*) FROM bkproyectoxobjetoestudio b WHERE b.IdProyecto = p.IdProyecto) AS ObjetosEstudioHeredados
FROM proyectos p
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = p.IdLineaServicio
WHERE p.IdProyecto IN (SELECT x.IdProyecto FROM proyectoxcontratante x WHERE FIND_IN_SET(x.IdContratante, @clientes))
   OR p.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE FIND_IN_SET(c.IdContratante, @clientes))
ORDER BY p.IdProyecto;

-- Contratos de cualquier tipo en esos proyectos (esperado: ninguno)
SELECT k.IdContratoProyecto, k.IdProyecto, k.TipoContrato, k.NroDocumentoProyecto, k.FechaSuscripcion,
       k.ImporteTotal, k.VariacionImporte, k.IdContratante1, k.Estado
FROM contratosdeproyectos k
WHERE k.IdProyecto IN (SELECT c.IdProyecto FROM comprobantespago c WHERE FIND_IN_SET(c.IdContratante, @clientes))
   OR FIND_IN_SET(k.IdContratante1, @clientes);

-- -------------------------------------------------------------------------------------
-- 4. LISTADO COMPLETO DE LOS 57 COMPROBANTES (una fila por línea de detalle; hoy todos
--    tienen una sola línea). Estado: VIGENTE / ANULADA (por NC de anulación) / NC tipo.
-- -------------------------------------------------------------------------------------
SELECT LEFT(k.NombreEmpresa, 28) AS Cliente, c.IdComprobante, t.CodigoSunat AS Tipo,
       CONCAT(c.Serie, '-', c.Correlativo) AS Numero, c.FechaEmision,
       CASE WHEN t.CodigoSunat = '07' THEN CONCAT('NC ', COALESCE(n.CodigoTipoNota, '?'), ' ', COALESCE(n.TipoAfectacion, ''))
            WHEN EXISTS (SELECT 1 FROM notacredito_referencia x JOIN notascredito n2 ON n2.IdComprobanteNC = x.IdComprobanteNC
                          WHERE x.IdComprobanteFactura = c.IdComprobante AND n2.TipoAfectacion = 'ANULACION') THEN 'ANULADA'
            ELSE 'VIGENTE' END AS Estado,
       c.IdProyecto, LEFT(p.Nombre, 40) AS Proyecto, pl.Codigo AS LineaProyecto,
       c.IdContratante, c.IdDireccion, d.Direccion,
       cc.OrdenDetalle AS Linea, CONCAT(COALESCE(l.Codigo, '?'), '/', COALESCE(e.Codigo, 'SIN')) AS Entregable,
       cc.ClasificacionServicio, cc.Descripcion, CHAR_LENGTH(cc.Descripcion) AS LargoDescripcion,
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
LEFT JOIN cat_linea_servicio pl ON pl.IdLineaServicio = p.IdLineaServicio
LEFT JOIN contratantedirecciones d ON d.IdDireccion = c.IdDireccion
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdContratante, @clientes)
ORDER BY c.IdContratante, c.FechaEmision, t.CodigoSunat, c.Correlativo, cc.OrdenDetalle;

-- Correcciones previas (migraciones 015–036) sobre estos comprobantes, clientes y proyectos
SELECT h.Migracion, h.Hallazgo, h.Tabla, h.Columna, COUNT(*) AS Filas,
       GROUP_CONCAT(DISTINCT h.ValorNuevo ORDER BY h.ValorNuevo SEPARATOR ' | ') AS ValoresNuevos
FROM sis_correccion_historica h
WHERE SUBSTRING_INDEX(h.Registro, '#', 1) IN (
        SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo)
        FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
        WHERE FIND_IN_SET(c.IdContratante, @clientes))
   OR h.Registro IN (SELECT CONCAT('cliente ', IdContratante) FROM contratantes WHERE FIND_IN_SET(IdContratante, @clientes))
   OR h.Registro IN (SELECT CONCAT('direccion ', IdDireccion) FROM contratantedirecciones WHERE FIND_IN_SET(IdContratante, @clientes))
   OR h.Registro IN (SELECT CONCAT('proyecto ', c.IdProyecto) FROM comprobantespago c WHERE FIND_IN_SET(c.IdContratante, @clientes))
GROUP BY h.Migracion, h.Hallazgo, h.Tabla, h.Columna
ORDER BY h.Migracion, h.Hallazgo, h.Tabla, h.Columna;

-- Cambios hechos desde la web (auditoría) sobre estos comprobantes y sus proyectos
SELECT e.IdEvento, e.OcurridoEn, e.Usuario, e.Accion, e.Entidad, e.IdEntidad,
       LEFT(CAST(e.Antes AS CHAR), 150) AS Antes, LEFT(CAST(e.Despues AS CHAR), 250) AS Despues
FROM aud_evento e
WHERE (e.Entidad = 'comprobante' AND e.IdEntidad IN (
         SELECT CAST(IdComprobante AS CHAR) FROM comprobantespago WHERE FIND_IN_SET(IdContratante, @clientes)))
   OR (e.Entidad = 'proyecto' AND e.IdEntidad IN (
         SELECT CAST(IdProyecto AS CHAR) FROM comprobantespago WHERE FIND_IN_SET(IdContratante, @clientes)))
ORDER BY e.IdEvento;

-- -------------------------------------------------------------------------------------
-- 5. Direcciones de los 8 clientes y qué comprobantes usan cada una. La copia del
--    adquirente (Cliente*) está vacía en todo el histórico: la dirección sale de IdDireccion.
-- -------------------------------------------------------------------------------------
SELECT d.IdContratante, d.IdDireccion, d.EsPrincipal, d.Activa, d.Direccion,
       (SELECT GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo, ' (', c.FechaEmision, ')')
                            ORDER BY c.FechaEmision, t.CodigoSunat, c.Correlativo)
          FROM comprobantespago c JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
         WHERE c.IdDireccion = d.IdDireccion) AS Comprobantes
FROM contratantedirecciones d
WHERE FIND_IN_SET(d.IdContratante, @clientes)
ORDER BY d.IdContratante, d.IdDireccion;

-- Mismo texto de dirección en clientes distintos (en toda la base, contra estos 8)
SELECT a.IdContratante AS Cliente1, a.IdDireccion AS Direccion1, b.IdContratante AS Cliente2,
       b.IdDireccion AS Direccion2, a.Direccion
FROM contratantedirecciones a
JOIN contratantedirecciones b
  ON b.IdDireccion > a.IdDireccion AND b.IdContratante <> a.IdContratante
 AND REPLACE(REPLACE(a.Direccion, '-', ''), ' ', '') = REPLACE(REPLACE(b.Direccion, '-', ''), ' ', '')
WHERE FIND_IN_SET(a.IdContratante, @clientes) OR FIND_IN_SET(b.IdContratante, @clientes);

-- Comprobantes cuya dirección no pertenece a su propio cliente (esperado: ninguno)
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       c.IdDireccion, d.IdContratante AS ClienteDeLaDireccion
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN contratantedirecciones d ON d.IdDireccion = c.IdDireccion
WHERE FIND_IN_SET(c.IdContratante, @clientes) AND (d.IdDireccion IS NULL OR d.IdContratante <> c.IdContratante);

-- -------------------------------------------------------------------------------------
-- 6. CASO E001-313: registrada en CVLL, el PDF de SUNAT la emite a CVSSM
-- -------------------------------------------------------------------------------------

-- 6.1 E001-313 frente a E001-314 (misma fecha, mismo proyecto, misma dirección textual)
SELECT c.IdComprobante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.IdContratante,
       k.NroDocumento, k.NombreEmpresa, c.IdProyecto, p.Nombre AS Proyecto, c.IdDireccion, d.Direccion,
       d.IdContratante AS ClienteDeLaDireccion, c.ValorVenta, c.IGV, c.Total, c.CondicionPago,
       c.IdContratoProyecto, c.Observacion, cc.Descripcion,
       CONCAT(l.Codigo, '/', e.Codigo) AS Entregable
FROM comprobantespago c
JOIN contratantes k ON k.IdContratante = c.IdContratante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
LEFT JOIN contratantedirecciones d ON d.IdDireccion = c.IdDireccion
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE c.IdComprobante IN (@f313, @f314);

-- 6.2 Direcciones de CVLL y CVSSM: la de E001-313 es igual a la de CVSSM y no la usa
--     ningún otro comprobante de CVLL
SELECT d.IdContratante, d.IdDireccion, d.EsPrincipal, d.Activa, d.Direccion,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion) AS Usos,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdDireccion = d.IdDireccion AND c.IdComprobante <> @f313) AS UsosSinE001_313,
       (SELECT COUNT(*) FROM fac_borrador b WHERE b.IdDireccion = d.IdDireccion) AS Borradores
FROM contratantedirecciones d
WHERE d.IdContratante IN (@cvll, @cvssm)
ORDER BY d.IdContratante, d.IdDireccion;

-- 6.3 Proyecto 16: clientes vinculados y comprobantes. Tras mover E001-313, CVLL ya no
--     tendría comprobantes en él (precedente 036: DESASOCIAR del proyecto 53)
SELECT x.IdProyectoxContratante, x.IdProyecto, x.IdContratante,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante = x.IdContratante) AS Comprobantes,
       (SELECT COUNT(*) FROM comprobantespago c WHERE c.IdProyecto = x.IdProyecto AND c.IdContratante = x.IdContratante
                                                  AND c.IdComprobante <> @f313) AS ComprobantesSinE001_313,
       (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = x.IdProyecto AND k.IdContratante1 = x.IdContratante) AS Contratos,
       (SELECT COUNT(*) FROM fac_borrador b WHERE b.IdProyecto = x.IdProyecto AND b.IdContratante = x.IdContratante) AS Borradores
FROM proyectoxcontratante x
WHERE x.IdProyecto = (SELECT IdProyecto FROM comprobantespago WHERE IdComprobante = @f313);

-- 6.4 Pagos de E001-313 y E001-314, y todas las aplicaciones de esos depósitos: si un
--     depósito solo paga E001-313, al cambiar el cliente sigue siendo de un solo cliente
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.IdContratante, c.FechaEmision, c.Total,
       pg.IdPagoFactura, pg.MontoAplicado, pg.MontoConsumidoDeposito,
       d.IdDepositoBancario, d.FechaAbono, DATEDIFF(d.FechaAbono, c.FechaEmision) AS DiasDesdeEmision,
       d.MontoTotalDepositado, d.IdBanco, d.IdCuentaEmpresa, d.NumeroOperacion, d.Canal, d.DepositadoPor,
       d.Estado, LEFT(d.HipervinculoVoucher, 70) AS Voucher, d.Observacion,
       (SELECT GROUP_CONCAT(DISTINCT c2.IdContratante) FROM pagosfactura p2
          JOIN comprobantespago c2 ON c2.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario) AS ClientesDelDeposito,
       (SELECT GROUP_CONCAT(CONCAT(c2.Serie, '-', c2.Correlativo)) FROM pagosfactura p2
          JOIN comprobantespago c2 ON c2.IdComprobante = p2.IdComprobante
         WHERE p2.IdDepositoBancario = d.IdDepositoBancario AND p2.IdComprobante <> c.IdComprobante) AS OtrasFacturasDelDeposito,
       (SELECT COUNT(*) FROM depositosbanco d2 WHERE d2.HipervinculoVoucher = d.HipervinculoVoucher
                                                AND d2.IdDepositoBancario <> d.IdDepositoBancario) AS VoucherCompartidoCon
FROM comprobantespago c
JOIN pagosfactura pg ON pg.IdComprobante = c.IdComprobante
JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
WHERE c.IdComprobante IN (@f313, @f314)
ORDER BY c.Correlativo, d.FechaAbono;

-- Depósitos que comparten voucher con los de E001-313/314 (el 183 repite fecha y voucher
-- de depósitos de ZANELLI de junio de 2025: arrastre del Excel, para el lote 15)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado, d.Estado,
       (SELECT GROUP_CONCAT(CONCAT(c.Serie, '-', c.Correlativo, ' cliente ', c.IdContratante, ' (', c.FechaEmision, ')'))
          FROM pagosfactura pg JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE pg.IdDepositoBancario = d.IdDepositoBancario) AS Facturas
FROM depositosbanco d
WHERE d.HipervinculoVoucher IN (
        SELECT d2.HipervinculoVoucher FROM depositosbanco d2
          JOIN pagosfactura p2 ON p2.IdDepositoBancario = d2.IdDepositoBancario
         WHERE p2.IdComprobante IN (@f313, @f314) AND d2.HipervinculoVoucher IS NOT NULL)
ORDER BY d.IdDepositoBancario;

-- 6.5 Neto pagado frente a total − detracción (la detracción no cambia con el cliente)
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total, dt.IdDetraccion, dt.Estado, dt.PorcentajeDetraccion,
       dt.MontoDetraccion, dt.NumeroConstancia, dt.DepositadoPor, dt.CodigoBienServicio, dt.Observacion,
       c.Total - COALESCE(dt.MontoDetraccion, 0) AS NetoEsperado,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagado,
       c.Total - COALESCE(dt.MontoDetraccion, 0)
         - (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Diferencia
FROM comprobantespago c
LEFT JOIN detracciones dt ON dt.IdComprobante = c.IdComprobante
WHERE c.IdComprobante IN (@f313, @f314);

-- 6.6 Vecinos de los depósitos 182/183 por Id (pista de su fecha real para el lote 15)
SELECT d.IdDepositoBancario, d.FechaAbono, d.MontoTotalDepositado,
       (SELECT GROUP_CONCAT(CONCAT(c.Serie, '-', c.Correlativo, ' (', c.FechaEmision, ')'))
          FROM pagosfactura pg JOIN comprobantespago c ON c.IdComprobante = pg.IdComprobante
         WHERE pg.IdDepositoBancario = d.IdDepositoBancario) AS Facturas
FROM depositosbanco d
WHERE d.IdDepositoBancario BETWEEN 179 AND 186 OR d.IdDepositoBancario BETWEEN 207 AND 210
ORDER BY d.IdDepositoBancario;

-- 6.7 Auditoría y relaciones que bloquearían el cambio de cliente (esperado: vacío)
SELECT 'aud_evento' AS Origen, COUNT(*) AS Filas FROM aud_evento e
 WHERE (e.Entidad = 'comprobante' AND e.IdEntidad = CAST(@f313 AS CHAR))
    OR (e.Entidad = 'deposito' AND e.IdEntidad IN (SELECT CAST(IdDepositoBancario AS CHAR) FROM pagosfactura WHERE IdComprobante = @f313))
UNION ALL
SELECT 'comprobantesrelacionados', COUNT(*) FROM comprobantesrelacionados
 WHERE IdComprobanteOrigen = @f313 OR IdComprobanteRelacionado = @f313
UNION ALL
SELECT 'notacredito_referencia', COUNT(*) FROM notacredito_referencia WHERE IdComprobanteFactura = @f313
UNION ALL
SELECT 'regularizacionesfactura', COUNT(*) FROM regularizacionesfactura WHERE IdComprobante = @f313
UNION ALL
SELECT 'fac_borrador (corrección)', COUNT(*) FROM fac_borrador WHERE IdComprobanteCorregido = @f313;

-- -------------------------------------------------------------------------------------
-- 7. CASO E001-299 y NC E001-75 (ZANELLI): NC tipo 13 sin cuotas
-- -------------------------------------------------------------------------------------

-- 7.1 Cabecera, nota y referencia
SELECT c.IdComprobante, CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.FechaEmision,
       c.IdProyecto, c.IdDireccion, c.ValorVenta, c.IGV, c.Total, c.CondicionPago, c.TipoOperacion, c.Observacion,
       n.CodigoTipoNota, n.TipoAfectacion, n.AfectaSaldo, n.Motivo, cc.Descripcion,
       (SELECT GROUP_CONCAT(CONCAT(x.IdComprobanteFactura, ':', x.MontoAfectado)) FROM notacredito_referencia x
         WHERE x.IdComprobanteNC = c.IdComprobante) AS ReferenciaFactura,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ':', q.FechaVencimiento, ':', q.Monto)) FROM comprobante_cuota q
         WHERE q.IdComprobante = c.IdComprobante) AS Cuotas
FROM comprobantespago c
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN notascredito n ON n.IdComprobanteNC = c.IdComprobante
LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante
WHERE c.IdComprobante IN (@f299, @nc75);

-- 7.2 Detracción y pagos de E001-299: la cuota única esperada = total − detracción
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total, dt.Estado, dt.MontoDetraccion, dt.NumeroConstancia,
       dt.FechaDetraccion, c.Total - COALESCE(dt.MontoDetraccion, 0) AS CuotaEsperada,
       (SELECT GROUP_CONCAT(CONCAT('dep ', d.IdDepositoBancario, ' ', d.FechaAbono, ' ', pg.MontoAplicado))
          FROM pagosfactura pg JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante) AS Pagos
FROM comprobantespago c
LEFT JOIN detracciones dt ON dt.IdComprobante = c.IdComprobante
WHERE c.IdComprobante = @f299;

-- 7.3 Precedentes de NC tipo 13 (lotes 2 y 9): factura CREDITO con su cuota original y
--     la NC con la cuota reprogramada
SELECT CONCAT('07-', nc.Serie, '-', nc.Correlativo) AS NC, nc.FechaEmision, nc.Total,
       CONCAT('01-', f.Serie, '-', f.Correlativo) AS Factura, f.CondicionPago,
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
-- 8. OTRAS INCONSISTENCIAS DESCRIPTIVAS (sin saldos, detracciones ni depósitos)
-- -------------------------------------------------------------------------------------

-- 8.1 Entregable de otra línea que la del proyecto, o PROPUESTA_TECNICA en una factura
--     (precedentes: lotes 6 y 11 los pasaron a GENERAL / TRABAJO_CAMPO)
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante, c.IdProyecto,
       LEFT(p.Nombre, 35) AS Proyecto, pl.Codigo AS LineaProyecto, CONCAT(l.Codigo, '/', e.Codigo) AS Entregable,
       cc.ClasificacionServicio,
       CONCAT_WS('; ', IF(l.IdLineaServicio <> p.IdLineaServicio, 'línea distinta a la del proyecto', NULL),
                       IF(e.Codigo = 'PROPUESTA_TECNICA', 'factura como propuesta técnica', NULL)) AS Hallazgo
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
LEFT JOIN proyectos p ON p.IdProyecto = c.IdProyecto
LEFT JOIN cat_linea_servicio pl ON pl.IdLineaServicio = p.IdLineaServicio
LEFT JOIN cat_tipo_entregable e ON e.IdTipoEntregable = cc.IdTipoEntregable
LEFT JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
WHERE FIND_IN_SET(c.IdContratante, @clientes)
  AND (l.IdLineaServicio <> p.IdLineaServicio OR e.Codigo = 'PROPUESTA_TECNICA')
ORDER BY c.IdContratante, c.FechaEmision, c.Correlativo;

-- 8.2 CUI citados en las descripciones, por proyecto: un mismo proyecto con varios CUI
--     sugiere arrastre de Excel (correlativo que se incrementa) o texto truncado
SELECT c.IdProyecto, REGEXP_SUBSTR(cc.Descripcion, 'CUI[^0-9]*[0-9]+') AS CuiCitado, COUNT(*) AS Comprobantes,
       GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY c.Correlativo) AS Lista
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE FIND_IN_SET(c.IdContratante, @clientes) AND cc.Descripcion REGEXP 'CUI'
GROUP BY c.IdProyecto, CuiCitado
ORDER BY c.IdProyecto, CuiCitado;

-- 8.3 Misma vía en proyectos distintos (ISE: AY-125 Tambillo–Tambochuco–Matara en los
--     proyectos 38 y 67)
SELECT c.IdProyecto, p.Nombre, pl.Codigo AS Linea, COUNT(*) AS Comprobantes,
       GROUP_CONCAT(CONCAT(t.CodigoSunat, '-', c.Correlativo) ORDER BY c.FechaEmision) AS Lista,
       MIN(c.FechaEmision) AS Desde, MAX(c.FechaEmision) AS Hasta
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
JOIN proyectos p ON p.IdProyecto = c.IdProyecto
LEFT JOIN cat_linea_servicio pl ON pl.IdLineaServicio = p.IdLineaServicio
WHERE FIND_IN_SET(c.IdContratante, @clientes) AND cc.Descripcion REGEXP 'AY-125|TAMBILLO|MATARA'
GROUP BY c.IdProyecto, p.Nombre, pl.Codigo;

-- 8.4 Descripciones de factura repetidas literalmente entre facturas de estos clientes
--     (pueden ser legítimas: hitos iguales; o copia del Excel)
SELECT COUNT(*) AS Facturas, GROUP_CONCAT(c.Correlativo ORDER BY c.Correlativo) AS Correlativos,
       GROUP_CONCAT(DISTINCT c.IdContratante) AS Clientes, LEFT(cc.Descripcion, 120) AS Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante AND c.IdTipoComprobante = @t01
WHERE FIND_IN_SET(c.IdContratante, @clientes)
GROUP BY cc.Descripcion
HAVING COUNT(*) > 1
ORDER BY Facturas DESC;

-- 8.5 Palabras sospechosas de error de tipeo o de pérdida de caracteres (H-29); el PDF
--     decide si el texto se corrige o se deja literal
SELECT CONCAT(t.CodigoSunat, '-', c.Serie, '-', c.Correlativo) AS Comprobante, c.IdContratante,
       COALESCE(REGEXP_SUBSTR(cc.Descripcion,
         'SOCIAMBIENTAL|SOCIO BIENTAL|TRANSITIBILIDAD|METROPOLITATANA|MEJORMAMIENTO|SANCHEZ CERRO|CHUGUY|PE-35|CACULO|ACABO|PE- 8B'),
         CONCAT('clasificación: ', cc.ClasificacionServicio)) AS Sospecha,
       cc.Descripcion
FROM comprobanteconceptos cc
JOIN comprobantespago c ON c.IdComprobante = cc.IdComprobante
JOIN tiposcomprobante t ON t.IdTipoComprobante = c.IdTipoComprobante
WHERE FIND_IN_SET(c.IdContratante, @clientes)
  AND (cc.Descripcion REGEXP 'SOCIAMBIENTAL|SOCIO BIENTAL|TRANSITIBILIDAD|METROPOLITATANA|MEJORMAMIENTO|SANCHEZ CERRO|CHUGUY|PE-35|CACULO|ACABO|PE- 8B'
       OR cc.ClasificacionServicio REGEXP 'SUPERVISON')
ORDER BY c.Correlativo;

-- 8.6 Facturas sujetas a detracción (1001) por debajo del monto mínimo (coordinar con el
--     lote 14, que pasa su detracción a NO_APLICA)
SELECT CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.Total, c.TipoOperacion, @umbral AS MontoMinimo,
       (SELECT dt.Estado FROM detracciones dt WHERE dt.IdComprobante = c.IdComprobante) AS EstadoDetraccion
FROM comprobantespago c
WHERE FIND_IN_SET(c.IdContratante, @clientes) AND c.IdTipoComprobante = @t01
  AND c.TipoOperacion = '1001' AND c.Total <= @umbral;

-- 8.7 NC cuya línea no coincide con el entregable de la factura que modifican
SELECT CONCAT('07-', nc.Serie, '-', nc.Correlativo) AS NC, CONCAT('01-', f.Serie, '-', f.Correlativo) AS Factura,
       en.Codigo AS EntregableNC, ef.Codigo AS EntregableFactura, nc.IdProyecto AS ProyectoNC, f.IdProyecto AS ProyectoFactura,
       nc.IdDireccion AS DireccionNC, f.IdDireccion AS DireccionFactura
FROM notacredito_referencia x
JOIN comprobantespago nc ON nc.IdComprobante = x.IdComprobanteNC
JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
LEFT JOIN comprobanteconceptos ccn ON ccn.IdComprobante = nc.IdComprobante AND ccn.OrdenDetalle = 1
LEFT JOIN comprobanteconceptos ccf ON ccf.IdComprobante = f.IdComprobante AND ccf.OrdenDetalle = 1
LEFT JOIN cat_tipo_entregable en ON en.IdTipoEntregable = ccn.IdTipoEntregable
LEFT JOIN cat_tipo_entregable ef ON ef.IdTipoEntregable = ccf.IdTipoEntregable
WHERE FIND_IN_SET(nc.IdContratante, @clientes)
  AND (NOT (ccn.IdTipoEntregable <=> ccf.IdTipoEntregable) OR NOT (nc.IdProyecto <=> f.IdProyecto)
       OR NOT (nc.IdDireccion <=> f.IdDireccion));

-- 8.8 Ubigeos INEI que las descripciones permiten proponer (a confirmar con el contrato)
SELECT u.idubigeo, u.nomdep, u.nomprov, u.nomdist
FROM ubigeo u
WHERE u.idubigeo IN ('010101', '010601', '010706', '010508', '230109', '150110', '150117', '150135', '150101',
                     '050113', '080910', '050407', '130902', '130903', '120608', '030208')
ORDER BY u.idubigeo;

-- -------------------------------------------------------------------------------------
-- 9. CONTEXTO PARA LOS LOTES 14 Y 15 (solo informativo; este lote no lo toca)
-- -------------------------------------------------------------------------------------

-- 9.1 Detracciones y pagos de las 44 facturas (depósito con «!ANTES» = abono anterior a
--     la emisión)
SELECT c.IdContratante, CONCAT(c.Serie, '-', c.Correlativo) AS Factura, c.FechaEmision, c.Total,
       dt.Estado AS Detraccion, dt.MontoDetraccion, dt.NumeroConstancia, dt.DepositadoPor, dt.CodigoBienServicio,
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = c.IdComprobante) AS Pagado,
       (SELECT GROUP_CONCAT(CONCAT(d.IdDepositoBancario, '@', d.FechaAbono, '=', pg.MontoAplicado,
                                   IF(d.FechaAbono < c.FechaEmision, '!ANTES', '')) ORDER BY d.FechaAbono SEPARATOR ' ')
          FROM pagosfactura pg JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
         WHERE pg.IdComprobante = c.IdComprobante) AS Depositos
FROM comprobantespago c
LEFT JOIN detracciones dt ON dt.IdComprobante = c.IdComprobante
WHERE FIND_IN_SET(c.IdContratante, @clientes) AND c.IdTipoComprobante = @t01
ORDER BY c.IdContratante, c.FechaEmision, c.Correlativo;

ROLLBACK;
SET SESSION TRANSACTION READ WRITE;
