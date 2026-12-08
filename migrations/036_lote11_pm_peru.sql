-- =============================================================================
-- 036_lote11_pm_peru.sql
--
-- Objetivo : lote 11, carpeta CONTRATOS/PM PERU: PROJECT MANAGEMENT PERU S.A.C (RUC
--            20506559201), con los datos que Eleazar verificó el 2026-12-08 en sus 4 órdenes
--            de servicio, los PDF de SUNAT de sus 18 facturas y 5 NC y sus 13 constancias SPOT.
--            Diagnóstico previo: docs/db/verificacion_lote11_pm_peru.sql (solo lectura).
--
--   Caso 1: OS-061-2017, Lircay - Lagunillas (proyecto «LIRCAY-LAGUNILLAS»).
--   Caso 2: OS-016-2020, Pte. Pallar - Pte. Chagual (en el proyecto «PTE. PALLAR - CHAGUAL»,
--           compartido con el CONSORCIO VIAL LA LIBERTAD, que tiene allí otro servicio).
--   Caso 3: OS-0022-2021, carretera Emp. Ruta AN-111 - Llata - Tingo Chico (proyecto «LLATA»).
--   Caso 4: OS-040-2021, Nuevo Siasme - Saramiriza (proyecto «NUEVO SIASME PROYECTO
--           SARAMIRIZA»).
--
--   1. Proyectos (H-13): los casos 1, 3 y 4 conservan su ID y pasan a su nombre oficial, con
--      su ámbito (Huancavelica '09'; Áncash '02' y Huánuco '10'; Condorcanqui '0104' y
--      Manseriche '160703', como el proyecto del lote 2 en la misma carretera). El caso 2 pasa
--      a un proyecto nuevo de PAC (La Libertad, '13') con sus 3 facturas, con el mismo ID, y el
--      cliente deja el proyecto compartido, que queda intacto para el consorcio.
--   2. Contratos (H-14): las 4 órdenes de servicio, principales, sin fechas de inicio ni de fin,
--      con todas sus facturas (también las anuladas); las NC no se vinculan. El caso 3 queda
--      con S/ 106,300.00 facturados y S/ 248,700.00 por facturar (proyecto pospuesto).
--   3. Entregable: E001-141, -174 y -201 pasan de «Propuesta técnica» a «Servicio PAC»: sus
--      PDF facturan la ejecución del estudio (como los proyectos 69 y 70 en el lote 2).
--   4. H-12: E001-174 y E001-201 pasan a la dirección de Surco que usan los demás
--      comprobantes, y la duplicada (solo cambiaban los guiones) se desactiva sin borrarse.
--      E001-180 y la NC E001-47 siguen sin dirección: sus PDF no la imprimen (por eso se
--      anuló la factura).
--   5. H-05: la NC E001-54 se emitió por S/ 27,140.00 (valor de venta 23,000.00, según su
--      PDF), no por 27,141.18: se corrigen su valor de venta, su línea y el importe que anula
--      de E001-222. El facturado neto del cliente pasa de 202,315.08 a 202,316.26.
--   6. H-19: el motivo de las NC E001-9, E001-47 y E001-54 queda literal como en su PDF
--      (después de «/»), en la nota y en su línea.
--   7. H-29: 14 de las 18 facturas quedan con el literal de su PDF, tal como se emitió
--      («PE-38», «PRORGESO», «TRAMO_LIRCAY», «EMP, RUTA»...).
--   8. H-18 y H-31: E001-186 y E001-196 al contado; E001-201, -214, -218, -219, -222 y -223
--      al crédito, con la cuota de su PDF (8,956.20 en E001-218 y E001-219: el PDF descontó
--      la detracción sin redondear); E001-219, con la observación de su PDF. Las demás siguen
--      sin condición: sus PDF no la indican.
--   9. H-21: las 13 detracciones registradas: código 022, quién depositó (el cliente; GM en la
--      autodetracción de E001-15) y el número de operación de su constancia. E001-12 conserva
--      S/ 462.00 (su constancia es por S/ 461.64): la observación lo anota para el lote de
--      pagos. Quién depositó coincide con lo que la API ya deduce: ningún saldo cambia.
--   Sin cambios: la razón social (SUNAT imprime «S.A.C» sin punto), la línea (PAC), los
--   pagos, los depósitos, los ajustes, los saldos y ningún ID de cliente, proyecto,
--   comprobante ni depósito.
--
-- Antes de cambiar nada verifica el cliente por RUC, su facturado neto (el anterior o el
-- nuevo), sus pagos y sus ajustes; cada proyecto por su cliente y su nombre (actual u
-- oficial), su línea, sin otros clientes ni otra ubicación; el proyecto compartido por su
-- nombre, con otros clientes y sin contratos del cliente; los contratos (si ya existen, con
-- sus datos) y lo que dejan por facturar; que el cliente y sus proyectos solo tengan los
-- comprobantes del lote, con su entregable y sin otro contrato; las notas de crédito y sus
-- facturas; la NC por corregir y su motivo; las descripciones, las direcciones, la condición,
-- las cuotas, la observación y las detracciones con su valor anterior (o el nuevo). Si algo
-- no coincide, se detiene sin cambios. Sin el cliente (p. ej. una base nueva) no hace nada.
--
-- Cada cambio queda en sis_correccion_historica y en aud_evento (usuario
-- «sistema:migracion_036», visible en la página de Auditoría).
-- Fecha    : 2026-12-08
-- Reversión: según la bitácora (Migracion = '036'): restaurar los nombres, las direcciones,
--            el entregable, los importes y motivos de las NC, las descripciones, la condición,
--            la observación y las detracciones; volver E001-141, -174 y -201 al proyecto
--            compartido (con el cliente vinculado de nuevo); borrar las cuotas, los 4
--            contratos (desvinculando antes sus facturas), las ubicaciones y el proyecto nuevo
--            con su cliente.
-- =============================================================================

START TRANSACTION;

-- ----------------------------------------------------------------------------- datos

