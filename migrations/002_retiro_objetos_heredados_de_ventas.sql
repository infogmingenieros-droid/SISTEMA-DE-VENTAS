-- =============================================================================
-- 002_retiro_objetos_heredados_de_ventas.sql
--
-- Objetivo : Retirar los procedimientos almacenados, vistas y la tabla heredados del
--            flujo de ventas anterior. Gerencia confirmó (2026-11-20) que ninguna
--            aplicación, persona ni reporte los usa. Su lógica la reemplaza la API
--            (servicios con transacción, permisos y auditoría).
--            - Las vistas calculaban el estado de cobranza con la tolerancia fija en
--              S/ 1.00 y los nombres de banco escritos en el código; el cálculo pasa a
--              la API con tolerancias parametrizadas (migración 006).
--            - `pagoscuotas` estaba marcada como LEGACY y no tiene registros.
--            No se tocan los procedimientos de otros módulos ni los de proyectos y
--            contratos (se revisan en la fase de maestros).
-- Fecha    : 2026-11-20
-- Reversión: las definiciones originales están en docs/db/esquema.sql (línea base);
--            basta volver a ejecutar sus bloques CREATE VIEW / CREATE PROCEDURE.
-- =============================================================================

-- Vistas (vista_comprobante_excel depende de vistaestadofacturacion).
DROP VIEW IF EXISTS vista_comprobante_excel;
DROP VIEW IF EXISTS vistaestadofacturacion;

-- Procedimientos de facturación, notas de crédito, detalle, depósitos y pagos.
DROP PROCEDURE IF EXISTS factura_insertar;
DROP PROCEDURE IF EXISTS factura_actualizar;
DROP PROCEDURE IF EXISTS nota_credito_insertar;
DROP PROCEDURE IF EXISTS detalle_insertar;
DROP PROCEDURE IF EXISTS detalle_actualizar;
DROP PROCEDURE IF EXISTS detalle_eliminar;
DROP PROCEDURE IF EXISTS deposito_insertar;
DROP PROCEDURE IF EXISTS deposito_actualizar;
DROP PROCEDURE IF EXISTS deposito_eliminar_si_no_aplicado;
DROP PROCEDURE IF EXISTS deposito_saldo;
DROP PROCEDURE IF EXISTS pago_aplicar;
DROP PROCEDURE IF EXISTS pago_revertir;
DROP PROCEDURE IF EXISTS sp_vta_consultar_comprobante;

-- Tabla de cuotas heredada, sin registros (reemplazada por depositosbanco + pagosfactura).
-- Salvaguarda: si en el entorno de destino tuviera datos, la migración se detiene.
DROP PROCEDURE IF EXISTS mig002_verificar_pagoscuotas_vacia;

DELIMITER ;;
CREATE PROCEDURE mig002_verificar_pagoscuotas_vacia()
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.TABLES
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'pagoscuotas')
     AND (SELECT COUNT(*) FROM pagoscuotas) > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'pagoscuotas tiene registros: revisar antes de retirarla.';
  END IF;
END;;
DELIMITER ;

CALL mig002_verificar_pagoscuotas_vacia();
DROP PROCEDURE mig002_verificar_pagoscuotas_vacia;
DROP TABLE IF EXISTS pagoscuotas;
