-- =============================================================================
-- 039_lote14_detracciones.sql
--
-- Objetivo : lote 14, las detracciones, con las constancias SPOT que Eleazar verificó en
--            Drive el 2026-12-19. Diagnóstico previo: docs/db/verificacion_lote14.sql (solo
--            lectura).
--   1. H-36: 4 detracciones pasan a «no aplica». E001-99 (S/ 59.00) y E001-285 (S/ 590.00,
--      cuyo PDF no trae la leyenda SPOT) no superan S/ 700; E001-93 y E001-241 están anuladas.
--      Se borran su monto, porcentaje y código y, en E001-99, la constancia 306342986 y su
--      fecha (02/06/2026), que eran de una compra de GM (lo anota su observación). H-03: E001-99
--      pasa a operación no sujeta (0101), como E001-285 en la 037.
--   2. H-02: los 19 cursos anulados de 2020-2021 (de hasta S/ 700) sin fila de detracción
--      reciben la suya, «no aplica», como las demás facturas anuladas.
--   3. H-21: quién depositó la detracción en 137 de las 141 registradas incompletas, según su
--      constancia: el cliente en 124 y GM (autodetracción) en 13 (ZANELLI y PUENTES PIURA con
--      el usuario SOL GALENEWA; GESTOP con constancias presenciales del BN). Es el mismo que la
--      API ya deducía de lo pagado: ningún saldo cambia por esto. Y el código del bien o
--      servicio de las 135 sin código, como su constancia: 037 en E001-5, -80, -81 y -211 y
--      022 en las demás.
--   4. H-21: el monto depositado con los céntimos de la constancia en E001-39 y E001-40
--      (S/ 390.36) y en E001-41 y E001-42 (S/ 933.42), de ECOCEL. Es el único cambio de saldo
--      del lote: 0.00 / 0.70 / 0.00 / 0.84 pasan a -0.36 / 0.34 / -0.42 / 0.42 (S/ -1.56).
--   5. Observaciones: H-21 en E001-299 (constancia pagada por GM; su depositante queda para el
--      lote 15) y H-37 en E001-298, -302 y -303 (el PDF trae mal la cuenta del BN) y en E001-300
--      (la constancia trae el código 027).
--   Sin cambios: E001-83 (sigue no ubicada: lote 15, con E001-76 y la NC E001-14); el
--   depositante de E001-299, E001-34, E001-48 y E001-77 (lote 15); E001-263, -264 y -269
--   (migración 028); los céntimos de E001-35; las 22 detracciones no ubicadas o pendientes;
--   los pagos, los depósitos, las NC, los ajustes y los IDs.
--
-- Antes de cambiar nada verifica cada cliente por RUC (los 44 o ninguno) y cada factura con su
-- cliente. Las que pasan a «no aplica»: con la detracción del diagnóstico (o ya «no aplica»),
-- anuladas o sin superar el mínimo, sin conciliar con el extracto del BN, con el tipo de
-- operación anterior (o el nuevo) y sin que la API descuente hoy su detracción. Los cursos:
-- anulados y sin detracción (o con la de este lote). Cada registrada: con su constancia, fecha
-- y monto; el depositado, el depositante y el código anteriores (o los nuevos); un depositante
-- nuevo que sea el que la API deduce de lo pagado y un código con la tasa de la detracción en
-- par_tasa. Las observaciones: la anterior (o la nueva). Si algo no coincide, se detiene sin
-- cambios. Sin los clientes (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_039», visible en la página de Auditoría).
-- Fecha    : 2026-12-19
-- Reversión: según la bitácora (Migracion = '039'): restaurar en cada detracción el estado,
--            la constancia, la fecha, el monto, el porcentaje, el código, el depositante, el
--            monto depositado y la observación, y el tipo de operación de E001-99; borrar las
--            19 detracciones creadas (Columna 'Estado' con ValorAnterior NULL).
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