DROP TEMPORARY TABLE IF EXISTS tmp_pm_cliente;
CREATE TEMPORARY TABLE tmp_pm_cliente (
  Ruc          CHAR(11)      NOT NULL PRIMARY KEY,
  NetoAnterior DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente antes de corregir la NC',
  NetoNuevo    DECIMAL(18,2) NOT NULL COMMENT 'Facturado neto del cliente con la NC corregida'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_cliente (Ruc, NetoAnterior, NetoNuevo) VALUES
  ('20506559201', 202315.08, 202316.26);

-- Un proyecto por caso: el actual (por su nombre) o, sin nombre actual, uno nuevo. El neto es
-- el facturado neto esperado de sus documentos, con la NC corregida.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_proyecto;
CREATE TEMPORARY TABLE tmp_pm_proyecto (
  Caso          TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  NombreActual  VARCHAR(500)     NULL COMMENT 'NULL: el caso pasa a un proyecto nuevo',
  NombreOficial VARCHAR(500)     NOT NULL,
  Linea         VARCHAR(20)      NOT NULL COMMENT 'No cambia en los existentes: se verifica',
  Neto          DECIMAL(18,2)    NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_proyecto (Caso, NombreActual, NombreOficial, Linea, Neto) VALUES
  (1, 'LIRCAY-LAGUNILLAS', 'Elaboración del Plan de Compensación y Reasentamiento Involuntario (PACRI) - Estudio de Preinversión a Nivel de Perfil de la Carretera Huancavelica - Emp. PE-3S, Tramo: Lircay - Lagunillas - Emp. Ruta PE-3S', 'PAC', 15388.11),
  (2, NULL, 'Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Pte. Pallar - Pte. Chagual', 'PAC', 39918.15),
  (3, 'LLATA', 'Estudio de Afectaciones Prediales - Estudio Definitivo: Rehabilitación y Mejoramiento de la Carretera Emp. Ruta AN-111 - Huamanín - Progreso - Poque - Llata - Cochapata (Túnel Tantamayo) - Nuevas Flores - Quivilla - Tingo Chico', 'PAC', 106300.00),
  (4, 'NUEVO SIASME PROYECTO SARAMIRIZA', 'Estudio de Afectaciones Prediales - Estudio de Preinversión a Nivel de Perfil de la Carretera Nuevo Siasme - Saramiriza', 'PAC', 40710.00);

-- Proyecto compartido del que sale el caso 2: el cliente deja de estar vinculado; su nombre,
-- su línea, sus otros clientes y sus comprobantes no cambian.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_compartido;
CREATE TEMPORARY TABLE tmp_pm_compartido (
  Caso   TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Nombre VARCHAR(500)     NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_compartido (Caso, Nombre) VALUES
  (2, 'PTE. PALLAR - CHAGUAL');

-- Ámbito: Huancavelica; La Libertad; Áncash y Huánuco; Condorcanqui (Amazonas) y Manseriche
-- (Datem del Marañón, Loreto), igual que el proyecto 70 de CESEL en la misma carretera.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_ubicacion;
CREATE TEMPORARY TABLE tmp_pm_ubicacion (
  Caso         TINYINT UNSIGNED NOT NULL,
  CodigoUbigeo VARCHAR(6)       NOT NULL,
  PRIMARY KEY (Caso, CodigoUbigeo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_ubicacion (Caso, CodigoUbigeo) VALUES
  (1, '09'),
  (2, '13'),
  (3, '02'),
  (3, '10'),
  (4, '0104'),
  (4, '160703');

-- Órdenes de servicio: importe con IGV y lo que dejan por facturar frente a sus facturas (con
-- la NC corregida).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_contrato;
CREATE TEMPORARY TABLE tmp_pm_contrato (
  Caso             TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Numero           VARCHAR(150)     NOT NULL,
  Objeto           VARCHAR(2000)    NOT NULL,
  FechaSuscripcion DATE             NOT NULL,
  FechaInicio      DATE             NULL,
  FechaFin         DATE             NULL,
  ImporteTotal     DECIMAL(18,2)    NOT NULL,
  PorFacturar      DECIMAL(18,2)    NOT NULL COMMENT 'Control: importe menos el facturado neto de sus facturas',
  Observacion      VARCHAR(500)     NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_contrato (Caso, Numero, Objeto, FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, PorFacturar, Observacion) VALUES
  (1, 'OS-061-2017', 'Elaboración del Plan de Compensación y Reasentamiento Involuntario (PACRI) para el Proyecto: Estudio de Preinversión a Nivel de Perfil de la Carretera Huancavelica - Emp. PE-3S, Tramo: Lircay - Lagunillas - Emp. Ruta PE-3S', '2017-10-19', NULL, NULL, 15388.12, 0.01, 'Orden de Servicio N° 061-2017 (formato F-CO-004, Propuesta Económica 0101004-PTE-16-007). Plazo: BIF 15 días desde inicio, IF 7 días tras aprobación BIF. Pagos: 30% firma, 20% avance, 30% informe componente, 20% aprobación Provías. Suscrita bajo razón social anterior Geogismap Proyectos S.A.C. (RUC 20555841095).'),
  (2, 'OS-016-2020', 'Estudio de Afectaciones Prediales para el Proyecto: Estudio de Pre Inversión a Nivel de Perfil de la Carretera Pte. Pallar - Pte. Chagual', '2020-12-01', NULL, NULL, 39918.17, 0.02, 'Orden de Servicio N° 016-2020 (formato F-CO-004). Plazo: 40 días calendario. Pagos: 20% inicio (7,983.63), 30% informe de avance a 14 d (11,975.45), 40% informe a presentar a Provías (15,967.27), 10% aprobación final Provías (3,991.82).'),
  (3, 'OS-0022-2021', 'Estudio de Afectaciones Prediales para el Estudio Definitivo: Rehabilitación y Mejoramiento de la Carretera Emp. Ruta AN-111 - Huamanín - Progreso - Poque - Llata - Cochapata (Túnel Tantamayo) - Nuevas Flores - Quivilla - Tingo Chico', '2021-06-10', NULL, NULL, 355000.00, 248700.00, 'Orden de Servicio N° 0022-2021 (formato F-CO-004; citada como OT 0022-2021 en facturas). Plazo: 210 días calendario. 8 hitos por S/ 355,000.00 inc. IGV. Proyecto inconcluso/pospuesto (ver NC E001-55); facturado neto S/ 106,300.00 (29.94 %).'),
  (4, 'OS-040-2021', 'Estudio de Afectaciones Prediales para el Proyecto: Estudio de Pre Inversión a Nivel de Perfil de la Carretera Nuevo Siasme - Saramiriza', '2021-11-16', NULL, NULL, 40710.00, 0.00, 'Orden de Servicio N° 040-2021 (formato F-CO-004). Plazo: 40 días calendario. Pagos: 20% inicio (8,142.00), 30% avance 14 d (12,213.00), 40% entrega informe Provías (16,284.00), 10% aprobación final Provías (4,071.00). El 3er y 4to pago (20,355.00) se facturaron en dos mitades de 10,177.50.');

-- Todos los comprobantes del cliente, con su caso, el entregable de sus líneas (el anterior y
-- el nuevo) y si se vinculan al contrato (las facturas, también las anuladas).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_comprobante;
CREATE TEMPORARY TABLE tmp_pm_comprobante (
  CodigoSunat        CHAR(2)          NOT NULL,
  Serie              CHAR(4)          NOT NULL,
  Correlativo        INT              NOT NULL,
  Caso               TINYINT UNSIGNED NOT NULL,
  Linea              VARCHAR(20)      NOT NULL,
  EntregableAnterior VARCHAR(30)      NOT NULL,
  Entregable         VARCHAR(30)      NOT NULL,
  Vincular           TINYINT UNSIGNED NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_comprobante (CodigoSunat, Serie, Correlativo, Caso, Linea, EntregableAnterior, Entregable, Vincular) VALUES
  ('01', 'E001', 12, 1, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 15, 1, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 53, 1, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 54, 1, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 128, 1, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('07', 'E001', 9, 1, 'PAC', 'GENERAL', 'GENERAL', 0),
  ('07', 'E001', 10, 1, 'PAC', 'GENERAL', 'GENERAL', 0),
  ('01', 'E001', 141, 2, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 1),
  ('01', 'E001', 174, 2, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 1),
  ('01', 'E001', 201, 2, 'PAC', 'PROPUESTA_TECNICA', 'GENERAL', 1),
  ('01', 'E001', 177, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 180, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 181, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 196, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 222, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 223, 3, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('07', 'E001', 47, 3, 'PAC', 'GENERAL', 'GENERAL', 0),
  ('07', 'E001', 54, 3, 'PAC', 'GENERAL', 'GENERAL', 0),
  ('07', 'E001', 55, 3, 'PAC', 'GENERAL', 'GENERAL', 0),
  ('01', 'E001', 186, 4, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 214, 4, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 218, 4, 'PAC', 'GENERAL', 'GENERAL', 1),
  ('01', 'E001', 219, 4, 'PAC', 'GENERAL', 'GENERAL', 1);

-- Notas de crédito y la factura que anula cada una, con el importe que anulan (el anterior y
-- el de su PDF: solo cambia el de E001-54).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_nota;
CREATE TEMPORARY TABLE tmp_pm_nota (
  Serie              CHAR(4)       NOT NULL,
  Correlativo        INT           NOT NULL,
  SerieFactura       CHAR(4)       NOT NULL,
  CorrelativoFactura INT           NOT NULL,
  CodigoTipoNota     CHAR(2)       NOT NULL,
  MontoAnterior      DECIMAL(18,2) NOT NULL,
  MontoAfectado      DECIMAL(18,2) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_nota (Serie, Correlativo, SerieFactura, CorrelativoFactura, CodigoTipoNota, MontoAnterior, MontoAfectado) VALUES
  ('E001', 9, 'E001', 53, '01', 4616.44, 4616.44),
  ('E001', 10, 'E001', 54, '01', 3077.62, 3077.62),
  ('E001', 47, 'E001', 180, '01', 65550.00, 65550.00),
  ('E001', 54, 'E001', 222, '01', 27141.18, 27140.00),
  ('E001', 55, 'E001', 223, '01', 23000.01, 23000.01);

-- H-05: importe de la NC según su PDF (una sola línea, cantidad 1, por el valor de venta).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_nota_importe;
CREATE TEMPORARY TABLE tmp_pm_nota_importe (
  Serie              CHAR(4)           NOT NULL,
  Correlativo        INT               NOT NULL,
  Orden              SMALLINT UNSIGNED NOT NULL,
  ValorVentaAnterior DECIMAL(18,2)     NOT NULL,
  ValorVentaNuevo    DECIMAL(18,2)     NOT NULL,
  TotalNuevo         DECIMAL(18,2)     NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_nota_importe (Serie, Correlativo, Orden, ValorVentaAnterior, ValorVentaNuevo, TotalNuevo) VALUES
  ('E001', 54, 1, 23001.00, 23000.00, 27140.00);

-- H-19: motivo literal del PDF (después de «/»), en la nota y en su línea (que lo repite).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_motivo;
CREATE TEMPORARY TABLE tmp_pm_motivo (
  Serie       CHAR(4)       NOT NULL,
  Correlativo INT           NOT NULL,
  Anterior    VARCHAR(1000) NOT NULL,
  Nuevo       VARCHAR(1000) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_motivo (Serie, Correlativo, Anterior, Nuevo) VALUES
  ('E001', 9, 'ANULACIÓN DE LA OPERACIÓN / PM PERU NO TIENE APROBACION DE FONDOS PARA EFECTUAR ESTE PAGO', 'ANULACIÓN DE LA OPERACIÓN / PM PERU NO TIENE APROBACION DE FONDOS PARA ESTE PAGO'),
  ('E001', 47, 'ANULA OPERACION / ERROR DIRECCION', 'ANULA OPERACION / ERROR EN DIRECCION'),
  ('E001', 54, 'ANULACION DE LA OPERACIÓN / ERROR EN EL MONTO ASIGNADO', 'ANULACION DE LA OPERACIÓN / ERROR EN EL MONTO CONSIGANDO');

-- Descripción literal del PDF de SUNAT (H-29), con la anterior exacta. E001-15, -141, -174 y
-- -201 ya coinciden con su PDF.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_descripcion;
CREATE TEMPORARY TABLE tmp_pm_descripcion (
  CodigoSunat CHAR(2)           NOT NULL,
  Serie       CHAR(4)           NOT NULL,
  Correlativo INT               NOT NULL,
  Orden       SMALLINT UNSIGNED NOT NULL,
  Anterior    VARCHAR(2000)     NOT NULL,
  Nueva       VARCHAR(2000)     NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, Orden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_descripcion (CodigoSunat, Serie, Correlativo, Orden, Anterior, Nueva) VALUES
  ('01', 'E001', 12, 1, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38,TRAMO: LIRCAY-LAGUNILLAS-EMP. RUTA PE-38.', 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY-LAGUNILLAS-EMP. RUTA PE-38.'),
  ('01', 'E001', 53, 1, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP, RUTA PE - 39', 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP. RUTA PE-38 CORRESPONDE AL 3ER. PAGO SEGUN ORDEN DE SERVICIO NUMERO 061-2017.'),
  ('01', 'E001', 54, 1, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP, RUTA PE - 40', 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP. PE-38, TRAMO: LIRCAY - LAGUNILLAS - EMP. RUTA PE-38 CORRESPONDE AL 4TO. PAGO SEGUN ORDEN DE SERVICIO NUMERO 061-2017.'),
  ('01', 'E001', 128, 1, 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP.PE-38,TRAMO_LIRCAY-LAGUNILLAS-EMP.RUTA PE-38', 'ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DEL PROYECTO DE LA CARRETERA HUANCAVELICA-EMP.PE-38, TRAMO_LIRCAY-LAGUNILLAS-EMP.RUTA PE-38'),
  ('01', 'E001', 177, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)-NUEVAS FLORES-QUIVILLA-TINGO CHICO, 11% SEGUN OT 0022-2021'),
  ('01', 'E001', 180, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO,18% SEGUN OT 0022-2021'),
  ('01', 'E001', 181, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO,18% SEGUN OT 0022-2021'),
  ('01', 'E001', 186, 1, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA', 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA, PRIMER PAGO 20%'),
  ('01', 'E001', 196, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES.QUIVILLA-TINGO CHICO, PAGO A CUENTA'),
  ('01', 'E001', 214, 1, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA', 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA, SEGUNDO PAGO 40%'),
  ('01', 'E001', 218, 1, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA', 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME-SARAMIRIZA, 50% DE LOS PAGOS 3ER Y 4TO.'),
  ('01', 'E001', 219, 1, 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PREINVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME -SARAMIRIZA', 'ESTUDIO AFECTACIONES PREDIALES PARA EL PROYECTO ESTUDIO DE PRE INVERSION A NIVEL DE PERFIL DE LA CARRETERA NUEVO SIASME - SARAMIRIZA, PAGO FINAL DEL 50% DE LOS PAGOS 3ERO Y 4TO'),
  ('01', 'E001', 222, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACIÓN PREDIAL PARA LA REHABILITACIÓN Y MEJORAMIENTO - CARRETERA EMP. RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO) NUEVAS FLORES.QUIVILLA-TINGO CHICO'),
  ('01', 'E001', 223, 1, 'ESTUDIO AFECTACION PREDIAL PARA LA REHABILITACION Y MEJORAMIENTO CARRETERA EMP RUTA AN-111 HUAMANIN PRORGESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES-QUIVILLA-TINGO CHICO', 'ESTUDIO AFECTACIÓN PREDIAL PARA LA REHABILITACIÓN Y MEJORAMIENTO-CARRETERA EMP. RUTA AN-111 HUAMANIN- PROGRESO-POQUE-LLATA-COCHAPATA-(TUNEL TANTAMAYO)NUEVAS FLORES.QUIVILLA-TINGO CHICO');

-- H-12: comprobantes que pasan de la dirección duplicada a la que usan los demás (mismo texto
-- salvo los guiones), y la dirección que se desactiva.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_direccion;
CREATE TEMPORARY TABLE tmp_pm_direccion (
  CodigoSunat CHAR(2)      NOT NULL,
  Serie       CHAR(4)      NOT NULL,
  Correlativo INT          NOT NULL,
  Anterior    VARCHAR(500) NOT NULL,
  Nueva       VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_direccion (CodigoSunat, Serie, Correlativo, Anterior, Nueva) VALUES
  ('01', 'E001', 174, 'JR. MONTEROSA 239 URB.CHACARILLA DEL ESTANQUE DPTO. 401 A 1 CDRA DE WONG DE CHACARILLA LIMA LIMA SANTIAGO DE SURCO', 'JR. MONTEROSA 239 URB.CHACARILLA DEL ESTANQUE DPTO. 401 A 1 CDRA DE WONG DE CHACARILLA LIMA-LIMA-SANTIAGO DE SURCO'),
  ('01', 'E001', 201, 'JR. MONTEROSA 239 URB.CHACARILLA DEL ESTANQUE DPTO. 401 A 1 CDRA DE WONG DE CHACARILLA LIMA LIMA SANTIAGO DE SURCO', 'JR. MONTEROSA 239 URB.CHACARILLA DEL ESTANQUE DPTO. 401 A 1 CDRA DE WONG DE CHACARILLA LIMA-LIMA-SANTIAGO DE SURCO');

DROP TEMPORARY TABLE IF EXISTS tmp_pm_direccion_inactiva;
CREATE TEMPORARY TABLE tmp_pm_direccion_inactiva (
  Direccion VARCHAR(500) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_direccion_inactiva (Direccion) VALUES
  ('JR. MONTEROSA 239 URB.CHACARILLA DEL ESTANQUE DPTO. 401 A 1 CDRA DE WONG DE CHACARILLA LIMA LIMA SANTIAGO DE SURCO');

-- H-18: condición de pago según el PDF (las demás no la indican).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_condicion;
CREATE TEMPORARY TABLE tmp_pm_condicion (
  Serie       CHAR(4)     NOT NULL,
  Correlativo INT         NOT NULL,
  Condicion   VARCHAR(10) NOT NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_condicion (Serie, Correlativo, Condicion) VALUES
  ('E001', 186, 'CONTADO'),
  ('E001', 196, 'CONTADO'),
  ('E001', 201, 'CREDITO'),
  ('E001', 214, 'CREDITO'),
  ('E001', 218, 'CREDITO'),
  ('E001', 219, 'CREDITO'),
  ('E001', 222, 'CREDITO'),
  ('E001', 223, 'CREDITO');

-- Cuotas literales de los PDF de SUNAT (las de E001-218 y E001-219 descuentan la detracción
-- sin redondear; E001-222 y E001-223 están anuladas, como E001-193 en el lote 9).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_cuota;
CREATE TEMPORARY TABLE tmp_pm_cuota (
  CodigoSunat      CHAR(2)          NOT NULL,
  Serie            CHAR(4)          NOT NULL,
  Correlativo      INT              NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_cuota (CodigoSunat, Serie, Correlativo, NumeroCuota, FechaVencimiento, Monto) VALUES
  ('01', 'E001', 201, 1, '2022-06-15', 17564.07),
  ('01', 'E001', 214, 1, '2022-11-30', 10747.00),
  ('01', 'E001', 218, 1, '2023-02-15', 8956.20),
  ('01', 'E001', 219, 1, '2023-03-15', 8956.20),
  ('01', 'E001', 222, 1, '2023-05-10', 23883.00),
  ('01', 'E001', 223, 1, '2023-05-11', 20240.00);

-- H-31: observación impresa en el PDF de SUNAT.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_observacion;
CREATE TEMPORARY TABLE tmp_pm_observacion (
  CodigoSunat CHAR(2)      NOT NULL,
  Serie       CHAR(4)      NOT NULL,
  Correlativo INT          NOT NULL,
  Observacion VARCHAR(500) NOT NULL,
  PRIMARY KEY (CodigoSunat, Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_observacion (CodigoSunat, Serie, Correlativo, Observacion) VALUES
  ('01', 'E001', 219, 'OPERACION AFECTA AL SPOT 12%');

-- Detracciones registradas según su constancia SPOT: la constancia, el cálculo, la fecha y el
-- monto depositado no cambian (se verifican); quién depositó, el código (022, «Otros servicios
-- empresariales») y la observación se completan.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_detraccion;
CREATE TEMPORARY TABLE tmp_pm_detraccion (
  Serie           CHAR(4)       NOT NULL,
  Correlativo     INT           NOT NULL,
  Constancia      VARCHAR(100)  NOT NULL,
  Porcentaje      DECIMAL(5,2)  NOT NULL,
  MontoDetraccion DECIMAL(18,2) NOT NULL,
  FechaDeposito   DATE          NOT NULL,
  MontoDepositado DECIMAL(18,2) NOT NULL,
  DepositadoPor   VARCHAR(10)   NOT NULL,
  Codigo          CHAR(3)       NOT NULL,
  Observacion     VARCHAR(500)  NULL,
  PRIMARY KEY (Serie, Correlativo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_detraccion (Serie, Correlativo, Constancia, Porcentaje, MontoDetraccion, FechaDeposito, MontoDepositado, DepositadoPor, Codigo, Observacion) VALUES
  ('E001', 12, '1817C0402438897', 10.00, 462.00, '2017-12-04', 462.00, 'CLIENTE', '022', 'Constancia SPOT por S/ 461.64; pendiente de ajustar con el lote de pagos'),
  ('E001', 15, '131761184', 12.00, 369.00, '2021-01-17', 369.00, 'PROVEEDOR', '022', 'Operación 1470264080'),
  ('E001', 128, '121306716', 12.00, 923.00, '2020-10-07', 923.00, 'CLIENTE', '022', 'Operación 1454041203'),
  ('E001', 141, '130646866', 12.00, 958.00, '2021-01-05', 958.00, 'CLIENTE', '022', 'Operación 1468414620'),
  ('E001', 174, '140691685', 12.00, 1437.00, '2021-06-03', 1437.00, 'CLIENTE', '022', 'Operación 1501189820'),
  ('E001', 177, '143101092', 12.00, 4290.00, '2021-07-05', 4290.00, 'CLIENTE', '022', 'Operación 1508566238'),
  ('E001', 181, '150726427', 12.00, 7866.00, '2021-10-15', 7866.00, 'CLIENTE', '022', 'Operación 1536709650'),
  ('E001', 186, '153672949', 12.00, 977.00, '2021-11-25', 977.00, 'CLIENTE', '022', 'Operación 1548988212'),
  ('E001', 196, '162818985', 12.00, 600.00, '2022-03-23', 600.00, 'CLIENTE', '022', 'Operación 1585288144'),
  ('E001', 201, '173712914', 12.00, 2395.00, '2022-07-27', 2395.00, 'CLIENTE', '022', 'Operación 1647076151'),
  ('E001', 214, '184610113', 12.00, 1466.00, '2022-11-24', 1466.00, 'CLIENTE', '022', 'Operación 1710622036'),
  ('E001', 218, '192378410', 12.00, 1221.00, '2023-02-14', 1221.00, 'CLIENTE', '022', 'Operación 1743749549'),
  ('E001', 219, '194220845', 12.00, 1221.00, '2023-03-09', 1221.00, 'CLIENTE', '022', 'Operación 1755695060');

-- ----------------------------------------------------------------------------- verificación

-- Sin el cliente (base nueva) la migración no hace nada.
SET @lote036_cliente = (
  SELECT c.IdContratante FROM contratantes c JOIN tmp_pm_cliente t ON t.Ruc = c.NroDocumento);
SET @lote036_aplica = @lote036_cliente IS NOT NULL;
SET @lote036_neto_anterior = (SELECT NetoAnterior FROM tmp_pm_cliente);
SET @lote036_neto_nuevo = (SELECT NetoNuevo FROM tmp_pm_cliente);

-- 0. Control: el facturado neto de todo el cliente (el anterior o, si ya se aplicó, el nuevo).
SET @lote036_neto_actual = (
  SELECT COALESCE(SUM(cp.Total), 0)
    FROM comprobantespago cp
    JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
   WHERE cp.IdContratante = @lote036_cliente)
  - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
       FROM notacredito_referencia x
       JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
      WHERE f.IdContratante = @lote036_cliente);

CALL sis_exigir(
  NOT @lote036_aplica OR @lote036_neto_actual IN (@lote036_neto_anterior, @lote036_neto_nuevo),
  'Lote 11: el facturado neto del cliente no coincide con el del diagnóstico.');

-- Control de lo que determina el saldo y no debe cambiar: los pagos y depósitos del cliente
-- y sus ajustes.
SET @lote036_pagos = (
  SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                '|', COALESCE(SUM(d.MontoTotalDepositado), 0), '|', COALESCE(SUM(d.Estado = 'VIGENTE'), 0))
    FROM pagosfactura pg
    JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
    JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
   WHERE cp.IdContratante = @lote036_cliente);

SET @lote036_ajustes = (
  SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(a.MontoRegularizado), 0), '|',
                COALESCE(GROUP_CONCAT(CONCAT(a.IdRegularizacion, ':', a.Estado, ':', a.Naturaleza)
                                      ORDER BY a.IdRegularizacion), ''))
    FROM regularizacionesfactura a
    JOIN comprobantespago cp ON cp.IdComprobante = a.IdComprobante
   WHERE cp.IdContratante = @lote036_cliente);

-- 1. Proyectos: los existentes por su cliente y su nombre actual o, si ya se aplicó, el
--    oficial; el nuevo por su nombre oficial (no existe o ya está completo). Con su línea, sin
--    otros clientes y sin otra ubicación.
CALL sis_exigir(
  (SELECT COUNT(*) <= 1 FROM tmp_pm_proyecto WHERE NombreActual IS NULL),
  'Lote 11: solo un caso pasa a un proyecto nuevo.');

DROP TEMPORARY TABLE IF EXISTS tmp_pm_proyecto_resuelto;
CREATE TEMPORARY TABLE tmp_pm_proyecto_resuelto (
  Caso            TINYINT UNSIGNED  NOT NULL PRIMARY KEY,
  IdProyecto      INT               NULL COMMENT 'NULL: el proyecto nuevo aún no existe',
  NombreOficial   VARCHAR(500)      NOT NULL,
  LineaActual     SMALLINT UNSIGNED NULL,
  IdLineaServicio SMALLINT UNSIGNED NULL,
  Neto            DECIMAL(18,2)     NOT NULL,
  EsNuevo         TINYINT UNSIGNED  NOT NULL,
  Crear           TINYINT UNSIGNED  NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaActual, IdLineaServicio, Neto, EsNuevo)
SELECT t.Caso, p.IdProyecto, t.NombreOficial, p.IdLineaServicio, l.IdLineaServicio, t.Neto, 0
  FROM tmp_pm_proyecto t
  JOIN proyectoxcontratante x ON x.IdContratante = @lote036_cliente
  JOIN proyectos p
    ON p.IdProyecto = x.IdProyecto
   AND (TRIM(p.Nombre) = t.NombreActual OR TRIM(p.Nombre) = t.NombreOficial)
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
 WHERE t.NombreActual IS NOT NULL;

SET @lote036_nuevos = (
  SELECT COUNT(*) FROM proyectos p
    JOIN tmp_pm_proyecto t ON t.NombreActual IS NULL AND p.Nombre = t.NombreOficial COLLATE utf8mb4_bin);
SET @lote036_nuevo = (
  SELECT MIN(p.IdProyecto) FROM proyectos p
    JOIN tmp_pm_proyecto t ON t.NombreActual IS NULL AND p.Nombre = t.NombreOficial COLLATE utf8mb4_bin);

CALL sis_exigir(
  NOT @lote036_aplica OR @lote036_nuevos <= 1,
  'Lote 11: hay más de un proyecto con el nombre del proyecto nuevo.');

INSERT INTO tmp_pm_proyecto_resuelto (Caso, IdProyecto, NombreOficial, LineaActual, IdLineaServicio, Neto, EsNuevo, Crear)
SELECT t.Caso, @lote036_nuevo, t.NombreOficial, p.IdLineaServicio, l.IdLineaServicio, t.Neto, 1, @lote036_nuevo IS NULL
  FROM tmp_pm_proyecto t
  LEFT JOIN proyectos p ON p.IdProyecto = @lote036_nuevo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
 WHERE t.NombreActual IS NULL AND @lote036_aplica;

SET @lote036_casos = (SELECT COUNT(*) FROM tmp_pm_proyecto);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_casos FROM tmp_pm_proyecto_resuelto),
  'Lote 11: un proyecto no se encontró (cliente y nombre actual) o el nombre es ambiguo.');

CALL sis_exigir(
  (SELECT COUNT(IdProyecto) = COUNT(DISTINCT IdProyecto) FROM tmp_pm_proyecto_resuelto),
  'Lote 11: dos casos del lote resuelven al mismo proyecto.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto
               WHERE IdLineaServicio IS NULL
                  OR (IdProyecto IS NOT NULL AND NOT (LineaActual <=> IdLineaServicio))),
  'Lote 11: un proyecto no tiene la línea de servicio indicada.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM proyectoxcontratante x JOIN tmp_pm_proyecto_resuelto r ON r.IdProyecto = x.IdProyecto
               WHERE x.IdContratante <> @lote036_cliente),
  'Lote 11: un proyecto del lote está vinculado a otros clientes.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto r
               WHERE r.EsNuevo = 1 AND r.IdProyecto IS NOT NULL
                 AND NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
                                  WHERE x.IdProyecto = r.IdProyecto AND x.IdContratante = @lote036_cliente)),
  'Lote 11: el proyecto nuevo ya existe sin el cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM proyecto_ubicacion pu
      JOIN tmp_pm_proyecto_resuelto r ON r.IdProyecto = pu.IdProyecto
     WHERE NOT EXISTS (SELECT 1 FROM tmp_pm_ubicacion u WHERE u.Caso = r.Caso AND u.CodigoUbigeo = pu.CodigoUbigeo)),
  'Lote 11: un proyecto del lote ya tiene otra ubicación.');

-- 2. Proyecto compartido: existe una vez, tiene otros clientes (no queda sin ninguno) y el
--    cliente no tiene contratos en él. Su huella (nombre, línea, otros clientes, sus
--    comprobantes, ubicaciones y contratos) no debe cambiar.
SET @lote036_compartidos = (
  SELECT COUNT(*) FROM proyectos p JOIN tmp_pm_compartido t ON TRIM(p.Nombre) = t.Nombre COLLATE utf8mb4_bin);
SET @lote036_compartido = (
  SELECT MIN(p.IdProyecto) FROM proyectos p JOIN tmp_pm_compartido t ON TRIM(p.Nombre) = t.Nombre COLLATE utf8mb4_bin);

CALL sis_exigir(
  NOT @lote036_aplica OR @lote036_compartidos = 1,
  'Lote 11: el proyecto compartido no se encontró por su nombre o es ambiguo.');

CALL sis_exigir(
  NOT @lote036_aplica
  OR EXISTS (SELECT 1 FROM proyectoxcontratante x
              WHERE x.IdProyecto = @lote036_compartido AND x.IdContratante <> @lote036_cliente),
  'Lote 11: el proyecto compartido no tiene otros clientes (quedaría sin ninguno).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k
               WHERE k.IdProyecto = @lote036_compartido AND k.IdContratante1 = @lote036_cliente),
  'Lote 11: el cliente tiene contratos en el proyecto compartido.');

SET @lote036_huella_compartido = (
  SELECT CONCAT(p.Nombre, '|', COALESCE(p.IdLineaServicio, ''), '|',
                COALESCE((SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
                            FROM proyectoxcontratante x
                           WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @lote036_cliente), ''), '|',
                COALESCE((SELECT GROUP_CONCAT(CONCAT(cp.IdComprobante, ':', cp.IdContratante, ':', cp.Total, ':',
                                                     COALESCE(cp.IdContratoProyecto, '')) ORDER BY cp.IdComprobante)
                            FROM comprobantespago cp
                           WHERE cp.IdProyecto = p.IdProyecto AND cp.IdContratante <> @lote036_cliente), ''), '|',
                COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                            FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), ''), '|',
                (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto))
    FROM proyectos p
   WHERE p.IdProyecto = @lote036_compartido);

-- 3. Contratos: cada orden de servicio no está registrada en otro proyecto del cliente; si ya
--    existe (principal de su proyecto y del cliente, con su número), con los mismos datos; su
--    proyecto no tiene otros contratos.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos k
      JOIN tmp_pm_contrato g ON k.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin
      JOIN tmp_pm_proyecto_resuelto r ON r.Caso = g.Caso
     WHERE k.IdContratante1 = @lote036_cliente AND NOT (k.IdProyecto <=> r.IdProyecto)),
  'Lote 11: una orden de servicio del lote ya está registrada en otro proyecto.');

DROP TEMPORARY TABLE IF EXISTS tmp_pm_contrato_resuelto;
CREATE TEMPORARY TABLE tmp_pm_contrato_resuelto (
  Caso       TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  IdProyecto INT              NULL,
  IdContrato INT              NULL,
  Nuevo      TINYINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_contrato_resuelto (Caso, IdProyecto, IdContrato)
SELECT g.Caso, r.IdProyecto,
       (SELECT MIN(k.IdContratoProyecto) FROM contratosdeproyectos k
         WHERE k.IdProyecto = r.IdProyecto AND k.IdContratante1 = @lote036_cliente
           AND k.TipoContrato = 'PRINCIPAL' AND k.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
  FROM tmp_pm_contrato g
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = g.Caso;

SET @lote036_contratos = (SELECT COUNT(*) FROM tmp_pm_contrato);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_contratos FROM tmp_pm_contrato_resuelto),
  'Lote 11: una orden de servicio del lote no tiene su caso.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k JOIN tmp_pm_contrato_resuelto x ON x.IdProyecto = k.IdProyecto
               WHERE NOT (k.IdContratoProyecto <=> x.IdContrato)),
  'Lote 11: un proyecto del lote ya tiene contratos o adendas distintos a su orden de servicio.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM contratosdeproyectos k
      JOIN tmp_pm_contrato_resuelto x ON x.IdContrato = k.IdContratoProyecto
      JOIN tmp_pm_contrato g ON g.Caso = x.Caso
     WHERE NOT (k.ImporteTotal <=> g.ImporteTotal) OR NOT (k.FechaSuscripcion <=> g.FechaSuscripcion)
        OR NOT (k.FechaInicio <=> g.FechaInicio) OR NOT (k.FechaFin <=> g.FechaFin)
        OR NOT (k.ObjetoContrato <=> g.Objeto COLLATE utf8mb4_bin)
        OR NOT (k.Observacion <=> g.Observacion COLLATE utf8mb4_bin)
        OR k.VariacionImporte IS NOT NULL OR k.IdContratoPadre IS NOT NULL
        OR k.Estado <> 'A' OR k.Moneda <> 'PEN'),
  'Lote 11: una orden de servicio del lote ya existe con otros datos, otra moneda o inactiva.');

-- 4. Comprobantes del lote: existen, son del cliente, están en el proyecto de su caso (los del
--    caso nuevo, en el compartido o ya en el nuevo); el cliente y los proyectos del lote no
--    tienen otros; cada línea tiene su entregable anterior o el nuevo; sin contrato o ya con el
--    de su caso (las NC, sin contrato). Sin el cliente no se resuelve ninguno (los mismos
--    números pueden ser de otro cliente en otra base).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_comprobante_resuelto;
CREATE TEMPORARY TABLE tmp_pm_comprobante_resuelto (
  IdComprobante        INT               NOT NULL PRIMARY KEY,
  CodigoSunat          CHAR(2)           NOT NULL,
  Serie                CHAR(4)           NOT NULL,
  Correlativo          INT               NOT NULL,
  Registro             VARCHAR(100)      NOT NULL,
  Caso                 TINYINT UNSIGNED  NOT NULL,
  IdContratante        INT               NOT NULL,
  IdProyecto           INT               NULL,
  IdDireccion          INT               NULL,
  DireccionEsperada    INT               NULL,
  Total                DECIMAL(18,2)     NOT NULL,
  TotalEsperado        DECIMAL(18,2)     NOT NULL,
  ProyectoNuevo        INT               NULL,
  ContratoAnterior     INT               NULL,
  ContratoNuevo        INT               NULL,
  Vincular             TINYINT UNSIGNED  NOT NULL,
  IdEntregableAnterior SMALLINT UNSIGNED NULL,
  IdEntregable         SMALLINT UNSIGNED NULL,
  EntregableAnterior   VARCHAR(60)       NOT NULL,
  Entregable           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_comprobante_resuelto
  (IdComprobante, CodigoSunat, Serie, Correlativo, Registro, Caso, IdContratante, IdProyecto, IdDireccion,
   DireccionEsperada, Total, TotalEsperado, ContratoAnterior, Vincular, IdEntregableAnterior, IdEntregable,
   EntregableAnterior, Entregable)
SELECT cp.IdComprobante, t.CodigoSunat, cp.Serie, cp.Correlativo,
       CONCAT(t.CodigoSunat, '-', cp.Serie, '-', cp.Correlativo), t.Caso, cp.IdContratante, cp.IdProyecto,
       cp.IdDireccion, cp.IdDireccion, cp.Total, cp.Total, cp.IdContratoProyecto, t.Vincular,
       ea.IdTipoEntregable, e.IdTipoEntregable,
       CONCAT(t.Linea, '/', t.EntregableAnterior), CONCAT(t.Linea, '/', t.Entregable)
  FROM tmp_pm_comprobante t
  JOIN tiposcomprobante tc ON tc.CodigoSunat = t.CodigoSunat
  JOIN comprobantespago cp
    ON cp.IdTipoComprobante = tc.IdTipoComprobante AND cp.Serie = t.Serie AND cp.Correlativo = t.Correlativo
  LEFT JOIN cat_linea_servicio l ON l.Codigo = t.Linea
  LEFT JOIN cat_tipo_entregable e ON e.IdLineaServicio = l.IdLineaServicio AND e.Codigo = t.Entregable
  LEFT JOIN cat_tipo_entregable ea ON ea.IdLineaServicio = l.IdLineaServicio AND ea.Codigo = t.EntregableAnterior
 WHERE @lote036_aplica;

SET @lote036_comprobantes = (SELECT COUNT(*) FROM tmp_pm_comprobante);

CALL sis_exigir(
  NOT @lote036_aplica
  OR (SELECT COUNT(*) = @lote036_comprobantes FROM tmp_pm_comprobante_resuelto),
  'Lote 11: algún comprobante del lote no existe (tipo, serie y número).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_comprobante_resuelto WHERE IdContratante <> @lote036_cliente),
  'Lote 11: algún comprobante del lote es de otro cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_comprobante_resuelto c
      JOIN tmp_pm_proyecto_resuelto r ON r.Caso = c.Caso
     WHERE NOT (c.IdProyecto <=> r.IdProyecto)
       AND NOT (r.EsNuevo = 1 AND c.IdProyecto <=> @lote036_compartido)),
  'Lote 11: algún comprobante del lote no está en el proyecto de su caso.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobantespago cp
     WHERE (cp.IdContratante = @lote036_cliente
            OR cp.IdProyecto IN (SELECT r.IdProyecto FROM tmp_pm_proyecto_resuelto r WHERE r.IdProyecto IS NOT NULL))
       AND NOT EXISTS (SELECT 1 FROM tmp_pm_comprobante_resuelto c WHERE c.IdComprobante = cp.IdComprobante)),
  'Lote 11: el cliente o sus proyectos tienen comprobantes que no figuran en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_comprobante WHERE Vincular = 1 AND CodigoSunat <> '01'),
  'Lote 11: solo las facturas se vinculan al contrato.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_comprobante_resuelto WHERE IdEntregable IS NULL OR IdEntregableAnterior IS NULL),
  'Lote 11: un tipo de entregable indicado no existe en el catálogo de su línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_comprobante_resuelto c
     WHERE NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc WHERE cc.IdComprobante = c.IdComprobante)
        OR EXISTS (SELECT 1 FROM comprobanteconceptos cc
                    WHERE cc.IdComprobante = c.IdComprobante
                      AND NOT (cc.IdTipoEntregable <=> c.IdEntregableAnterior)
                      AND NOT (cc.IdTipoEntregable <=> c.IdEntregable))),
  'Lote 11: una línea de un comprobante del lote no tiene el entregable indicado.');

-- Una factura del lote solo puede estar sin contrato o ya en la orden de su caso; una NC, sin
-- contrato.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_comprobante_resuelto c
      LEFT JOIN tmp_pm_contrato_resuelto x ON x.Caso = c.Caso
     WHERE c.ContratoAnterior IS NOT NULL
       AND (c.Vincular = 0 OR NOT (c.ContratoAnterior <=> x.IdContrato))),
  'Lote 11: un comprobante del lote ya está vinculado a otro contrato.');

-- 5. Notas de crédito: cada una modifica solo su factura, con su tipo y el importe anterior o
--    el nuevo; las facturas del lote no tienen otras.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_nota_resuelta;
CREATE TEMPORARY TABLE tmp_pm_nota_resuelta (
  IdNC          INT           NOT NULL PRIMARY KEY,
  IdFactura     INT           NOT NULL,
  Registro      VARCHAR(100)  NOT NULL,
  MontoActual   DECIMAL(18,2) NOT NULL,
  MontoNuevo    DECIMAL(18,2) NOT NULL,
  Anulacion     TINYINT       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_nota_resuelta (IdNC, IdFactura, Registro, MontoActual, MontoNuevo, Anulacion)
SELECT nc.IdComprobante, f.IdComprobante, CONCAT('07-', nc.Serie, '-', nc.Correlativo), x.MontoAfectado,
       t.MontoAfectado, n.TipoAfectacion = 'ANULACION'
  FROM tmp_pm_nota t
  JOIN comprobantespago nc ON nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
  JOIN tiposcomprobante tn ON tn.IdTipoComprobante = nc.IdTipoComprobante AND tn.CodigoSunat = '07'
  JOIN comprobantespago f ON f.Serie = t.SerieFactura AND f.Correlativo = t.CorrelativoFactura
  JOIN tiposcomprobante tf ON tf.IdTipoComprobante = f.IdTipoComprobante AND tf.CodigoSunat = '01'
  JOIN notascredito n ON n.IdComprobanteNC = nc.IdComprobante AND n.CodigoTipoNota = t.CodigoTipoNota
  JOIN notacredito_referencia x
    ON x.IdComprobanteNC = nc.IdComprobante AND x.IdComprobanteFactura = f.IdComprobante
   AND x.MontoAfectado IN (t.MontoAnterior, t.MontoAfectado)
 WHERE nc.IdContratante = @lote036_cliente AND f.IdContratante = @lote036_cliente;

SET @lote036_notas = (SELECT COUNT(*) FROM tmp_pm_nota);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_notas FROM tmp_pm_nota_resuelta),
  'Lote 11: una nota de crédito del lote no modifica su factura con el tipo y el importe esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM notacredito_referencia x
      JOIN tmp_pm_comprobante_resuelto c ON c.IdComprobante IN (x.IdComprobanteNC, x.IdComprobanteFactura)
     WHERE NOT EXISTS (SELECT 1 FROM tmp_pm_nota_resuelta n
                        WHERE n.IdNC = x.IdComprobanteNC AND n.IdFactura = x.IdComprobanteFactura)),
  'Lote 11: hay notas de crédito sobre las facturas del lote que no figuran en el lote.');

-- La NC por corregir (H-05): su única línea, por cantidad 1, tiene el valor de venta anterior o
-- el nuevo; con el nuevo, su total es el de la factura que anula. Esa factura queda anulada
-- y sin pagos ni ajustes, así que su saldo no cambia.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_nota_importe_resuelta;
CREATE TEMPORARY TABLE tmp_pm_nota_importe_resuelta (
  IdNC                  INT           NOT NULL PRIMARY KEY,
  IdFactura             INT           NOT NULL,
  IdComprobanteConcepto INT           NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Lineas                INT           NOT NULL,
  Cantidad              DECIMAL(18,6) NULL,
  ValorUnitario         DECIMAL(18,6) NULL,
  ValorVentaActual      DECIMAL(18,2) NOT NULL,
  ValorVentaAnterior    DECIMAL(18,2) NOT NULL,
  ValorVentaNuevo       DECIMAL(18,2) NOT NULL,
  TotalActual           DECIMAL(18,2) NOT NULL,
  TotalNuevo            DECIMAL(18,2) NOT NULL,
  TotalCalculado        DECIMAL(18,2) NOT NULL,
  MontoActual           DECIMAL(18,2) NOT NULL,
  MontoNuevo            DECIMAL(18,2) NOT NULL,
  Anulacion             TINYINT       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_nota_importe_resuelta
  (IdNC, IdFactura, IdComprobanteConcepto, Registro, Orden, Lineas, Cantidad, ValorUnitario, ValorVentaActual,
   ValorVentaAnterior, ValorVentaNuevo, TotalActual, TotalNuevo, TotalCalculado, MontoActual, MontoNuevo, Anulacion)
SELECT n.IdNC, n.IdFactura, cc.IdComprobanteConcepto, n.Registro, t.Orden,
       (SELECT COUNT(*) FROM comprobanteconceptos k WHERE k.IdComprobante = nc.IdComprobante),
       cc.Cantidad, cc.ValorUnitario, nc.ValorVenta, t.ValorVentaAnterior, t.ValorVentaNuevo, nc.Total,
       t.TotalNuevo, ROUND(t.ValorVentaNuevo + ROUND(t.ValorVentaNuevo * nc.TasaIGV / 100, 2), 2),
       n.MontoActual, n.MontoNuevo, n.Anulacion
  FROM tmp_pm_nota_importe t
  JOIN comprobantespago nc ON nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
  JOIN tmp_pm_nota_resuelta n ON n.IdNC = nc.IdComprobante
  LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = nc.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote036_importes = (SELECT COUNT(*) FROM tmp_pm_nota_importe);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_importes FROM tmp_pm_nota_importe_resuelta),
  'Lote 11: la NC por corregir no figura entre las notas del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_nota_importe_resuelta
     WHERE IdComprobanteConcepto IS NULL OR Lineas <> 1 OR NOT (Cantidad <=> 1.000000)
        OR ValorVentaActual NOT IN (ValorVentaAnterior, ValorVentaNuevo)
        OR NOT (ValorUnitario <=> CAST(ValorVentaActual AS DECIMAL(18,6)))),
  'Lote 11: la NC por corregir no tiene el valor de venta anterior ni el nuevo en su única línea.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_nota_importe_resuelta i
      JOIN comprobantespago f ON f.IdComprobante = i.IdFactura
     WHERE i.TotalCalculado <> i.TotalNuevo OR i.MontoNuevo <> i.TotalNuevo OR f.Total <> i.TotalNuevo),
  'Lote 11: el importe corregido de la NC no es el total de la factura que anula.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_nota_resuelta n
     WHERE n.MontoActual <> n.MontoNuevo
       AND (n.Anulacion = 0
            OR EXISTS (SELECT 1 FROM pagosfactura pg WHERE pg.IdComprobante = n.IdFactura)
            OR EXISTS (SELECT 1 FROM regularizacionesfactura a WHERE a.IdComprobante = n.IdFactura))),
  'Lote 11: la factura de la NC por corregir tiene pagos o ajustes, o la NC no es una anulación.');

