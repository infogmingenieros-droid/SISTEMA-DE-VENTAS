-- =============================================================================
-- 008_correccion_catalogo_servicios.sql
--
-- Objetivo : Corregir dos tipos de entregable de la semilla 003 según la aclaración de
--            Gerencia (2026-11-22):
--            - SST "SCI" / "SPCI" significan Sistema de Protección Contra Incendios.
--            - PAC "LOCALIZACION SERV." era un error de tipeo de "Locación de servicios".
--            Los códigos PTE.001 / PTE.04 / PTE.005 del histórico no son entregables: eran
--            códigos de Propuesta Técnica Económica digitados por error; esos conceptos se
--            reclasifican a su entregable real en la migración histórica (no se agregan).
--            Ningún concepto apunta aún a estos entregables (verificado), por lo que se
--            pueden corregir código y nombre.
-- Fecha    : 2026-11-22
-- Reversión: aplicar los UPDATE inversos (SISTEMA_CONTRA_INCENDIOS / LOCALIZACION_SERVICIOS).
-- =============================================================================

UPDATE cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
   SET e.Codigo = 'SPCI',
       e.Nombre = 'Sistema de protección contra incendios (SPCI)'
 WHERE l.Codigo = 'SST' AND e.Codigo = 'SISTEMA_CONTRA_INCENDIOS';

UPDATE cat_tipo_entregable e
JOIN cat_linea_servicio l ON l.IdLineaServicio = e.IdLineaServicio
   SET e.Codigo = 'LOCACION_SERVICIOS',
       e.Nombre = 'Locación de servicios'
 WHERE l.Codigo = 'PAC' AND e.Codigo = 'LOCALIZACION_SERVICIOS';