-- H-36: detracciones que pasan a «no aplica», con sus datos según el diagnóstico (estado,
-- constancia, fecha, monto, porcentaje, código y tipo de operación de la factura), el tipo de
-- operación nuevo y la observación anterior y la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_no_aplica;
CREATE TEMPORARY TABLE tmp_l14_no_aplica (
  Serie               VARCHAR(4)    NOT NULL,
  Correlativo         INT           NOT NULL,
  Ruc                 CHAR(11)      NOT NULL,
  Estado              VARCHAR(20)   NOT NULL,
  Constancia          VARCHAR(100)  NULL,
  Fecha               DATE          NULL,
  Monto               DECIMAL(18,2) NOT NULL,
  Porcentaje          DECIMAL(5,2)  NULL,
  Codigo              CHAR(3)       NULL,
  TipoAnterior        CHAR(4)       NULL,
  TipoNuevo           CHAR(4)       NULL,
  ObservacionAnterior VARCHAR(500)  NULL,
  ObservacionNueva    VARCHAR(500)  NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_no_aplica (Serie, Correlativo, Ruc, Estado, Constancia, Fecha, Monto, Porcentaje, Codigo,
                               TipoAnterior, TipoNuevo, ObservacionAnterior, ObservacionNueva) VALUES
  ('E001', 99, '20515390368', 'PENDIENTE', '306342986', '2026-06-02', 7.00, 12.00, '022', '1001', '0101',
   'Existe informacion de detraccion incompleta; pendiente completar datos',
   'Monto menor a S/ 700: la detracción no aplica. La constancia 306342986 del 02/06/2026 registrada aquí era de una compra de GM: LABORATORIO TECNOLOGICO Y AMBIENTAL (RUC 20607185001), S/ 360.00, código 037, por su factura E001-99.'),
  ('E001', 285, '20608898019', 'PENDIENTE', NULL, NULL, 71.00, 12.00, '022', '0101', '0101',
   'Existe informacion de detraccion incompleta; pendiente completar datos',
   'Monto menor a S/ 700 y el PDF no trae la leyenda SPOT: la detracción no aplica.'),
  ('E001', 93, '20605135537', 'NO_UBICADA', NULL, NULL, 2719.00, 12.00, '022', '1001', '1001',
   'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece',
   'Factura anulada: la detracción no aplica (migración histórica, H-02).'),
  ('E001', 241, '20611950161', 'NO_UBICADA', NULL, NULL, 283.00, 12.00, '022', '1001', '1001',
   'Documento/constancia SUNAT no ubicado según Excel; pendiente completar si aparece',
   'Factura anulada: la detracción no aplica (migración histórica, H-02).');

-- H-02: facturas anuladas sin fila de detracción (los cursos de 2020-2021, de hasta S/ 700).
DROP TEMPORARY TABLE IF EXISTS tmp_l14_sin_fila;
CREATE TEMPORARY TABLE tmp_l14_sin_fila (
  Serie       VARCHAR(4) NOT NULL,
  Correlativo INT        NOT NULL,
  Ruc         CHAR(11)   NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_sin_fila (Serie, Correlativo, Ruc) VALUES
  ('E001', 96, '10428808971'),
  ('E001', 108, '20102048106'),
  ('E001', 143, '10413712195'),
  ('E001', 154, '20604863695'),
  ('E001', 155, '10404472866'),
  ('E001', 157, '20606545101'),
  ('E001', 158, '20606093081'),
  ('E001', 160, '20602752705'),
  ('E001', 161, '20605843884'),
  ('E001', 162, '10429296931'),
  ('E001', 163, '20558732084'),
  ('E001', 164, '10425602034'),
  ('E001', 165, '20478110589'),
  ('E001', 166, '20478110589'),
  ('E001', 169, '20558732084'),
  ('E001', 170, '20601435421'),
  ('E001', 171, '20602046983'),
  ('E001', 172, '20510433590'),
  ('E001', 173, '10429296931');

-- H-21: detracciones registradas por completar según su constancia. Número, fecha y monto (para
-- identificarlas); monto depositado anterior y nuevo (cambia solo con los céntimos de la
-- constancia); depositante (NULL: sigue sin él hasta el lote 15); código anterior y nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_registrada;
CREATE TEMPORARY TABLE tmp_l14_registrada (
  Serie              VARCHAR(4)    NOT NULL,
  Correlativo        INT           NOT NULL,
  Ruc                CHAR(11)      NOT NULL,
  Constancia         VARCHAR(100)  NOT NULL,
  Fecha              DATE          NOT NULL,
  Monto              DECIMAL(18,2) NOT NULL,
  DepositadoAnterior DECIMAL(18,2) NOT NULL,
  DepositadoNuevo    DECIMAL(18,2) NOT NULL,
  DepositadoPor      VARCHAR(10)   NULL,
  CodigoAnterior     CHAR(3)       NULL,
  CodigoNuevo        CHAR(3)       NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_registrada (Serie, Correlativo, Ruc, Constancia, Fecha, Monto, DepositadoAnterior,
                                DepositadoNuevo, DepositadoPor, CodigoAnterior, CodigoNuevo) VALUES
  ('E001', 1, '20477905731', '66380905', '2017-05-26', 995.00, 995.00, 995.00, 'CLIENTE', NULL, '022'),
  ('E001', 2, '20477905731', '66380965', '2017-05-26', 513.00, 513.00, 513.00, 'CLIENTE', NULL, '022'),
  ('E001', 3, '20467491467', '67589113', '2017-06-27', 399.00, 399.00, 399.00, 'CLIENTE', NULL, '022'),
  ('E001', 5, '20514527475', '68581320', '2017-07-22', 309.00, 309.00, 309.00, 'CLIENTE', NULL, '037'),
  ('E001', 7, '20477905731', '69373205', '2017-08-10', 1493.00, 1493.00, 1493.00, 'CLIENTE', NULL, '022'),
  ('E001', 8, '20477905731', '69372616', '2017-08-10', 769.00, 769.00, 769.00, 'CLIENTE', NULL, '022'),
  ('E001', 10, '20477905731', '69771344', '2017-08-24', 788.00, 788.00, 788.00, 'CLIENTE', NULL, '022'),
  ('E001', 11, '20477905731', '71004977', '2017-09-26', 1577.00, 1577.00, 1577.00, 'CLIENTE', NULL, '022'),
  ('E001', 17, '20602420109', '181822803335845', '2018-02-28', 180.00, 180.00, 180.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 18, '20477905731', '75910297', '2018-01-25', 930.00, 930.00, 930.00, 'CLIENTE', NULL, '022'),
  ('E001', 19, '20546233481', '75969787', '2018-01-26', 217.00, 217.00, 217.00, 'CLIENTE', NULL, '022'),
  ('E001', 20, '20546233481', '77765018', '2018-03-09', 704.00, 704.00, 704.00, 'CLIENTE', NULL, '022'),
  ('E001', 21, '20602420109', '18182280338304', '2018-02-28', 180.00, 180.00, 180.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 22, '20477905731', '77310796', '2018-03-02', 1577.00, 1577.00, 1577.00, 'CLIENTE', NULL, '022'),
  ('E001', 23, '20570763564', '181841902695746', '2018-04-19', 325.00, 325.00, 325.00, 'CLIENTE', NULL, '022'),
  ('E001', 24, '20477905731', '78967960', '2018-04-12', 1230.00, 1230.00, 1230.00, 'CLIENTE', NULL, '022'),
  ('E001', 25, '20477905731', '79856458', '2018-05-07', 329.00, 329.00, 329.00, 'CLIENTE', NULL, '022'),
  ('E001', 26, '20477905731', '79854588', '2018-05-07', 329.00, 329.00, 329.00, 'CLIENTE', NULL, '022'),
  ('E001', 27, '20477905731', '80379771', '2018-05-18', 2232.00, 2232.00, 2232.00, 'CLIENTE', NULL, '022'),
  ('E001', 28, '20570763564', '181861502084403', '2018-06-15', 390.00, 390.00, 390.00, 'CLIENTE', NULL, '022'),
  ('E001', 29, '20570763564', '181862002696670', '2018-06-20', 1867.00, 1867.00, 1867.00, 'CLIENTE', NULL, '022'),
  ('E001', 32, '20477905731', '82898260', '2018-07-19', 1674.00, 1674.00, 1674.00, 'CLIENTE', NULL, '022'),
  ('E001', 35, '20294921312', '181871901936521', '2018-07-19', 8610.00, 8610.00, 8610.00, 'CLIENTE', '022', '022'),
  ('E001', 36, '20477905731', '84810012', '2018-09-06', 558.00, 558.00, 558.00, 'CLIENTE', NULL, '022'),
  ('E001', 38, '20603334231', '181892701150388', '2018-09-27', 288.00, 288.00, 288.00, 'CLIENTE', NULL, '022'),
  ('E001', 39, '20570763564', '1818A0500933807', '2018-10-05', 390.00, 390.00, 390.36, 'CLIENTE', NULL, '022'),
  ('E001', 40, '20570763564', '1818A0500940376', '2018-10-05', 390.00, 390.00, 390.36, 'CLIENTE', NULL, '022'),
  ('E001', 41, '20570763564', '1818A0500944356', '2018-10-05', 933.00, 933.00, 933.42, 'CLIENTE', NULL, '022'),
  ('E001', 42, '20570763564', '1818A0500949575', '2018-10-05', 933.00, 933.00, 933.42, 'CLIENTE', NULL, '022'),
  ('E001', 43, '20477905731', '87443909', '2018-11-07', 659.00, 659.00, 659.00, 'CLIENTE', NULL, '022'),
  ('E001', 44, '20477905731', '87444123', '2018-11-07', 659.00, 659.00, 659.00, 'CLIENTE', NULL, '022'),
  ('E001', 45, '20477905731', '87446597', '2018-11-08', 494.00, 494.00, 494.00, 'CLIENTE', NULL, '022'),
  ('E001', 46, '20477905731', '87446472', '2018-11-08', 494.00, 494.00, 494.00, 'CLIENTE', NULL, '022'),
  ('E001', 47, '20294921312', '181910302236018', '2019-01-03', 7740.00, 7740.00, 7740.00, 'CLIENTE', '022', '022'),
  ('E001', 58, '20574718326', '181912102809781', '2019-01-21', 708.00, 708.00, 708.00, 'CLIENTE', NULL, '022'),
  ('E001', 63, '20603707070', '181922102576779', '2019-02-21', 2832.00, 2832.00, 2832.00, 'CLIENTE', NULL, '022'),
  ('E001', 64, '20101064191', '92656279', '2019-02-22', 13604.00, 13604.00, 13604.00, 'CLIENTE', NULL, '022'),
  ('E001', 65, '20101064191', '95194801', '2019-03-08', 8371.00, 8371.00, 8371.00, 'CLIENTE', NULL, '022'),
  ('E001', 67, '20574718326', '181940901297049', '2019-04-09', 2400.00, 2400.00, 2400.00, 'CLIENTE', NULL, '022'),
  ('E001', 68, '20477905731', '97060924', '2019-04-29', 308.00, 308.00, 308.00, 'CLIENTE', NULL, '022'),
  ('E001', 69, '20101064191', '96479071', '2019-04-08', 2832.00, 2832.00, 2832.00, 'CLIENTE', NULL, '022'),
  ('E001', 70, '20477905731', '97274902', '2019-05-03', 2389.00, 2389.00, 2389.00, 'CLIENTE', NULL, '022'),
  ('E001', 71, '20101064191', '97096380', '2019-04-30', 7080.00, 7080.00, 7080.00, 'CLIENTE', NULL, '022'),
  ('E001', 75, '20603334231', '181960601510011', '2019-06-06', 865.00, 865.00, 865.00, 'CLIENTE', NULL, '022'),
  ('E001', 77, '20574718326', '181970802606157', '2019-07-08', 3600.00, 3600.00, 3600.00, NULL, NULL, '022'),
  ('E001', 78, '20101064191', '101011982', '2019-07-26', 2832.00, 2832.00, 2832.00, 'CLIENTE', NULL, '022'),
  ('E001', 79, '20546233481', '101250525', '2019-08-02', 195.00, 195.00, 195.00, 'CLIENTE', NULL, '022'),
  ('E001', 80, '20507667300', '104475073', '2019-10-09', 488.00, 488.00, 488.00, 'CLIENTE', NULL, '037'),
  ('E001', 81, '20507667300', '104475074', '2019-10-09', 488.00, 488.00, 488.00, 'CLIENTE', NULL, '037'),
  ('E001', 82, '20563186314', '103880199', '2019-09-30', 2266.00, 2266.00, 2266.00, 'CLIENTE', NULL, '022'),
  ('E001', 84, '20101064191', '104546005', '2019-10-11', 4794.00, 4794.00, 4794.00, 'CLIENTE', NULL, '022'),
  ('E001', 85, '20603334231', '1819B2503412295', '2019-11-25', 865.00, 865.00, 865.00, 'CLIENTE', NULL, '022'),
  ('E001', 86, '20101064191', '108070438', '2019-12-18', 5255.00, 5255.00, 5255.00, 'CLIENTE', NULL, '022'),
  ('E001', 88, '20603334231', '109297075', '2020-01-07', 865.00, 865.00, 865.00, 'CLIENTE', NULL, '022'),
  ('E001', 92, '20101064191', '114330459', '2020-04-07', 2275.00, 2275.00, 2275.00, 'CLIENTE', NULL, '022'),
  ('E001', 116, '20605135537', '119502667', '2020-09-03', 3208.00, 3208.00, 3208.00, 'CLIENTE', NULL, '022'),
  ('E001', 130, '20563186314', '130139825', '2020-12-29', 8461.00, 8461.00, 8461.00, 'CLIENTE', NULL, '022'),
  ('E001', 142, '20605135537', '135291939', '2021-03-05', 3208.00, 3208.00, 3208.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 144, '20101064191', '130807541', '2021-01-07', 2832.00, 2832.00, 2832.00, 'CLIENTE', NULL, '022'),
  ('E001', 147, '20294921312', '132663774', '2021-02-02', 5163.00, 5163.00, 5163.00, 'CLIENTE', '022', '022'),
  ('E001', 148, '20101064191', '143091175', '2021-07-05', 1674.00, 1674.00, 1674.00, 'CLIENTE', NULL, '022'),
  ('E001', 149, '20101064191', '143091176', '2021-07-05', 1992.00, 1992.00, 1992.00, 'CLIENTE', NULL, '022'),
  ('E001', 150, '20294921312', '137796588', '2021-04-20', 5163.00, 5163.00, 5163.00, 'CLIENTE', '022', '022'),
  ('E001', 168, '20563186314', '139896262', '2021-05-21', 3191.00, 3191.00, 3191.00, 'CLIENTE', NULL, '022'),
  ('E001', 178, '20607312461', '144202996', '2021-07-19', 4230.00, 4230.00, 4230.00, 'CLIENTE', NULL, '022'),
  ('E001', 179, '10433217476', '146437106', '2021-08-20', 4654.00, 4654.00, 4654.00, 'CLIENTE', NULL, '022'),
  ('E001', 184, '20605135537', '148398729', '2021-09-14', 1604.00, 1604.00, 1604.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 185, '20607626384', '152755505', '2021-11-09', 2187.00, 2187.00, 2187.00, 'CLIENTE', NULL, '022'),
  ('E001', 188, '20549322434', '155048686', '2021-12-09', 4213.00, 4213.00, 4213.00, 'CLIENTE', NULL, '022'),
  ('E001', 191, '20607626384', '158309524', '2022-01-18', 1750.00, 1750.00, 1750.00, 'CLIENTE', NULL, '022'),
  ('E001', 197, '20607626384', '163396344', '2022-04-01', 1312.00, 1312.00, 1312.00, 'CLIENTE', NULL, '022'),
  ('E001', 199, '20601074240', '165284221', '2022-04-22', 785.00, 785.00, 785.00, 'CLIENTE', NULL, '022'),
  ('E001', 202, '20607626384', '170471695', '2022-06-16', 2625.00, 2625.00, 2625.00, 'CLIENTE', NULL, '022'),
  ('E001', 206, '20605135537', '176209782', '2022-08-22', 8020.00, 8020.00, 8020.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 209, '20605171941', '180546471', '2022-10-06', 1648.00, 1648.00, 1648.00, 'CLIENTE', NULL, '022'),
  ('E001', 211, '20605171941', '185610889', '2022-12-07', 1099.00, 1099.00, 1099.00, 'CLIENTE', NULL, '037'),
  ('E001', 216, '20601074240', '191232131', '2023-01-31', 1955.00, 1955.00, 1955.00, 'CLIENTE', NULL, '022'),
  ('E001', 217, '20601074240', '191232106', '2023-01-31', 3276.00, 3276.00, 3276.00, 'CLIENTE', NULL, '022'),
  ('E001', 221, '20601074240', '195065550', '2023-03-23', 2015.00, 2015.00, 2015.00, 'CLIENTE', NULL, '022'),
  ('E001', 224, '20605135537', '200949056', '2023-05-26', 1907.00, 1907.00, 1907.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 227, '20605135537', '208210869', '2023-08-16', 6675.00, 6675.00, 6675.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 228, '20101064191', '211371136', '2023-09-28', 1922.00, 1922.00, 1922.00, 'CLIENTE', NULL, '022'),
  ('E001', 230, '20101064191', '214678626', '2023-10-27', 2562.00, 2562.00, 2562.00, 'CLIENTE', NULL, '022'),
  ('E001', 231, '20101064191', '216579671', '2023-11-09', 1922.00, 1922.00, 1922.00, 'CLIENTE', NULL, '022'),
  ('E001', 235, '20486081750', '218435543', '2023-11-30', 320.00, 320.00, 320.00, 'CLIENTE', NULL, '022'),
  ('E001', 236, '20101064191', '221230837', '2023-12-18', 1928.00, 1928.00, 1928.00, 'CLIENTE', NULL, '022'),
  ('E001', 237, '20101064191', '224285470', '2024-01-15', 2571.00, 2571.00, 2571.00, 'CLIENTE', NULL, '022'),
  ('E001', 238, '20101064191', '226550125', '2024-02-09', 1928.00, 1928.00, 1928.00, 'CLIENTE', NULL, '022'),
  ('E001', 240, '20477905731', '232488818', '2024-04-29', 597.00, 597.00, 597.00, 'CLIENTE', NULL, '022'),
  ('E001', 245, '20570763564', '247615414', '2024-10-07', 283.00, 283.00, 283.00, 'CLIENTE', NULL, '022'),
  ('E001', 246, '20570763564', '247599555', '2024-10-07', 312.00, 312.00, 312.00, 'CLIENTE', NULL, '022'),
  ('E001', 247, '20570763564', '247592438', '2024-10-07', 566.00, 566.00, 566.00, 'CLIENTE', NULL, '022'),
  ('E001', 248, '20570763564', '247590092', '2024-10-07', 425.00, 425.00, 425.00, 'CLIENTE', NULL, '022'),
  ('E001', 249, '20607626384', '239761668', '2024-07-22', 875.00, 875.00, 875.00, 'CLIENTE', NULL, '022'),
  ('E001', 250, '20570763564', '247582524', '2024-10-07', 2832.00, 2832.00, 2832.00, 'CLIENTE', NULL, '022'),
  ('E001', 251, '20610271571', '244019070', '2024-09-04', 217.00, 217.00, 217.00, 'CLIENTE', NULL, '022'),
  ('E001', 254, '20570763564', '247578690', '2024-10-07', 120.00, 120.00, 120.00, 'CLIENTE', NULL, '022'),
  ('E001', 255, '20570763564', '247576260', '2024-10-07', 770.00, 770.00, 770.00, 'CLIENTE', NULL, '022'),
  ('E001', 256, '20610271571', '252595946', '2024-11-29', 217.00, 217.00, 217.00, 'CLIENTE', NULL, '022'),
  ('E001', 260, '20570763564', '282641389', '2025-09-06', 300.00, 300.00, 300.00, 'CLIENTE', NULL, '022'),
  ('E001', 261, '20570763564', '282642707', '2025-09-06', 600.00, 600.00, 600.00, 'CLIENTE', NULL, '022'),
  ('E001', 268, '20570763564', '282642733', '2025-09-06', 1008.00, 1008.00, 1008.00, 'CLIENTE', NULL, '022'),
  ('E001', 271, '20613596721', '262249568', '2025-03-10', 5111.00, 5111.00, 5111.00, 'CLIENTE', NULL, '022'),
  ('E001', 273, '20549322434', '264119196', '2025-04-03', 425.00, 425.00, 425.00, 'CLIENTE', NULL, '022'),
  ('E001', 277, '20101064191', '265965526', '2025-04-09', 467.00, 467.00, 467.00, 'CLIENTE', NULL, '022'),
  ('E001', 278, '20101064191', '265965527', '2025-04-09', 467.00, 467.00, 467.00, 'CLIENTE', NULL, '022'),
  ('E001', 279, '20101064191', '265965528', '2025-04-09', 935.00, 935.00, 935.00, 'CLIENTE', NULL, '022'),
  ('E001', 280, '20101064191', '268381198', '2025-05-02', 935.00, 935.00, 935.00, 'CLIENTE', NULL, '022'),
  ('E001', 281, '20101064191', '268381199', '2025-05-02', 1402.00, 1402.00, 1402.00, 'CLIENTE', NULL, '022'),
  ('E001', 282, '20101064191', '270718467', '2025-05-23', 2143.00, 2143.00, 2143.00, 'CLIENTE', NULL, '022'),
  ('E001', 283, '20101064191', '270718468', '2025-05-23', 2679.00, 2679.00, 2679.00, 'CLIENTE', NULL, '022'),
  ('E001', 284, '20608898019', '272928705', '2025-06-17', 283.00, 283.00, 283.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 286, '20608898019', '279150296', '2025-08-18', 2124.00, 2124.00, 2124.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 287, '20608898019', '275425021', '2025-07-08', 283.00, 283.00, 283.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 289, '20613596721', '276081161', '2025-07-18', 5111.00, 5111.00, 5111.00, 'CLIENTE', NULL, '022'),
  ('E001', 290, '20613596721', '276081297', '2025-07-18', 5111.00, 5111.00, 5111.00, 'CLIENTE', NULL, '022'),
  ('E001', 291, '20608898019', '275424928', '2025-07-08', 1826.00, 1826.00, 1826.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 292, '20608898019', '280067607', '2025-08-28', 2282.00, 2282.00, 2282.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 295, '20608898019', '284742072', '2025-10-04', 850.00, 850.00, 850.00, 'PROVEEDOR', NULL, '022'),
  ('E001', 296, '20570763564', '285793593', '2025-10-11', 283.00, 283.00, 283.00, 'CLIENTE', NULL, '022'),
  ('E001', 299, '20608898019', '290448958', '2025-11-27', 5021.00, 5021.00, 5021.00, NULL, NULL, '022'),
  ('E001', 300, '20521694450', '290259615', '2025-11-25', 2407.00, 2407.00, 2407.00, 'CLIENTE', NULL, '022'),
  ('E001', 301, '20521694450', '290260047', '2025-11-25', 2407.00, 2407.00, 2407.00, 'CLIENTE', NULL, '022'),
  ('E001', 302, '20503028655', '290165342', '2025-11-24', 708.00, 708.00, 708.00, 'CLIENTE', NULL, '022'),
  ('E001', 303, '20570763564', '293430752', '2025-12-30', 1632.00, 1632.00, 1632.00, 'CLIENTE', NULL, '022'),
  ('E001', 304, '20613596721', '293964899', '2026-01-06', 10222.00, 10222.00, 10222.00, 'CLIENTE', NULL, '022'),
  ('E001', 309, '20521694450', '296961299', '2026-02-05', 2407.00, 2407.00, 2407.00, 'CLIENTE', NULL, '022'),
  ('E001', 310, '20570763564', '300034818', '2026-03-10', 3342.00, 3342.00, 3342.00, 'CLIENTE', NULL, '022'),
  ('E001', 311, '20613596721', '300416338', '2026-03-18', 4080.00, 4080.00, 4080.00, 'CLIENTE', NULL, '022'),
  ('E001', 312, '20521694450', '303081259', '2026-04-22', 1860.00, 1860.00, 1860.00, 'CLIENTE', NULL, '022'),
  ('E001', 315, '20521694450', '303007009', '2026-04-21', 2407.00, 2407.00, 2407.00, 'CLIENTE', NULL, '022'),
  ('E001', 316, '20521694450', '303734633', '2026-05-04', 6000.00, 6000.00, 6000.00, 'CLIENTE', NULL, '022'),
  ('E001', 317, '20521694450', '306250849', '2026-06-02', 4200.00, 4200.00, 4200.00, 'CLIENTE', NULL, '022'),
  ('E001', 318, '20521694450', '308798595', '2026-07-02', 1440.00, 1440.00, 1440.00, 'CLIENTE', NULL, '022'),
  ('E001', 319, '20521694450', '311464368', '2026-08-04', 3000.00, 3000.00, 3000.00, 'CLIENTE', NULL, '022'),
  ('E001', 320, '20521694450', '313552031', '2026-08-26', 1800.00, 1800.00, 1800.00, 'CLIENTE', NULL, '022'),
  ('E001', 321, '20613596721', '313551465', '2026-08-26', 1530.00, 1530.00, 1530.00, 'CLIENTE', NULL, '022'),
  ('E001', 322, '20521694450', '311465259', '2026-08-04', 7200.00, 7200.00, 7200.00, 'CLIENTE', NULL, '022'),
  ('E001', 324, '20521694450', '313549265', '2026-08-26', 6000.00, 6000.00, 6000.00, 'CLIENTE', NULL, '022');

-- Observación de la detracción: la anterior (NULL: vacía) y la nueva. H-21: depositante
-- pendiente del lote 15; H-37: errores de documentos de terceros, que no se corrigen.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_observacion;
CREATE TEMPORARY TABLE tmp_l14_observacion (
  Serie       VARCHAR(4)   NOT NULL,
  Correlativo INT          NOT NULL,
  Ruc         CHAR(11)     NOT NULL,
  Hallazgo    VARCHAR(10)  NOT NULL,
  Anterior    VARCHAR(500) NULL,
  Nueva       VARCHAR(500) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_observacion (Serie, Correlativo, Ruc, Hallazgo, Anterior, Nueva) VALUES
  ('E001', 298, '20503028655', 'H-37',
   'Factura anulada: la detracción no aplica (migración histórica, H-02).',
   'Factura anulada: la detracción no aplica (migración histórica, H-02). Su PDF consigna por error la cuenta del Banco de la Nación 00012023366 en vez de 00012026633.'),
  ('E001', 299, '20608898019', 'H-21',
   NULL,
   'Constancia 290448958 (27/11/2025, S/ 5,021.00) pagada por GM con el usuario SOL GALENEWA, aunque solo figura el abono del neto (S/ 36,820.03). Quién depositó queda pendiente del estado de cuenta de noviembre de 2025 (lote 15).'),
  ('E001', 300, '20521694450', 'H-37',
   NULL,
   'La constancia del cliente consigna por error el código 027; corresponde el 022 (12 %).'),
  ('E001', 302, '20503028655', 'H-37',
   NULL,
   'El PDF de la factura consigna por error la cuenta del Banco de la Nación 00012023366 en vez de 00012026633; la detracción se acreditó en la cuenta correcta.'),
  ('E001', 303, '20570763564', 'H-37',
   NULL,
   'El PDF de la factura consigna por error la cuenta del Banco de la Nación 00012023366 en vez de 00012026633; la detracción se acreditó en la cuenta correcta.');

-- ----------------------------------------------------------------------------- verificación

-- Sin los clientes (base nueva) la migración no hace nada; con algunos, se detiene.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_cliente;
CREATE TEMPORARY TABLE tmp_l14_cliente (
  Ruc           CHAR(11) NOT NULL PRIMARY KEY,
  IdContratante INT      NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_cliente (Ruc)
SELECT Ruc FROM tmp_l14_no_aplica
UNION SELECT Ruc FROM tmp_l14_sin_fila
UNION SELECT Ruc FROM tmp_l14_registrada
UNION SELECT Ruc FROM tmp_l14_observacion;

UPDATE tmp_l14_cliente t
  JOIN contratantes c ON c.NroDocumento = t.Ruc
   SET t.IdContratante = c.IdContratante;

SET @lote039_clientes = (SELECT COUNT(*) FROM tmp_l14_cliente WHERE IdContratante IS NOT NULL);
SET @lote039_esperados = (SELECT COUNT(*) FROM tmp_l14_cliente);
SET @lote039_aplica = @lote039_clientes > 0;
SET @lote039_minimo = (SELECT CAST(p.Valor AS DECIMAL(18,2)) FROM par_parametro p
                        WHERE p.Codigo = 'DETRACCION_MONTO_MINIMO');
SET @lote039_anulada = 'Factura anulada: la detracción no aplica (migración histórica, H-02).';

CALL sis_exigir(
  @lote039_clientes IN (0, @lote039_esperados),
  'Lote 14: falta alguno de los clientes del lote.');

CALL sis_exigir(
  NOT @lote039_aplica OR @lote039_minimo IS NOT NULL,
  'Lote 14: falta el parámetro DETRACCION_MONTO_MINIMO.');

-- 1. Cada factura del lote, por su número y su cliente.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_no_aplica_resuelta;
CREATE TEMPORARY TABLE tmp_l14_no_aplica_resuelta (
  IdComprobante       INT           NOT NULL PRIMARY KEY,
  IdDetraccion        INT           NULL,
  Registro            VARCHAR(100)  NOT NULL,
  Estado              VARCHAR(20)   NOT NULL,
  Constancia          VARCHAR(100)  NULL,
  Fecha               DATE          NULL,
  Monto               DECIMAL(18,2) NOT NULL,
  Porcentaje          DECIMAL(5,2)  NULL,
  Codigo              CHAR(3)       NULL,
  TipoAnterior        CHAR(4)       NULL,
  TipoNuevo           CHAR(4)       NULL,
  ObservacionAnterior VARCHAR(500)  NULL,
  ObservacionNueva    VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_no_aplica_resuelta
  (IdComprobante, IdDetraccion, Registro, Estado, Constancia, Fecha, Monto, Porcentaje, Codigo, TipoAnterior,
   TipoNuevo, ObservacionAnterior, ObservacionNueva)
SELECT cp.IdComprobante, d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.Estado, t.Constancia,
       t.Fecha, t.Monto, t.Porcentaje, t.Codigo, t.TipoAnterior, t.TipoNuevo, t.ObservacionAnterior,
       t.ObservacionNueva
  FROM tmp_l14_no_aplica t
  JOIN contratantes k ON k.NroDocumento = t.Ruc
  JOIN comprobantespago cp ON cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
                          AND cp.IdContratante = k.IdContratante
  JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante AND tc.CodigoSunat = '01'
  LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
 WHERE @lote039_aplica;

DROP TEMPORARY TABLE IF EXISTS tmp_l14_sin_fila_resuelta;
CREATE TEMPORARY TABLE tmp_l14_sin_fila_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Crear         TINYINT      NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_sin_fila_resuelta (IdComprobante, Registro)
SELECT cp.IdComprobante, CONCAT('01-', cp.Serie, '-', cp.Correlativo)
  FROM tmp_l14_sin_fila t
  JOIN contratantes k ON k.NroDocumento = t.Ruc
  JOIN comprobantespago cp ON cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
                          AND cp.IdContratante = k.IdContratante
  JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante AND tc.CodigoSunat = '01'
 WHERE @lote039_aplica;

DROP TEMPORARY TABLE IF EXISTS tmp_l14_registrada_resuelta;
CREATE TEMPORARY TABLE tmp_l14_registrada_resuelta (
  IdComprobante      INT           NOT NULL PRIMARY KEY,
  IdDetraccion       INT           NULL,
  Registro           VARCHAR(100)  NOT NULL,
  Constancia         VARCHAR(100)  NOT NULL,
  Fecha              DATE          NOT NULL,
  Monto              DECIMAL(18,2) NOT NULL,
  DepositadoAnterior DECIMAL(18,2) NOT NULL,
  DepositadoNuevo    DECIMAL(18,2) NOT NULL,
  DepositadoPor      VARCHAR(10)   NULL,
  CodigoAnterior     CHAR(3)       NULL,
  CodigoNuevo        CHAR(3)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_registrada_resuelta
  (IdComprobante, IdDetraccion, Registro, Constancia, Fecha, Monto, DepositadoAnterior, DepositadoNuevo,
   DepositadoPor, CodigoAnterior, CodigoNuevo)
SELECT cp.IdComprobante, d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.Constancia, t.Fecha,
       t.Monto, t.DepositadoAnterior, t.DepositadoNuevo, t.DepositadoPor, t.CodigoAnterior, t.CodigoNuevo
  FROM tmp_l14_registrada t
  JOIN contratantes k ON k.NroDocumento = t.Ruc
  JOIN comprobantespago cp ON cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
                          AND cp.IdContratante = k.IdContratante
  JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante AND tc.CodigoSunat = '01'
  LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
 WHERE @lote039_aplica;

DROP TEMPORARY TABLE IF EXISTS tmp_l14_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_l14_observacion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  IdDetraccion  INT          NULL,
  Registro      VARCHAR(100) NOT NULL,
  Hallazgo      VARCHAR(10)  NOT NULL,
  Anterior      VARCHAR(500) NULL,
  Nueva         VARCHAR(500) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_observacion_resuelta (IdComprobante, IdDetraccion, Registro, Hallazgo, Anterior, Nueva)
SELECT cp.IdComprobante, d.IdDetraccion, CONCAT('01-', cp.Serie, '-', cp.Correlativo), t.Hallazgo, t.Anterior,
       t.Nueva
  FROM tmp_l14_observacion t
  JOIN contratantes k ON k.NroDocumento = t.Ruc
  JOIN comprobantespago cp ON cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
                          AND cp.IdContratante = k.IdContratante
  JOIN tiposcomprobante tc ON tc.IdTipoComprobante = cp.IdTipoComprobante AND tc.CodigoSunat = '01'
  LEFT JOIN detracciones d ON d.IdComprobante = cp.IdComprobante
 WHERE @lote039_aplica;

SET @lote039_no_aplica = (SELECT COUNT(*) FROM tmp_l14_no_aplica);
SET @lote039_sin_fila = (SELECT COUNT(*) FROM tmp_l14_sin_fila);
SET @lote039_registradas = (SELECT COUNT(*) FROM tmp_l14_registrada);
SET @lote039_observaciones = (SELECT COUNT(*) FROM tmp_l14_observacion);

CALL sis_exigir(
  NOT @lote039_aplica
  OR ((SELECT COUNT(*) FROM tmp_l14_no_aplica_resuelta) = @lote039_no_aplica
      AND (SELECT COUNT(*) FROM tmp_l14_sin_fila_resuelta) = @lote039_sin_fila
      AND (SELECT COUNT(*) FROM tmp_l14_registrada_resuelta) = @lote039_registradas
      AND (SELECT COUNT(*) FROM tmp_l14_observacion_resuelta) = @lote039_observaciones),
  'Lote 14: alguna factura del lote no existe o es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_observacion_resuelta WHERE IdDetraccion IS NULL),
  'Lote 14: una factura con observación por registrar no tiene detracción.');

-- Lo que la API usa para el saldo de cada factura: NC aplicadas, si está anulada y lo cubierto
-- (pagos y ajustes aprobados).
DROP TEMPORARY TABLE IF EXISTS tmp_l14_cobro;
CREATE TEMPORARY TABLE tmp_l14_cobro (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Moneda        CHAR(3)       NOT NULL,
  Total         DECIMAL(18,2) NOT NULL,
  Creditos      DECIMAL(18,2) NOT NULL,
  Anulada       TINYINT       NOT NULL,
  Cubierto      DECIMAL(18,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_cobro (IdComprobante, Moneda, Total, Creditos, Anulada, Cubierto)
SELECT cp.IdComprobante, cp.Moneda, cp.Total,
       (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
         WHERE x.IdComprobanteFactura = cp.IdComprobante),
       EXISTS (SELECT 1 FROM notacredito_referencia x
                 JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                WHERE x.IdComprobanteFactura = cp.IdComprobante AND n.TipoAfectacion = 'ANULACION'),
       (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg WHERE pg.IdComprobante = cp.IdComprobante)
       + (SELECT COALESCE(SUM(IF(a.Naturaleza = 'FALTANTE', a.MontoRegularizado, -a.MontoRegularizado)), 0)
            FROM regularizacionesfactura a
           WHERE a.IdComprobante = cp.IdComprobante AND a.Estado = 'APROBADA')
  FROM comprobantespago cp
 WHERE cp.IdComprobante IN (SELECT IdComprobante FROM tmp_l14_no_aplica_resuelta
                            UNION SELECT IdComprobante FROM tmp_l14_sin_fila_resuelta
                            UNION SELECT IdComprobante FROM tmp_l14_registrada_resuelta);

-- 2. «No aplica» (H-36): con la detracción del diagnóstico, o ya «no aplica» con su
--    observación; sin enlace, depósito ni conciliación con el extracto del BN.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l14_no_aplica_resuelta r
      LEFT JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
     WHERE d.IdDetraccion IS NULL
        OR d.HipervinculoDetraccion IS NOT NULL OR d.MontoDepositado IS NOT NULL OR d.DepositadoPor IS NOT NULL
        OR NOT ((d.Estado = r.Estado AND d.NumeroConstancia <=> r.Constancia AND d.FechaDetraccion <=> r.Fecha
                 AND d.MontoDetraccion <=> r.Monto AND d.PorcentajeDetraccion <=> r.Porcentaje
                 AND d.CodigoBienServicio <=> r.Codigo
                 AND d.Observacion <=> r.ObservacionAnterior COLLATE utf8mb4_bin)
                OR (d.Estado = 'NO_APLICA' AND d.NumeroConstancia IS NULL AND d.FechaDetraccion IS NULL
                    AND d.MontoDetraccion IS NULL AND d.PorcentajeDetraccion IS NULL
                    AND d.CodigoBienServicio IS NULL
                    AND d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin))),
  'Lote 14: una detracción por pasar a «no aplica» no tiene los datos del diagnóstico.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_no_aplica_resuelta r
                JOIN tes_movimiento_detraccion m ON m.IdDetraccion = r.IdDetraccion),
  'Lote 14: una detracción por pasar a «no aplica» está conciliada con el extracto del BN.');

-- Anulada, o en soles y sin superar el mínimo de la detracción.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_no_aplica_resuelta r
                JOIN tmp_l14_cobro c ON c.IdComprobante = r.IdComprobante
               WHERE NOT c.Anulada AND NOT (c.Moneda = 'PEN' AND c.Total <= @lote039_minimo)),
  'Lote 14: una factura por pasar a «no aplica» no está anulada y supera el mínimo.');

-- La API ya no descuenta su detracción (anulada, o lo cubierto está más cerca del total que
-- del neto): pasarla a «no aplica» no cambia el saldo.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_no_aplica_resuelta r
                JOIN tmp_l14_cobro c ON c.IdComprobante = r.IdComprobante
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE d.Estado <> 'NO_APLICA' AND NOT c.Anulada
                 AND NOT (2 * c.Cubierto > 2 * (c.Total - c.Creditos) - d.MontoDetraccion)),
  'Lote 14: la API descuenta la detracción de una factura por pasar a «no aplica».');

-- H-03: tipo de operación anterior o nuevo; 0101 solo sin superar el mínimo.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_no_aplica_resuelta r
                JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT (cp.TipoOperacion <=> r.TipoAnterior OR cp.TipoOperacion <=> r.TipoNuevo)
                  OR (r.TipoNuevo = '0101' AND NOT (cp.Moneda = 'PEN' AND cp.Total <= @lote039_minimo))),
  'Lote 14: una factura no tiene el tipo de operación anterior ni el nuevo, o supera el mínimo.');

