-- =============================================================================
-- 001_identidad_y_auditoria.sql
--
-- Objetivo : Identidad, control de acceso por roles (RBAC) y auditoría del sistema
--            de ventas. Crea tablas NUEVAS y propias de este sistema:
--              iam_*  identidad y acceso (usuarios, roles, permisos, sesiones)
--              aud_*  auditoría inmutable de operaciones
--            NO modifica la tabla heredada `usuarios` ni las tablas `seg*` de los
--            otros módulos de la empresa.
-- Fecha    : 2026-11-20
-- Requiere : MySQL 8.0.16 o superior (CHECK y DEFAULT con expresiones).
-- Fechas   : todas las columnas de fecha y hora se guardan en UTC.
-- Reversión: ejecutar el bloque "REVERSIÓN" del final (comentado).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Roles
-- -----------------------------------------------------------------------------
CREATE TABLE iam_rol (
  IdRol       SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  Codigo      VARCHAR(30)  NOT NULL COMMENT 'Identificador estable, en mayúsculas (p. ej. CONTABILIDAD)',
  Nombre      VARCHAR(60)  NOT NULL,
  Descripcion VARCHAR(255) NOT NULL,
  EsSistema   TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '1 = rol base del sistema: no se renombra',
  CreadoEn    DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  PRIMARY KEY (IdRol),
  UNIQUE KEY uq_iam_rol_codigo (Codigo),
  CONSTRAINT ck_iam_rol_codigo CHECK (REGEXP_LIKE(Codigo, '^[A-Z][A-Z0-9_]{1,29}$', 'c')),
  CONSTRAINT ck_iam_rol_es_sistema CHECK (EsSistema IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Roles del sistema de ventas (RBAC)';

-- -----------------------------------------------------------------------------
-- Permisos (catálogo fijo: lo define el código de la aplicación)
-- -----------------------------------------------------------------------------
CREATE TABLE iam_permiso (
  IdPermiso          SMALLINT UNSIGNED NOT NULL,
  Codigo             VARCHAR(60)  NOT NULL COMMENT 'modulo:accion, p. ej. comprobantes:emitir',
  Modulo             VARCHAR(40)  NOT NULL,
  Descripcion        VARCHAR(255) NOT NULL,
  EsLecturaOperativa TINYINT(1)   NOT NULL DEFAULT 0
    COMMENT '1 = solo lectura de un módulo operativo: único tipo asignable a practicantes',
  PRIMARY KEY (IdPermiso),
  UNIQUE KEY uq_iam_permiso_codigo (Codigo),
  CONSTRAINT ck_iam_permiso_codigo CHECK (REGEXP_LIKE(Codigo, '^[a-z]+:[a-z_]+$', 'c')),
  CONSTRAINT ck_iam_permiso_lectura CHECK (EsLecturaOperativa IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Catálogo de permisos (acciones protegidas)';

CREATE TABLE iam_rol_permiso (
  IdRol     SMALLINT UNSIGNED NOT NULL,
  IdPermiso SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (IdRol, IdPermiso),
  KEY ix_iam_rol_permiso_permiso (IdPermiso),
  CONSTRAINT fk_iam_rol_permiso_rol FOREIGN KEY (IdRol) REFERENCES iam_rol (IdRol),
  CONSTRAINT fk_iam_rol_permiso_permiso FOREIGN KEY (IdPermiso) REFERENCES iam_permiso (IdPermiso)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Permisos de cada rol';

-- -----------------------------------------------------------------------------
-- Usuarios del sistema de ventas (independientes de la tabla heredada `usuarios`)
-- -----------------------------------------------------------------------------
CREATE TABLE iam_usuario (
  IdUsuario        INT UNSIGNED NOT NULL AUTO_INCREMENT,
  Usuario          VARCHAR(60)  NOT NULL COMMENT 'Nombre de inicio de sesión, en minúsculas',
  Correo           VARCHAR(254) NOT NULL,
  NombreCompleto   VARCHAR(150) NOT NULL,
  HashClave        VARCHAR(255) NOT NULL COMMENT 'Hash Argon2id (formato PHC). Nunca la clave',
  Activo           TINYINT(1)   NOT NULL DEFAULT 1,
  DebeCambiarClave TINYINT(1)   NOT NULL DEFAULT 1 COMMENT '1 = clave temporal asignada por un administrador',
  IntentosFallidos SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  BloqueadoHasta   DATETIME(6)  NULL,
  UltimoAccesoEn   DATETIME(6)  NULL,
  ClaveCambiadaEn  DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  CreadoEn         DATETIME(6)  NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  CreadoPor        INT UNSIGNED NULL,
  ActualizadoEn    DATETIME(6)  NULL,
  ActualizadoPor   INT UNSIGNED NULL,
  PRIMARY KEY (IdUsuario),
  UNIQUE KEY uq_iam_usuario_usuario (Usuario),
  UNIQUE KEY uq_iam_usuario_correo (Correo),
  KEY ix_iam_usuario_creado_por (CreadoPor),
  KEY ix_iam_usuario_actualizado_por (ActualizadoPor),
  CONSTRAINT fk_iam_usuario_creado_por FOREIGN KEY (CreadoPor) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_iam_usuario_actualizado_por FOREIGN KEY (ActualizadoPor) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_iam_usuario_usuario CHECK (REGEXP_LIKE(Usuario, '^[a-z0-9][a-z0-9._-]{2,59}$', 'c')),
  CONSTRAINT ck_iam_usuario_activo CHECK (Activo IN (0, 1)),
  CONSTRAINT ck_iam_usuario_debe_cambiar CHECK (DebeCambiarClave IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Usuarios del sistema de ventas. Contraseñas solo como hash Argon2id';

CREATE TABLE iam_usuario_rol (
  IdUsuario  INT UNSIGNED      NOT NULL,
  IdRol      SMALLINT UNSIGNED NOT NULL,
  AsignadoEn DATETIME(6)       NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  AsignadoPor INT UNSIGNED     NULL,
  PRIMARY KEY (IdUsuario, IdRol),
  KEY ix_iam_usuario_rol_rol (IdRol),
  KEY ix_iam_usuario_rol_asignado_por (AsignadoPor),
  CONSTRAINT fk_iam_usuario_rol_usuario FOREIGN KEY (IdUsuario) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_iam_usuario_rol_rol FOREIGN KEY (IdRol) REFERENCES iam_rol (IdRol),
  CONSTRAINT fk_iam_usuario_rol_asignado_por FOREIGN KEY (AsignadoPor) REFERENCES iam_usuario (IdUsuario)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Roles asignados a cada usuario';

CREATE TABLE iam_usuario_permiso (
  IdUsuario   INT UNSIGNED      NOT NULL,
  IdPermiso   SMALLINT UNSIGNED NOT NULL,
  AsignadoEn  DATETIME(6)       NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  AsignadoPor INT UNSIGNED      NULL,
  PRIMARY KEY (IdUsuario, IdPermiso),
  KEY ix_iam_usuario_permiso_permiso (IdPermiso),
  KEY ix_iam_usuario_permiso_asignado_por (AsignadoPor),
  CONSTRAINT fk_iam_usuario_permiso_usuario FOREIGN KEY (IdUsuario) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT fk_iam_usuario_permiso_permiso FOREIGN KEY (IdPermiso) REFERENCES iam_permiso (IdPermiso),
  CONSTRAINT fk_iam_usuario_permiso_asignado_por FOREIGN KEY (AsignadoPor) REFERENCES iam_usuario (IdUsuario)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Permisos de lectura asignados individualmente (módulos de un practicante)';

-- -----------------------------------------------------------------------------
-- Sesiones (tokens de refresco). Solo se guarda el hash SHA-256 del token.
-- Cada inicio de sesión abre una "familia"; cada refresco rota el token dentro de
-- ella. Reutilizar un token ya rotado revoca la familia completa (robo de token).
-- -----------------------------------------------------------------------------
CREATE TABLE iam_sesion (
  IdSesion         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  IdUsuario        INT UNSIGNED    NOT NULL,
  Familia          CHAR(32)        NOT NULL COMMENT 'Identificador de la sesión de inicio (estable entre rotaciones)',
  HashToken        CHAR(64)        NOT NULL COMMENT 'SHA-256 hexadecimal del token de refresco',
  CreadaEn         DATETIME(6)     NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  ExpiraEn         DATETIME(6)     NOT NULL COMMENT 'Vencimiento absoluto de la familia',
  RotadaEn         DATETIME(6)     NULL COMMENT 'Momento en que el token se canjeó por uno nuevo',
  RevocadaEn       DATETIME(6)     NULL,
  MotivoRevocacion VARCHAR(30)     NULL,
  Ip               VARCHAR(45)     NULL,
  AgenteUsuario    VARCHAR(255)    NULL,
  PRIMARY KEY (IdSesion),
  UNIQUE KEY uq_iam_sesion_hash (HashToken),
  KEY ix_iam_sesion_familia (Familia),
  KEY ix_iam_sesion_usuario (IdUsuario, RevocadaEn),
  CONSTRAINT fk_iam_sesion_usuario FOREIGN KEY (IdUsuario) REFERENCES iam_usuario (IdUsuario),
  CONSTRAINT ck_iam_sesion_motivo CHECK (
    MotivoRevocacion IS NULL
    OR MotivoRevocacion IN ('CIERRE_SESION', 'REUTILIZACION', 'CAMBIO_CLAVE',
                            'USUARIO_DESACTIVADO', 'CLAVE_RESTABLECIDA', 'ADMINISTRADOR')
  )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Sesiones activas e historial de tokens de refresco (solo hashes)';

-- -----------------------------------------------------------------------------
-- Auditoría: registro inmutable (solo inserción) de quién hizo qué, cuándo y desde dónde
-- -----------------------------------------------------------------------------
CREATE TABLE aud_evento (
  IdEvento      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  OcurridoEn    DATETIME(6)     NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
  IdUsuario     INT UNSIGNED    NULL COMMENT 'Actor; NULL en intentos de inicio de sesión fallidos',
  Usuario       VARCHAR(60)     NULL COMMENT 'Nombre del actor al momento del evento',
  Accion        VARCHAR(40)     NOT NULL,
  Entidad       VARCHAR(60)     NOT NULL,
  IdEntidad     VARCHAR(64)     NULL,
  Antes         JSON            NULL COMMENT 'Estado previo de los campos modificados',
  Despues       JSON            NULL COMMENT 'Estado posterior de los campos modificados',
  RequestId     VARCHAR(64)     NULL COMMENT 'Correlación con los logs (X-Request-ID)',
  Ip            VARCHAR(45)     NULL,
  AgenteUsuario VARCHAR(255)    NULL,
  PRIMARY KEY (IdEvento),
  KEY ix_aud_evento_entidad (Entidad, IdEntidad, OcurridoEn),
  KEY ix_aud_evento_usuario (IdUsuario, OcurridoEn),
  KEY ix_aud_evento_accion (Accion, OcurridoEn),
  KEY ix_aud_evento_fecha (OcurridoEn),
  CONSTRAINT fk_aud_evento_usuario FOREIGN KEY (IdUsuario) REFERENCES iam_usuario (IdUsuario)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  COMMENT='Auditoría de operaciones. Inmutable: los triggers impiden modificar o borrar';

-- -----------------------------------------------------------------------------
-- Reglas protegidas en la base (defensa en profundidad)
-- -----------------------------------------------------------------------------
DELIMITER ;;

CREATE TRIGGER trg_aud_evento_sin_modificar BEFORE UPDATE ON aud_evento
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La auditoría es inmutable: no se puede modificar un evento.';
END;;

CREATE TRIGGER trg_aud_evento_sin_borrar BEFORE DELETE ON aud_evento
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La auditoría es inmutable: no se puede eliminar un evento.';
END;;

-- Un permiso asignado individualmente solo puede ser de lectura operativa.
CREATE TRIGGER trg_iam_usuario_permiso_solo_lectura BEFORE INSERT ON iam_usuario_permiso
FOR EACH ROW
BEGIN
  IF (SELECT EsLecturaOperativa FROM iam_permiso WHERE IdPermiso = NEW.IdPermiso) <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo se pueden asignar individualmente permisos de lectura de módulos operativos.';
  END IF;
END;;

-- El rol PRACTICANTE solo puede tener permisos de lectura operativa.
CREATE TRIGGER trg_iam_rol_permiso_practicante BEFORE INSERT ON iam_rol_permiso
FOR EACH ROW
BEGIN
  IF (SELECT Codigo FROM iam_rol WHERE IdRol = NEW.IdRol) = 'PRACTICANTE'
     AND (SELECT EsLecturaOperativa FROM iam_permiso WHERE IdPermiso = NEW.IdPermiso) <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'El rol Practicante solo puede tener permisos de lectura de módulos operativos.';
  END IF;
END;;

-- El rol ADMINISTRADOR conserva siempre todos los permisos.
CREATE TRIGGER trg_iam_rol_permiso_admin_intacto BEFORE DELETE ON iam_rol_permiso
FOR EACH ROW
BEGIN
  IF (SELECT Codigo FROM iam_rol WHERE IdRol = OLD.IdRol) = 'ADMINISTRADOR' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'No se pueden quitar permisos al rol Administrador.';
  END IF;
END;;

DELIMITER ;

-- -----------------------------------------------------------------------------
-- Datos base: roles
-- -----------------------------------------------------------------------------
INSERT INTO iam_rol (IdRol, Codigo, Nombre, Descripcion, EsSistema) VALUES
  (1, 'ADMINISTRADOR', 'Administrador', 'Control total del sistema: usuarios, roles y parámetros globales.', 1),
  (2, 'GERENCIA',      'Gerencia',      'Acceso total a los módulos de negocio, reportes gerenciales y de experiencia, y aprobación de ajustes que superan la tolerancia de Contabilidad.', 1),
  (3, 'VENTAS',        'Ventas',        'Clientes, direcciones, proyectos, contratos y adendas, y borradores de comprobantes. Solo lectura en cobranzas y reportes.', 1),
  (4, 'CONTABILIDAD',  'Contabilidad',  'Emisión y anulación de comprobantes, detracciones, depósitos, conciliación bancaria y aprobación de ajustes menores.', 1),
  (5, 'PRACTICANTE',   'Practicante',   'Solo lectura de los módulos operativos que se le asignen individualmente.', 1);

-- -----------------------------------------------------------------------------
-- Datos base: permisos
-- -----------------------------------------------------------------------------
INSERT INTO iam_permiso (IdPermiso, Codigo, Modulo, Descripcion, EsLecturaOperativa) VALUES
  ( 1, 'usuarios:gestionar',     'Administración', 'Crear, editar y desactivar usuarios; asignar roles y permisos.', 0),
  ( 2, 'parametros:gestionar',   'Administración', 'Configurar parámetros globales (tasas, series, tolerancias).', 0),
  ( 3, 'auditoria:leer',         'Auditoría',      'Consultar el registro de auditoría.', 0),
  (10, 'clientes:leer',          'Clientes',       'Consultar clientes, direcciones y contactos.', 1),
  (11, 'clientes:escribir',      'Clientes',       'Crear y editar clientes, direcciones y contactos.', 0),
  (20, 'proyectos:leer',         'Proyectos',      'Consultar proyectos, contratos y adendas.', 1),
  (21, 'proyectos:escribir',     'Proyectos',      'Crear y editar proyectos, contratos y adendas.', 0),
  (30, 'comprobantes:leer',      'Comprobantes',   'Consultar facturas y notas de crédito.', 1),
  (31, 'comprobantes:borrador',  'Comprobantes',   'Crear y editar borradores de comprobantes.', 0),
  (32, 'comprobantes:emitir',    'Comprobantes',   'Emitir facturas y notas de crédito (asigna serie y correlativo).', 0),
  (33, 'comprobantes:anular',    'Comprobantes',   'Anular comprobantes emitidos.', 0),
  (40, 'detracciones:leer',      'Detracciones',   'Consultar detracciones (SPOT).', 1),
  (41, 'detracciones:gestionar', 'Detracciones',   'Registrar y actualizar detracciones y sus constancias.', 0),
  (50, 'cobranzas:leer',         'Cobranzas',      'Consultar depósitos, pagos y estados de cuenta.', 1),
  (51, 'cobranzas:registrar',    'Cobranzas',      'Registrar depósitos y aplicar pagos a comprobantes.', 0),
  (52, 'conciliacion:gestionar', 'Cobranzas',      'Conciliar estados de cuenta bancarios.', 0),
  (53, 'ajustes:aprobar_menor',  'Cobranzas',      'Aprobar ajustes de saldo dentro de la tolerancia de Contabilidad.', 0),
  (54, 'ajustes:aprobar_mayor',  'Cobranzas',      'Aprobar ajustes de saldo que superan la tolerancia de Contabilidad.', 0),
  (60, 'reportes:leer',          'Reportes',       'Consultar reportes operativos (ventas, cobranzas, cuentas por cobrar).', 1),
  (61, 'reportes:gerenciales',   'Reportes',       'Consultar reportes gerenciales y de experiencia de la empresa.', 0);

-- -----------------------------------------------------------------------------
-- Matriz de permisos aprobada (2026-11-20)
-- -----------------------------------------------------------------------------
-- Administrador: todos los permisos.
INSERT INTO iam_rol_permiso (IdRol, IdPermiso)
SELECT 1, IdPermiso FROM iam_permiso;

-- Gerencia: todo el negocio, reportes gerenciales, ajustes mayores y auditoría.
INSERT INTO iam_rol_permiso (IdRol, IdPermiso)
SELECT 2, IdPermiso FROM iam_permiso
WHERE Codigo NOT IN ('usuarios:gestionar', 'parametros:gestionar');

-- Ventas: maestros comerciales y borradores; lectura en cobranzas y reportes.
INSERT INTO iam_rol_permiso (IdRol, IdPermiso)
SELECT 3, IdPermiso FROM iam_permiso
WHERE Codigo IN ('clientes:leer', 'clientes:escribir', 'proyectos:leer', 'proyectos:escribir',
                 'comprobantes:leer', 'comprobantes:borrador', 'detracciones:leer',
                 'cobranzas:leer', 'reportes:leer');

-- Contabilidad: comprobantes, detracciones, cobranzas, conciliación y ajustes menores.
INSERT INTO iam_rol_permiso (IdRol, IdPermiso)
SELECT 4, IdPermiso FROM iam_permiso
WHERE Codigo IN ('clientes:leer', 'proyectos:leer',
                 'comprobantes:leer', 'comprobantes:borrador', 'comprobantes:emitir',
                 'comprobantes:anular', 'detracciones:leer', 'detracciones:gestionar',
                 'cobranzas:leer', 'cobranzas:registrar', 'conciliacion:gestionar',
                 'ajustes:aprobar_menor', 'reportes:leer');

-- Practicante: sin permisos de rol; se le asignan módulos de lectura individualmente.

-- =============================================================================
-- REVERSIÓN (no ejecutar salvo decisión explícita; borra usuarios y auditoría)
-- =============================================================================
-- DROP TRIGGER IF EXISTS trg_iam_rol_permiso_admin_intacto;
-- DROP TRIGGER IF EXISTS trg_iam_rol_permiso_practicante;
-- DROP TRIGGER IF EXISTS trg_iam_usuario_permiso_solo_lectura;
-- DROP TRIGGER IF EXISTS trg_aud_evento_sin_borrar;
-- DROP TRIGGER IF EXISTS trg_aud_evento_sin_modificar;
-- DROP TABLE IF EXISTS aud_evento;
-- DROP TABLE IF EXISTS iam_sesion;
-- DROP TABLE IF EXISTS iam_usuario_permiso;
-- DROP TABLE IF EXISTS iam_usuario_rol;
-- DROP TABLE IF EXISTS iam_usuario;
-- DROP TABLE IF EXISTS iam_rol_permiso;
-- DROP TABLE IF EXISTS iam_permiso;
-- DROP TABLE IF EXISTS iam_rol;
-- DELETE FROM sis_migracion WHERE Version = '001';