-- Lo que corrige el total de la NC: el comprobante lo debe tener al final.
UPDATE tmp_pm_comprobante_resuelto c
  JOIN tmp_pm_nota_importe_resuelta i ON i.IdNC = c.IdComprobante
   SET c.TotalEsperado = i.TotalNuevo;

-- 6. Motivo de las NC (H-19): en la nota y en su primera línea, el anterior o ya el nuevo.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_motivo_resuelto;
CREATE TEMPORARY TABLE tmp_pm_motivo_resuelto (
  IdNC                  INT           NOT NULL PRIMARY KEY,
  IdComprobanteConcepto INT           NULL,
  Registro              VARCHAR(100)  NOT NULL,
  MotivoActual          VARCHAR(1000) NULL,
  LineaActual           VARCHAR(2000) NULL,
  Anterior              VARCHAR(1000) NOT NULL,
  Nuevo                 VARCHAR(1000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_motivo_resuelto (IdNC, IdComprobanteConcepto, Registro, MotivoActual, LineaActual, Anterior, Nuevo)
SELECT n.IdNC, cc.IdComprobanteConcepto, n.Registro, k.Motivo, cc.Descripcion, t.Anterior, t.Nuevo
  FROM tmp_pm_motivo t
  JOIN comprobantespago nc ON nc.Serie = t.Serie AND nc.Correlativo = t.Correlativo
  JOIN tmp_pm_nota_resuelta n ON n.IdNC = nc.IdComprobante
  JOIN notascredito k ON k.IdComprobanteNC = n.IdNC
  LEFT JOIN comprobanteconceptos cc ON cc.IdComprobante = n.IdNC AND cc.OrdenDetalle = 1;

SET @lote036_motivos = (SELECT COUNT(*) FROM tmp_pm_motivo);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_motivos FROM tmp_pm_motivo_resuelto),
  'Lote 11: una NC con motivo por corregir no figura entre las notas del lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_motivo_resuelto
     WHERE NOT (MotivoActual = Anterior COLLATE utf8mb4_bin OR MotivoActual = Nuevo COLLATE utf8mb4_bin)
        OR NOT (LineaActual = Anterior COLLATE utf8mb4_bin OR LineaActual = Nuevo COLLATE utf8mb4_bin)),
  'Lote 11: una NC del lote no tiene el motivo anterior ni el nuevo (en la nota o en su línea).');