-- 3. Cursos (H-02): anulados, sin detracción o ya con la «no aplica» de este lote.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_sin_fila_resuelta r
                JOIN tmp_l14_cobro c ON c.IdComprobante = r.IdComprobante
                LEFT JOIN detracciones d ON d.IdComprobante = r.IdComprobante
               WHERE NOT c.Anulada
                  OR NOT (d.IdDetraccion IS NULL
                          OR (d.Estado = 'NO_APLICA' AND d.Observacion <=> @lote039_anulada COLLATE utf8mb4_bin))),
  'Lote 14: una factura por recibir «no aplica» no está anulada o ya tiene otra detracción.');

-- 4. Registradas (H-21): con su constancia, fecha y monto; el depositado, el depositante y el
--    código anteriores o ya los nuevos.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta r
                LEFT JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE d.IdDetraccion IS NULL OR d.Estado <> 'REGISTRADA'
                  OR NOT (d.NumeroConstancia <=> r.Constancia COLLATE utf8mb4_bin)
                  OR NOT (d.FechaDetraccion <=> r.Fecha) OR NOT (d.MontoDetraccion <=> r.Monto)),
  'Lote 14: una detracción registrada no tiene la constancia, la fecha o el monto del diagnóstico.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE NOT (d.MontoDepositado <=> r.DepositadoAnterior OR d.MontoDepositado <=> r.DepositadoNuevo)
                  OR NOT (d.DepositadoPor IS NULL OR d.DepositadoPor <=> r.DepositadoPor)
                  OR NOT (d.CodigoBienServicio <=> r.CodigoAnterior OR d.CodigoBienServicio <=> r.CodigoNuevo)),
  'Lote 14: una detracción registrada ya tiene otro depositado, otro depositante u otro código.');

