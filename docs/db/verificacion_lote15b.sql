-- =====================================================================================
-- Verificación de SOLO LECTURA — Lote 15B: casos complejos de pagos y depósitos y
-- paquete de decisiones de Gerencia / Contabilidad antes del cierre de tolerancias.
-- Diagnóstico previo a la migración del lote 15B (041). Requiere la 040 aplicada.
-- Ejecutar en el Docker local (127.0.0.1:3308, base gmingenieros) desde MySQL Workbench:
-- cada SELECT devuelve una pestaña de resultados.
--
-- No modifica nada: la transacción se marca READ ONLY. Solo usa tablas TEMPORARY propias
-- de esta sesión (tmp_v15b_*): se crean antes de la transacción y se borran al final (MySQL
-- no admite DDL dentro de una transacción READ ONLY; el DML sobre temporales sí).
--
-- El saldo se calcula con la regla de la API (app/dominio/cobranza.py y services/saldos.py),
-- sin fecha de corte, igual que docs/db/verificacion_lote15.sql (verificado igual a
-- `saldos.cobranzas` en las 324 facturas):
--   NC aplicadas = Σ MontoAfectado; anulada = alguna NC de tipo de afectación ANULACION.
--   cubierto = Σ pagos + ajustes FALTANTE − ajustes EXCEDENTE (solo APROBADOS).
--   Detracción: NO_APLICA o sin fila → no se descuenta. REGISTRADA con DepositadoPor
--   CLIENTE → se descuenta MontoDepositado; PROVEEDOR → 0. Sin DepositadoPor o por
--   depositar: si 2·cubierto > 2·(total − NC) − monto, el cliente pagó el total
--   (PROVEEDOR, 0); si no, CLIENTE (se descuenta el monto).
--   saldo = total − NC − detracción descontada − cubierto; anulada: saldo = −cubierto.
--
-- Secciones: 0 control · 1 SIGT · 2 CARE · 3 facturas sin pago o con saldo por rastrear
-- en los EECC · 4 casos menores · 5 escenarios (qué saldo quedaría) · 6 lo que no está en
-- la lista del 15B · 7 resumen por caso.
--
-- Cifras de control esperadas (2026-12-22, tras la 040): Σ saldos 74,454.76; 284 depósitos
-- vigentes (S/ 3,170,525.06); sin aplicar solo #262 (S/ 0.60) y #329 (S/ 3,240.00); en
-- tolerancia 43 positivas (S/ 20.80) y 25 negativas (S/ −5.38).
--
-- Resultado del 2026-12-22 (por confirmar contra los EECC y PDF de Drive):
--   SIGT: hasta la Liquidación se facturó 272,119.40 (E001-34, 35, 47 y 48) y la base tiene
--   cobrado 270,859.40 (depósitos 238,205.07 + constancias 32,654.33): faltan 1,260.00. La
--   Liquidación lista 272,678.31 (= 358,731.35 − 86,053.04 de E001-147 y 150): 1,818.91 más
--   que la base (1,260.00 + los 558.91 no facturados). El depósito 281 (100,000.00) no está
--   en ningún Excel; sin él la diferencia sería 101,818.91. Escenario D: SIGT 1,260.36.
--   PUENTES PIURA: el abono de 10,000.00 es del 20/03/2020 (BBVA, Excel original), antes de
--   E001-116; la base no tiene depósitos de marzo de 2020. Con él y los 0.12: saldo 0.00.
--   Abonos «YCA» del Excel original (fuera de banco): CVE E001-262 300.00, ECOCEL E001-269
--   250.00 e ISE E001-300 2,000.00, igual a su saldo. LIZANA E001-252, 253 y 267: sin pago
--   (S/ 7,253.01); el Excel anota 4,050 / 2,700 / 1,700 sin fecha ni banco.
--   CESEL: el cliente paga el neto con la detracción exacta (12 %, con céntimos) y deposita la
--   constancia redondeada: −0.12 (E001-277 a 279), +0.60 (#262, E001-280 y 281) y −0.33
--   (E001-282 y 283). Los 0.60 no son de E001-279 ni E001-283 (0.45).
-- =====================================================================================

SET @tol_pen = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_PEN');
SET @tol_usd = (SELECT CAST(Valor AS DECIMAL(18,2)) FROM par_parametro WHERE Codigo = 'TOLERANCIA_CONTABILIDAD_USD');
SET SESSION group_concat_max_len = 16384;
SET @v15b_040 = EXISTS (SELECT 1 FROM sis_migracion WHERE Version = '040');

DROP TEMPORARY TABLE IF EXISTS tmp_v15b_factura, tmp_v15b_simulada, tmp_v15b_deposito, tmp_v15b_caso,
  tmp_v15b_pago, tmp_v15b_spot, tmp_v15b_excel, tmp_v15b_mes, tmp_v15b_eecc, tmp_v15b_escenario, tmp_v15b_cliente;

CREATE TEMPORARY TABLE tmp_v15b_factura (
  IdComprobante   INT           NOT NULL PRIMARY KEY,
  Correlativo     INT UNSIGNED  NOT NULL,
  Factura         VARCHAR(20)   NOT NULL,
  FechaEmision    DATE          NOT NULL,
  Moneda          CHAR(3)       NOT NULL,
  IdCliente       INT           NOT NULL,
  Ruc             VARCHAR(20)   NULL,
  Cliente         VARCHAR(300)  NULL,
  IdProyecto      INT           NULL,
  Total           DECIMAL(18,2) NOT NULL,
  NC              DECIMAL(18,2) NOT NULL,
  Anulada         TINYINT       NOT NULL,
  Pagado          DECIMAL(18,2) NOT NULL,
  AjFaltante      DECIMAL(18,2) NOT NULL,
  AjExcedente     DECIMAL(18,2) NOT NULL,
  Cubierto        DECIMAL(18,2) NOT NULL,
  EstadoDet       VARCHAR(12)   NOT NULL COMMENT 'SIN_FILA si la factura no tiene detracción',
  Constancia      VARCHAR(100)  NULL,
  MontoDet        DECIMAL(18,2) NULL,
  MontoDepositado DECIMAL(18,2) NULL,
  DepositadoPor   VARCHAR(10)   NULL,
  FechaDet        DATE          NULL,
  Porcentaje      DECIMAL(5,2)  NULL,
  Tolerancia      DECIMAL(18,2) NOT NULL,
  Depositada      DECIMAL(18,2) NULL COMMENT 'Lo que la API descontaría si la deposita el cliente',
  ACargo          VARCHAR(10)   NULL,
  Descontada      DECIMAL(18,2) NOT NULL DEFAULT 0,
  Saldo           DECIMAL(18,2) NOT NULL DEFAULT 0,
  Estado          VARCHAR(12)   NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Misma estructura, para los escenarios de la sección 5.
CREATE TEMPORARY TABLE tmp_v15b_simulada LIKE tmp_v15b_factura;

CREATE TEMPORARY TABLE tmp_v15b_deposito (
  IdDeposito      INT           NOT NULL PRIMARY KEY,
  Banco           VARCHAR(50)   NOT NULL,
  FechaAbono      DATE          NOT NULL,
  Monto           DECIMAL(18,2) NOT NULL,
  Operacion       VARCHAR(100)  NULL,
  Canal           VARCHAR(20)   NULL,
  Voucher         VARCHAR(500)  NULL,
  Aplicado        DECIMAL(18,2) NOT NULL,
  Libre           DECIMAL(18,2) NOT NULL,
  Facturas        VARCHAR(2000) NULL COMMENT 'E001-n=monto aplicado',
  IdCliente       INT           NULL,
  Ruc             VARCHAR(20)   NULL,
  Comparte        VARCHAR(500)  NULL COMMENT 'Otros depósitos con el mismo enlace de voucher',
  Observacion     VARCHAR(500)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Facturas del lote 15B (y sus anuladas, para ver el cliente completo).
CREATE TEMPORARY TABLE tmp_v15b_caso (
  Ruc             VARCHAR(20)   NOT NULL,
  Correlativo     INT UNSIGNED  NOT NULL,
  Grupo           VARCHAR(30)   NOT NULL,
  Nota            VARCHAR(300)  NOT NULL,
  PRIMARY KEY (Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Pagos (depósito × factura) de las facturas del lote.
CREATE TEMPORARY TABLE tmp_v15b_pago (
  IdPago          INT           NOT NULL PRIMARY KEY,
  IdDeposito      INT           NOT NULL,
  IdComprobante   INT           NOT NULL,
  Aplicado        DECIMAL(18,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Importe exacto de las constancias SPOT de SIGT (cabecera de verificacion_lote10_sigt.sql).
CREATE TEMPORARY TABLE tmp_v15b_spot (
  Correlativo     INT UNSIGNED  NOT NULL PRIMARY KEY,
  Constancia      VARCHAR(30)   NOT NULL,
  Fecha           DATE          NOT NULL,
  Importe         DECIMAL(18,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Abonos según los Excel (no versionados), como referencia para encontrar qué abonos no
-- están en la base o están distintos:
--   PAGOS   = hoja PAGOS de «GM GESTION VENTAS.xlsx» (SIGT y CARE).
--   RESUMEN = hoja RESUMEN de «FACTURAS-DEPOSITOS BCOS-DTR.xlsx», el Excel original
--             (IdExcel = R-fila); «YCA» es como el Excel marca abonos fuera de banco.
CREATE TEMPORARY TABLE tmp_v15b_excel (
  IdExcel         VARCHAR(10)   NOT NULL PRIMARY KEY,
  Fuente          VARCHAR(10)   NOT NULL,
  Ruc             VARCHAR(20)   NOT NULL,
  Fecha           DATE          NULL,
  Banco           VARCHAR(10)   NULL,
  Correlativo     INT UNSIGNED  NOT NULL,
  Monto           DECIMAL(18,2) NOT NULL,
  Nota            VARCHAR(200)  NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Meses de EECC por revisar en Drive para las facturas de la sección 3.
CREATE TEMPORARY TABLE tmp_v15b_mes (
  Ruc             VARCHAR(20)   NOT NULL,
  Correlativo     INT UNSIGNED  NOT NULL,
  Mes             DATE          NOT NULL COMMENT 'Primer día del mes',
  PRIMARY KEY (Ruc, Correlativo, Mes)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- EECC mensuales que ya están enlazados en la base (un enlace por banco y mes).
CREATE TEMPORARY TABLE tmp_v15b_eecc (
  Banco           VARCHAR(50)   NOT NULL,
  Mes             DATE          NOT NULL,
  Enlaces         VARCHAR(4000) NULL,
  Depositos       VARCHAR(500)  NULL,
  PRIMARY KEY (Banco, Mes)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Saldo por cliente (sección 5.2).
CREATE TEMPORARY TABLE tmp_v15b_cliente (
  Ruc             VARCHAR(20)   NOT NULL PRIMARY KEY,
  Cliente         VARCHAR(300)  NULL,
  Saldo           DECIMAL(18,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Escenarios de la sección 5 (solo cambian las tablas temporales).
CREATE TEMPORARY TABLE tmp_v15b_escenario (
  Correlativo     INT UNSIGNED  NOT NULL,
  Ruc             VARCHAR(20)   NOT NULL,
  Escenario       VARCHAR(10)   NOT NULL,
  DeltaTotal      DECIMAL(18,2) NOT NULL DEFAULT 0,
  DeltaNC         DECIMAL(18,2) NOT NULL DEFAULT 0,
  DeltaPagado     DECIMAL(18,2) NOT NULL DEFAULT 0,
  DeltaAjuste     DECIMAL(18,2) NOT NULL DEFAULT 0 COMMENT '+ faltante / − excedente',
  DepositadoPor   VARCHAR(10)   NULL,
  MontoDepositado DECIMAL(18,2) NULL,
  MontoDet        DECIMAL(18,2) NULL,
  Nota            VARCHAR(250)  NOT NULL,
  PRIMARY KEY (Escenario, Ruc, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

SET SESSION TRANSACTION READ ONLY;
START TRANSACTION READ ONLY;

INSERT INTO tmp_v15b_caso (Ruc, Correlativo, Grupo, Nota) VALUES
  ('20294921312',  30, '1 SIGT', 'Anulada por NC E001-3'),
  ('20294921312',  31, '1 SIGT', 'Anulada por NC E001-4'),
  ('20294921312',  33, '1 SIGT', 'Anulada por NC E001-5'),
  ('20294921312',  34, '1 SIGT', 'Constancia 4,304.78; sin DepositadoPor'),
  ('20294921312',  35, '1 SIGT', 'Constancia 8,609.55; ajuste LIQUIDACION 21,636.27'),
  ('20294921312',  47, '1 SIGT', 'Constancia 7,740.00'),
  ('20294921312',  48, '1 SIGT', 'Constancia 12,000.00; sin DepositadoPor; depósito 281 sin voucher'),
  ('20294921312', 147, '1 SIGT', 'Constancia 5,163.00'),
  ('20294921312', 150, '1 SIGT', 'Constancia 5,163.00'),
  ('20574718326',  57, '2 CARE', 'Anulada'),
  ('20574718326',  58, '2 CARE', 'Vigente'),
  ('20574718326',  61, '2 CARE', 'Anulada'),
  ('20574718326',  62, '2 CARE', 'Anulada'),
  ('20574718326',  67, '2 CARE', 'Vigente'),
  ('20574718326',  77, '2 CARE', 'Voucher BN del cliente S/ 3,600; sin DepositadoPor'),
  ('20570763564',  29, '3 EECC', 'ECOCEL: sin pagos desde 2018 (Fortaleza, lote 1)'),
  ('20507667300',  80, '3 EECC', 'CROVISA'),
  ('20507667300',  81, '3 EECC', 'CROVISA'),
  ('20605135537', 116, '3 EECC', 'PUENTES PIURA: abono de S/ 10,000 del correo no ubicado'),
  ('20563186314', 168, '3 EECC', 'GEOMETRICA: Excel «PAGADO-SALDO PENDIENTE»'),
  ('20101064191', 144, '3 EECC', 'CESEL: Excel «PAGADO-SALDO PENDIENTE»'),
  ('20601176298', 187, '3 EECC', 'GBO: PDF sin leyenda SPOT (Contabilidad)'),
  ('20425123115', 200, '3 EECC', 'OHLA: H-28, «CREDITO A 7 DIAS»'),
  ('20101064191', 279, '4 menor', 'CESEL: céntimos'),
  ('20101064191', 280, '4 menor', 'CESEL: depósito 262'),
  ('20101064191', 281, '4 menor', 'CESEL: depósito 262'),
  ('20101064191', 283, '4 menor', 'CESEL: céntimos'),
  ('20602039448',  76, '4 menor', 'EPCM-GEOCONSULT: detracción 3,590 → ¿3,000? con NC E001-14'),
  ('20602039448',  83, '4 menor', 'EPCM-GEOCONSULT: compensa NC E001-14; detracción NO_UBICADA'),
  ('10105011399', 252, '4 menor', 'LIZANA: factura de la NC E001-66/67/72'),
  ('10105011399', 253, '4 menor', 'LIZANA: factura de la NC E001-66/67/72'),
  ('10105011399', 267, '4 menor', 'LIZANA: factura de la NC E001-66/67/72'),
  ('20521694450', 320, '4 menor', 'ISE: 15,000.01 vs PDF 15,000.00 (H-27)'),
  ('20570763564', 305, '4 menor', 'ECOCEL: H-27 + autodetracción pendiente'),
  ('20570763564', 264, '4 menor', 'ECOCEL: −480 (cliente pagó también la detracción)'),
  ('20570763564', 269, '4 menor', 'ECOCEL: +249 (abono de S/ 250 sin fecha en el Excel)'),
  ('20506559201', 141, '4 menor', 'PM PERU: faltan 6.19');

INSERT INTO tmp_v15b_spot (Correlativo, Constancia, Fecha, Importe) VALUES
  ( 34, '181871901937700', '2018-07-19',  4304.78),
  ( 35, '181871901936521', '2018-07-19',  8609.55),
  ( 47, '181910302236018', '2019-01-03',  7740.00),
  ( 48, '181910302239825', '2019-01-03', 12000.00),
  (147, '132663774',       '2021-02-02',  5163.00),
  (150, '137796588',       '2021-04-20',  5163.00);

INSERT INTO tmp_v15b_excel (IdExcel, Fuente, Ruc, Fecha, Banco, Correlativo, Monto, Nota) VALUES
  ('R-62',  'RESUMEN', '20294921312', NULL,         NULL,   48,     0.00, 'Sin abonos; estado «PAGADO, CON F-147 Y F-150»'),
  ('R-33',  'RESUMEN', '20570763564', NULL,         NULL,   29,     0.00, 'Sin abonos; «PENDIENTE DE PAGO»; constancia de aprobación: FALTA'),
  ('R-109', 'RESUMEN', '20507667300', NULL,         NULL,   81,     0.00, 'Sin abonos; observación «cheques/BCP»'),
  ('R-147', 'RESUMEN', '20605135537', '2020-03-20', 'BBVA', 116, 10000.00, 'Abono anterior a la emisión (E001-93 del 16/03/2020, anulada por NC E001-19)'),
  ('R-148', 'RESUMEN', '20605135537', '2020-09-21', 'BBVA', 116, 13525.12, 'La base tiene 13,525.00 (depósito 196, sin voucher)'),
  ('R-176', 'RESUMEN', '20101064191', '2021-02-26', 'BCP',  144,  5000.00, '«PAGADO-SALDO PENDIENTE», saldo 15,768'),
  ('R-201', 'RESUMEN', '20563186314', '2021-05-21', 'BBVA', 168, 11700.00, '«PAGADO-SALDO PENDIENTE», saldo 11,699.19'),
  ('R-235', 'RESUMEN', '20425123115', '2022-06-14', 'BCP',  200, 24441.36, '«PAGADO-SALDO PENDIENTE», saldo 1,053'),
  ('R-290', 'RESUMEN', '10105011399', NULL,         NULL,  252,  4050.00, 'Sin fecha ni banco, estado PENDIENTE («SE CREA NOTA NC N 006»)'),
  ('R-291', 'RESUMEN', '10105011399', NULL,         NULL,  253,  2700.00, 'Sin fecha ni banco, estado PENDIENTE'),
  ('R-311', 'RESUMEN', '10105011399', NULL,         NULL,  267,  1700.00, 'Sin fecha ni banco, estado PENDIENTE'),
  ('R-303', 'RESUMEN', '20611950161', '2024-11-02', 'YCA',  262,   200.00, '«200.00 YCA»; estado «PAGADO- POR REVISAR»'),
  ('R-304', 'RESUMEN', '20611950161', '2024-11-15', 'YCA',  262,   100.00, '«100.00 YCA»'),
  ('R-340', 'RESUMEN', '20611950161', NULL,         NULL,  294,     0.00, 'Sin abonos; PENDIENTE'),
  ('R-314', 'RESUMEN', '20570763564', NULL,         'YCA',  269,   250.00, '«250.00 YCA», sin fecha'),
  ('R-347', 'RESUMEN', '20521694450', '2025-10-24', 'YCA',  300,  2000.00, '«2652 ERA EL TOTAL PERO DEPOSITARON 2000 Y QUEDÓ PENDIENTE 652»'),
  ('DEP-0027', 'PAGOS', '20294921312', '2018-07-05', 'BCP',   34, 14705.07, NULL),
  ('DEP-0029', 'PAGOS', '20294921312', '2018-08-04', 'BCP',   34,  7000.00, NULL),
  ('DEP-0030', 'PAGOS', '20294921312', '2018-08-10', 'BCP',   34, 10000.00, NULL),
  ('DEP-0031', 'PAGOS', '20294921312', '2018-08-17', 'BCP',   34,  5000.00, NULL),
  ('DEP-0032', 'PAGOS', '20294921312', '2018-08-24', 'BBVA',  35,  1500.00, NULL),
  ('DEP-0033', 'PAGOS', '20294921312', '2018-08-24', 'BBVA',  35, 10000.00, NULL),
  ('DEP-0038', 'PAGOS', '20294921312', '2018-10-01', 'BBVA',  35, 25000.00, NULL),
  ('DEP-0039', 'PAGOS', '20294921312', '2018-10-01', 'BBVA',  35,  5000.00, NULL),
  ('DEP-0048', 'PAGOS', '20294921312', '2019-01-04', 'BBVA',  47, 20000.00, NULL),
  ('DEP-0049', 'PAGOS', '20294921312', '2019-01-08', 'BBVA',  47, 20000.00, NULL),
  ('DEP-0054', 'PAGOS', '20294921312', '2019-02-07', 'BBVA',  47, 10000.00, NULL),
  ('DEP-0071', 'PAGOS', '20294921312', '2019-05-31', 'BBVA',  47, 10000.00, NULL),
  ('DEP-0072', 'PAGOS', '20294921312', '2019-05-31', 'BBVA',  47, 10000.00, NULL),
  ('DEP-0142', 'PAGOS', '20294921312', '2021-02-02', 'BBVA', 147, 37863.34, NULL),
  ('DEP-0145', 'PAGOS', '20294921312', '2021-04-12', 'BBVA', 150, 17863.34, NULL),
  ('DEP-0146', 'PAGOS', '20294921312', '2021-05-11', 'BBVA', 150, 20000.00, NULL),
  ('DEP-0051', 'PAGOS', '20574718326', '2019-01-21', 'BBVA',  58,  5192.00, NULL),
  ('DEP-0062', 'PAGOS', '20574718326', '2019-03-28', 'BBVA',  67,  5000.00, NULL),
  ('DEP-0065', 'PAGOS', '20574718326', '2019-04-11', 'BBVA',  67,  8000.00, NULL),
  ('DEP-0066', 'PAGOS', '20574718326', '2019-04-17', 'BBVA',  67,  2000.00, NULL),
  ('DEP-0069', 'PAGOS', '20574718326', '2019-05-21', 'BBVA',  67,  1800.00, NULL),
  ('DEP-0078', 'PAGOS', '20574718326', '2019-06-20', 'BCP',   77, 10000.00, NULL),
  ('DEP-0079', 'PAGOS', '20574718326', '2019-06-26', 'BBVA',  77,  3635.00, NULL),
  ('DEP-0080', 'PAGOS', '20574718326', '2019-06-27', 'BBVA',  77,  2264.00, NULL),
  ('DEP-0081', 'PAGOS', '20574718326', '2019-07-01', 'BBVA',  77, 10000.00, NULL),
  ('DEP-0082', 'PAGOS', '20574718326', '2019-07-13', 'BBVA',  77, 10000.00, NULL);

-- -------------------------------------------------------------------------------------
-- Base: saldo de las 324 facturas y depósitos vigentes
-- -------------------------------------------------------------------------------------
INSERT INTO tmp_v15b_factura
  (IdComprobante, Correlativo, Factura, FechaEmision, Moneda, IdCliente, Ruc, Cliente, IdProyecto, Total, NC,
   Anulada, Pagado, AjFaltante, AjExcedente, Cubierto, EstadoDet, Constancia, MontoDet, MontoDepositado,
   DepositadoPor, FechaDet, Porcentaje, Tolerancia)
SELECT cp.IdComprobante, cp.Correlativo, CONCAT(cp.Serie, '-', cp.Correlativo), cp.FechaEmision, cp.Moneda,
       k.IdContratante, k.NroDocumento, k.NombreEmpresa, cp.IdProyecto, cp.Total,
       (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
         WHERE x.IdComprobanteFactura = cp.IdComprobante),
       EXISTS (SELECT 1 FROM notacredito_referencia x
                 JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante),
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'FALTANTE'),
       (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
         WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'EXCEDENTE'),
       0, COALESCE(d.Estado, 'SIN_FILA'), d.NumeroConstancia, d.MontoDetraccion, d.MontoDepositado,
       d.DepositadoPor, d.FechaDetraccion, d.PorcentajeDetraccion,
       IF(cp.Moneda = 'USD', @tol_usd, @tol_pen)
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante;

UPDATE tmp_v15b_factura SET Cubierto = Pagado + AjFaltante - AjExcedente;

UPDATE tmp_v15b_factura
   SET Depositada = CASE WHEN EstadoDet IN ('SIN_FILA', 'NO_APLICA') THEN NULL
                         WHEN EstadoDet = 'REGISTRADA' THEN COALESCE(MontoDepositado, MontoDet)
                         ELSE MontoDet END;
UPDATE tmp_v15b_factura
   SET ACargo = CASE WHEN Anulada OR Depositada IS NULL THEN NULL
                     WHEN EstadoDet = 'REGISTRADA' AND DepositadoPor IS NOT NULL THEN DepositadoPor
                     WHEN Depositada <= 0 THEN NULL
                     WHEN 2 * Cubierto > 2 * (Total - NC) - Depositada THEN 'PROVEEDOR'
                     ELSE 'CLIENTE' END;
UPDATE tmp_v15b_factura
   SET Descontada = IF(ACargo = 'CLIENTE', Depositada, 0),
       Saldo = IF(Anulada, -Cubierto, Total - NC - IF(ACargo = 'CLIENTE', Depositada, 0) - Cubierto);
UPDATE tmp_v15b_factura
   SET Estado = CASE WHEN Anulada THEN 'ANULADA' WHEN Saldo = 0 THEN 'PAGADA' WHEN Saldo < 0 THEN 'SOBREPAGADA'
                     WHEN Pagado = 0 AND AjFaltante = 0 AND AjExcedente = 0 THEN 'SIN_PAGO' ELSE 'PARCIAL' END;

INSERT INTO tmp_v15b_deposito
  (IdDeposito, Banco, FechaAbono, Monto, Operacion, Canal, Voucher, Aplicado, Libre, Facturas, IdCliente, Ruc,
   Comparte, Observacion)
SELECT d.IdDepositoBancario, b.descripcion, d.FechaAbono, d.MontoTotalDepositado, d.NumeroOperacion, d.Canal,
       d.HipervinculoVoucher,
       COALESCE(SUM(p.MontoConsumidoDeposito), 0),
       d.MontoTotalDepositado - COALESCE(SUM(p.MontoConsumidoDeposito), 0),
       GROUP_CONCAT(CONCAT(c.Serie, '-', c.Correlativo, '=', p.MontoAplicado) ORDER BY c.Correlativo SEPARATOR ' '),
       MIN(k.IdContratante), MIN(k.NroDocumento),
       (SELECT GROUP_CONCAT(x.IdDepositoBancario ORDER BY x.IdDepositoBancario)
          FROM depositosbanco x
         WHERE x.HipervinculoVoucher = d.HipervinculoVoucher AND x.IdDepositoBancario <> d.IdDepositoBancario
           AND x.Estado = 'VIGENTE'),
       d.Observacion
FROM depositosbanco d
JOIN bancos b ON b.IdBanco = d.IdBanco
LEFT JOIN pagosfactura p ON p.IdDepositoBancario = d.IdDepositoBancario
LEFT JOIN comprobantespago c ON c.IdComprobante = p.IdComprobante
LEFT JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE d.Estado = 'VIGENTE'
GROUP BY d.IdDepositoBancario;

INSERT INTO tmp_v15b_pago (IdPago, IdDeposito, IdComprobante, Aplicado)
SELECT p.IdPagoFactura, p.IdDepositoBancario, p.IdComprobante, p.MontoAplicado
FROM pagosfactura p
JOIN tmp_v15b_factura f ON f.IdComprobante = p.IdComprobante
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo;

-- EECC por banco y mes: los enlaces de voucher distintos de ese mes (un EECC por mes).
INSERT INTO tmp_v15b_eecc (Banco, Mes, Enlaces, Depositos)
SELECT Banco, DATE_FORMAT(FechaAbono, '%Y-%m-01'),
       GROUP_CONCAT(DISTINCT Voucher ORDER BY Voucher SEPARATOR ' '),
       GROUP_CONCAT(IdDeposito ORDER BY IdDeposito)
FROM tmp_v15b_deposito
WHERE Voucher IS NOT NULL
GROUP BY Banco, DATE_FORMAT(FechaAbono, '%Y-%m-01');

-- Meses por revisar (sección 3): del mes de emisión a 3 meses después, y el de la detracción.
INSERT IGNORE INTO tmp_v15b_mes (Ruc, Correlativo, Mes)
SELECT f.Ruc, f.Correlativo, DATE_FORMAT(f.FechaEmision, '%Y-%m-01') + INTERVAL n.n MONTH
FROM tmp_v15b_factura f
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo AND c.Grupo = '3 EECC'
JOIN (SELECT 0 n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3) n;
INSERT IGNORE INTO tmp_v15b_mes (Ruc, Correlativo, Mes)
SELECT f.Ruc, f.Correlativo, DATE_FORMAT(f.FechaDet, '%Y-%m-01')
FROM tmp_v15b_factura f
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo AND c.Grupo = '3 EECC'
WHERE f.FechaDet IS NOT NULL;

-- =====================================================================================
-- 0. Control: la 040 aplicada y las cifras de ESTADO_ACTUAL.md
-- =====================================================================================
-- (MySQL no puede abrir dos veces una tabla temporal en la misma consulta: ERROR 1137.)
SELECT COUNT(*), SUM(Saldo),
       SUM(Saldo > 0 AND Saldo <= Tolerancia), SUM(IF(Saldo > 0 AND Saldo <= Tolerancia, Saldo, 0)),
       SUM(Saldo < 0 AND -Saldo <= Tolerancia), SUM(IF(Saldo < 0 AND -Saldo <= Tolerancia, Saldo, 0))
  INTO @c_fact, @c_saldo, @c_tolp, @c_tolp_m, @c_toln, @c_toln_m
FROM tmp_v15b_factura;
SELECT COUNT(*), SUM(Monto), GROUP_CONCAT(IF(Libre <> 0, CONCAT('#', IdDeposito, '=', Libre), NULL))
  INTO @c_dep, @c_dep_m, @c_libre
FROM tmp_v15b_deposito;

SELECT '0.1 control' AS Seccion, @v15b_040 AS Migracion040Aplicada, @c_fact AS Facturas_324,
       @c_saldo AS SumaSaldos_74454_76, @c_tolp AS TolPositivas_43, @c_tolp_m AS TolPositivas_20_80,
       @c_toln AS TolNegativas_25, @c_toln_m AS TolNegativas_m5_38, @c_dep AS Depositos_284,
       @c_dep_m AS MontoDepositos_3170525_06, @c_libre AS SinAplicar;

-- =====================================================================================
-- 1. SIGT (cliente 22, RUC 20294921312) — cuadre contra la Liquidación N° 001
-- =====================================================================================

-- 1.1 Comprobantes del cliente (facturas y NC) con su PDF.
SELECT '1.1 SIGT comprobantes' AS Seccion, t.CodigoSunat AS Tipo, CONCAT(cp.Serie, '-', cp.Correlativo) AS Comprobante,
       cp.FechaEmision, cp.ValorVenta, cp.IGV, cp.Total,
       (SELECT GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, '=', r.MontoAfectado))
          FROM notacredito_referencia r JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante) AS AnulaA,
       cp.IdContratoProyecto AS Contrato, cp.HipervinculoComprobante AS PDF
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE k.NroDocumento = '20294921312'
ORDER BY t.CodigoSunat, cp.Correlativo;

-- 1.2 Facturas: cobranza, detracción y saldo actual de la API.
SELECT '1.2 SIGT facturas' AS Seccion, f.Factura, f.FechaEmision, f.Total, f.NC, f.Pagado AS Depositos,
       f.AjFaltante AS AjusteLiquidacion, f.EstadoDet, f.Constancia, f.FechaDet, f.Porcentaje, f.MontoDet,
       f.MontoDepositado, s.Importe AS ImporteConstancia, f.MontoDepositado - s.Importe AS DifConstancia,
       f.DepositadoPor, f.ACargo AS ACargoSegunAPI, f.Descontada, f.Saldo, f.Estado,
       d.HipervinculoDetraccion AS LinkConstancia, d.Observacion AS ObsDetraccion
FROM tmp_v15b_factura f
LEFT JOIN tmp_v15b_spot s ON s.Correlativo = f.Correlativo
LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
WHERE f.Ruc = '20294921312'
ORDER BY f.Correlativo;

-- 1.3 Ajuste de saldo actual (H-25: sin fecha, documento ni aprobador).
SELECT '1.3 SIGT ajuste' AS Seccion, a.IdRegularizacion, CONCAT(c.Serie, '-', c.Correlativo) AS Factura,
       a.TipoRegularizacion, a.Naturaleza, a.MontoRegularizado, a.FechaRegularizacion, a.HipervinculoDocumento,
       a.Estado, a.SolicitadoPor, a.ResueltoPor, a.Observacion
FROM regularizacionesfactura a
JOIN comprobantespago c ON c.IdComprobante = a.IdComprobante
JOIN contratantes k ON k.IdContratante = c.IdContratante
WHERE k.NroDocumento = '20294921312';

-- 1.4 Todos sus depósitos (los aplicados a sus facturas y el 329 sin aplicar), con voucher.
SELECT '1.4 SIGT depositos' AS Seccion, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, d.Operacion, d.Facturas AS AplicadoA,
       d.Libre, d.Voucher, d.Comparte AS MismoVoucherQue, d.Observacion
FROM tmp_v15b_deposito d
WHERE d.Ruc = '20294921312' OR d.IdDeposito = 329
ORDER BY d.FechaAbono, d.IdDeposito;

-- 1.5 Cruce con la hoja PAGOS del Excel: abono por abono (fecha y monto).
SELECT '1.5 SIGT Excel vs base' AS Seccion, e.IdExcel, e.Fecha, e.Banco, CONCAT('E001-', e.Correlativo) AS FacturaExcel,
       e.Monto,
       (SELECT GROUP_CONCAT(CONCAT('#', d.IdDeposito, ' ', d.Banco, ' ', d.FechaAbono, ' ', d.Monto, ' → ',
                                   COALESCE(d.Facturas, 'sin aplicar')) SEPARATOR ' | ')
          FROM tmp_v15b_deposito d
         WHERE d.Monto = e.Monto AND ABS(DATEDIFF(d.FechaAbono, e.Fecha)) <= 3
           AND (d.Ruc = e.Ruc OR d.Ruc IS NULL)) AS EnLaBase
FROM tmp_v15b_excel e
WHERE e.Ruc = '20294921312' AND e.Fuente = 'PAGOS'
ORDER BY e.Fecha, e.IdExcel;

SELECT '1.5b SIGT base sin par en Excel' AS Seccion, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, d.Facturas, d.Libre
FROM tmp_v15b_deposito d
WHERE (d.Ruc = '20294921312' OR d.IdDeposito = 329)
  AND NOT EXISTS (SELECT 1 FROM tmp_v15b_excel e
                   WHERE e.Ruc = '20294921312' AND e.Fuente = 'PAGOS' AND e.Monto = d.Monto
                     AND ABS(DATEDIFF(d.FechaAbono, e.Fecha)) <= 3)
ORDER BY d.FechaAbono;

-- 1.6 Cuadre global del contrato (Liquidación N° 001 del 30/11/2020).
--     Liquidación: monto con IGV S/ 358,731.35; pagos a cuenta (incl. las 4 detracciones de
--     2018-19) S/ 272,678.31; 358,731.35 − 272,678.31 = 86,053.04 = E001-147 + E001-150.
--     Antes de la liquidación se facturó E001-34 + 35 + 47 + 48 = S/ 272,119.40.
--     Los depósitos se cuentan por su monto total (el 329 incluye sus S/ 3,240.00 libres).
SELECT SUM(Total - NC), SUM(IF(FechaEmision <= '2020-11-30', Total - NC, 0)), SUM(Saldo), SUM(AjFaltante - AjExcedente)
  INTO @s_neto, @s_neto_liq, @s_saldo, @s_ajuste
FROM tmp_v15b_factura WHERE Ruc = '20294921312';
SELECT SUM(IF(Ruc = '20294921312', Monto, 0)),
       SUM(IF(Ruc = '20294921312' AND FechaAbono <= '2020-11-30', Monto, 0)),
       SUM(IF(IdDeposito = 329, Libre, 0))
  INTO @s_dep, @s_dep_liq, @s_libre
FROM tmp_v15b_deposito;
SELECT SUM(Importe), SUM(IF(Fecha <= '2020-11-30', Importe, 0)) INTO @s_spot, @s_spot_liq FROM tmp_v15b_spot;

SELECT '1.6 SIGT cuadre' AS Seccion, 358731.35 AS LiquidacionMonto, @s_neto AS FacturadoNeto,
       358731.35 - @s_neto AS PorFacturar_558_91, @s_neto_liq AS FacturadoHastaLiquidacion,
       @s_dep_liq AS DepositosHastaLiquidacion, @s_libre AS DeEllosLibre329, @s_spot_liq AS Detracciones2018_19,
       @s_dep_liq + @s_spot_liq AS CobradoHastaLiquidacion,
       @s_neto_liq - (@s_dep_liq + @s_spot_liq) AS FaltaFrenteAFacturado,
       272678.31 AS PagosSegunLiquidacion,
       272678.31 - (@s_dep_liq + @s_spot_liq) AS FaltaFrenteALiquidacion,
       272678.31 - @s_neto_liq AS LiquidacionMenosFacturado,
       @s_dep AS DepositosTotal, @s_spot AS DetraccionesTotal, @s_ajuste AS AjusteActual,
       @s_neto - (@s_dep + @s_spot) AS FaltaTotalSinAjuste, @s_saldo AS SaldoClienteAPI;

-- 1.7 Cuadre por factura: neto esperado (total − NC − constancia) frente a lo depositado.
SELECT '1.7 SIGT por factura' AS Seccion, f.Factura, f.Total - f.NC AS TotalNeto, s.Importe AS Constancia,
       f.Total - f.NC - COALESCE(s.Importe, 0) AS NetoEsperado, f.Pagado AS Depositado,
       f.Total - f.NC - COALESCE(s.Importe, 0) - f.Pagado AS DiferenciaSinAjuste, f.AjFaltante AS Ajuste,
       f.Total - f.NC - COALESCE(s.Importe, 0) - f.Pagado - f.AjFaltante AS SaldoLimpio_ClienteDeposito
FROM tmp_v15b_factura f
LEFT JOIN tmp_v15b_spot s ON s.Correlativo = f.Correlativo
WHERE f.Ruc = '20294921312' AND NOT f.Anulada
ORDER BY f.Correlativo;

-- =====================================================================================
-- 2. CARE (cliente 58, RUC 20574718326)
-- =====================================================================================
SELECT '2.1 CARE comprobantes' AS Seccion, t.CodigoSunat AS Tipo, CONCAT(cp.Serie, '-', cp.Correlativo) AS Comprobante,
       cp.FechaEmision, cp.Total, cp.IdProyecto,
       (SELECT GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, '=', r.MontoAfectado))
          FROM notacredito_referencia r JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante) AS AnulaA,
       cp.CondicionPago, cp.Observacion, cp.HipervinculoComprobante AS PDF
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE k.NroDocumento = '20574718326'
ORDER BY t.CodigoSunat, cp.Correlativo;

SELECT '2.2 CARE facturas' AS Seccion, f.Factura, f.FechaEmision, f.Total, f.NC, f.Pagado, f.EstadoDet, f.Constancia,
       f.FechaDet, f.MontoDet, f.MontoDepositado, f.DepositadoPor, f.ACargo AS ACargoSegunAPI, f.Saldo, f.Estado,
       f.Total - f.NC - COALESCE(f.MontoDet, 0) AS NetoEsperado, d.HipervinculoDetraccion AS LinkConstancia,
       d.Observacion AS ObsDetraccion
FROM tmp_v15b_factura f
LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
WHERE f.Ruc = '20574718326'
ORDER BY f.Correlativo;

SELECT '2.3 CARE depositos' AS Seccion, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, d.Operacion, d.Canal,
       d.Facturas AS AplicadoA, d.Libre, d.Voucher, d.Comparte AS MismoVoucherQue, d.Observacion
FROM tmp_v15b_deposito d
WHERE d.Ruc = '20574718326' OR d.IdDeposito IN (292, 311, 316, 318, 319)
ORDER BY d.FechaAbono, d.IdDeposito;

SELECT '2.4 CARE Excel vs base' AS Seccion, e.IdExcel, e.Fecha, e.Banco, CONCAT('E001-', e.Correlativo) AS FacturaExcel,
       e.Monto,
       (SELECT GROUP_CONCAT(CONCAT('#', d.IdDeposito, ' ', d.Banco, ' ', d.FechaAbono, ' → ', COALESCE(d.Facturas, 'sin aplicar'))
                            SEPARATOR ' | ')
          FROM tmp_v15b_deposito d
         WHERE d.Monto = e.Monto AND ABS(DATEDIFF(d.FechaAbono, e.Fecha)) <= 3
           AND (d.Ruc = e.Ruc OR d.Ruc IS NULL)) AS EnLaBase
FROM tmp_v15b_excel e
WHERE e.Ruc = '20574718326' AND e.Fuente = 'PAGOS'
ORDER BY e.Fecha;

-- 2.5 EECC de junio y julio de 2019 ya enlazados en la base (para abrir en Drive).
SELECT '2.5 EECC jun-jul 2019' AS Seccion, e.Banco, e.Mes, e.Depositos, e.Enlaces
FROM tmp_v15b_eecc e
WHERE e.Mes BETWEEN '2019-03-01' AND '2019-07-01'
ORDER BY e.Mes, e.Banco;

-- =====================================================================================
-- 3. Facturas sin pago o con saldo por rastrear en los EECC de Drive
-- =====================================================================================
SELECT '3.1 facturas' AS Seccion, f.Factura, f.Cliente, f.FechaEmision, cp.CondicionPago,
       (SELECT GROUP_CONCAT(CONCAT(q.NumeroCuota, ': ', q.FechaVencimiento, ' ', q.Monto) SEPARATOR ' | ')
          FROM comprobante_cuota q WHERE q.IdComprobante = f.IdComprobante) AS Cuotas,
       f.Total, f.NC, f.EstadoDet, f.MontoDet, f.FechaDet, f.Constancia, f.DepositadoPor, f.ACargo,
       f.Pagado, f.Saldo, f.Estado, c.Nota,
       cp.Observacion, cp.HipervinculoComprobante AS PDF, d.HipervinculoDetraccion AS LinkConstancia
FROM tmp_v15b_factura f
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo AND c.Grupo = '3 EECC'
JOIN comprobantespago cp ON cp.IdComprobante = f.IdComprobante
LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
ORDER BY f.FechaEmision;

SELECT '3.2 depositos actuales' AS Seccion, f.Factura, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, p.Aplicado,
       d.Facturas AS DepositoAplicadoA, d.Operacion, d.Voucher
FROM tmp_v15b_factura f
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo AND c.Grupo = '3 EECC'
JOIN tmp_v15b_pago p ON p.IdComprobante = f.IdComprobante
JOIN tmp_v15b_deposito d ON d.IdDeposito = p.IdDeposito
ORDER BY f.FechaEmision, d.FechaAbono;

-- 3.3 Las demás facturas del mismo cliente (para ver si un abono quedó en otra factura).
SELECT '3.3 resto del cliente' AS Seccion, f.Cliente, f.Factura, f.FechaEmision, f.Total, f.NC, f.Pagado, f.Saldo, f.Estado
FROM tmp_v15b_factura f
WHERE f.Ruc IN (SELECT Ruc FROM tmp_v15b_caso WHERE Grupo = '3 EECC') AND f.Saldo <> 0
ORDER BY f.Cliente, f.Correlativo;

-- 3.4 Meses de EECC por buscar en Drive (BCP y BBVA) y el EECC del mes ya enlazado en la base.
SELECT '3.4 meses EECC' AS Seccion, CONCAT('E001-', m.Correlativo) AS Factura, DATE_FORMAT(m.Mes, '%Y-%m') AS Mes,
       e.Banco, e.Depositos AS DepositosDelMes, e.Enlaces AS EECC_enlazado
FROM tmp_v15b_mes m
LEFT JOIN tmp_v15b_eecc e ON e.Mes = m.Mes
ORDER BY m.Correlativo, m.Mes, e.Banco;

-- 3.5 Lo que dice el Excel original (hoja RESUMEN) frente a la base: abonos que la base no
--     tiene (PUENTES PIURA 10,000 del 20/03/2020), céntimos (13,525.12) y abonos «YCA».
SELECT '3.5 Excel original vs base' AS Seccion, e.IdExcel, CONCAT('E001-', e.Correlativo) AS Factura, e.Fecha, e.Banco,
       e.Monto, e.Nota,
       (SELECT GROUP_CONCAT(CONCAT('#', d.IdDeposito, ' ', d.Banco, ' ', d.FechaAbono, ' ', d.Monto, ' → ',
                                   COALESCE(d.Facturas, 'sin aplicar')) SEPARATOR ' | ')
          FROM tmp_v15b_deposito d
         WHERE e.Monto > 0 AND d.Ruc = e.Ruc AND ABS(d.Monto - e.Monto) < 1
           AND (e.Fecha IS NULL OR ABS(DATEDIFF(d.FechaAbono, e.Fecha)) <= 5)) AS EnLaBase
FROM tmp_v15b_excel e
WHERE e.Fuente = 'RESUMEN'
ORDER BY e.Correlativo, e.Fecha;

-- =====================================================================================
-- 4. Casos menores y ajustes pendientes del 15B
-- =====================================================================================

-- 4.1 CESEL depósito 262 (S/ 0.60 sin aplicar) y sus facturas.
SELECT '4.1 CESEL #262' AS Seccion, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, d.Aplicado, d.Libre, d.Facturas,
       d.Operacion, d.Voucher, d.Comparte, d.Observacion
FROM tmp_v15b_deposito d
WHERE d.IdDeposito = 262 OR d.Ruc = '20101064191' AND d.FechaAbono BETWEEN '2025-03-01' AND '2025-08-31';

SELECT '4.2 CESEL facturas' AS Seccion, f.Factura, f.FechaEmision, f.Total, f.NC, f.EstadoDet, f.MontoDet,
       f.MontoDepositado, f.Constancia, f.FechaDet, f.DepositadoPor, f.Pagado,
       f.Total - f.NC - COALESCE(f.MontoDepositado, f.MontoDet, 0) AS NetoEsperado, f.Saldo, f.Estado,
       (SELECT GROUP_CONCAT(CONCAT('#', p.IdDeposito, '=', p.Aplicado)) FROM tmp_v15b_pago p
         WHERE p.IdComprobante = f.IdComprobante) AS Pagos
FROM tmp_v15b_factura f
WHERE f.Ruc = '20101064191' AND (f.Correlativo BETWEEN 277 AND 283 OR f.Correlativo = 144)
ORDER BY f.Correlativo;

-- 4.3 EPCM-GEOCONSULT: E001-76, E001-83 y la NC E001-14.
SELECT '4.3 EPCM comprobantes' AS Seccion, t.CodigoSunat AS Tipo, CONCAT(cp.Serie, '-', cp.Correlativo) AS Comprobante,
       cp.FechaEmision, cp.ValorVenta, cp.IGV, cp.Total,
       (SELECT GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, '=', r.MontoAfectado))
          FROM notacredito_referencia r JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante) AS AfectaA,
       (SELECT CONCAT(n.CodigoTipoNota, ' ', n.TipoAfectacion, ' ', n.Motivo) FROM notascredito n
         WHERE n.IdComprobanteNC = cp.IdComprobante) AS Nota,
       cp.Observacion, cp.HipervinculoComprobante AS PDF
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante
JOIN contratantes k ON k.IdContratante = cp.IdContratante
WHERE k.NroDocumento = '20602039448'
  AND (t.CodigoSunat = '01' AND cp.Correlativo IN (76, 83) OR t.CodigoSunat = '07' AND cp.Correlativo = 14);

SELECT '4.4 EPCM detraccion' AS Seccion, f.Factura, f.Total, f.NC, f.Total - f.NC AS TotalNeto, f.EstadoDet, f.Porcentaje,
       f.MontoDet, ROUND((f.Total - f.NC) * 0.12, 0) AS Det12SobreNeto, f.Constancia, f.FechaDet, f.DepositadoPor,
       f.ACargo, f.Pagado, f.Saldo, f.Estado, d.Observacion AS ObsDetraccion,
       (SELECT GROUP_CONCAT(CONCAT('#', p.IdDeposito, '=', p.Aplicado)) FROM tmp_v15b_pago p
         WHERE p.IdComprobante = f.IdComprobante) AS Pagos
FROM tmp_v15b_factura f
LEFT JOIN detracciones d ON d.IdComprobante = f.IdComprobante
WHERE f.Ruc = '20602039448' AND f.Correlativo IN (76, 83);

SELECT '4.4b EPCM operacion' AS Seccion,
       SUM(f.Total - f.NC) AS TotalOperacion_25000_mas_83,
       SUM(f.Pagado) AS Depositado,
       SUM(f.Total - f.NC) - SUM(f.Pagado) AS DetraccionImplicita,
       ROUND(25000 * 0.12, 0) AS Det12_25000,
       SUM(f.Saldo) AS SaldoActual
FROM tmp_v15b_factura f
WHERE f.Ruc = '20602039448' AND f.Correlativo IN (76, 83);

-- 4.5 LIZANA: NC E001-66, -67 y -72 y sus facturas (NC E001-67 485.99 vs PDF 486.00).
SELECT '4.5 LIZANA NC' AS Seccion, CONCAT(cp.Serie, '-', cp.Correlativo) AS NC, cp.FechaEmision, cp.ValorVenta, cp.IGV,
       cp.Total, n.CodigoTipoNota, n.TipoAfectacion, n.Motivo,
       (SELECT GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, '=', r.MontoAfectado))
          FROM notacredito_referencia r JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante) AS AfectaA,
       cp.HipervinculoComprobante AS PDF
FROM comprobantespago cp
JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '07'
JOIN contratantes k ON k.IdContratante = cp.IdContratante AND k.NroDocumento = '10105011399'
LEFT JOIN notascredito n ON n.IdComprobanteNC = cp.IdComprobante
ORDER BY cp.Correlativo;

SELECT '4.6 casos menores' AS Seccion, c.Nota, f.Factura, f.Cliente, f.FechaEmision, cp.ValorVenta, cp.IGV, f.Total, f.NC,
       f.EstadoDet, f.MontoDet, f.MontoDepositado, f.Constancia, f.FechaDet, f.DepositadoPor, f.ACargo, f.Pagado,
       f.Saldo, f.Estado,
       (SELECT GROUP_CONCAT(CONCAT('#', p.IdDeposito, ' ', d.FechaAbono, ' ', d.Banco, ' ', p.Aplicado, '/', d.Monto)
                            SEPARATOR ' | ')
          FROM tmp_v15b_pago p JOIN tmp_v15b_deposito d ON d.IdDeposito = p.IdDeposito
         WHERE p.IdComprobante = f.IdComprobante) AS Pagos,
       cp.HipervinculoComprobante AS PDF
FROM tmp_v15b_factura f
JOIN tmp_v15b_caso c ON c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo AND c.Grupo = '4 menor'
JOIN comprobantespago cp ON cp.IdComprobante = f.IdComprobante
WHERE f.Ruc IN ('10105011399', '20521694450', '20570763564', '20506559201')
ORDER BY f.Ruc, f.Correlativo;

-- =====================================================================================
-- 5. Escenarios (solo tablas temporales): qué saldo quedaría con cada decisión
--    Cada escenario toca facturas distintas, así que se simulan todos a la vez.
--    D = SIGT limpio: detracciones del cliente por el importe de su constancia; los excesos
--        de E001-34 (5,136.72) y E001-48 (12,000.00) y los 3,240.00 libres del 329 pasan a
--        E001-35; se anula el ajuste LIQUIDACION (21,636.27). Lo que queda es lo que falta.
--    B = EPCM: detracción de E001-76 en 3,000 (12 % de 25,000) a cargo del cliente.
--    C = céntimos frente al PDF: E001-320 15,000.00 y NC E001-67 486.00 (afecta E001-253).
--    E = PUENTES PIURA: el abono de 10,000.00 del 20/03/2020 (BBVA, Excel original) y los
--        0.12 truncados del depósito 196 (13,525.12).
--    Y = abonos «YCA» del Excel original (fuera de banco): decisión de Gerencia.
--    G = CARE: detracción de E001-77 depositada por el cliente (voucher BN S/ 3,600).
-- =====================================================================================
INSERT INTO tmp_v15b_escenario
  (Correlativo, Ruc, Escenario, DeltaTotal, DeltaNC, DeltaPagado, DeltaAjuste, DepositadoPor, MontoDepositado, MontoDet, Nota)
VALUES
  ( 34, '20294921312', 'D', 0, 0,  -5136.72,         0, 'CLIENTE',  4304.78, NULL, 'Constancia 4,304.78; exceso 5,136.72 a E001-35'),
  ( 35, '20294921312', 'D', 0, 0,  20376.72, -21636.27, 'CLIENTE',  8609.55, NULL, 'Constancia 8,609.55; recibe 5,136.72 + 12,000 + 3,240 (329); sin ajuste LIQUIDACION'),
  ( 47, '20294921312', 'D', 0, 0,         0,         0, 'CLIENTE',  7740.00, NULL, 'Constancia 7,740.00'),
  ( 48, '20294921312', 'D', 0, 0, -12000.00,         0, 'CLIENTE', 12000.00, NULL, 'Constancia 12,000.00; exceso 12,000 (depósito 281) a E001-35'),
  ( 76, '20602039448', 'B', 0, 0,         0,         0, 'CLIENTE',     NULL, 3000.00, 'Detracción 12 % de 25,000 (neto tras NC E001-14)'),
  (320, '20521694450', 'C', -0.01, 0,     0,         0, NULL,          NULL, NULL, 'Total 15,000.01 → 15,000.00 según PDF'),
  (253, '10105011399', 'C', 0, 0.01,      0,         0, NULL,          NULL, NULL, 'NC E001-67 485.99 → 486.00 según PDF'),
  (116, '20605135537', 'E', 0, 0,  10000.12,         0, NULL,          NULL, NULL, 'Abono 10,000.00 del 20/03/2020 + 0.12 del depósito 196'),
  (262, '20611950161', 'Y', 0, 0,    300.00,         0, NULL,          NULL, NULL, 'YCA 200.00 (02/11/2024) + 100.00 (15/11/2024)'),
  (269, '20570763564', 'Y', 0, 0,    250.00,         0, NULL,          NULL, NULL, 'YCA 250.00 sin fecha'),
  (300, '20521694450', 'Y', 0, 0,   2000.00,         0, NULL,          NULL, NULL, 'YCA 2,000.00 (24/10/2025)'),
  ( 77, '20574718326', 'G', 0, 0,         0,         0, 'CLIENTE',     NULL, NULL, 'Voucher BN del cliente por S/ 3,600 (constancia 181970802606157)');

INSERT INTO tmp_v15b_simulada SELECT * FROM tmp_v15b_factura;
UPDATE tmp_v15b_simulada s
JOIN tmp_v15b_escenario e ON e.Correlativo = s.Correlativo AND e.Ruc = s.Ruc
   SET s.Pagado = s.Pagado + e.DeltaPagado,
       s.Cubierto = s.Cubierto + e.DeltaPagado + e.DeltaAjuste,
       s.Total = s.Total + e.DeltaTotal,
       s.NC = s.NC + e.DeltaNC,
       s.DepositadoPor = COALESCE(e.DepositadoPor, s.DepositadoPor),
       s.MontoDepositado = COALESCE(e.MontoDepositado, s.MontoDepositado),
       s.MontoDet = COALESCE(e.MontoDet, s.MontoDet);
UPDATE tmp_v15b_simulada
   SET Depositada = CASE WHEN EstadoDet IN ('SIN_FILA', 'NO_APLICA') THEN NULL
                         WHEN EstadoDet = 'REGISTRADA' THEN COALESCE(MontoDepositado, MontoDet)
                         ELSE MontoDet END;
UPDATE tmp_v15b_simulada s
LEFT JOIN tmp_v15b_escenario e ON e.Correlativo = s.Correlativo AND e.Ruc = s.Ruc
   SET s.ACargo = CASE WHEN s.Anulada OR s.Depositada IS NULL THEN NULL
                       WHEN e.DepositadoPor IS NOT NULL THEN e.DepositadoPor
                       WHEN s.EstadoDet = 'REGISTRADA' AND s.DepositadoPor IS NOT NULL THEN s.DepositadoPor
                       WHEN s.Depositada <= 0 THEN NULL
                       WHEN 2 * s.Cubierto > 2 * (s.Total - s.NC) - s.Depositada THEN 'PROVEEDOR'
                       ELSE 'CLIENTE' END;
UPDATE tmp_v15b_simulada
   SET Descontada = IF(ACargo = 'CLIENTE', Depositada, 0),
       Saldo = IF(Anulada, -Cubierto, Total - NC - IF(ACargo = 'CLIENTE', Depositada, 0) - Cubierto);

SELECT '5.1 escenarios' AS Seccion, e.Escenario, f.Factura, f.Cliente, e.Nota, f.ACargo AS ACargoHoy, f.Descontada AS DetHoy,
       f.Saldo AS SaldoHoy, s.ACargo AS ACargoEscenario, s.Descontada AS DetEscenario, s.Saldo AS SaldoEscenario,
       s.Saldo - f.Saldo AS Cambio
FROM tmp_v15b_escenario e
JOIN tmp_v15b_factura f ON f.Correlativo = e.Correlativo AND f.Ruc = e.Ruc
JOIN tmp_v15b_simulada s ON s.IdComprobante = f.IdComprobante
ORDER BY e.Escenario, f.Correlativo;

-- 5.2 Saldo del cliente hoy y con solo ese escenario (un cliente puede estar en dos).
INSERT INTO tmp_v15b_cliente (Ruc, Cliente, Saldo)
SELECT Ruc, MIN(Cliente), SUM(Saldo) FROM tmp_v15b_factura GROUP BY Ruc;

SELECT '5.2 escenarios por cliente' AS Seccion, e.Escenario, c.Cliente, c.Saldo AS SaldoClienteHoy,
       SUM(s.Saldo - f.Saldo) AS CambioDelEscenario, c.Saldo + SUM(s.Saldo - f.Saldo) AS SaldoClienteEscenario
FROM tmp_v15b_escenario e
JOIN tmp_v15b_factura f ON f.Correlativo = e.Correlativo AND f.Ruc = e.Ruc
JOIN tmp_v15b_simulada s ON s.IdComprobante = f.IdComprobante
JOIN tmp_v15b_cliente c ON c.Ruc = e.Ruc
GROUP BY e.Escenario, c.Ruc, c.Cliente, c.Saldo
ORDER BY e.Escenario, c.Cliente;

-- =====================================================================================
-- 6. Lo que no está en la lista del 15B (revisión de olvidos)
-- =====================================================================================

-- 6.1 Facturas fuera de la tolerancia que no están en la lista.
SELECT '6.1 fuera de tolerancia no listadas' AS Seccion, f.Factura, f.Cliente, f.FechaEmision, f.Total, f.NC, f.Pagado,
       f.EstadoDet, f.ACargo, f.Saldo, f.Estado
FROM tmp_v15b_factura f
WHERE ABS(f.Saldo) > f.Tolerancia
  AND NOT EXISTS (SELECT 1 FROM tmp_v15b_caso c WHERE c.Ruc = f.Ruc AND c.Correlativo = f.Correlativo)
ORDER BY f.Saldo DESC;

-- 6.2 Detracciones por depositar (NO_UBICADA / PENDIENTE): esperan el extracto histórico del BN.
SELECT '6.2 detracciones por depositar' AS Seccion, f.Factura, f.Cliente, f.FechaEmision, f.EstadoDet, f.MontoDet,
       f.ACargo, f.Saldo, f.Estado
FROM tmp_v15b_factura f
WHERE f.EstadoDet IN ('NO_UBICADA', 'PENDIENTE')
ORDER BY f.FechaEmision;

-- 6.3 Depósitos sin voucher (por monto) y los que comparten EECC con otro cliente.
SELECT '6.3 depositos sin voucher' AS Seccion, d.IdDeposito, d.FechaAbono, d.Banco, d.Monto, d.Facturas,
       k.NombreEmpresa AS Cliente
FROM tmp_v15b_deposito d
LEFT JOIN contratantes k ON k.IdContratante = d.IdCliente
WHERE d.Voucher IS NULL
ORDER BY d.Monto DESC;

-- 6.4 Otros pendientes de datos: H-25 (ajuste sin sustento), NC 13 sin cuotas (H-04),
--     facturas sin condición de pago desde 2021-09-01, E001-15 (H-01) y casos del Excel.
SELECT '6.4 otros' AS Seccion, 'NC tipo 13' AS Caso, CONCAT(cp.Serie, '-', cp.Correlativo) AS Comprobante, k.NombreEmpresa,
       cp.FechaEmision, cp.Total,
       (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = cp.IdComprobante) AS CuotasPropias,
       (SELECT GROUP_CONCAT(CONCAT(f.Serie, '-', f.Correlativo, ' ', COALESCE(f.CondicionPago, 'sin condición')))
          FROM notacredito_referencia r JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
         WHERE r.IdComprobanteNC = cp.IdComprobante) AS Factura
FROM comprobantespago cp
JOIN notascredito n ON n.IdComprobanteNC = cp.IdComprobante AND n.CodigoTipoNota = '13'
JOIN contratantes k ON k.IdContratante = cp.IdContratante
ORDER BY cp.Correlativo;

SELECT '6.5 sin condicion de pago' AS Seccion, f.Factura, f.Cliente, f.FechaEmision, f.Total, f.Estado
FROM tmp_v15b_factura f JOIN comprobantespago cp ON cp.IdComprobante = f.IdComprobante
WHERE cp.CondicionPago IS NULL AND f.FechaEmision >= '2021-09-01';

-- 6.6 Casos de la hoja REVISIÓN de «GM GESTION VENTAS.xlsx» que no están en la lista del 15B.
SELECT '6.6 Excel REVISION' AS Seccion, f.Factura, f.Cliente, f.FechaEmision, f.Total, f.NC, f.Pagado, f.EstadoDet,
       f.MontoDet, f.Constancia, f.DepositadoPor, f.ACargo, f.Saldo, f.Estado
FROM tmp_v15b_factura f
WHERE f.Correlativo IN (15, 17, 21, 68, 98, 109, 138, 140, 252, 253, 267)
ORDER BY f.Correlativo;

-- =====================================================================================
-- 7. Resumen: saldo de cada caso del lote 15B
-- =====================================================================================
SELECT '7.1 resumen' AS Seccion, c.Grupo, f.Factura, f.Cliente, f.Saldo, f.Estado, c.Nota
FROM tmp_v15b_caso c
JOIN tmp_v15b_factura f ON f.Ruc = c.Ruc AND f.Correlativo = c.Correlativo
WHERE f.Saldo <> 0 OR c.Grupo IN ('1 SIGT', '2 CARE')
ORDER BY c.Grupo, f.Correlativo;

COMMIT;
SET SESSION TRANSACTION READ WRITE;

DROP TEMPORARY TABLE IF EXISTS tmp_v15b_factura, tmp_v15b_simulada, tmp_v15b_deposito, tmp_v15b_caso,
  tmp_v15b_pago, tmp_v15b_spot, tmp_v15b_excel, tmp_v15b_mes, tmp_v15b_eecc, tmp_v15b_escenario, tmp_v15b_cliente;