-- 7. Lo que cada orden deja por facturar: su importe menos sus facturas y las NC que las
--    modifican (como la API), con el importe corregido de la NC. El facturado neto de cada
--    servicio es el de su orden (todas sus facturas se vinculan).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_facturado;
CREATE TEMPORARY TABLE tmp_pm_facturado (
  Caso      TINYINT UNSIGNED NOT NULL PRIMARY KEY,
  Facturas  DECIMAL(18,2)    NOT NULL,
  Notas     DECIMAL(18,2)    NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_facturado (Caso, Facturas)
SELECT c.Caso, SUM(c.Total) FROM tmp_pm_comprobante_resuelto c WHERE c.Vincular = 1 GROUP BY c.Caso;

UPDATE tmp_pm_facturado g
   SET g.Notas = (SELECT COALESCE(SUM(n.MontoNuevo), 0)
                    FROM tmp_pm_nota_resuelta n
                    JOIN tmp_pm_comprobante_resuelto c ON c.IdComprobante = n.IdFactura
                   WHERE c.Caso = g.Caso AND c.Vincular = 1);

CALL sis_exigir(
  NOT @lote036_aplica
  OR NOT EXISTS (
    SELECT 1 FROM tmp_pm_contrato g
      LEFT JOIN tmp_pm_facturado k ON k.Caso = g.Caso
     WHERE NOT (g.ImporteTotal - g.PorFacturar <=> k.Facturas - k.Notas)),
  'Lote 11: las facturas de una orden de servicio no dejan por facturar lo esperado.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_proyecto_resuelto r
      LEFT JOIN tmp_pm_facturado k ON k.Caso = r.Caso
     WHERE NOT (r.Neto <=> k.Facturas - k.Notas)),
  'Lote 11: el facturado neto de un servicio no coincide con el de sus documentos.');