-- El depositado solo cambia por los céntimos de la constancia.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta
               WHERE DepositadoNuevo <> DepositadoAnterior AND ABS(DepositadoNuevo - Monto) >= 1),
  'Lote 14: un monto depositado nuevo difiere de la detracción en S/ 1 o más.');

-- El depositante nuevo es el que la API ya deduce de lo pagado (con el depositado actual):
-- registrarlo no cambia el saldo.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta r
                JOIN tmp_l14_cobro c ON c.IdComprobante = r.IdComprobante
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE d.DepositadoPor IS NULL AND r.DepositadoPor IS NOT NULL
                 AND (c.Moneda <> 'PEN' OR c.Anulada
                      OR r.DepositadoPor <> IF(2 * c.Cubierto > 2 * (c.Total - c.Creditos) - d.MontoDepositado,
                                               'PROVEEDOR', 'CLIENTE'))),
  'Lote 14: un depositante nuevo no es el que la API deduce de lo pagado.');

-- El código nuevo tiene en par_tasa la tasa de la detracción a la fecha de emisión.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
                JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT EXISTS (SELECT 1 FROM par_tasa p
                                  WHERE p.Tributo = 'DETRACCION' AND p.Codigo = r.CodigoNuevo
                                    AND p.Porcentaje = d.PorcentajeDetraccion
                                    AND cp.FechaEmision >= p.VigenteDesde
                                    AND (p.VigenteHasta IS NULL OR cp.FechaEmision <= p.VigenteHasta))),
  'Lote 14: un código nuevo no tiene en par_tasa la tasa de su detracción.');

