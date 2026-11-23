-- =============================================================================
-- 020_historico_vouchers_de_depositos.sql
--
-- Objetivo : H-09. Enlazar a cada depósito histórico su voucher, tomado del Excel de
--            control de facturación (hoja RESUMEN, columna HIPERVINCULO).
--
--   Origen de los datos: cada voucher del Excel se emparejó con el pago aplicado a la misma
--   factura con el mismo monto y la misma fecha de abono (5 coincidían solo por monto:
--   la fecha del Excel difiere, H-08; la fecha no se cambia aquí). Se excluyeron los
--   vouchers sin depósito en la base (14, para la entrega 3) y los que no apuntaban a un
--   único depósito. Resultado: 246 vouchers.
--   Clave natural de cada fila: factura E001-N, fecha de abono y monto aplicado.
--   El canal, la cuenta y el número de operación no figuran en el Excel: se completan al
--   conciliar con los estados de cuenta (H-26).
--
-- Cada enlace queda en sis_correccion_historica.
-- Fecha    : 2026-11-23
-- Reversión: borrar HipervinculoVoucher de los depósitos de la bitácora (Migracion = '020').
-- =============================================================================

START TRANSACTION;

DROP TEMPORARY TABLE IF EXISTS tmp_voucher;
CREATE TEMPORARY TABLE tmp_voucher (
  Correlativo INT           NOT NULL,
  FechaAbono  DATE          NOT NULL,
  Monto       DECIMAL(18,2) NOT NULL,
  Enlace      VARCHAR(1000) NOT NULL,
  PRIMARY KEY (Correlativo, FechaAbono, Monto)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_voucher (Correlativo, FechaAbono, Monto, Enlace) VALUES
  (1, '2017-05-26', 8959.06, 'https://drive.google.com/file/d/1l__GJBw98VRGVymR8HMWaU_Xd7PWXsIo/view?usp=drive_link'),
  (2, '2017-05-26', 4613.24, 'https://drive.google.com/file/d/1l__GJBw98VRGVymR8HMWaU_Xd7PWXsIo/view?usp=drive_link'),
  (3, '2017-06-27', 3589.40, 'https://drive.google.com/file/d/1MA-mAl1VZDUa0dZy6MIuE4tAPb-h8yhB/view?usp=drive_link'),
  (5, '2017-07-24', 2782.60, 'https://drive.google.com/file/d/18xs9Ae2UGxVsZMROcTvbLVY1XPMacDuq/view?usp=drive_link'),
  (6, '2017-08-02', 354.00, 'https://drive.google.com/file/d/1KrzQUuqegvAh2gEvaUebIalgjg4pZPOe/view?usp=drive_link'),
  (7, '2017-08-10', 13438.07, 'https://drive.google.com/file/d/1KrzQUuqegvAh2gEvaUebIalgjg4pZPOe/view?usp=drive_link'),
  (8, '2017-08-10', 6918.84, 'https://drive.google.com/file/d/1KrzQUuqegvAh2gEvaUebIalgjg4pZPOe/view?usp=drive_link'),
  (10, '2017-08-23', 7096.88, 'https://drive.google.com/file/d/1KrzQUuqegvAh2gEvaUebIalgjg4pZPOe/view?usp=drive_link'),
  (11, '2017-09-26', 14192.77, 'https://drive.google.com/file/d/1LVWzS6o-_7pAbNze-gs_rjau7Om2E7dR/view?usp=drive_link'),
  (12, '2017-11-21', 4154.78, 'https://drive.google.com/file/d/1u-NJpG7n3YcYYuwgWoiYr_FYL85qBN3X/view?usp=drive_link'),
  (13, '2017-11-23', 4038.95, 'https://drive.google.com/file/d/1u-NJpG7n3YcYYuwgWoiYr_FYL85qBN3X/view?usp=drive_link'),
  (14, '2017-12-14', 1500.00, 'https://drive.google.com/file/d/1X0Lf5TucTGZf91WBLi22GmK_W94aQGYO/view?usp=drive_link'),
  (15, '2018-09-21', 3077.62, 'https://drive.google.com/file/d/1vjz-7BTe5LfAU6kzNNsSvhher51dSnEj/view?usp=drive_link'),
  (16, '2017-12-22', 590.00, 'https://drive.google.com/file/d/1X0Lf5TucTGZf91WBLi22GmK_W94aQGYO/view?usp=drive_link'),
  (17, '2018-01-20', 1800.34, 'https://drive.google.com/file/d/1TNgFqUwXf9O7wJ_heXBZd-Ga0ZYEDPat/view?usp=drive_link'),
  (18, '2018-01-25', 8371.26, 'https://drive.google.com/file/d/1TNgFqUwXf9O7wJ_heXBZd-Ga0ZYEDPat/view?usp=drive_link'),
  (19, '2018-01-29', 1948.69, 'https://drive.google.com/file/d/1TNgFqUwXf9O7wJ_heXBZd-Ga0ZYEDPat/view?usp=drive_link'),
  (20, '2018-05-09', 2600.55, 'https://drive.google.com/file/d/1PV_BOrA3drW0DrqTjBdfXnehlhspirE7/view?usp=drive_link'),
  (21, '2018-02-16', 1800.34, 'https://drive.google.com/file/d/1TMTITQOVMwZnEaGfsUVG_k5lMqjJgbKh/view?usp=drive_link'),
  (22, '2018-03-02', 14192.77, 'https://drive.google.com/file/d/1p3FgmJjTPKGF55AHjKjOqFhylAGSJHRG/view?usp=drive_link'),
  (23, '2018-04-11', 2927.67, 'https://drive.google.com/file/d/1SvnNxBWHJD3R_UTfbA1keR2YqSsej84h/view?usp=drive_link'),
  (24, '2018-04-12', 9020.46, 'https://drive.google.com/file/d/1SvnNxBWHJD3R_UTfbA1keR2YqSsej84h/view?usp=drive_link'),
  (25, '2018-05-07', 2414.80, 'https://drive.google.com/file/d/1PV_BOrA3drW0DrqTjBdfXnehlhspirE7/view?usp=drive_link'),
  (26, '2018-05-07', 2414.80, 'https://drive.google.com/file/d/1PV_BOrA3drW0DrqTjBdfXnehlhspirE7/view?usp=drive_link'),
  (27, '2018-05-18', 16369.52, 'https://drive.google.com/file/d/1PV_BOrA3drW0DrqTjBdfXnehlhspirE7/view?usp=drive_link'),
  (28, '2018-06-15', 2862.61, 'https://drive.google.com/file/d/14itzKf4XrpFGLbnpqHha8y1szv_9KLMS/view?usp=drive_link'),
  (32, '2018-07-19', 12277.90, 'https://drive.google.com/file/d/1rSdmg5o2tNZUsZqjuTo5OOARF9xHNxCm/view?usp=drive_link'),
  (34, '2018-07-05', 14705.07, 'https://drive.google.com/file/d/1rSdmg5o2tNZUsZqjuTo5OOARF9xHNxCm/view?usp=drive_link'),
  (34, '2018-08-04', 7000.00, 'https://drive.google.com/file/d/1iWWaNVGcs7-JpDs6LmBengefqz6ptV0x/view?usp=drive_link'),
  (35, '2018-08-24', 1500.00, 'https://drive.google.com/file/d/1nldFGxCLnuQ9bO3f1D4itGStHVZqLXjM/view?usp=drive_link'),
  (35, '2018-10-01', 25000.00, 'https://drive.google.com/file/d/1vKY-Qtaq1RLSIHVAdyx81wRSpVvc-t9I/view?usp=drive_link'),
  (36, '2018-09-07', 4092.63, 'https://drive.google.com/file/d/1vjz-7BTe5LfAU6kzNNsSvhher51dSnEj/view?usp=drive_link'),
  (37, '2018-09-17', 6811.47, 'https://drive.google.com/file/d/1vjz-7BTe5LfAU6kzNNsSvhher51dSnEj/view?usp=drive_link'),
  (38, '2018-09-27', 2115.12, 'https://drive.google.com/file/d/1vjz-7BTe5LfAU6kzNNsSvhher51dSnEj/view?usp=drive_link'),
  (39, '2018-10-04', 2862.97, 'https://drive.google.com/file/d/1cmYWZAmcCB1x9BAtfWp01PIvHc_kdBDv/view?usp=drive_link'),
  (41, '2018-10-04', 6845.54, 'https://drive.google.com/file/d/1cmYWZAmcCB1x9BAtfWp01PIvHc_kdBDv/view?usp=drive_link'),
  (43, '2018-11-13', 4830.61, 'https://drive.google.com/file/d/18e6E1_dXafyndxUsaBtsV100Nr6fvDbW/view?usp=drive_link'),
  (44, '2028-11-15', 4830.61, 'https://drive.google.com/file/d/18e6E1_dXafyndxUsaBtsV100Nr6fvDbW/view?usp=drive_link'),
  (45, '2018-11-13', 3623.21, 'https://drive.google.com/file/d/18e6E1_dXafyndxUsaBtsV100Nr6fvDbW/view?usp=drive_link'),
  (46, '2018-11-15', 3623.21, 'https://drive.google.com/file/d/18e6E1_dXafyndxUsaBtsV100Nr6fvDbW/view?usp=drive_link'),
  (47, '2019-01-04', 20000.00, 'https://drive.google.com/file/d/14Y5WWUtoxMdSUYlrxuA-5koLnTXTFB98/view?usp=drive_link'),
  (47, '2019-02-07', 10000.00, 'https://drive.google.com/file/d/1kGPDWsEI9UeS-rWTZwF939MEyD9_V4FI/view?usp=drive_link'),
  (47, '2019-05-31', 6760.00, 'https://drive.google.com/file/d/1k0zOu2thYNQQICmoG301a0pcNLUyiDg5/view?usp=drive_link'),
  (50, '2018-12-03', 6048.18, 'https://drive.google.com/file/d/1oqlN0jINElzCqKQX1ReUq5MUPbP05VPr/view?usp=drive_link'),
  (51, '2018-12-13', 735.44, 'https://drive.google.com/file/d/1ILaHjKPxpiSKx0qKoi7Rx7iehoZwn1er/view?usp=drive_link'),
  (52, '2018-12-12', 731.90, 'https://drive.google.com/file/d/1ILaHjKPxpiSKx0qKoi7Rx7iehoZwn1er/view?usp=drive_link'),
  (55, '2019-03-29', 1715.36, 'https://drive.google.com/file/d/11GUmCvoNhjShVz9nUupFKFg3spviLiUD/view?usp=sharing'),
  (56, '2019-03-03', 1708.10, 'https://drive.google.com/file/d/11GUmCvoNhjShVz9nUupFKFg3spviLiUD/view?usp=drive_link'),
  (58, '2019-01-21', 5192.00, 'https://drive.google.com/file/d/14Y5WWUtoxMdSUYlrxuA-5koLnTXTFB98/view?usp=drive_link'),
  (60, '2019-01-23', 3000.00, 'https://drive.google.com/file/d/14NfbW-l36vpgri6EiBY7QUrSmmDutBdX/view?usp=drive_link'),
  (63, '2019-02-20', 17168.00, 'https://drive.google.com/file/d/1kGPDWsEI9UeS-rWTZwF939MEyD9_V4FI/view?usp=drive_link'),
  (63, '2019-03-07', 3600.00, 'https://drive.google.com/file/d/11GUmCvoNhjShVz9nUupFKFg3spviLiUD/view?usp=drive_link'),
  (64, '2019-02-21', 30000.00, 'https://drive.google.com/file/d/1kGPDWsEI9UeS-rWTZwF939MEyD9_V4FI/view?usp=drive_link'),
  (65, '2019-03-08', 35000.00, 'https://drive.google.com/file/d/1JgWWQd_m0AZb7SpS-RxbQL_P6mTHuwQx/view?usp=drive_link'),
  (66, '2019-05-22', 236.00, 'https://drive.google.com/file/d/1LhlxsHbDoeKMPr6x7LiOhWRX9tDT9TnB/view?usp=drive_link'),
  (67, '2019-03-28', 5000.00, 'https://drive.google.com/file/d/11GUmCvoNhjShVz9nUupFKFg3spviLiUD/view?usp=drive_link'),
  (67, '2019-04-11', 8000.00, 'https://drive.google.com/file/d/1rvq9cLIwMtCWN561rlFgwO4MdGofwMcF/view?usp=drive_link'),
  (67, '2019-05-21', 1800.00, 'https://drive.google.com/file/d/1k0zOu2thYNQQICmoG301a0pcNLUyiDg5/view?usp=drive_link'),
  (68, '2019-03-04', 2250.00, 'https://drive.google.com/file/d/1JgWWQd_m0AZb7SpS-RxbQL_P6mTHuwQx/view?usp=drive_link'),
  (69, '2019-04-09', 20768.00, 'https://drive.google.com/file/d/1lCQAGdBRLD6j41Ni58XLn0kE4gcTL3g-/view?usp=drive_link'),
  (70, '2019-06-04', 10000.00, 'https://drive.google.com/file/d/1wpXHddUK4-eDwB4x3vO90LgYLpqEKSx9/view?usp=drive_link'),
  (71, '2019-04-30', 51920.00, 'https://drive.google.com/file/d/1lCQAGdBRLD6j41Ni58XLn0kE4gcTL3g-/view?usp=drive_link'),
  (72, '2019-05-20', 7040.00, 'https://drive.google.com/file/d/1LhlxsHbDoeKMPr6x7LiOhWRX9tDT9TnB/view?usp=drive_link'),
  (73, '2019-06-07', 2500.00, 'https://drive.google.com/file/d/11d3zns5Rkn82e1MIIwlyp7qjm4eDniIg/view?usp=drive_link'),
  (75, '2019-06-06', 6345.36, 'https://drive.google.com/file/d/1wpXHddUK4-eDwB4x3vO90LgYLpqEKSx9/view?usp=drive_link'),
  (76, '2019-08-07', 15000.00, 'https://drive.google.com/file/d/1Zf5dgczvxtupagHdBOyhJD7_fJ2tUHGD/view?usp=drive_link'),
  (76, '2019-09-19', 3500.00, 'https://drive.google.com/file/d/1m_eGvtmJBIbfmPx23kgcYEb9_OmEWFSJ/view?usp=drive_link'),
  (77, '2019-06-20', 10000.00, 'https://drive.google.com/file/d/1wpXHddUK4-eDwB4x3vO90LgYLpqEKSx9/view?usp=drive_link'),
  (77, '2019-06-26', 3635.00, 'https://drive.google.com/file/d/11d3zns5Rkn82e1MIIwlyp7qjm4eDniIg/view?usp=drive_link'),
  (77, '2019-07-01', 10000.00, 'https://drive.google.com/file/d/1daseDSTv0ccW08LspKGtUi2VocDCveIY/view?usp=drive_link'),
  (78, '2019-07-26', 20768.00, 'https://drive.google.com/file/d/1cOSxlQI0b7qF9l2Dg1Lt6PjiNgPDvCha/view?usp=drive_link'),
  (79, '2019-08-01', 1429.27, 'https://drive.google.com/file/d/1Zf5dgczvxtupagHdBOyhJD7_fJ2tUHGD/view?usp=drive_link'),
  (80, '2019-08-15', 3577.69, 'https://drive.google.com/file/d/1Zf5dgczvxtupagHdBOyhJD7_fJ2tUHGD/view?usp=drive_link'),
  (82, '2019-09-09', 16619.29, 'https://drive.google.com/file/d/1m_eGvtmJBIbfmPx23kgcYEb9_OmEWFSJ/view?usp=drive_link'),
  (83, '2019-10-10', 901.95, 'https://drive.google.com/file/d/1-FaQiBDMU7nDjbj-AH5LO8bobwkEmWyh/view?usp=drive_link'),
  (84, '2019-10-11', 15181.33, 'https://drive.google.com/file/d/1VNzaopQQHnkOa7pNbmeRK3vb7SfBwxUZ/view?usp=drive_link'),
  (85, '2019-10-29', 6345.36, 'https://drive.google.com/file/d/1VNzaopQQHnkOa7pNbmeRK3vb7SfBwxUZ/view?usp=drive_link'),
  (86, '2019-12-20', 20000.00, 'https://drive.google.com/file/d/12TU0oJ5z327AkSBq7pMEQLMUtuiYhej1/view?usp=drive_link'),
  (88, '2020-01-06', 6345.36, 'https://drive.google.com/file/d/1-xuUUatuKBcLZ1XffS045JXD6QYEg5e3/view?usp=drive_link'),
  (90, '2020-01-10', 5192.00, 'https://drive.google.com/file/d/13XEfrJoud3tkQuxBXG7f9Ql0yCE1k5xc/view?usp=drive_link'),
  (91, '2020-01-23', 7000.00, 'https://drive.google.com/file/d/13XEfrJoud3tkQuxBXG7f9Ql0yCE1k5xc/view?usp=drive_link'),
  (91, '2020-02-07', 3384.00, 'https://docs.google.com/spreadsheets/d/1cxt2dr9g0Fg--jzaGhnvrTmqzqEHKO8w/edit?usp=drive_link&ouid=109168089979938645537&rtpof=true&sd=true'),
  (92, '2020-04-30', 16681.90, 'https://drive.google.com/file/d/1soqwAZK5DgAf_cJEs9ADtED2MjfmAh9R/view?usp=drive_link'),
  (94, '2020-05-22', 430.11, 'https://drive.google.com/file/d/17aIEYPH_RrYnVW355sJOsSy7FxeU1MYw/view?usp=drive_link'),
  (95, '2020-05-28', 59.00, 'https://drive.google.com/file/d/17aIEYPH_RrYnVW355sJOsSy7FxeU1MYw/view?usp=sharing'),
  (97, '2020-06-02', 59.00, 'https://drive.google.com/file/d/17aIEYPH_RrYnVW355sJOsSy7FxeU1MYw/view?usp=sharing'),
  (98, '2020-06-01', 140.00, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=sharing'),
  (99, '2020-06-15', 59.00, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=sharing'),
  (100, '2020-06-13', 153.40, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=drive_link'),
  (101, '2020-06-13', 153.60, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=drive_link'),
  (102, '2020-07-01', 59.00, 'https://drive.google.com/file/d/11kNbo_u-Oj8_2jN8dBpzH7F2aWq1slkL/view?usp=drive_link'),
  (103, '2020-07-08', 59.00, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=sharing'),
  (104, '2020-07-08', 59.00, 'https://drive.google.com/file/d/1bLhiKluMOYy6VRB18tp19I62n54k1bfg/view?usp=sharing'),
  (105, '2020-07-06', 59.00, 'https://drive.google.com/file/d/1oPgtfmR1luLHnLG9pyad6qsJf97M7SDB/view?usp=drive_link'),
  (106, '2020-07-08', 59.00, 'https://drive.google.com/file/d/1oPgtfmR1luLHnLG9pyad6qsJf97M7SDB/view?usp=drive_link'),
  (107, '2020-07-08', 59.00, 'https://drive.google.com/file/d/1oPgtfmR1luLHnLG9pyad6qsJf97M7SDB/view?usp=drive_link'),
  (110, '2020-07-17', 270.00, 'https://drive.google.com/file/d/1oPgtfmR1luLHnLG9pyad6qsJf97M7SDB/view?usp=drive_link'),
  (111, '2020-07-25', 35.40, 'https://drive.google.com/file/d/1oPgtfmR1luLHnLG9pyad6qsJf97M7SDB/view?usp=drive_link'),
  (112, '2020-08-14', 45.00, 'https://drive.google.com/file/d/16vTsKhBmPRNy7cyd9kGUYv6wqKnUlKW4/view?usp=drive_link'),
  (113, '2020-08-10', 90.00, 'https://drive.google.com/file/d/16vTsKhBmPRNy7cyd9kGUYv6wqKnUlKW4/view?usp=sharing'),
  (114, '2020-08-12', 90.00, 'https://drive.google.com/file/d/16vTsKhBmPRNy7cyd9kGUYv6wqKnUlKW4/view?usp=sharing'),
  (115, '2020-08-30', 45.00, 'https://drive.google.com/file/d/16vTsKhBmPRNy7cyd9kGUYv6wqKnUlKW4/view?usp=drive_link'),
  (117, '2020-09-09', 50.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (118, '2020-09-20', 150.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (119, '2020-09-19', 200.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (120, '2020-09-22', 150.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (124, '2020-09-22', 200.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (127, '2020-09-24', 150.00, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=drive_link'),
  (128, '2020-09-30', 6770.77, 'https://drive.google.com/file/d/1-O0vlHujFMprvSCJ-lZ3_P9ks0yzy0-5/view?usp=sharing'),
  (129, '2020-10-15', 120.00, 'https://drive.google.com/file/d/1SkeH4duci7OTtvUTB3FzrPKvgtvrajWD/view?usp=drive_link'),
  (130, '2020-12-23', 62045.65, 'https://drive.google.com/file/d/11rthOCg0-B0iL93I-7LTwSzw52wgYb2o/view?usp=drive_link'),
  (131, '2020-10-27', 50.00, 'https://drive.google.com/file/d/1SkeH4duci7OTtvUTB3FzrPKvgtvrajWD/view?usp=drive_link'),
  (133, '2020-10-30', 120.00, 'https://drive.google.com/file/d/1SkeH4duci7OTtvUTB3FzrPKvgtvrajWD/view?usp=drive_link'),
  (134, '2020-11-07', 177.00, 'https://drive.google.com/file/d/1NcfxLRvO822qpmoThp8pnMWR7FrMpDcW/view?usp=drive_link'),
  (135, '2020-11-09', 240.00, 'https://drive.google.com/file/d/1NcfxLRvO822qpmoThp8pnMWR7FrMpDcW/view?usp=drive_link'),
  (136, '2020-10-31', 120.00, 'https://drive.google.com/file/d/1YjGqivlJTfL14rb9r6jtuGNMaJ4tNrCe/view?usp=drive_link'),
  (137, '2020-11-17', 350.00, 'https://drive.google.com/file/d/1NcfxLRvO822qpmoThp8pnMWR7FrMpDcW/view?usp=drive_link'),
  (138, '2020-11-20', 1180.00, 'https://drive.google.com/file/d/1fLMh5nmFpXKmoITi-meGSO4SvTlzTANv/view?usp=drive_link'),
  (139, '2020-11-29', 350.00, 'https://drive.google.com/file/d/1NcfxLRvO822qpmoThp8pnMWR7FrMpDcW/view?usp=drive_link'),
  (140, '2020-11-30', 1180.00, 'https://drive.google.com/file/d/1fLMh5nmFpXKmoITi-meGSO4SvTlzTANv/view?usp=drive_link'),
  (141, '2020-12-03', 7019.44, 'https://drive.google.com/file/d/1LIUTdFSnyhq-jKtjC5gkTtARlF_Spc71/view?usp=drive_link'),
  (142, '2021-02-24', 26733.12, 'https://drive.google.com/file/d/1ov9J-l3UKPV4025iRRudcV-mejntVVUy/view?usp=drive_link'),
  (144, '2021-02-26', 5000.00, 'https://drive.google.com/file/d/1ov9J-l3UKPV4025iRRudcV-mejntVVUy/view?usp=drive_link'),
  (147, '2021-02-02', 37863.34, 'https://drive.google.com/file/d/195d2ezemkqFOrc-JYeI8jp1iG0dkodE8/view?usp=drive_link'),
  (148, '2021-08-02', 12273.89, 'https://drive.google.com/file/d/1Hhf8mBTiyfkMVzT0giefwyXeDtYBap6R/view?usp=drive_link'),
  (149, '2021-08-13', 14610.29, 'https://drive.google.com/file/d/1Hhf8mBTiyfkMVzT0giefwyXeDtYBap6R/view?usp=drive_link'),
  (150, '2021-04-12', 17863.34, 'https://drive.google.com/file/d/1XUtgnaulJe6gMPpP3_D6GqDLeimZCo05/view?usp=drive_link'),
  (150, '2021-05-11', 20000.00, 'https://drive.google.com/file/d/1Izwps5U4Q6TCkbAs7iS6DGv0Iql-yGWC/view?usp=drive_link'),
  (168, '2021-05-21', 11700.00, 'https://drive.google.com/file/d/1Izwps5U4Q6TCkbAs7iS6DGv0Iql-yGWC/view?usp=drive_link'),
  (174, '2021-05-18', 10538.39, 'https://drive.google.com/file/d/1Izwps5U4Q6TCkbAs7iS6DGv0Iql-yGWC/view?usp=drive_link'),
  (176, '2021-05-25', 2273.00, 'https://drive.google.com/file/d/1Izwps5U4Q6TCkbAs7iS6DGv0Iql-yGWC/view?usp=drive_link'),
  (177, '2021-06-14', 31460.00, 'https://drive.google.com/file/d/1DKcVcpAACsfxDe57APG114PrP-Hu3TdE/view?usp=drive_link'),
  (178, '2021-07-19', 31023.33, 'https://drive.google.com/file/d/15PuXetDgD9zV2B2ks-xX84fTSdK7XNbl/view?usp=drive_link'),
  (179, '2021-08-19', 34128.00, 'https://drive.google.com/file/d/1DTHxcHJfWscYSqhsGgBtCqzYan83GiZc/view?usp=drive_link'),
  (181, '2021-09-14', 57684.00, 'https://drive.google.com/file/d/1VoMn4EXz9jztQSZWglHwjSk__3NNubaX/view?usp=drive_link'),
  (184, '2021-09-10', 13366.56, 'https://drive.google.com/file/d/1VoMn4EXz9jztQSZWglHwjSk__3NNubaX/view?usp=drive_link'),
  (185, '2021-11-09', 16040.46, 'https://drive.google.com/file/d/1v3yY1ALJ93seCjYLcqxTW1Nt_QP5EKGZ/view?usp=drive_link'),
  (186, '2021-11-19', 7164.96, 'https://drive.google.com/file/d/1g4zV1jCeqAm7dEfpWuzBUZwsKayfaur1/view?usp=drive_link'),
  (188, '2021-12-09', 30892.00, 'https://drive.google.com/file/d/13cs4cSRbDfgkDaHcK_AyS5afqp1ARaGy/view?usp=drive_link'),
  (189, '2022-01-27', 30000.00, 'https://drive.google.com/file/d/1moSMYt3V0G-oMej4XJRQOA9ZYJb8nKzk/view?usp=drive_link'),
  (189, '2022-02-02', 20000.00, 'https://drive.google.com/file/d/10Qjl6-MCkNyzxb9vKPyLjDEmvnUlblNJ/view?usp=drive_link'),
  (191, '2022-01-18', 12831.97, 'https://drive.google.com/file/d/1KnxUMJb_Bgod_G5LjT3nGlZ31dizc3_y/view?usp=drive_link'),
  (194, '2022-02-25', 38577.47, 'https://drive.google.com/file/d/13BY25tIQUQIpbW-M2Oo-CqPET92e4JJ5/view?usp=drive_link'),
  (195, '2022-04-11', 1485.40, 'https://drive.google.com/file/d/1kJdBc9l_ATb7EI67WovzBOioo-ftwJTD/view?usp=drive_link'),
  (196, '2022-03-22', 4400.00, 'https://drive.google.com/file/d/1iqNaE6pGoQd-8Ke-EOrfw97ragXLnFdg/view?usp=drive_link'),
  (197, '2022-04-01', 9624.48, 'https://drive.google.com/file/d/1QODYPQaOixA13_1ARLHxS_MOxFM-r3Rw/view?usp=drive_link'),
  (198, '2022-05-15', 9644.37, 'https://drive.google.com/file/d/19xZtWSj1KrLXRr6JUm1pYvZxuYF6kcBf/view?usp=drive_link'),
  (199, '2022-04-19', 5756.92, 'https://drive.google.com/file/d/1kJdBc9l_ATb7EI67WovzBOioo-ftwJTD/view?usp=drive_link'),
  (200, '2022-06-14', 24441.36, 'https://drive.google.com/file/d/1fYPOR4_JOUrjZg52c9wx3I6oR4K6V3rC/view?usp=drive_link'),
  (201, '2022-07-25', 17563.98, 'https://drive.google.com/file/d/1XtPurRHK47MxakC6ZoC3rEC7p0iSqbmS/view?usp=drive_link'),
  (202, '2022-06-17', 19247.95, 'https://drive.google.com/file/d/1fYPOR4_JOUrjZg52c9wx3I6oR4K6V3rC/view?usp=drive_link'),
  (203, '2022-06-16', 12500.00, 'https://drive.google.com/file/d/1fYPOR4_JOUrjZg52c9wx3I6oR4K6V3rC/view?usp=drive_link'),
  (204, '2023-02-06', 25494.36, 'https://drive.google.com/file/d/1IbIY0fDFam2oFRkz0xGueWBthM6DJ1Hn/view?usp=drive_link'),
  (206, '2022-08-19', 66832.82, 'https://drive.google.com/file/d/1b1aqme1gAvNhKcdyrspUElyKZdrmCEWn/view?usp=drive_link'),
  (207, '2022-08-04', 6160.00, 'https://drive.google.com/file/d/1b1aqme1gAvNhKcdyrspUElyKZdrmCEWn/view?usp=drive_link'),
  (208, '2022-10-17', 17814.37, 'https://drive.google.com/file/d/1l8p7Lmzea-0eIccusvQEmo6KltAK1t0a/view?usp=drive_link'),
  (209, '2022-10-06', 12087.20, 'https://drive.google.com/file/d/1DrsKOr1ZagPVQLIPgdWyUHZi0gdipIoF/view?usp=drive_link'),
  (210, '2022-10-18', 4984.00, 'https://drive.google.com/file/d/1l8p7Lmzea-0eIccusvQEmo6KltAK1t0a/view?usp=drive_link'),
  (211, '2022-12-14', 8057.80, 'https://drive.google.com/file/d/1P3fT27yzhtW9UFvdtmmPR3SPb51idES8/view?usp=drive_link'),
  (212, '2022-11-28', 10586.34, 'https://drive.google.com/file/d/1kjV8TZ7nE2IkQjAYTVaKwraplyhyXW_U/view?usp=drive_link'),
  (214, '2022-11-08', 10747.00, 'https://drive.google.com/file/d/1kjV8TZ7nE2IkQjAYTVaKwraplyhyXW_U/view?usp=drive_link'),
  (215, '2023-02-21', 38577.47, 'https://drive.google.com/file/d/1IbIY0fDFam2oFRkz0xGueWBthM6DJ1Hn/view?usp=drive_link'),
  (216, '2022-12-09', 13360.14, 'https://drive.google.com/file/d/1P3fT27yzhtW9UFvdtmmPR3SPb51idES8/view?usp=drive_link'),
  (217, '2023-01-27', 24024.00, 'https://drive.google.com/file/d/1M0s3scvEhFgLKDk1w6gdDLoaPiJw3ctJ/view?usp=drive_link'),
  (218, '2023-02-13', 8956.20, 'https://drive.google.com/file/d/1DGlOY84N2yg6q-VmNKowGggjw0fR7Osn/view?usp=drive_link'),
  (219, '2023-03-08', 8956.20, 'https://drive.google.com/file/d/18_yvOMpP_W_nr3zUeTHtu8ibS2CzK3nY/view?usp=drive_link'),
  (221, '2023-03-20', 14775.57, 'https://drive.google.com/file/d/18_yvOMpP_W_nr3zUeTHtu8ibS2CzK3nY/view?usp=drive_link'),
  (224, '2023-05-15', 15892.82, 'https://drive.google.com/file/d/1inr853l7qSIcq0NWACU8qHuG9S8GgeXJ/view?usp=drive_link'),
  (226, '2023-08-18', 27458.74, 'https://drive.google.com/file/d/1G_zRmxqygCnjQ_pBom7ylx_ot0T-zRo0/view?usp=drive_link'),
  (227, '2023-08-08', 55624.87, 'https://drive.google.com/file/d/1v1TDhsUuEYeO-pab3k_pTFYaTu1a7dnK/view?usp=drive_link'),
  (228, '2023-09-28', 14093.16, 'https://drive.google.com/file/d/1J98lm8PCjX8a2QzrNEA4J9rxtnSvjl_K/view?usp=drive_link'),
  (230, '2023-10-30', 18790.89, 'https://drive.google.com/file/d/1RtGPH0chOLmMtvboh1IJy2XRp3V6cRPW/view?usp=drive_link'),
  (231, '2023-11-09', 14093.16, 'https://drive.google.com/file/d/1NKJysy4wD4maQ4v_4DfxeIXclUXMy6Cc/view?usp=drive_link'),
  (232, '2023-11-13', 1416.00, 'https://drive.google.com/file/d/1HhLyTXaToWQRARE-rmO4JpHCij9Q5lvw/view?usp=drive_link'),
  (233, '2023-11-14', 200.00, 'https://drive.google.com/file/d/1HhLyTXaToWQRARE-rmO4JpHCij9Q5lvw/view?usp=drive_link'),
  (235, '2023-11-29', 2346.80, 'https://drive.google.com/file/d/1HhLyTXaToWQRARE-rmO4JpHCij9Q5lvw/view?usp=drive_link'),
  (236, '2023-12-18', 14138.03, 'https://drive.google.com/file/d/167pzPlIfdvjtr_14nBfPUHau258GHAGT/view?usp=drive_link'),
  (237, '2024-01-15', 18850.70, 'https://drive.google.com/file/d/1q5GhySYTQdd8SXK6kcJjwtmNG7q8iPIU/view?usp=drive_link'),
  (238, '2024-02-09', 14138.03, 'https://drive.google.com/file/d/18E5ggaU1gudZdvf8T0do3s3EirxSPbS9/view?usp=drive_link'),
  (239, '2024-04-06', 15843.00, 'https://drive.google.com/file/d/1rzJS1JrdkVSmtmphhy7Icnt4qNS7pOk3/view?usp=drive_link'),
  (240, '2024-04-29', 4380.03, 'https://drive.google.com/file/d/1ytOzNwh2FWgaw7CaH2UfsNpNZXIjHPi6/view?usp=drive_link'),
  (245, '2024-05-30', 2000.00, 'https://drive.google.com/file/d/18qZKZDkZOyS9iEtle4bp-m-Mi4-yhpan/view?usp=drive_link'),
  (246, '2024-06-10', 2361.00, 'https://drive.google.com/file/d/1x1y9v53fGyzWreAHhQ3aNUVhw0Q4PRVV/view?usp=drive_link'),
  (247, '2024-07-03', 4154.00, 'https://drive.google.com/file/d/1aBHKyCIHXKQ4Sq5rTD_v2jwH32jQMyr8/view?usp=drive_link'),
  (248, '2024-07-18', 2000.00, 'https://drive.google.com/file/d/1aBHKyCIHXKQ4Sq5rTD_v2jwH32jQMyr8/view?usp=drive_link'),
  (248, '2024-12-10', 1115.00, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (249, '2024-07-25', 6415.98, 'https://drive.google.com/file/d/1aBHKyCIHXKQ4Sq5rTD_v2jwH32jQMyr8/view?usp=drive_link'),
  (250, '2024-08-16', 20768.00, 'https://drive.google.com/file/d/1YaRFDlcueI5vc8ytlJ7o8Rb6Wk0lXZQE/view?usp=drive_link'),
  (251, '2024-09-03', 1588.40, 'https://drive.google.com/file/d/1M8rFhH9a9FHKFbWBavnJPfQfnG2zukVn/view?usp=drive_link'),
  (254, '2024-09-12', 820.00, 'https://drive.google.com/file/d/1M8rFhH9a9FHKFbWBavnJPfQfnG2zukVn/view?usp=drive_link'),
  (255, '2024-09-20', 1000.00, 'https://drive.google.com/file/d/1M8rFhH9a9FHKFbWBavnJPfQfnG2zukVn/view?usp=drive_link'),
  (256, '2024-10-04', 1000.00, 'https://drive.google.com/file/d/1Yit2VjoChyNkXhVj3GSbTNAjn259DQjv/view?usp=drive_link'),
  (257, '2024-10-06', 3520.00, 'https://drive.google.com/file/d/1NShYHrR8RYKo76vCs-61egv9AlVwsya4/view?usp=drive_link'),
  (258, '2024-10-15', 2640.00, 'https://drive.google.com/file/d/1NShYHrR8RYKo76vCs-61egv9AlVwsya4/view?usp=drive_link'),
  (259, '2024-10-22', 927.20, 'https://drive.google.com/file/d/1Yit2VjoChyNkXhVj3GSbTNAjn259DQjv/view?usp=drive_link'),
  (260, '2024-11-07', 2200.00, 'https://drive.google.com/file/d/1TXpFak4EiSIq3oHthnpHK3FC6Y3ZnLnc/view?usp=drive_link'),
  (261, '2024-11-16', 4404.10, 'https://drive.google.com/file/d/1TXpFak4EiSIq3oHthnpHK3FC6Y3ZnLnc/view?usp=drive_link'),
  (263, '2024-12-13', 2539.00, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (264, '2024-12-03', 4000.00, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (265, '2024-12-17', 2433.09, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (266, '2024-12-17', 1628.00, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (268, '2024-12-31', 7392.00, 'https://drive.google.com/file/d/1V-q2l7GTTfsrLhs7b0l6EV-6Ey3BynS1/view?usp=drive_link'),
  (269, '2025-01-27', 3236.80, 'https://drive.google.com/file/d/1VSkR32Z62aXLH_vNAPdw5mW8zUrYX8Bx/view?usp=drive_link'),
  (270, '2024-11-05', 2500.00, 'https://drive.google.com/file/d/1TXpFak4EiSIq3oHthnpHK3FC6Y3ZnLnc/view?usp=drive_link'),
  (270, '2025-02-10', 2340.00, 'https://drive.google.com/file/d/1rHg9VulMBKqBMeHORdseGf-hCdCfO_t-/view?usp=drive_link'),
  (271, '2025-03-07', 37480.01, 'https://drive.google.com/file/d/16bMBJojE9l6vCjg5dwBKoi60RTh1vKHT/view?usp=drive_link'),
  (273, '2025-03-26', 3115.00, 'https://drive.google.com/file/d/16bMBJojE9l6vCjg5dwBKoi60RTh1vKHT/view?usp=drive_link'),
  (277, '2025-04-09', 3427.00, 'https://drive.google.com/file/d/1uUgNTWmB1XeCBlLZ8m_eL0-T9wcOBFWD/view?usp=drive_link'),
  (280, '2025-05-02', 6853.00, 'https://drive.google.com/file/d/1VVO7vWGopYCB0q9VaTMTLs7lt6J0BG3n/view?usp=drive_link'),
  (282, '2025-05-23', 15717.48, 'https://drive.google.com/file/d/1VVO7vWGopYCB0q9VaTMTLs7lt6J0BG3n/view?usp=drive_link'),
  (284, '2025-06-09', 2360.00, 'https://drive.google.com/file/d/1lwd40ZXVSGVlzFR7KPHJjrdJWY_W9M1l/view?usp=drive_link'),
  (285, '2025-06-09', 590.00, 'https://drive.google.com/file/d/1lwd40ZXVSGVlzFR7KPHJjrdJWY_W9M1l/view?usp=drive_link'),
  (286, '2025-07-08', 17700.00, 'https://drive.google.com/file/d/1dKdr-FwcfGZmmwNlBJzavc0yFDUX--UT/view?usp=drive_link'),
  (287, '2025-06-09', 2360.00, 'https://drive.google.com/file/d/1lwd40ZXVSGVlzFR7KPHJjrdJWY_W9M1l/view?usp=drive_link'),
  (288, '2025-06-30', 10620.00, 'https://drive.google.com/file/d/1lwd40ZXVSGVlzFR7KPHJjrdJWY_W9M1l/view?usp=drive_link'),
  (289, '2025-07-01', 20635.10, 'https://drive.google.com/file/d/1dKdr-FwcfGZmmwNlBJzavc0yFDUX--UT/view?usp=drive_link'),
  (290, '2025-07-01', 37480.01, 'https://drive.google.com/file/d/1dKdr-FwcfGZmmwNlBJzavc0yFDUX--UT/view?usp=drive_link'),
  (291, '2025-07-08', 15215.00, 'https://drive.google.com/file/d/1dKdr-FwcfGZmmwNlBJzavc0yFDUX--UT/view?usp=drive_link'),
  (292, '2025-08-15', 19019.00, 'https://drive.google.com/file/d/1fydjzHMptyzaGNFBC_Z0MGmSpvQXhK5y/view?usp=drive_link'),
  (293, '2025-09-20', 13207.18, 'https://drive.google.com/file/d/1Tozt6mVBq979CZbG_to3fXvo00cISrJX/view?usp=drive_link'),
  (295, '2025-09-21', 7080.00, 'https://drive.google.com/file/d/1nAPE7Lzyzerg2RlW2wceQ_a_WVtH-f4B/view?usp=drive_link'),
  (296, '2025-09-23', 2077.00, 'https://drive.google.com/file/d/1Tozt6mVBq979CZbG_to3fXvo00cISrJX/view?usp=drive_link'),
  (299, '2025-11-17', 36820.03, 'https://drive.google.com/file/d/1dKOabrSti7QrTL9Xlr1-vMrk_o0yfuLX/view?usp=drive_link'),
  (300, '2025-09-19', 15000.00, 'https://drive.google.com/file/d/1nAPE7Lzyzerg2RlW2wceQ_a_WVtH-f4B/view?usp=drive_link'),
  (301, '2025-11-11', 18305.00, 'https://drive.google.com/file/d/1dKOabrSti7QrTL9Xlr1-vMrk_o0yfuLX/view?usp=drive_link'),
  (302, '2025-11-20', 5192.00, 'https://drive.google.com/file/d/1bG89eATNW3xUFK5R6l6yfPf8I-yPdrGk/view?usp=drive_link'),
  (303, '2025-11-17', 5984.02, 'https://drive.google.com/file/d/1bG89eATNW3xUFK5R6l6yfPf8I-yPdrGk/view?usp=drive_link'),
  (304, '2025-12-22', 74960.03, 'https://drive.google.com/file/d/1MqVdWdtaH5U65XPAU77A_LgQQReuxyzZ/view?usp=drive_link'),
  (305, '2025-12-23', 20000.00, 'https://drive.google.com/file/d/10hhwDgu9ckjwP5z1d-08ftYDjBSt5fFK/view?usp=drive_link'),
  (306, '2026-01-16', 4400.00, 'https://drive.google.com/file/d/1GQVlnZ9ws8T3dlGXpnfBTOSytdyiaowc/view?usp=drive_link'),
  (307, '2026-01-26', 8800.00, 'https://drive.google.com/file/d/1GQVlnZ9ws8T3dlGXpnfBTOSytdyiaowc/view?usp=drive_link'),
  (309, '2026-02-10', 17653.00, 'https://drive.google.com/file/d/15a0FKF_f0dMavEe5pWaudF8eUjio-QKT/view?usp=drive_link'),
  (310, '2026-03-10', 10000.00, 'https://drive.google.com/file/d/1HX0ASX0X2BaVp60wMi2UNAhonj_anJ1U/view?usp=drive_link'),
  (310, '2026-04-10', 10000.00, 'https://drive.google.com/file/d/1ddK1Twsf3UccFnPR5FyDypLPZtpUu6Ci/view?usp=drive_link'),
  (311, '2026-03-17', 29920.00, 'https://drive.google.com/file/d/1lihj882jhvXqc_wpr3Sjiy9ubHKHrPsj/view?usp=drive_link'),
  (312, '2026-04-07', 13637.41, 'https://drive.google.com/file/d/1ltvhusds1hT6i1Pl19GaL663fYLARjny/view?usp=drive_link'),
  (313, '2024-12-15', 8382.00, 'https://drive.google.com/file/d/1nhMX_EFjhczDhB0OM6bxAlmz7JgAZXJ1/view?usp=drive_link'),
  (314, '2025-06-09', 10000.00, 'https://drive.google.com/file/d/1lwd40ZXVSGVlzFR7KPHJjrdJWY_W9M1l/view?usp=drive_link'),
  (315, '2026-04-20', 17653.00, 'https://drive.google.com/file/d/1ltvhusds1hT6i1Pl19GaL663fYLARjny/view?usp=drive_link'),
  (316, '2026-05-06', 44000.00, 'https://drive.google.com/file/d/1VSdvVMVR1kD_G13H69xSdxdHSyveBHu-/view?usp=drive_link'),
  (317, '2026-06-01', 7500.00, 'https://drive.google.com/file/d/1iQMI6LRsuBn77FEnjXEwjeCgtOx4XPbE/view?usp=drive_link'),
  (318, '2026-06-18', 10560.00, 'https://drive.google.com/file/d/1iQMI6LRsuBn77FEnjXEwjeCgtOx4XPbE/view?usp=drive_link'),
  (319, '2026-07-02', 22000.00, 'https://drive.google.com/file/d/1LxwuoBCi_JKjQ8e8HM84PRYm_k0FUg3L/view?usp=drive_link'),
  (320, '2026-07-14', 13200.00, 'https://drive.google.com/file/d/1LxwuoBCi_JKjQ8e8HM84PRYm_k0FUg3L/view?usp=drive_link'),
  (321, '2026-08-07', 11220.00, 'https://drive.google.com/file/d/12QRLPymH6MsX_gnk9GhueohcwvK3yHzj/view?usp=drive_link'),
  (322, '2026-07-22', 30000.00, 'https://drive.google.com/file/d/1LxwuoBCi_JKjQ8e8HM84PRYm_k0FUg3L/view?usp=drive_link');

-- Cada voucher corresponde a un único pago de su factura (si la factura existe).
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1
      FROM tmp_voucher v
      JOIN comprobantespago cp ON cp.Serie = 'E001' AND cp.Correlativo = v.Correlativo
      JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
     WHERE (SELECT COUNT(*)
              FROM pagosfactura pf
              JOIN depositosbanco d ON d.IdDepositoBancario = pf.IdDepositoBancario
             WHERE pf.IdComprobante = cp.IdComprobante
               AND d.FechaAbono = v.FechaAbono
               AND pf.MontoAplicado = v.Monto) <> 1),
  'H-09: un voucher no corresponde a un único pago de su factura.');

DROP TEMPORARY TABLE IF EXISTS tmp_deposito;
CREATE TEMPORARY TABLE tmp_deposito (
  IdDeposito INT           NOT NULL PRIMARY KEY,
  Registro   VARCHAR(100)  NOT NULL,
  Enlace     VARCHAR(1000) NOT NULL
) ENGINE=InnoDB;

INSERT INTO tmp_deposito (IdDeposito, Registro, Enlace)
SELECT d.IdDepositoBancario,
       CONCAT('deposito ', d.IdDepositoBancario, ' (01-E001-', v.Correlativo, ')'),
       v.Enlace
  FROM tmp_voucher v
  JOIN comprobantespago cp ON cp.Serie = 'E001' AND cp.Correlativo = v.Correlativo
  JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
  JOIN pagosfactura pf ON pf.IdComprobante = cp.IdComprobante
  JOIN depositosbanco d ON d.IdDepositoBancario = pf.IdDepositoBancario
 WHERE d.FechaAbono = v.FechaAbono
   AND pf.MontoAplicado = v.Monto
   AND d.HipervinculoVoucher IS NULL;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '020', 'H-09', 'depositosbanco', Registro, 'HipervinculoVoucher', NULL, Enlace FROM tmp_deposito;

UPDATE depositosbanco d
  JOIN tmp_deposito t ON t.IdDeposito = d.IdDepositoBancario
   SET d.HipervinculoVoucher = t.Enlace;

DROP TEMPORARY TABLE tmp_deposito;
DROP TEMPORARY TABLE tmp_voucher;

COMMIT;