-- 8. Descripciones: la anterior o, si ya se aplicó, la nueva (comparación exacta).
DROP TEMPORARY TABLE IF EXISTS tmp_pm_descripcion_resuelta;
CREATE TEMPORARY TABLE tmp_pm_descripcion_resuelta (
  IdComprobanteConcepto INT           NOT NULL PRIMARY KEY,
  IdComprobante         INT           NOT NULL,
  Registro              VARCHAR(100)  NOT NULL,
  Orden                 INT           NOT NULL,
  Actual                VARCHAR(2000) NOT NULL,
  Anterior              VARCHAR(2000) NOT NULL,
  Nueva                 VARCHAR(2000) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_descripcion_resuelta (IdComprobanteConcepto, IdComprobante, Registro, Orden, Actual, Anterior, Nueva)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       cc.Descripcion, t.Anterior, t.Nueva
  FROM tmp_pm_descripcion t
  JOIN tmp_pm_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.OrdenDetalle = t.Orden;

SET @lote036_descripciones = (SELECT COUNT(*) FROM tmp_pm_descripcion);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_descripciones FROM tmp_pm_descripcion_resuelta),
  'Lote 11: alguna línea con descripción no existe o su comprobante no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_descripcion_resuelta
               WHERE NOT (Actual = Anterior COLLATE utf8mb4_bin OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 11: una línea del lote no tiene la descripción anterior ni la nueva.');

-- 9. Direcciones (H-12): cada comprobante por reasignar tiene la dirección anterior o ya la
--    nueva, ambas del cliente; la nueva está activa. La que se desactiva no es la principal y,
--    fuera de los comprobantes que la dejan, ningún comprobante ni borrador la usa.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_direccion_resuelta;
CREATE TEMPORARY TABLE tmp_pm_direccion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Actual        INT          NULL,
  IdAnterior    INT          NULL,
  IdNueva       INT          NULL,
  NuevaActiva   TINYINT      NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_direccion_resuelta (IdComprobante, Registro, Actual, IdAnterior, IdNueva, NuevaActiva)
SELECT c.IdComprobante, c.Registro, c.IdDireccion,
       (SELECT MIN(d.IdDireccion) FROM contratantedirecciones d
         WHERE d.IdContratante = @lote036_cliente AND d.Direccion = t.Anterior COLLATE utf8mb4_bin),
       (SELECT MIN(d.IdDireccion) FROM contratantedirecciones d
         WHERE d.IdContratante = @lote036_cliente AND d.Direccion = t.Nueva COLLATE utf8mb4_bin),
       (SELECT MIN(d.Activa) FROM contratantedirecciones d
         WHERE d.IdContratante = @lote036_cliente AND d.Direccion = t.Nueva COLLATE utf8mb4_bin)
  FROM tmp_pm_direccion t
  JOIN tmp_pm_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote036_reasignaciones = (SELECT COUNT(*) FROM tmp_pm_direccion);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_reasignaciones FROM tmp_pm_direccion_resuelta),
  'Lote 11: algún comprobante con dirección por cambiar no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_direccion_resuelta
               WHERE IdAnterior IS NULL OR IdNueva IS NULL OR IdAnterior = IdNueva OR NOT (NuevaActiva <=> 1)
                  OR NOT (Actual <=> IdAnterior OR Actual <=> IdNueva)),
  'Lote 11: un comprobante no tiene la dirección anterior ni la nueva, o la nueva no existe o está inactiva.');

UPDATE tmp_pm_comprobante_resuelto c
  JOIN tmp_pm_direccion_resuelta d ON d.IdComprobante = c.IdComprobante
   SET c.DireccionEsperada = d.IdNueva;

DROP TEMPORARY TABLE IF EXISTS tmp_pm_direccion_inactiva_resuelta;
CREATE TEMPORARY TABLE tmp_pm_direccion_inactiva_resuelta (
  IdDireccion INT          NOT NULL PRIMARY KEY,
  Registro    VARCHAR(100) NOT NULL,
  Activa      TINYINT      NOT NULL,
  EsPrincipal TINYINT      NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_direccion_inactiva_resuelta (IdDireccion, Registro, Activa, EsPrincipal)
SELECT d.IdDireccion, CONCAT('direccion ', d.IdDireccion, ' (cliente ', d.IdContratante, ')'), d.Activa, d.EsPrincipal
  FROM tmp_pm_direccion_inactiva t
  JOIN contratantedirecciones d ON d.IdContratante = @lote036_cliente AND d.Direccion = t.Direccion COLLATE utf8mb4_bin;

SET @lote036_inactivas = (SELECT COUNT(*) FROM tmp_pm_direccion_inactiva);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_inactivas FROM tmp_pm_direccion_inactiva_resuelta),
  'Lote 11: alguna dirección por desactivar no existe (o está repetida).');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_direccion_inactiva_resuelta WHERE EsPrincipal <> 0),
  'Lote 11: una dirección por desactivar es la principal del cliente.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_direccion_inactiva_resuelta d
      JOIN comprobantespago cp ON cp.IdContratante = @lote036_cliente AND cp.IdDireccion = d.IdDireccion
     WHERE NOT EXISTS (SELECT 1 FROM tmp_pm_direccion_resuelta r
                        WHERE r.IdComprobante = cp.IdComprobante AND r.IdAnterior = d.IdDireccion)),
  'Lote 11: una dirección por desactivar la usan comprobantes que no cambian de dirección.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_direccion_inactiva_resuelta d
      JOIN fac_borrador b ON b.IdContratante = @lote036_cliente AND b.IdDireccion = d.IdDireccion),
  'Lote 11: una dirección por desactivar la usa un borrador.');

-- 10. Condición de pago: vacía o ya la nueva; una factura al contado no tiene cuotas.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_condicion_resuelta;
CREATE TEMPORARY TABLE tmp_pm_condicion_resuelta (
  IdComprobante INT          NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100) NOT NULL,
  Total         DECIMAL(18,2) NOT NULL,
  Anterior      VARCHAR(10)  NULL,
  Nueva         VARCHAR(10)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_condicion_resuelta (IdComprobante, Registro, Total, Anterior, Nueva)
SELECT c.IdComprobante, c.Registro, c.Total, cp.CondicionPago, t.Condicion
  FROM tmp_pm_condicion t
  JOIN tmp_pm_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote036_condiciones = (SELECT COUNT(*) FROM tmp_pm_condicion);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_condiciones FROM tmp_pm_condicion_resuelta),
  'Lote 11: alguna factura con condición de pago no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_condicion_resuelta WHERE Anterior IS NOT NULL AND Anterior <> Nueva),
  'Lote 11: una factura del lote ya tiene otra condición de pago.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_condicion_resuelta c
               WHERE c.Nueva = 'CONTADO'
                 AND EXISTS (SELECT 1 FROM comprobante_cuota q WHERE q.IdComprobante = c.IdComprobante)),
  'Lote 11: una factura al contado del lote tiene cuotas.');

-- 11. Cuotas (literales del PDF): solo de facturas que quedan al crédito, sin superar su
--     total; la factura no tiene ninguna o ya tiene exactamente las del lote.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_cuota_resuelta;
CREATE TEMPORARY TABLE tmp_pm_cuota_resuelta (
  IdComprobante    INT              NOT NULL,
  Registro         VARCHAR(100)     NOT NULL,
  NumeroCuota      TINYINT UNSIGNED NOT NULL,
  FechaVencimiento DATE             NOT NULL,
  Monto            DECIMAL(18,2)    NOT NULL,
  PRIMARY KEY (IdComprobante, NumeroCuota)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_cuota_resuelta (IdComprobante, Registro, NumeroCuota, FechaVencimiento, Monto)
SELECT c.IdComprobante, c.Registro, t.NumeroCuota, t.FechaVencimiento, t.Monto
  FROM tmp_pm_cuota t
  JOIN tmp_pm_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo;

SET @lote036_cuotas = (SELECT COUNT(*) FROM tmp_pm_cuota);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_cuotas FROM tmp_pm_cuota_resuelta),
  'Lote 11: algún comprobante con cuotas no figura en el lote.');

DROP TEMPORARY TABLE IF EXISTS tmp_pm_cuota_comprobante;
CREATE TEMPORARY TABLE tmp_pm_cuota_comprobante (
  IdComprobante INT NOT NULL PRIMARY KEY,
  Cuotas        INT NOT NULL,
  Existentes    INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_cuota_comprobante (IdComprobante, Cuotas)
SELECT r.IdComprobante, COUNT(*) FROM tmp_pm_cuota_resuelta r GROUP BY r.IdComprobante;

UPDATE tmp_pm_cuota_comprobante k
   SET k.Existentes = (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante);

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_cuota_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM tmp_pm_condicion_resuelta c
                        WHERE c.IdComprobante = r.IdComprobante AND c.Nueva = 'CREDITO')),
  'Lote 11: una factura con cuotas no queda al crédito.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_cuota_resuelta r
      JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
     WHERE r.Monto > cp.Total),
  'Lote 11: una cuota supera el total de su factura.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM comprobante_cuota q
      JOIN tmp_pm_cuota_comprobante k ON k.IdComprobante = q.IdComprobante
     WHERE k.Existentes <> k.Cuotas
        OR NOT EXISTS (SELECT 1 FROM tmp_pm_cuota_resuelta r
                        WHERE r.IdComprobante = q.IdComprobante AND r.NumeroCuota = q.NumeroCuota
                          AND r.FechaVencimiento = q.FechaVencimiento AND r.Monto = q.Monto)),
  'Lote 11: un comprobante del lote ya tiene otras cuotas.');

-- 12. Observación: vacía o ya la nueva.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_observacion_resuelta;
CREATE TEMPORARY TABLE tmp_pm_observacion_resuelta (
  IdComprobante INT           NOT NULL PRIMARY KEY,
  Registro      VARCHAR(100)  NOT NULL,
  Actual        VARCHAR(1000) NULL,
  Nueva         VARCHAR(500)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_observacion_resuelta (IdComprobante, Registro, Actual, Nueva)
SELECT c.IdComprobante, c.Registro, cp.Observacion, t.Observacion
  FROM tmp_pm_observacion t
  JOIN tmp_pm_comprobante_resuelto c
    ON c.CodigoSunat = t.CodigoSunat AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante;

SET @lote036_observaciones = (SELECT COUNT(*) FROM tmp_pm_observacion);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_observaciones FROM tmp_pm_observacion_resuelta),
  'Lote 11: algún comprobante con observación no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_observacion_resuelta
               WHERE NOT (COALESCE(TRIM(Actual), '') = '' OR Actual = Nueva COLLATE utf8mb4_bin)),
  'Lote 11: un comprobante del lote ya tiene otra observación.');

-- 13. Detracciones: registradas con la constancia, el cálculo, la fecha y el monto depositado
--     de su constancia; quién depositó, el código y la observación están vacíos o ya son los
--     nuevos. Quién depositó es el que la API ya deduce por cercanía (lo pagado frente al
--     total y al neto): así ningún saldo cambia. Las facturas sin constancia (anuladas) tienen
--     la detracción como no aplica.
DROP TEMPORARY TABLE IF EXISTS tmp_pm_detraccion_resuelta;
CREATE TEMPORARY TABLE tmp_pm_detraccion_resuelta (
  IdDetraccion       INT           NOT NULL PRIMARY KEY,
  IdComprobante      INT           NOT NULL,
  Registro           VARCHAR(100)  NOT NULL,
  Estado             VARCHAR(20)   NOT NULL,
  Constancia         VARCHAR(100)  NULL,
  Porcentaje         DECIMAL(5,2)  NULL,
  MontoDetraccion    DECIMAL(18,2) NULL,
  FechaDetraccion    DATE          NULL,
  MontoDepositado    DECIMAL(18,2) NULL,
  PorActual          VARCHAR(10)   NULL,
  CodigoActual       CHAR(3)       NULL,
  ObservacionActual  VARCHAR(500)  NULL,
  ConstanciaEsperada VARCHAR(100)  NOT NULL,
  PorcentajeEsperado DECIMAL(5,2)  NOT NULL,
  MontoEsperado      DECIMAL(18,2) NOT NULL,
  FechaEsperada      DATE          NOT NULL,
  DepositadoEsperado DECIMAL(18,2) NOT NULL,
  PorNuevo           VARCHAR(10)   NOT NULL,
  CodigoNuevo        CHAR(3)       NOT NULL,
  ObservacionNueva   VARCHAR(500)  NULL,
  Total              DECIMAL(18,2) NOT NULL,
  Creditos           DECIMAL(18,2) NOT NULL DEFAULT 0,
  Cubierto           DECIMAL(18,2) NOT NULL DEFAULT 0,
  Anulada            TINYINT       NOT NULL DEFAULT 0,
  PorDeducido        VARCHAR(10)   NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_detraccion_resuelta
  (IdDetraccion, IdComprobante, Registro, Estado, Constancia, Porcentaje, MontoDetraccion, FechaDetraccion,
   MontoDepositado, PorActual, CodigoActual, ObservacionActual, ConstanciaEsperada, PorcentajeEsperado,
   MontoEsperado, FechaEsperada, DepositadoEsperado, PorNuevo, CodigoNuevo, ObservacionNueva, Total)
SELECT d.IdDetraccion, c.IdComprobante, c.Registro, d.Estado, d.NumeroConstancia, d.PorcentajeDetraccion,
       d.MontoDetraccion, d.FechaDetraccion, d.MontoDepositado, d.DepositadoPor, d.CodigoBienServicio,
       d.Observacion, t.Constancia, t.Porcentaje, t.MontoDetraccion, t.FechaDeposito, t.MontoDepositado,
       t.DepositadoPor, t.Codigo, t.Observacion, c.Total
  FROM tmp_pm_detraccion t
  JOIN tmp_pm_comprobante_resuelto c ON c.CodigoSunat = '01' AND c.Serie = t.Serie AND c.Correlativo = t.Correlativo
  JOIN detracciones d ON d.IdComprobante = c.IdComprobante;

SET @lote036_detracciones = (SELECT COUNT(*) FROM tmp_pm_detraccion);

CALL sis_exigir(
  NOT @lote036_aplica OR (SELECT COUNT(*) = @lote036_detracciones FROM tmp_pm_detraccion_resuelta),
  'Lote 11: alguna detracción del lote no existe o no figura en el lote.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_detraccion_resuelta
     WHERE Estado <> 'REGISTRADA'
        OR NOT (TRIM(Constancia) <=> ConstanciaEsperada)
        OR NOT (Porcentaje <=> PorcentajeEsperado)
        OR NOT (MontoDetraccion <=> MontoEsperado)
        OR NOT (FechaDetraccion <=> FechaEsperada)
        OR NOT (MontoDepositado <=> DepositadoEsperado)),
  'Lote 11: una detracción no tiene la constancia, el cálculo o el depósito esperados.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_detraccion_resuelta
     WHERE PorNuevo NOT IN ('CLIENTE', 'PROVEEDOR')
        OR NOT (PorActual IS NULL OR PorActual = PorNuevo)
        OR NOT (CodigoActual IS NULL OR CodigoActual = CodigoNuevo)
        OR NOT (ObservacionActual IS NULL OR ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 11: una detracción ya tiene otro depositante u otro código, o la observación no coincide.');

-- Lo que la API usa para decidir por cercanía (services/saldos.py y dominio/cobranza.py).
UPDATE tmp_pm_detraccion_resuelta r
   SET r.Creditos = (SELECT COALESCE(SUM(x.MontoAfectado), 0) FROM notacredito_referencia x
                      WHERE x.IdComprobanteFactura = r.IdComprobante),
       r.Cubierto = (SELECT COALESCE(SUM(pg.MontoAplicado), 0) FROM pagosfactura pg
                       JOIN depositosbanco b ON b.IdDepositoBancario = pg.IdDepositoBancario
                      WHERE pg.IdComprobante = r.IdComprobante)
                  + (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
                      WHERE a.IdComprobante = r.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'FALTANTE')
                  - (SELECT COALESCE(SUM(a.MontoRegularizado), 0) FROM regularizacionesfactura a
                      WHERE a.IdComprobante = r.IdComprobante AND a.Estado = 'APROBADA' AND a.Naturaleza = 'EXCEDENTE'),
       r.Anulada = EXISTS (SELECT 1 FROM notacredito_referencia x
                             JOIN notascredito n ON n.IdComprobanteNC = x.IdComprobanteNC
                            WHERE x.IdComprobanteFactura = r.IdComprobante AND n.TipoAfectacion = 'ANULACION');

UPDATE tmp_pm_detraccion_resuelta
   SET PorDeducido = CASE
         WHEN COALESCE(MontoDepositado, MontoDetraccion, 0) <= 0 THEN NULL
         WHEN 2 * Cubierto > 2 * (Total - Creditos) - COALESCE(MontoDepositado, MontoDetraccion) THEN 'PROVEEDOR'
         ELSE 'CLIENTE' END;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_detraccion_resuelta WHERE Anulada = 0 AND NOT (PorDeducido <=> PorNuevo)),
  'Lote 11: quién depositó una detracción no es el que la API ya deduce (movería el saldo de su factura).');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_comprobante_resuelto c
      LEFT JOIN detracciones d ON d.IdComprobante = c.IdComprobante
     WHERE c.CodigoSunat = '01'
       AND NOT EXISTS (SELECT 1 FROM tmp_pm_detraccion_resuelta r WHERE r.IdComprobante = c.IdComprobante)
       AND NOT (d.Estado <=> 'NO_APLICA')),
  'Lote 11: una factura del lote sin constancia no tiene la detracción como no aplica.');

