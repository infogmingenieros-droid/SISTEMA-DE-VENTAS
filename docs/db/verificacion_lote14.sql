-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 14: detracciones. Diagnóstico previo a la
-- migración 039: depuración de NO_APLICA, resolución de NO_UBICADA / PENDIENTE y
-- completado de DepositadoPor y CodigoBienServicio en las REGISTRADA.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la transacción se marca READ ONLY (cualquier INSERT/UPDATE/DELETE
-- sobre una tabla real fallaría). Solo usa la tabla TEMPORARY tmp_v14_factura, propia de
-- esta sesión: se crea antes de la transacción y se borra después (MySQL no admite DDL,
-- ni siquiera de tablas temporales, dentro de una transacción READ ONLY), y se llena dentro
-- de ella (el DML sobre tablas temporales sí está permitido).
--
-- El saldo de cada factura NO se recalcula aquí: es el de `saldos.cobranzas` de la API. El
-- impacto de cada cambio propuesto se midió con la misma regla de dominio
-- (`app.dominio.cobranza.calcular_saldo`) sobre los movimientos de la API, en memoria y sin
-- escribir. Aquí van los datos crudos que lo explican, con la misma definición que la API:
--   NC aplicadas = Σ MontoAfectado; anulada = alguna NC de tipo de afectación ANULACION;
--   cubierto = Σ pagos + ajustes FALTANTE − ajustes EXCEDENTE (solo APROBADOS).
--   Detracción descontada (regla de la API): NO_APLICA o sin fila → 0. REGISTRADA con
--   DepositadoPor = CLIENTE → MontoDepositado; = PROVEEDOR → 0. Sin DepositadoPor (o por
--   depositar): por cercanía, si 2·cubierto > 2·(total − NC) − monto el cliente pagó el
--   total (autodetracción, PROVEEDOR, 0); si no, CLIENTE (se descuenta el monto).
--   Así, completar DepositadoPor con lo que la API ya infiere NO mueve el saldo.
--
-- Cifras de control ANTES de la migración 039 (2026-12-19): 305 detracciones = NO_APLICA 94,
-- NO_UBICADA 23 (S/ 26,001), PENDIENTE 3 (S/ 1,352), REGISTRADA 185 (S/ 418,797; 141 sin
-- DepositadoPor, 135 sin CodigoBienServicio). 19 facturas (anuladas) sin fila de detracción.
-- tes_movimiento_detraccion vacía. Saldo de la API: 324 facturas, Σ 117,599.60.
--
-- DESPUÉS de la 039 (aplicada el 2026-12-19): 324 detracciones (ninguna factura sin fila) =
-- NO_APLICA 117, NO_UBICADA 21 (S/ 22,999, con E001-83), PENDIENTE 1 (E001-288, S/ 1,274),
-- REGISTRADA 185 (S/ 418,797; sin DepositadoPor solo E001-34, -48, -77 y -299; todas con
-- código). En 1.1 quedan E001-83 (no ubicada) y las 4 ya en NO_APLICA; en 3.1 y 3.2, solo
-- esas 4 sin depositante. Saldo de la API: 324 facturas, Σ 117,598.04.
-- =====================================================================================

SET @monto_minimo = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'DETRACCION_MONTO_MINIMO');
SET @tol_pen = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_PEN');

