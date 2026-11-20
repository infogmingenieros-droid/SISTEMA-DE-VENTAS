"""Catálogo de roles y permisos.

Debe coincidir exactamente con los datos de `iam_rol` e `iam_permiso` sembrados por las
migraciones (una prueba de integración lo verifica). Un permiso nuevo se agrega aquí y en
una migración nueva, en el mismo cambio.
"""

from enum import StrEnum


class Rol(StrEnum):
    ADMINISTRADOR = "ADMINISTRADOR"
    GERENCIA = "GERENCIA"
    VENTAS = "VENTAS"
    CONTABILIDAD = "CONTABILIDAD"
    PRACTICANTE = "PRACTICANTE"


class Permiso(StrEnum):
    # Administración y auditoría
    USUARIOS_GESTIONAR = "usuarios:gestionar"
    PARAMETROS_GESTIONAR = "parametros:gestionar"
    AUDITORIA_LEER = "auditoria:leer"
    # Clientes
    CLIENTES_LEER = "clientes:leer"
    CLIENTES_ESCRIBIR = "clientes:escribir"
    # Proyectos, contratos y adendas
    PROYECTOS_LEER = "proyectos:leer"
    PROYECTOS_ESCRIBIR = "proyectos:escribir"
    # Comprobantes
    COMPROBANTES_LEER = "comprobantes:leer"
    COMPROBANTES_BORRADOR = "comprobantes:borrador"
    COMPROBANTES_EMITIR = "comprobantes:emitir"
    COMPROBANTES_ANULAR = "comprobantes:anular"
    # Detracciones
    DETRACCIONES_LEER = "detracciones:leer"
    DETRACCIONES_GESTIONAR = "detracciones:gestionar"
    # Cobranzas
    COBRANZAS_LEER = "cobranzas:leer"
    COBRANZAS_REGISTRAR = "cobranzas:registrar"
    CONCILIACION_GESTIONAR = "conciliacion:gestionar"
    AJUSTES_APROBAR_MENOR = "ajustes:aprobar_menor"
    AJUSTES_APROBAR_MAYOR = "ajustes:aprobar_mayor"
    # Reportes
    REPORTES_LEER = "reportes:leer"
    REPORTES_GERENCIALES = "reportes:gerenciales"