-- ----------------------------------------------------------------------------- 1. proyectos existentes (H-13)

DROP TEMPORARY TABLE IF EXISTS tmp_pm_auditoria;
CREATE TEMPORARY TABLE tmp_pm_auditoria (
  IdProyecto         INT           NOT NULL PRIMARY KEY,
  Caso               TINYINT UNSIGNED NOT NULL,
  NombreAntes        VARCHAR(500)  NOT NULL,
  NombreDespues      VARCHAR(500)  NULL,
  UbicacionesAntes   VARCHAR(1000) NOT NULL,
  UbicacionesDespues VARCHAR(1000) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_auditoria (IdProyecto, Caso, NombreAntes, UbicacionesAntes)
SELECT p.IdProyecto, r.Caso, p.Nombre,
       COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                   FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '')
  FROM proyectos p
  JOIN tmp_pm_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE r.Crear = 0;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyectos', CONCAT('proyecto ', p.IdProyecto), 'Nombre', p.Nombre, r.NombreOficial
  FROM proyectos p
  JOIN tmp_pm_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
 WHERE r.Crear = 0 AND p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin
 ORDER BY r.Caso;

UPDATE proyectos p
  JOIN tmp_pm_proyecto_resuelto r ON r.IdProyecto = p.IdProyecto
   SET p.Nombre = r.NombreOficial
 WHERE r.Crear = 0 AND p.Nombre <> r.NombreOficial COLLATE utf8mb4_bin;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_pm_ubicacion u
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.Crear = 0
   AND NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_pm_ubicacion u
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.Crear = 0
   AND NOT EXISTS (SELECT 1 FROM proyecto_ubicacion pu
                    WHERE pu.IdProyecto = r.IdProyecto AND pu.CodigoUbigeo = u.CodigoUbigeo)
 ORDER BY r.Caso, u.CodigoUbigeo;

UPDATE tmp_pm_auditoria a
  JOIN proyectos p ON p.IdProyecto = a.IdProyecto
   SET a.NombreDespues = p.Nombre,
       a.UbicacionesDespues = COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                          FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), '');

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'proyecto', CAST(IdProyecto AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreAntes), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesAntes = '', '[]',
              CONCAT('["', REPLACE(UbicacionesAntes, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NombreAntes <> NombreDespues COLLATE utf8mb4_bin, JSON_OBJECT('nombre', NombreDespues), JSON_OBJECT()),
         IF(UbicacionesAntes <> UbicacionesDespues,
            JSON_OBJECT('ubicaciones', CAST(IF(UbicacionesDespues = '', '[]',
              CONCAT('["', REPLACE(UbicacionesDespues, ',', '","'), '"]')) AS JSON)),
            JSON_OBJECT())),
       'migracion-036'
  FROM tmp_pm_auditoria
 WHERE NombreAntes <> NombreDespues COLLATE utf8mb4_bin
    OR UbicacionesAntes <> UbicacionesDespues
 ORDER BY Caso;

-- ----------------------------------------------------------------------------- 2. proyecto nuevo (H-13)

SET @lote036_crear = (SELECT COUNT(*) > 0 FROM tmp_pm_proyecto_resuelto WHERE Crear = 1);

INSERT INTO proyectos (Nombre, IdLineaServicio)
SELECT r.NombreOficial, r.IdLineaServicio FROM tmp_pm_proyecto_resuelto r WHERE r.Crear = 1;

SET @lote036_nuevo = (
  SELECT MIN(p.IdProyecto) FROM proyectos p
    JOIN tmp_pm_proyecto t ON t.NombreActual IS NULL AND p.Nombre = t.NombreOficial COLLATE utf8mb4_bin);

UPDATE tmp_pm_proyecto_resuelto SET IdProyecto = @lote036_nuevo WHERE Crear = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto WHERE IdProyecto IS NULL),
  'Lote 11: no se pudo crear el proyecto nuevo.');

INSERT INTO proyectoxcontratante (IdProyecto, IdContratante)
SELECT r.IdProyecto, @lote036_cliente FROM tmp_pm_proyecto_resuelto r WHERE r.Crear = 1;

-- El trigger valida cada código contra el ubigeo del INEI.
INSERT INTO proyecto_ubicacion (IdProyecto, CodigoUbigeo)
SELECT r.IdProyecto, u.CodigoUbigeo
  FROM tmp_pm_ubicacion u
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.Crear = 1
 ORDER BY u.CodigoUbigeo;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyectos', CONCAT('proyecto ', r.IdProyecto), 'Nombre', NULL, r.NombreOficial
  FROM tmp_pm_proyecto_resuelto r WHERE r.Crear = 1;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyectos', CONCAT('proyecto ', r.IdProyecto), 'IdLineaServicio', NULL, t.Linea
  FROM tmp_pm_proyecto_resuelto r
  JOIN tmp_pm_proyecto t ON t.Caso = r.Caso
 WHERE r.Crear = 1;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', r.IdProyecto), 'IdContratante', NULL,
       CAST(@lote036_cliente AS CHAR)
  FROM tmp_pm_proyecto_resuelto r WHERE r.Crear = 1;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyecto_ubicacion', CONCAT('proyecto ', r.IdProyecto), 'CodigoUbigeo', NULL, u.CodigoUbigeo
  FROM tmp_pm_ubicacion u
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = u.Caso
 WHERE r.Crear = 1
 ORDER BY u.CodigoUbigeo;

-- Mismo contenido que registra la API al crear un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'CREAR', 'proyecto', CAST(r.IdProyecto AS CHAR), NULL,
       JSON_OBJECT(
         'nombre', r.NombreOficial,
         'id_linea_servicio', r.IdLineaServicio,
         'clientes', JSON_ARRAY(@lote036_cliente),
         'ubicaciones', (SELECT CAST(CONCAT('["', GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo SEPARATOR '","'), '"]') AS JSON)
                           FROM proyecto_ubicacion u WHERE u.IdProyecto = r.IdProyecto)),
       'migracion-036'
  FROM tmp_pm_proyecto_resuelto r WHERE r.Crear = 1;

-- ----------------------------------------------------------------------------- 3. contratos (H-14)

UPDATE tmp_pm_contrato_resuelto x
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = x.Caso
   SET x.IdProyecto = r.IdProyecto,
       x.Nuevo = x.IdContrato IS NULL;

INSERT INTO contratosdeproyectos
  (IdProyecto, IdContratante1, TipoContrato, IdContratoPadre, NroDocumentoProyecto, ObjetoContrato,
   FechaSuscripcion, FechaInicio, FechaFin, ImporteTotal, VariacionImporte, Moneda, Observacion, Estado)
SELECT x.IdProyecto, @lote036_cliente, 'PRINCIPAL', NULL, g.Numero, g.Objeto,
       g.FechaSuscripcion, g.FechaInicio, g.FechaFin, g.ImporteTotal, NULL, 'PEN', g.Observacion, 'A'
  FROM tmp_pm_contrato_resuelto x
  JOIN tmp_pm_contrato g ON g.Caso = x.Caso
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

UPDATE tmp_pm_contrato_resuelto x
  JOIN tmp_pm_contrato g ON g.Caso = x.Caso
   SET x.IdContrato = (SELECT MIN(k.IdContratoProyecto) FROM contratosdeproyectos k
                        WHERE k.IdProyecto = x.IdProyecto AND k.IdContratante1 = @lote036_cliente
                          AND k.TipoContrato = 'PRINCIPAL' AND k.NroDocumentoProyecto = g.Numero COLLATE utf8mb4_bin)
 WHERE x.Nuevo = 1;

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_contrato_resuelto WHERE IdContrato IS NULL),
  'Lote 11: no se pudo crear una orden de servicio del lote.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-14', 'contratosdeproyectos',
       CONCAT('proyecto ', k.IdProyecto, ' ', k.TipoContrato, ' ', k.IdContratoProyecto),
       'ImporteTotal', NULL, CAST(k.ImporteTotal AS CHAR)
  FROM tmp_pm_contrato_resuelto x
  JOIN contratosdeproyectos k ON k.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

-- Mismo contenido que registra la API al crear un contrato.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'CREAR', 'contrato', CAST(k.IdContratoProyecto AS CHAR), NULL,
       JSON_OBJECT(
         'id_proyecto', k.IdProyecto,
         'id_cliente', k.IdContratante1,
         'tipo_contrato', k.TipoContrato,
         'id_contrato_padre', k.IdContratoPadre,
         'numero_documento', k.NroDocumentoProyecto,
         'objeto', k.ObjetoContrato,
         'fecha_suscripcion', DATE_FORMAT(k.FechaSuscripcion, '%Y-%m-%d'),
         'fecha_inicio', DATE_FORMAT(k.FechaInicio, '%Y-%m-%d'),
         'fecha_fin', DATE_FORMAT(k.FechaFin, '%Y-%m-%d'),
         'importe_total', CAST(k.ImporteTotal AS CHAR),
         'variacion_importe', CAST(k.VariacionImporte AS CHAR),
         'moneda', k.Moneda,
         'nombre_consorcio', k.NombreConsorcio,
         'porcentaje_participacion', CAST(k.PorcentajeParticipacion AS CHAR),
         'observacion', k.Observacion,
         'estado', k.Estado),
       'migracion-036'
  FROM tmp_pm_contrato_resuelto x
  JOIN contratosdeproyectos k ON k.IdContratoProyecto = x.IdContrato
 WHERE x.Nuevo = 1
 ORDER BY x.Caso;

-- ----------------------------------------------------------------------------- 4. comprobantes: proyecto y contrato (H-13, H-14)

UPDATE tmp_pm_comprobante_resuelto c
  JOIN tmp_pm_proyecto_resuelto r ON r.Caso = c.Caso
  JOIN tmp_pm_contrato_resuelto x ON x.Caso = c.Caso
   SET c.ProyectoNuevo = r.IdProyecto,
       c.ContratoNuevo = IF(c.Vincular = 1, x.IdContrato, NULL);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'comprobantespago', Registro, 'IdProyecto',
       CAST(IdProyecto AS CHAR), CAST(ProyectoNuevo AS CHAR)
  FROM tmp_pm_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-14', 'comprobantespago', Registro, 'IdContratoProyecto',
       CAST(ContratoAnterior AS CHAR), CAST(ContratoNuevo AS CHAR)
  FROM tmp_pm_comprobante_resuelto
 WHERE NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (IdProyecto <=> ProyectoNuevo), JSON_OBJECT('id_proyecto', IdProyecto), JSON_OBJECT()),
         IF(NOT (ContratoAnterior <=> ContratoNuevo), JSON_OBJECT('id_contrato', ContratoAnterior), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (IdProyecto <=> ProyectoNuevo), JSON_OBJECT('id_proyecto', ProyectoNuevo), JSON_OBJECT()),
         IF(NOT (ContratoAnterior <=> ContratoNuevo), JSON_OBJECT('id_contrato', ContratoNuevo), JSON_OBJECT())),
       'migracion-036'
  FROM tmp_pm_comprobante_resuelto
 WHERE NOT (IdProyecto <=> ProyectoNuevo) OR NOT (ContratoAnterior <=> ContratoNuevo)
 ORDER BY IdComprobante;

-- Proyecto y contrato a la vez: las claves foráneas exigen el cliente vinculado al proyecto y
-- el contrato del mismo cliente y proyecto.
UPDATE comprobantespago cp
  JOIN tmp_pm_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
   SET cp.IdProyecto = c.ProyectoNuevo,
       cp.IdContratoProyecto = c.ContratoNuevo
 WHERE NOT (cp.IdProyecto <=> c.ProyectoNuevo) OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo);

-- ----------------------------------------------------------------------------- 5. proyecto compartido (H-13)

-- El cliente ya no tiene comprobantes ni contratos en el proyecto compartido: deja de estar
-- vinculado. El proyecto sigue con sus otros clientes.
CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp
               WHERE cp.IdProyecto = @lote036_compartido AND cp.IdContratante = @lote036_cliente),
  'Lote 11: el cliente aún tiene comprobantes en el proyecto compartido.');

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-13', 'proyectoxcontratante', CONCAT('proyecto ', x.IdProyecto), 'IdContratante',
       CAST(x.IdContratante AS CHAR), NULL
  FROM proyectoxcontratante x
 WHERE x.IdProyecto = @lote036_compartido AND x.IdContratante = @lote036_cliente;