DROP TEMPORARY TABLE IF EXISTS tmp_v14_factura;
CREATE TEMPORARY TABLE tmp_v14_factura (
  IdComprobante   INT           NOT NULL PRIMARY KEY,
  Factura         VARCHAR(20)   NOT NULL,
  FechaEmision    DATE          NOT NULL,
  TipoOperacion   VARCHAR(4)    NULL,
  Moneda          CHAR(3)       NOT NULL,
  IdCliente       INT           NOT NULL,
  Ruc             VARCHAR(20)   NULL,
  Cliente         VARCHAR(300)  NULL,
  Total           DECIMAL(18,2) NOT NULL,
  NC              DECIMAL(18,2) NOT NULL,
  Anulada         TINYINT       NOT NULL,
  Pagado          DECIMAL(18,2) NOT NULL,
  Cubierto        DECIMAL(18,2) NOT NULL,
  IdDetraccion    INT           NULL,
  Estado          VARCHAR(12)   NOT NULL COMMENT 'SIN_FILA si la factura no tiene detracción',
  Constancia      VARCHAR(100)  NULL,
  Monto           DECIMAL(18,2) NULL,
  MontoDepositado DECIMAL(18,2) NULL,
  FechaDetraccion DATE          NULL,
  DepositadoPor   VARCHAR(10)   NULL,
  Porcentaje      DECIMAL(5,2)  NULL,
  Codigo          CHAR(3)       NULL,
  Enlace          TINYINT       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  Teorico         DECIMAL(18,2) NOT NULL COMMENT '10 % antes del 2018-04-01, 12 % desde; 0 hasta el mínimo',
  Pago            VARCHAR(12)   NULL COMMENT 'ANULADA, SIN_PAGO, 100%, NETO u OTRO (tolerancia S/ 5)',
  InferenciaAPI   VARCHAR(10)   NULL COMMENT 'Quién asume la detracción según la regla de la API'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

INSERT INTO tmp_v14_factura
  (IdComprobante, Factura, FechaEmision, TipoOperacion, Moneda, IdCliente, Ruc, Cliente, Total, NC, Anulada,
   Pagado, Cubierto, IdDetraccion, Estado, Constancia, Monto, MontoDepositado, FechaDetraccion, DepositadoPor,
   Porcentaje, Codigo, Enlace, Observacion, Teorico)
SELECT cp.IdComprobante, CONCAT(cp.Serie, '-', cp.Correlativo), cp.FechaEmision, cp.TipoOperacion, cp.Moneda,
       k.IdContratante, k.NroDocumento, k.NombreEmpresa, cp.Total,
       (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
         WHERE x.IdComprobanteFactura = cp.IdComprobante),
       EXISTS (SELECT 1 FROM notacredito_referencia x
                 JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante),
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante)
       + (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
           WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'FALTANTE')
       - (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
           WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'EXCEDENTE'),
       d.IdDetraccion, COALESCE(d.Estado, 'SIN_FILA'), d.NumeroConstancia, d.MontoDetraccion, d.MontoDepositado,
       d.FechaDetraccion, d.DepositadoPor, d.PorcentajeDetraccion, d.CodigoBienServicio,
       d.HipervinculoDetraccion IS NOT NULL, d.Observacion,
       IF((CASE WHEN cp.Moneda = 'PEN' THEN cp.Total ELSE ROUND(cp.Total * COALESCE(cp.TipoCambio, 0), 2) END) > @monto_minimo,
          ROUND((CASE WHEN cp.Moneda = 'PEN' THEN cp.Total ELSE ROUND(cp.Total * COALESCE(cp.TipoCambio, 0), 2) END)
                * IF(cp.FechaEmision < '2018-04-01', 10, 12) / 100, 0),
          0)
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

UPDATE tmp_v14_factura
   SET Pago = CASE
         WHEN Anulada THEN 'ANULADA'
         WHEN Cubierto = 0 THEN 'SIN_PAGO'
         WHEN ABS(Cubierto - (Total - NC)) <= @tol_pen THEN '100%'
         WHEN ABS(Cubierto - (Total - NC - COALESCE(Monto, Teorico))) <= @tol_pen THEN 'NETO'
         ELSE 'OTRO' END,
       InferenciaAPI = CASE
         WHEN Estado IN ('NO_APLICA', 'SIN_FILA') OR Anulada THEN NULL
         WHEN Estado = 'REGISTRADA' AND DepositadoPor IS NOT NULL THEN DepositadoPor
         WHEN 2 * Cubierto > 2 * (Total - NC)
                             - IF(Estado = 'REGISTRADA', COALESCE(MontoDepositado, Monto), Monto) THEN 'PROVEEDOR'
         ELSE 'CLIENTE' END;

-- -------------------------------------------------------------------------------------
-- 0. CONTROL
-- -------------------------------------------------------------------------------------

-- 0.1 Detracciones por estado y datos faltantes
SELECT COALESCE(Estado, 'TOTAL') AS Estado, COUNT(*) AS N, SUM(DepositadoPor IS NULL) AS SinDepositadoPor,
       SUM(CodigoBienServicio IS NULL) AS SinCodigo, SUM(NumeroConstancia IS NULL) AS SinConstancia,
       SUM(MontoDetraccion IS NULL) AS SinMonto, SUM(HipervinculoDetraccion IS NULL) AS SinEnlace,
       SUM(MontoDetraccion) AS Monto