-- 5. Observaciones: la anterior o ya la nueva.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_observacion_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE NOT (d.Observacion <=> r.Anterior COLLATE utf8mb4_bin
                          OR d.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 14: una detracción del lote ya tiene otra observación.');

-- Huella de lo demás que determina el saldo de cada factura (total, pagos y sus depósitos, NC
-- y ajustes): al final debe ser la misma.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_huella;
CREATE TEMPORARY TABLE tmp_l14_huella (
  IdComprobante INT  NOT NULL PRIMARY KEY,
  Huella        TEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_l14_huella (IdComprobante, Huella)
SELECT cp.IdComprobante,
       CONCAT_WS('|', cp.Total, cp.Moneda, COALESCE(cp.TipoCambio, ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), dp.MontoTotalDepositado,
                                                 dp.Estado, COALESCE(dp.DepositadoPor, ''), COALESCE(dp.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco dp ON dp.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.MontoAfectado)
                                       ORDER BY x.IdComprobanteNC)
                     FROM notacredito_referencia x
                    WHERE x.IdComprobanteFactura = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''))
  FROM tmp_l14_cobro c
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

-- ----------------------------------------------------------------------------- cambios

-- Cada valor que cambia (lo ya aplicado no se repite): la bitácora y la auditoría salen de aquí.
DROP TEMPORARY TABLE IF EXISTS tmp_l14_cambio;
CREATE TEMPORARY TABLE tmp_l14_cambio (
  Orden     INT           NOT NULL AUTO_INCREMENT PRIMARY KEY,
  Hallazgo  VARCHAR(10)   NOT NULL,
  Tabla     VARCHAR(64)   NOT NULL,
  IdEntidad INT           NOT NULL,
  Registro  VARCHAR(100)  NOT NULL,
  Columna   VARCHAR(64)   NOT NULL,
  Clave     VARCHAR(64)   NOT NULL COMMENT 'Nombre del campo en la auditoría de la API',
  Anterior  VARCHAR(1000) NULL,
  Nuevo     VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- H-36: «no aplica» borra la constancia, la fecha, el monto, el porcentaje y el código.
INSERT INTO tmp_l14_cambio (Hallazgo, Tabla, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT 'H-36', 'detracciones', v.IdDetraccion, v.Registro, v.Columna, v.Clave, v.Anterior, v.Nuevo
  FROM (SELECT d.IdDetraccion, r.Registro, x.N, x.Columna, x.Clave,
               CASE x.Columna
                 WHEN 'Estado' THEN d.Estado
                 WHEN 'NumeroConstancia' THEN d.NumeroConstancia
                 WHEN 'FechaDetraccion' THEN DATE_FORMAT(d.FechaDetraccion, '%Y-%m-%d')
                 WHEN 'MontoDetraccion' THEN CAST(d.MontoDetraccion AS CHAR)
                 WHEN 'PorcentajeDetraccion' THEN CAST(d.PorcentajeDetraccion AS CHAR)
                 WHEN 'CodigoBienServicio' THEN d.CodigoBienServicio
                 ELSE d.Observacion
               END AS Anterior,
               CASE x.Columna
                 WHEN 'Estado' THEN 'NO_APLICA'
                 WHEN 'Observacion' THEN r.ObservacionNueva
                 ELSE NULL
               END AS Nuevo
          FROM tmp_l14_no_aplica_resuelta r
          JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
          CROSS JOIN (SELECT 1 AS N, 'Estado' AS Columna, 'estado' AS Clave
                      UNION ALL SELECT 2, 'NumeroConstancia', 'numero_constancia'
                      UNION ALL SELECT 3, 'FechaDetraccion', 'fecha_detraccion'
                      UNION ALL SELECT 4, 'MontoDetraccion', 'monto_detraccion'
                      UNION ALL SELECT 5, 'PorcentajeDetraccion', 'porcentaje_detraccion'
                      UNION ALL SELECT 6, 'CodigoBienServicio', 'codigo_bien_servicio'
                      UNION ALL SELECT 7, 'Observacion', 'observacion') x
         WHERE d.Estado <> 'NO_APLICA') v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDetraccion, v.N;

-- H-03: operación no sujeta a detracción.
INSERT INTO tmp_l14_cambio (Hallazgo, Tabla, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT 'H-03', 'comprobantespago', r.IdComprobante, r.Registro, 'TipoOperacion', 'tipo_operacion',
       cp.TipoOperacion, r.TipoNuevo
  FROM tmp_l14_no_aplica_resuelta r
  JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
 WHERE NOT (cp.TipoOperacion <=> r.TipoNuevo)
 ORDER BY r.IdComprobante;

-- H-21: depositante, código y monto depositado de las registradas.
INSERT INTO tmp_l14_cambio (Hallazgo, Tabla, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT 'H-21', 'detracciones', v.IdDetraccion, v.Registro, v.Columna, v.Clave, v.Anterior, v.Nuevo
  FROM (SELECT d.IdDetraccion, r.Registro, x.N, x.Columna, x.Clave,
               CASE x.Columna
                 WHEN 'DepositadoPor' THEN d.DepositadoPor
                 WHEN 'CodigoBienServicio' THEN d.CodigoBienServicio
                 ELSE CAST(d.MontoDepositado AS CHAR)
               END AS Anterior,
               CASE x.Columna
                 WHEN 'DepositadoPor' THEN COALESCE(d.DepositadoPor, r.DepositadoPor)
                 WHEN 'CodigoBienServicio' THEN r.CodigoNuevo
                 ELSE CAST(r.DepositadoNuevo AS CHAR)
               END AS Nuevo
          FROM tmp_l14_registrada_resuelta r
          JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
          CROSS JOIN (SELECT 1 AS N, 'DepositadoPor' AS Columna, 'depositado_por' AS Clave
                      UNION ALL SELECT 2, 'CodigoBienServicio', 'codigo_bien_servicio'
                      UNION ALL SELECT 3, 'MontoDepositado', 'monto_depositado') x) v
 WHERE NOT (v.Anterior <=> v.Nuevo COLLATE utf8mb4_bin)
 ORDER BY v.IdDetraccion, v.N;

-- H-21 y H-37: observaciones.
INSERT INTO tmp_l14_cambio (Hallazgo, Tabla, IdEntidad, Registro, Columna, Clave, Anterior, Nuevo)
SELECT r.Hallazgo, 'detracciones', d.IdDetraccion, r.Registro, 'Observacion', 'observacion', d.Observacion, r.Nueva
  FROM tmp_l14_observacion_resuelta r
  JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
 WHERE NOT (d.Observacion <=> r.Nueva COLLATE utf8mb4_bin)
 ORDER BY d.IdDetraccion;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '039', Hallazgo, Tabla, Registro, Columna, Anterior, Nuevo
  FROM tmp_l14_cambio
 ORDER BY Orden;

-- Mismo formato que la API al actualizar una detracción o un comprobante: un evento por
-- registro, solo con los campos que cambian.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_039', 'ACTUALIZAR',
       IF(Tabla = 'detracciones', 'detraccion', 'comprobante'), CAST(IdEntidad AS CHAR),
       JSON_OBJECTAGG(Clave, Anterior), JSON_OBJECTAGG(Clave, Nuevo), 'migracion-039'
  FROM tmp_l14_cambio
 GROUP BY Tabla, IdEntidad
 ORDER BY MIN(Orden);

-- ----------------------------------------------------------------------------- 1. «no aplica» (H-36, H-03)

-- El trigger acepta la fecha vacía; el CHECK de «no aplica» exige constancia, fecha, monto,
-- porcentaje y enlace vacíos.
UPDATE detracciones d
  JOIN tmp_l14_no_aplica_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.Estado = 'NO_APLICA',
       d.NumeroConstancia = NULL,
       d.FechaDetraccion = NULL,
       d.MontoDetraccion = NULL,
       d.PorcentajeDetraccion = NULL,
       d.CodigoBienServicio = NULL,
       d.Observacion = r.ObservacionNueva
 WHERE d.Estado <> 'NO_APLICA';

UPDATE comprobantespago cp
  JOIN tmp_l14_no_aplica_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.TipoOperacion = r.TipoNuevo
 WHERE NOT (cp.TipoOperacion <=> r.TipoNuevo);

-- ----------------------------------------------------------------------------- 2. cursos anulados (H-02)

UPDATE tmp_l14_sin_fila_resuelta r
   SET r.Crear = NOT EXISTS (SELECT 1 FROM detracciones d WHERE d.IdComprobante = r.IdComprobante);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '039', 'H-02', 'detracciones', Registro, 'Estado', NULL, 'NO_APLICA'
  FROM tmp_l14_sin_fila_resuelta
 WHERE Crear
 ORDER BY IdComprobante;

-- El trigger exige que sea una factura.
INSERT INTO detracciones (IdComprobante, Estado, Observacion)
SELECT IdComprobante, 'NO_APLICA', @lote039_anulada
  FROM tmp_l14_sin_fila_resuelta
 WHERE Crear
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_039', 'CREAR', 'detraccion', CAST(d.IdDetraccion AS CHAR), NULL,
       JSON_OBJECT('id_comprobante', r.IdComprobante, 'estado', d.Estado, 'observacion', d.Observacion),
       'migracion-039'
  FROM tmp_l14_sin_fila_resuelta r
  JOIN detracciones d ON d.IdComprobante = r.IdComprobante
 WHERE r.Crear
 ORDER BY r.IdComprobante;

-- ----------------------------------------------------------------------------- 3. registradas (H-21)

UPDATE detracciones d
  JOIN tmp_l14_registrada_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.MontoDepositado = r.DepositadoNuevo,
       d.DepositadoPor = COALESCE(d.DepositadoPor, r.DepositadoPor),
       d.CodigoBienServicio = r.CodigoNuevo
 WHERE NOT (d.MontoDepositado <=> r.DepositadoNuevo)
    OR (d.DepositadoPor IS NULL AND r.DepositadoPor IS NOT NULL)
    OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo);

-- ----------------------------------------------------------------------------- 4. observaciones (H-21, H-37)

UPDATE detracciones d
  JOIN tmp_l14_observacion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.Observacion = r.Nueva
 WHERE NOT (d.Observacion <=> r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_no_aplica_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
                JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE d.Estado <> 'NO_APLICA' OR d.MontoDetraccion IS NOT NULL OR d.CodigoBienServicio IS NOT NULL
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)
                  OR NOT (cp.TipoOperacion <=> r.TipoNuevo)),
  'Lote 14: una detracción no quedó en «no aplica» con su observación y su tipo de operación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_sin_fila_resuelta r
                LEFT JOIN detracciones d ON d.IdComprobante = r.IdComprobante
               WHERE NOT (d.Estado <=> 'NO_APLICA')),
  'Lote 14: un curso anulado no quedó con su detracción «no aplica».');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_registrada_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE NOT (d.MontoDepositado <=> r.DepositadoNuevo)
                  OR NOT (d.DepositadoPor <=> r.DepositadoPor)
                  OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)),
  'Lote 14: una detracción registrada no quedó con su depositado, su depositante o su código.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_l14_observacion_resuelta r
                JOIN detracciones d ON d.IdDetraccion = r.IdDetraccion
               WHERE NOT (d.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 14: una detracción no quedó con su observación.');

-- Las constancias de compras de GM no quedan en ninguna detracción de venta.
CALL sis_exigir(
  NOT @lote039_aplica
  OR NOT EXISTS (SELECT 1 FROM detracciones WHERE NumeroConstancia IN ('306342986', '181868034')),
  'Lote 14: una constancia de una compra de GM sigue en una detracción de venta.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_l14_huella h
      JOIN comprobantespago cp ON cp.IdComprobante = h.IdComprobante
     WHERE h.Huella <> CONCAT_WS('|', cp.Total, cp.Moneda, COALESCE(cp.TipoCambio, ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', pg.IdPagoFactura, pg.IdDepositoBancario, pg.MontoAplicado,
                                                 COALESCE(pg.MontoConsumidoDeposito, ''), dp.MontoTotalDepositado,
                                                 dp.Estado, COALESCE(dp.DepositadoPor, ''), COALESCE(dp.FechaAbono, ''))
                                       ORDER BY pg.IdPagoFactura)
                     FROM pagosfactura pg
                     JOIN depositosbanco dp ON dp.IdDepositoBancario = pg.IdDepositoBancario
                    WHERE pg.IdComprobante = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', x.IdComprobanteNC, x.MontoAfectado)
                                       ORDER BY x.IdComprobanteNC)
                     FROM notacredito_referencia x
                    WHERE x.IdComprobanteFactura = cp.IdComprobante), ''),
         COALESCE((SELECT GROUP_CONCAT(CONCAT_WS(':', a.IdRegularizacion, a.Estado, a.Naturaleza, a.MontoRegularizado)
                                       ORDER BY a.IdRegularizacion)
                     FROM regularizacionesfactura a WHERE a.IdComprobante = cp.IdComprobante), ''))),
  'Lote 14: cambió el total, un pago, una NC o un ajuste de una factura del lote.');

DROP TEMPORARY TABLE tmp_l14_cambio;
DROP TEMPORARY TABLE tmp_l14_huella;
DROP TEMPORARY TABLE tmp_l14_cobro;
DROP TEMPORARY TABLE tmp_l14_observacion_resuelta;
DROP TEMPORARY TABLE tmp_l14_registrada_resuelta;
DROP TEMPORARY TABLE tmp_l14_sin_fila_resuelta;
DROP TEMPORARY TABLE tmp_l14_no_aplica_resuelta;
DROP TEMPORARY TABLE tmp_l14_cliente;
DROP TEMPORARY TABLE tmp_l14_observacion;
DROP TEMPORARY TABLE tmp_l14_registrada;
DROP TEMPORARY TABLE tmp_l14_sin_fila;
DROP TEMPORARY TABLE tmp_l14_no_aplica;

COMMIT;