-- Mismo contenido que registra la API al desvincular un cliente de un proyecto.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'DESASOCIAR', 'proyecto', CAST(x.IdProyecto AS CHAR),
       JSON_OBJECT('id_cliente', x.IdContratante), NULL, 'migracion-036'
  FROM proyectoxcontratante x
 WHERE x.IdProyecto = @lote036_compartido AND x.IdContratante = @lote036_cliente;

DELETE x FROM proyectoxcontratante x
 WHERE x.IdProyecto = @lote036_compartido AND x.IdContratante = @lote036_cliente;

-- ----------------------------------------------------------------------------- 6. entregable

DROP TEMPORARY TABLE IF EXISTS tmp_pm_linea;
CREATE TEMPORARY TABLE tmp_pm_linea (
  IdComprobanteConcepto INT               NOT NULL PRIMARY KEY,
  IdComprobante         INT               NOT NULL,
  Registro              VARCHAR(100)      NOT NULL,
  Orden                 INT               NOT NULL,
  IdAnterior            SMALLINT UNSIGNED NOT NULL,
  IdNuevo               SMALLINT UNSIGNED NOT NULL,
  CodigoAnterior        VARCHAR(60)       NOT NULL,
  CodigoNuevo           VARCHAR(60)       NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO tmp_pm_linea
  (IdComprobanteConcepto, IdComprobante, Registro, Orden, IdAnterior, IdNuevo, CodigoAnterior, CodigoNuevo)
SELECT cc.IdComprobanteConcepto, c.IdComprobante, CONCAT(c.Registro, ' #', cc.OrdenDetalle), cc.OrdenDetalle,
       c.IdEntregableAnterior, c.IdEntregable, c.EntregableAnterior, c.Entregable
  FROM tmp_pm_comprobante_resuelto c
  JOIN comprobanteconceptos cc ON cc.IdComprobante = c.IdComprobante AND cc.IdTipoEntregable = c.IdEntregableAnterior
 WHERE c.IdEntregableAnterior <> c.IdEntregable;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'CATALOGO', 'comprobanteconceptos', Registro, 'IdTipoEntregable', CodigoAnterior, CodigoNuevo
  FROM tmp_pm_linea
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdAnterior),
       JSON_OBJECT('linea', Orden, 'id_tipo_entregable', IdNuevo),
       'migracion-036'
  FROM tmp_pm_linea
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_pm_linea x ON x.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.IdTipoEntregable = x.IdNuevo;

-- ----------------------------------------------------------------------------- 7. direcciones (H-12)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-12', 'comprobantespago', Registro, 'IdDireccion', CAST(Actual AS CHAR), CAST(IdNueva AS CHAR)
  FROM tmp_pm_direccion_resuelta
 WHERE NOT (Actual <=> IdNueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('id_direccion', Actual), JSON_OBJECT('id_direccion', IdNueva), 'migracion-036'
  FROM tmp_pm_direccion_resuelta
 WHERE NOT (Actual <=> IdNueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_pm_direccion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.IdDireccion = r.IdNueva
 WHERE NOT (cp.IdDireccion <=> r.IdNueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-12', 'contratantedirecciones', Registro, 'Activa', '1', '0'
  FROM tmp_pm_direccion_inactiva_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

-- Mismo formato que la API (actualizar una dirección del cliente).
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'direccion', CAST(IdDireccion AS CHAR),
       JSON_OBJECT('activa', TRUE), JSON_OBJECT('activa', FALSE), 'migracion-036'
  FROM tmp_pm_direccion_inactiva_resuelta
 WHERE Activa <> 0
 ORDER BY IdDireccion;

UPDATE contratantedirecciones d
  JOIN tmp_pm_direccion_inactiva_resuelta r ON r.IdDireccion = d.IdDireccion
   SET d.Activa = 0
 WHERE d.Activa <> 0;

-- ----------------------------------------------------------------------------- 8. importe de la NC (H-05)

-- Primero el importe que anula (el trigger revalida que no supere el total de la factura),
-- luego su valor de venta (el IGV y el total son columnas calculadas) y su línea.
INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-05', 'notacredito_referencia', Registro, 'MontoAfectado',
       CAST(MontoActual AS CHAR), CAST(MontoNuevo AS CHAR)
  FROM tmp_pm_nota_resuelta
 WHERE MontoActual <> MontoNuevo
 ORDER BY IdNC;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-05', 'comprobantespago', Registro, 'ValorVenta',
       CAST(ValorVentaActual AS CHAR), CAST(ValorVentaNuevo AS CHAR)
  FROM tmp_pm_nota_importe_resuelta
 WHERE ValorVentaActual <> ValorVentaNuevo
 ORDER BY IdNC;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-05', 'comprobanteconceptos', CONCAT(Registro, ' #', Orden), 'ValorUnitario',
       CAST(ValorUnitario AS CHAR), CAST(CAST(ValorVentaNuevo AS DECIMAL(18,6)) AS CHAR)
  FROM tmp_pm_nota_importe_resuelta
 WHERE ValorVentaActual <> ValorVentaNuevo
 ORDER BY IdNC;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdNC AS CHAR),
       JSON_OBJECT('valor_venta', CAST(ValorVentaActual AS CHAR), 'total', CAST(TotalActual AS CHAR),
                   'facturas', JSON_ARRAY(JSON_OBJECT('id_factura', IdFactura,
                                                      'monto_afectado', CAST(MontoActual AS CHAR))),
                   'linea', Orden, 'valor_unitario', CAST(ValorUnitario AS CHAR)),
       JSON_OBJECT('valor_venta', CAST(ValorVentaNuevo AS CHAR), 'total', CAST(TotalNuevo AS CHAR),
                   'facturas', JSON_ARRAY(JSON_OBJECT('id_factura', IdFactura,
                                                      'monto_afectado', CAST(MontoNuevo AS CHAR))),
                   'linea', Orden, 'valor_unitario', CAST(CAST(ValorVentaNuevo AS DECIMAL(18,6)) AS CHAR)),
       'migracion-036'
  FROM tmp_pm_nota_importe_resuelta
 WHERE ValorVentaActual <> ValorVentaNuevo OR MontoActual <> MontoNuevo
 ORDER BY IdNC;

UPDATE notacredito_referencia x
  JOIN tmp_pm_nota_resuelta n ON n.IdNC = x.IdComprobanteNC AND n.IdFactura = x.IdComprobanteFactura
   SET x.MontoAfectado = n.MontoNuevo
 WHERE x.MontoAfectado <> n.MontoNuevo;

UPDATE comprobantespago cp
  JOIN tmp_pm_nota_importe_resuelta i ON i.IdNC = cp.IdComprobante
   SET cp.ValorVenta = i.ValorVentaNuevo
 WHERE cp.ValorVenta <> i.ValorVentaNuevo;

UPDATE comprobanteconceptos cc
  JOIN tmp_pm_nota_importe_resuelta i ON i.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.ValorUnitario = i.ValorVentaNuevo
 WHERE cc.ValorUnitario <> i.ValorVentaNuevo;

-- ----------------------------------------------------------------------------- 9. motivo de las NC (H-19)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-19', 'notascredito', Registro, 'Motivo', MotivoActual, Nuevo
  FROM tmp_pm_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-19', 'comprobanteconceptos', CONCAT(Registro, ' #1'), 'Descripcion', LineaActual, Nuevo
  FROM tmp_pm_motivo_resuelto
 WHERE NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdNC AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', MotivoActual), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', LineaActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin), JSON_OBJECT('motivo', Nuevo), JSON_OBJECT()),
         IF(NOT (LineaActual = Nuevo COLLATE utf8mb4_bin),
            JSON_OBJECT('linea', 1, 'descripcion', Nuevo), JSON_OBJECT())),
       'migracion-036'
  FROM tmp_pm_motivo_resuelto
 WHERE NOT (MotivoActual = Nuevo COLLATE utf8mb4_bin) OR NOT (LineaActual = Nuevo COLLATE utf8mb4_bin)
 ORDER BY IdNC;

UPDATE notascredito n
  JOIN tmp_pm_motivo_resuelto r ON r.IdNC = n.IdComprobanteNC
   SET n.Motivo = r.Nuevo
 WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin);

UPDATE comprobanteconceptos cc
  JOIN tmp_pm_motivo_resuelto r ON r.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = r.Nuevo
 WHERE NOT (cc.Descripcion = r.Nuevo COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 10. descripciones (H-29)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-29', 'comprobanteconceptos', Registro, 'Descripcion', Actual, Nueva
  FROM tmp_pm_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('linea', Orden, 'descripcion', Actual),
       JSON_OBJECT('linea', Orden, 'descripcion', Nueva),
       'migracion-036'
  FROM tmp_pm_descripcion_resuelta
 WHERE NOT (Actual = Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante, Orden;

UPDATE comprobanteconceptos cc
  JOIN tmp_pm_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
   SET cc.Descripcion = d.Nueva
 WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 11. condición y cuotas (H-18)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-18', 'comprobantespago', Registro, 'CondicionPago', Anterior, Nueva
  FROM tmp_pm_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('condicion_pago', Anterior), JSON_OBJECT('condicion_pago', Nueva), 'migracion-036'
  FROM tmp_pm_condicion_resuelta
 WHERE NOT (Anterior <=> Nueva)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_pm_condicion_resuelta c ON c.IdComprobante = cp.IdComprobante
   SET cp.CondicionPago = c.Nueva
 WHERE NOT (cp.CondicionPago <=> c.Nueva);

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-18', 'comprobante_cuota', CONCAT(r.Registro, ' cuota ', r.NumeroCuota),
       'FechaVencimiento y Monto', NULL, CONCAT(DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'), ' ', r.Monto)
  FROM tmp_pm_cuota_resuelta r
  JOIN tmp_pm_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- Mismo formato que la ficha del comprobante en la API.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(r.IdComprobante AS CHAR),
       JSON_OBJECT('cuotas', JSON_ARRAY()),
       JSON_OBJECT('cuotas', JSON_ARRAYAGG(JSON_OBJECT(
         'numero', r.NumeroCuota,
         'vencimiento', DATE_FORMAT(r.FechaVencimiento, '%Y-%m-%d'),
         'monto', CAST(r.Monto AS CHAR)))),
       'migracion-036'
  FROM tmp_pm_cuota_resuelta r
  JOIN tmp_pm_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 GROUP BY r.IdComprobante
 ORDER BY r.IdComprobante;

-- El trigger exige factura al crédito (o NC tipo 13) y vencimiento posterior a la emisión.
INSERT INTO comprobante_cuota (IdComprobante, NumeroCuota, FechaVencimiento, Monto)
SELECT r.IdComprobante, r.NumeroCuota, r.FechaVencimiento, r.Monto
  FROM tmp_pm_cuota_resuelta r
  JOIN tmp_pm_cuota_comprobante k ON k.IdComprobante = r.IdComprobante
 WHERE k.Existentes = 0
 ORDER BY r.IdComprobante, r.NumeroCuota;

-- ----------------------------------------------------------------------------- 12. observación (H-31)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-31', 'comprobantespago', Registro, 'Observacion', Actual, Nueva
  FROM tmp_pm_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'comprobante', CAST(IdComprobante AS CHAR),
       JSON_OBJECT('observacion', Actual), JSON_OBJECT('observacion', Nueva), 'migracion-036'
  FROM tmp_pm_observacion_resuelta
 WHERE NOT (Actual <=> Nueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE comprobantespago cp
  JOIN tmp_pm_observacion_resuelta r ON r.IdComprobante = cp.IdComprobante
   SET cp.Observacion = r.Nueva
 WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- 13. detracciones (H-21)

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-21', 'detracciones', Registro, 'DepositadoPor', PorActual, PorNuevo
  FROM tmp_pm_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-21', 'detracciones', Registro, 'CodigoBienServicio', CodigoActual, CodigoNuevo
  FROM tmp_pm_detraccion_resuelta
 WHERE NOT (CodigoActual <=> CodigoNuevo)
 ORDER BY IdComprobante;

INSERT INTO sis_correccion_historica (Migracion, Hallazgo, Tabla, Registro, Columna, ValorAnterior, ValorNuevo)
SELECT '036', 'H-21', 'detracciones', Registro, 'Observacion', ObservacionActual, ObservacionNueva
  FROM tmp_pm_detraccion_resuelta
 WHERE NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

-- Mismo formato que la API: solo los campos que cambiaron.
INSERT INTO aud_evento (IdUsuario, Usuario, Accion, Entidad, IdEntidad, Antes, Despues, RequestId)
SELECT NULL, 'sistema:migracion_036', 'ACTUALIZAR', 'detraccion', CAST(IdDetraccion AS CHAR),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorActual), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoActual), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionActual), JSON_OBJECT())),
       JSON_MERGE_PRESERVE(
         IF(NOT (PorActual <=> PorNuevo), JSON_OBJECT('depositado_por', PorNuevo), JSON_OBJECT()),
         IF(NOT (CodigoActual <=> CodigoNuevo), JSON_OBJECT('codigo_bien_servicio', CodigoNuevo), JSON_OBJECT()),
         IF(NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin),
            JSON_OBJECT('observacion', ObservacionNueva), JSON_OBJECT())),
       'migracion-036'
  FROM tmp_pm_detraccion_resuelta
 WHERE NOT (PorActual <=> PorNuevo)
    OR NOT (CodigoActual <=> CodigoNuevo)
    OR NOT (ObservacionActual <=> ObservacionNueva COLLATE utf8mb4_bin)
 ORDER BY IdComprobante;

UPDATE detracciones d
  JOIN tmp_pm_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
   SET d.DepositadoPor = r.PorNuevo,
       d.CodigoBienServicio = r.CodigoNuevo,
       d.Observacion = r.ObservacionNueva
 WHERE NOT (r.PorActual <=> r.PorNuevo)
    OR NOT (r.CodigoActual <=> r.CodigoNuevo)
    OR NOT (r.ObservacionActual <=> r.ObservacionNueva COLLATE utf8mb4_bin);