FROM detracciones GROUP BY Estado WITH ROLLUP;

-- 0.2 Extractos y cuentas (esperado: todo en 0) y tasas vigentes
SELECT (SELECT COUNT(*) FROM tes_movimiento_detraccion) AS MovimientosBN,
       (SELECT COUNT(*) FROM tes_movimiento_bancario) AS MovimientosBanco,
       (SELECT COUNT(*) FROM tes_cuenta_empresa) AS CuentasEmpresa;
SELECT Codigo, Porcentaje, VigenteDesde, VigenteHasta FROM par_tasa WHERE Tributo = 'DETRACCION'
ORDER BY Codigo, VigenteDesde;

-- 0.3 Constancias repetidas (esperado: ninguna)
SELECT NumeroConstancia, COUNT(*) AS Veces, GROUP_CONCAT(IdComprobante) AS Facturas
FROM detracciones WHERE NumeroConstancia IS NOT NULL
GROUP BY NumeroConstancia HAVING Veces > 1;

-- -------------------------------------------------------------------------------------
-- 1. LAS 5 QUE PASAN A NO_APLICA Y OTRAS ANULADAS O DE HASTA S/ 700 SIN NO_APLICA
-- -------------------------------------------------------------------------------------

-- 1.1 E001-83, E001-99, E001-285 (hasta S/ 700) y E001-93, E001-241 (anuladas)
SELECT Factura, FechaEmision, TipoOperacion, Cliente, Total, NC, Anulada, Cubierto, Pago, Estado, Constancia,
       Monto, FechaDetraccion, Porcentaje, Codigo, Enlace, InferenciaAPI, Observacion
FROM tmp_v14_factura
WHERE Factura IN ('E001-83', 'E001-99', 'E001-285', 'E001-93', 'E001-241')
ORDER BY FechaEmision;

-- 1.2 Otras facturas anuladas o de hasta S/ 700 que no están en NO_APLICA (incluye las que
--     no tienen fila de detracción)
SELECT Factura, FechaEmision, TipoOperacion, Cliente, Total, Anulada, Estado, Monto
FROM tmp_v14_factura
WHERE (Anulada OR Total <= @monto_minimo) AND Estado <> 'NO_APLICA'
  AND Factura NOT IN ('E001-83', 'E001-99', 'E001-285', 'E001-93', 'E001-241')
ORDER BY FechaEmision, IdComprobante;

-- 1.3 A la inversa: NO_APLICA de más de S/ 700 sin anular (esperado: tipo de operación 0101 y
--     pagadas al 100 % o sin pago; un pago por el neto indicaría que la detracción sí existió)
SELECT Factura, FechaEmision, TipoOperacion, Moneda, Cliente, Total, Cubierto, Pago, Teorico, Observacion
FROM tmp_v14_factura
WHERE Estado = 'NO_APLICA' AND NOT Anulada AND Total > @monto_minimo
ORDER BY FechaEmision;

-- 1.4 Lo ya registrado en la bitácora sobre esas 5 detracciones
SELECT Migracion, Hallazgo, Registro, Columna, ValorAnterior, ValorNuevo
FROM sis_correccion_historica
WHERE Registro IN ('01-E001-83', '01-E001-99', '01-E001-285', '01-E001-93', '01-E001-241')
  AND Columna IN ('TipoOperacion', 'CodigoBienServicio', 'PorcentajeDetraccion', 'MontoDetraccion', 'Observacion')
ORDER BY IdCorreccion;

-- -------------------------------------------------------------------------------------
-- 2. LAS 21 NO_UBICADA / PENDIENTE RESTANTES
-- -------------------------------------------------------------------------------------

SELECT Factura, FechaEmision, Cliente, Total, NC, Pagado, Cubierto, Pago, Estado, Constancia, Monto, Teorico,
       FechaDetraccion, Codigo, InferenciaAPI, Observacion
FROM tmp_v14_factura
WHERE Estado IN ('NO_UBICADA', 'PENDIENTE')
  AND Factura NOT IN ('E001-83', 'E001-99', 'E001-285', 'E001-93', 'E001-241')
ORDER BY FechaEmision, IdComprobante;

-- -------------------------------------------------------------------------------------
-- 3. LAS 141 REGISTRADA INCOMPLETAS (sin DepositadoPor y/o sin CodigoBienServicio)
-- -------------------------------------------------------------------------------------

-- 3.1 Resumen por cliente
SELECT IdCliente, Cliente, COUNT(*) AS N, SUM(DepositadoPor IS NULL) AS SinDepositadoPor,
       SUM(Codigo IS NULL) AS SinCodigo, SUM(InferenciaAPI = 'CLIENTE') AS InfiereCliente,
       SUM(InferenciaAPI = 'PROVEEDOR') AS InfiereProveedor, SUM(Pago = 'NETO') AS PagoNeto,
       SUM(Pago = '100%') AS Pago100, SUM(Pago = 'OTRO') AS PagoOtro, SUM(Pago = 'SIN_PAGO') AS SinPago,
       SUM(Monto <> Teorico) AS MontoDistintoTeorico, SUM(MontoDepositado <> Monto) AS DepositadoDistinto
FROM tmp_v14_factura
WHERE Estado = 'REGISTRADA' AND (DepositadoPor IS NULL OR Codigo IS NULL)
GROUP BY IdCliente, Cliente
ORDER BY N DESC, IdCliente;

-- 3.2 Detalle por factura (Pago = 100% e InferenciaAPI = PROVEEDOR: autodetracción)
SELECT Cliente, Factura, FechaEmision, Constancia, FechaDetraccion, Monto, MontoDepositado, Teorico,
       Porcentaje, DepositadoPor IS NULL AS FaltaDepositadoPor, Codigo IS NULL AS FaltaCodigo,
       Total, NC, Cubierto, Pago, InferenciaAPI, Observacion
FROM tmp_v14_factura
WHERE Estado = 'REGISTRADA' AND (DepositadoPor IS NULL OR Codigo IS NULL)
ORDER BY Cliente, FechaEmision, IdComprobante;

-- 3.3 REGISTRADA completas cuyo DepositadoPor no coincide con lo pagado (revisar)
SELECT Factura, Cliente, Total, Cubierto, Monto, MontoDepositado, DepositadoPor, Codigo, Pago
FROM tmp_v14_factura
WHERE Estado = 'REGISTRADA' AND DepositadoPor IS NOT NULL
  AND NOT ((Pago = 'NETO' AND DepositadoPor = 'CLIENTE') OR (Pago = '100%' AND DepositadoPor = 'PROVEEDOR'))
ORDER BY FechaEmision;

-- -------------------------------------------------------------------------------------
-- 4. CASOS ESPECIALES
-- -------------------------------------------------------------------------------------

-- 4.1 ECOCEL E001-39 a E001-42 (monto entero frente a la constancia con céntimos),
--     E001-263 / E001-269 (depositado +1) y E001-264 (CLIENTE con pago del 100 %)
-- 4.2 SIGT (RUC 20294921312, 6), TYPSA E001-298 / E001-302, ECOCEL E001-303 (cuenta BN errada en el PDF),
--     ISE E001-300 (código 027 en la constancia) y ZANELLI (RUC 20608898019; constancias con el usuario SOL de GM)
SELECT Cliente, Factura, FechaEmision, Total, NC, Cubierto, Pago, Estado, Constancia, FechaDetraccion, Monto,
       MontoDepositado, Teorico, DepositadoPor, Codigo, InferenciaAPI, Observacion
FROM tmp_v14_factura
WHERE Factura IN ('E001-39', 'E001-40', 'E001-41', 'E001-42', 'E001-263', 'E001-269', 'E001-264',
                  'E001-298', 'E001-302', 'E001-303', 'E001-300')
   OR (IdCliente IN (SELECT IdContratante FROM contratantes WHERE NroDocumento IN ('20294921312', '20608898019'))
       AND Estado = 'REGISTRADA')
ORDER BY Cliente, FechaEmision;

COMMIT;
SET SESSION TRANSACTION READ WRITE;

DROP TEMPORARY TABLE tmp_v14_factura;