-- ----------------------------------------------------------------------------- comprobación final

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto r
                LEFT JOIN proyectos p ON p.IdProyecto = r.IdProyecto
               WHERE NOT (p.Nombre <=> r.NombreOficial COLLATE utf8mb4_bin)
                  OR NOT (p.IdLineaServicio <=> r.IdLineaServicio)),
  'Lote 11: un proyecto no quedó con su nombre oficial o su línea de servicio.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(pu.CodigoUbigeo ORDER BY pu.CodigoUbigeo)
                             FROM proyecto_ubicacion pu WHERE pu.IdProyecto = r.IdProyecto)
                          <=> (SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                 FROM tmp_pm_ubicacion u WHERE u.Caso = r.Caso))),
  'Lote 11: un proyecto no quedó con su ubicación.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_proyecto_resuelto r
               WHERE NOT ((SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
                             FROM proyectoxcontratante x WHERE x.IdProyecto = r.IdProyecto)
                          <=> CAST(@lote036_cliente AS CHAR))),
  'Lote 11: un proyecto del lote no quedó vinculado solo al cliente.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM contratosdeproyectos k JOIN tmp_pm_contrato_resuelto x ON x.IdProyecto = k.IdProyecto
               WHERE NOT (k.IdContratoProyecto <=> x.IdContrato)),
  'Lote 11: un proyecto del lote quedó con otros contratos.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_contrato_resuelto x
      JOIN tmp_pm_contrato g ON g.Caso = x.Caso
      LEFT JOIN contratosdeproyectos k ON k.IdContratoProyecto = x.IdContrato
     WHERE NOT (k.ImporteTotal <=> g.ImporteTotal) OR NOT (k.FechaSuscripcion <=> g.FechaSuscripcion)
        OR NOT (k.FechaInicio <=> g.FechaInicio) OR NOT (k.FechaFin <=> g.FechaFin)
        OR NOT (k.NroDocumentoProyecto <=> g.Numero COLLATE utf8mb4_bin)
        OR NOT (k.ObjetoContrato <=> g.Objeto COLLATE utf8mb4_bin)
        OR NOT (k.Observacion <=> g.Observacion COLLATE utf8mb4_bin) OR NOT (k.TipoContrato <=> 'PRINCIPAL')
        OR NOT (k.IdProyecto <=> x.IdProyecto) OR NOT (k.IdContratante1 <=> @lote036_cliente)
        OR NOT (k.Estado <=> 'A') OR NOT (k.Moneda <=> 'PEN')),
  'Lote 11: una orden de servicio no quedó con los datos del lote.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobantespago cp JOIN tmp_pm_comprobante_resuelto c ON c.IdComprobante = cp.IdComprobante
               WHERE cp.IdContratante <> @lote036_cliente OR NOT (cp.IdProyecto <=> c.ProyectoNuevo)
                  OR NOT (cp.IdContratoProyecto <=> c.ContratoNuevo) OR NOT (cp.IdDireccion <=> c.DireccionEsperada)
                  OR cp.Total <> c.TotalEsperado),
  'Lote 11: un comprobante no quedó con su cliente, proyecto, contrato, dirección o total.');

-- Cada orden deja por facturar lo esperado, con las mismas cuentas de la API.
CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_contrato_resuelto x
      JOIN tmp_pm_contrato g ON g.Caso = x.Caso
     WHERE g.ImporteTotal - g.PorFacturar
           <> (SELECT COALESCE(SUM(cp.Total), 0) FROM comprobantespago cp WHERE cp.IdContratoProyecto = x.IdContrato)
              - (SELECT COALESCE(SUM(r.MontoAfectado), 0)
                   FROM notacredito_referencia r
                   JOIN comprobantespago f ON f.IdComprobante = r.IdComprobanteFactura
                  WHERE f.IdContratoProyecto = x.IdContrato)),
  'Lote 11: una orden de servicio no quedó con lo que deja por facturar.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc JOIN tmp_pm_comprobante_resuelto c ON c.IdComprobante = cc.IdComprobante
               WHERE NOT (cc.IdTipoEntregable <=> c.IdEntregable)),
  'Lote 11: una línea no quedó con su tipo de entregable.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM comprobanteconceptos cc
                JOIN tmp_pm_descripcion_resuelta d ON d.IdComprobanteConcepto = cc.IdComprobanteConcepto
               WHERE NOT (cc.Descripcion = d.Nueva COLLATE utf8mb4_bin)),
  'Lote 11: una línea no quedó con la descripción de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_motivo_resuelto r
                JOIN notascredito n ON n.IdComprobanteNC = r.IdNC
                LEFT JOIN comprobanteconceptos cc ON cc.IdComprobanteConcepto = r.IdComprobanteConcepto
               WHERE NOT (n.Motivo = r.Nuevo COLLATE utf8mb4_bin) OR NOT (cc.Descripcion <=> r.Nuevo COLLATE utf8mb4_bin)),
  'Lote 11: una NC no quedó con el motivo de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_nota_resuelta n
                LEFT JOIN notacredito_referencia x
                  ON x.IdComprobanteNC = n.IdNC AND x.IdComprobanteFactura = n.IdFactura
               WHERE NOT (x.MontoAfectado <=> n.MontoNuevo)),
  'Lote 11: una NC no quedó con el importe que anula según su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_nota_importe_resuelta i
                JOIN comprobantespago cp ON cp.IdComprobante = i.IdNC
                LEFT JOIN comprobanteconceptos cc ON cc.IdComprobanteConcepto = i.IdComprobanteConcepto
               WHERE cp.ValorVenta <> i.ValorVentaNuevo OR cp.Total <> i.TotalNuevo
                  OR NOT (cc.ValorUnitario <=> CAST(i.ValorVentaNuevo AS DECIMAL(18,6)))
                  OR NOT (cc.Importe <=> i.ValorVentaNuevo)),
  'Lote 11: la NC corregida no quedó con el valor de venta y el total de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_condicion_resuelta c JOIN comprobantespago cp ON cp.IdComprobante = c.IdComprobante
               WHERE NOT (cp.CondicionPago <=> c.Nueva)),
  'Lote 11: una factura no quedó con su condición de pago.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_cuota_comprobante k
     WHERE k.Cuotas <> (SELECT COUNT(*) FROM comprobante_cuota q WHERE q.IdComprobante = k.IdComprobante))
  AND NOT EXISTS (
    SELECT 1 FROM tmp_pm_cuota_resuelta r
     WHERE NOT EXISTS (SELECT 1 FROM comprobante_cuota q
                        WHERE q.IdComprobante = r.IdComprobante AND q.NumeroCuota = r.NumeroCuota
                          AND q.FechaVencimiento = r.FechaVencimiento AND q.Monto = r.Monto)),
  'Lote 11: un comprobante no quedó con las cuotas de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_observacion_resuelta r JOIN comprobantespago cp ON cp.IdComprobante = r.IdComprobante
               WHERE NOT (cp.Observacion <=> r.Nueva COLLATE utf8mb4_bin)),
  'Lote 11: un comprobante no quedó con la observación de su PDF.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM detracciones d JOIN tmp_pm_detraccion_resuelta r ON r.IdDetraccion = d.IdDetraccion
               WHERE d.Estado <> 'REGISTRADA' OR NOT (TRIM(d.NumeroConstancia) <=> r.ConstanciaEsperada)
                  OR NOT (d.PorcentajeDetraccion <=> r.PorcentajeEsperado)
                  OR NOT (d.MontoDetraccion <=> r.MontoEsperado) OR NOT (d.FechaDetraccion <=> r.FechaEsperada)
                  OR NOT (d.MontoDepositado <=> r.DepositadoEsperado) OR NOT (d.DepositadoPor <=> r.PorNuevo)
                  OR NOT (d.CodigoBienServicio <=> r.CodigoNuevo)
                  OR NOT (d.Observacion <=> r.ObservacionNueva COLLATE utf8mb4_bin)),
  'Lote 11: una detracción no quedó con los datos de su constancia.');

CALL sis_exigir(
  NOT EXISTS (SELECT 1 FROM tmp_pm_direccion_inactiva_resuelta r
                JOIN contratantedirecciones d ON d.IdDireccion = r.IdDireccion
               WHERE d.Activa <> 0
                  OR EXISTS (SELECT 1 FROM comprobantespago cp WHERE cp.IdDireccion = r.IdDireccion)),
  'Lote 11: la dirección duplicada no quedó inactiva y sin comprobantes.');

-- El proyecto compartido queda sin el cliente y, por lo demás, como estaba.
CALL sis_exigir(
  NOT @lote036_aplica
  OR (NOT EXISTS (SELECT 1 FROM proyectoxcontratante x
                   WHERE x.IdProyecto = @lote036_compartido AND x.IdContratante = @lote036_cliente)
      AND @lote036_huella_compartido <=> (
        SELECT CONCAT(p.Nombre, '|', COALESCE(p.IdLineaServicio, ''), '|',
                      COALESCE((SELECT GROUP_CONCAT(x.IdContratante ORDER BY x.IdContratante)
                                  FROM proyectoxcontratante x
                                 WHERE x.IdProyecto = p.IdProyecto AND x.IdContratante <> @lote036_cliente), ''), '|',
                      COALESCE((SELECT GROUP_CONCAT(CONCAT(cp.IdComprobante, ':', cp.IdContratante, ':', cp.Total, ':',
                                                           COALESCE(cp.IdContratoProyecto, '')) ORDER BY cp.IdComprobante)
                                  FROM comprobantespago cp
                                 WHERE cp.IdProyecto = p.IdProyecto AND cp.IdContratante <> @lote036_cliente), ''), '|',
                      COALESCE((SELECT GROUP_CONCAT(u.CodigoUbigeo ORDER BY u.CodigoUbigeo)
                                  FROM proyecto_ubicacion u WHERE u.IdProyecto = p.IdProyecto), ''), '|',
                      (SELECT COUNT(*) FROM contratosdeproyectos k WHERE k.IdProyecto = p.IdProyecto))
          FROM proyectos p
         WHERE p.IdProyecto = @lote036_compartido)),
  'Lote 11: el proyecto compartido no quedó sin el cliente o cambió en otra cosa.');

-- Lo que determina el saldo no cambió: pagos, depósitos y ajustes; el facturado neto de cada
-- proyecto es el de sus documentos, y el del cliente es el nuevo.
CALL sis_exigir(
  NOT @lote036_aplica
  OR @lote036_pagos =
     (SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(pg.MontoAplicado), 0), '|', COALESCE(SUM(pg.MontoConsumidoDeposito), 0),
                    '|', COALESCE(SUM(d.MontoTotalDepositado), 0), '|', COALESCE(SUM(d.Estado = 'VIGENTE'), 0))
        FROM pagosfactura pg
        JOIN comprobantespago cp ON cp.IdComprobante = pg.IdComprobante
        JOIN depositosbanco d ON d.IdDepositoBancario = pg.IdDepositoBancario
       WHERE cp.IdContratante = @lote036_cliente),
  'Lote 11: los pagos o los depósitos del cliente cambiaron.');

CALL sis_exigir(
  NOT @lote036_aplica
  OR @lote036_ajustes =
     (SELECT CONCAT(COUNT(*), '|', COALESCE(SUM(a.MontoRegularizado), 0), '|',
                    COALESCE(GROUP_CONCAT(CONCAT(a.IdRegularizacion, ':', a.Estado, ':', a.Naturaleza)
                                          ORDER BY a.IdRegularizacion), ''))
        FROM regularizacionesfactura a
        JOIN comprobantespago cp ON cp.IdComprobante = a.IdComprobante
       WHERE cp.IdContratante = @lote036_cliente),
  'Lote 11: los ajustes del cliente cambiaron.');

CALL sis_exigir(
  NOT EXISTS (
    SELECT 1 FROM tmp_pm_proyecto_resuelto r
     WHERE r.Neto <> (SELECT COALESCE(SUM(cp.Total), 0)
                        FROM comprobantespago cp
                        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
                       WHERE cp.IdProyecto = r.IdProyecto)
                   - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
                        FROM notacredito_referencia x
                        JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
                       WHERE f.IdProyecto = r.IdProyecto)),
  'Lote 11: el facturado neto de un proyecto no es el de sus documentos.');

CALL sis_exigir(
  NOT @lote036_aplica
  OR @lote036_neto_nuevo =
     (SELECT COALESCE(SUM(cp.Total), 0)
        FROM comprobantespago cp
        JOIN tiposcomprobante t ON t.IdTipoComprobante = cp.IdTipoComprobante AND t.CodigoSunat = '01'
       WHERE cp.IdContratante = @lote036_cliente)
     - (SELECT COALESCE(SUM(x.MontoAfectado), 0)
          FROM notacredito_referencia x
          JOIN comprobantespago f ON f.IdComprobante = x.IdComprobanteFactura
         WHERE f.IdContratante = @lote036_cliente),
  'Lote 11: el facturado neto del cliente no quedó en el de sus PDF.');

DROP TEMPORARY TABLE tmp_pm_linea;
DROP TEMPORARY TABLE tmp_pm_auditoria;
DROP TEMPORARY TABLE tmp_pm_detraccion_resuelta;
DROP TEMPORARY TABLE tmp_pm_observacion_resuelta;
DROP TEMPORARY TABLE tmp_pm_cuota_comprobante;
DROP TEMPORARY TABLE tmp_pm_cuota_resuelta;
DROP TEMPORARY TABLE tmp_pm_condicion_resuelta;
DROP TEMPORARY TABLE tmp_pm_direccion_inactiva_resuelta;
DROP TEMPORARY TABLE tmp_pm_direccion_resuelta;
DROP TEMPORARY TABLE tmp_pm_descripcion_resuelta;
DROP TEMPORARY TABLE tmp_pm_facturado;
DROP TEMPORARY TABLE tmp_pm_motivo_resuelto;
DROP TEMPORARY TABLE tmp_pm_nota_importe_resuelta;
DROP TEMPORARY TABLE tmp_pm_nota_resuelta;
DROP TEMPORARY TABLE tmp_pm_comprobante_resuelto;
DROP TEMPORARY TABLE tmp_pm_contrato_resuelto;
DROP TEMPORARY TABLE tmp_pm_proyecto_resuelto;
DROP TEMPORARY TABLE tmp_pm_detraccion;
DROP TEMPORARY TABLE tmp_pm_observacion;
DROP TEMPORARY TABLE tmp_pm_cuota;
DROP TEMPORARY TABLE tmp_pm_condicion;
DROP TEMPORARY TABLE tmp_pm_direccion_inactiva;
DROP TEMPORARY TABLE tmp_pm_direccion;
DROP TEMPORARY TABLE tmp_pm_descripcion;
DROP TEMPORARY TABLE tmp_pm_motivo;
DROP TEMPORARY TABLE tmp_pm_nota_importe;
DROP TEMPORARY TABLE tmp_pm_nota;
DROP TEMPORARY TABLE tmp_pm_comprobante;
DROP TEMPORARY TABLE tmp_pm_contrato;
DROP TEMPORARY TABLE tmp_pm_ubicacion;
DROP TEMPORARY TABLE tmp_pm_compartido;
DROP TEMPORARY TABLE tmp_pm_proyecto;
DROP TEMPORARY TABLE tmp_pm_cliente;

COMMIT;
