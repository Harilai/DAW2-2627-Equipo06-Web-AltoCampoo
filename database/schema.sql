-- =====================================================================
--  Alto Campoo · Aplicación de dinamización · Esquema de base de datos
--  Versión 0.8 · 11/12/2026
--  Motor: MySQL 8 (InnoDB, utf8mb4).
--  Nombres de tablas y campos en castellano, sin tildes ni eñes.
--  Textos en español/inglés dentro de columnas JSON: {"es": "...", "en": "..."}
--
--  Este script SOLO crea la estructura: tablas, claves primarias, claves
--  foráneas, índices y vistas, más los valores de las tablas auxiliares.
--  Las reglas de funcionamiento (aforo, duplicados de DNI, idiomas
--  obligatorios, "adaptada solo a pie", etc.) NO están aquí: se
--  implementan en la aplicación (ver diseno-bd-alto-campoo.md, sección 4).
-- =====================================================================

CREATE DATABASE IF NOT EXISTS alto_campoo
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE alto_campoo;

SET FOREIGN_KEY_CHECKS = 0;
DROP VIEW  IF EXISTS v_agenda;
DROP TABLE IF EXISTS ajustes, reservas, convocatorias, eventos, restaurantes,
                     puntos_aves, rutas, usuarios,
                     estados_reserva, estados_convocatoria, tipos_ruta, perfiles;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- 0. Tablas auxiliares (sustituyen a los tipos ENUM)
--    Identificadores fijos (el programa se apoya en ellos); nombre: texto visible {"es":..., "en":...}.
-- ---------------------------------------------------------------------
CREATE TABLE perfiles (
  id      TINYINT UNSIGNED NOT NULL,
  nombre  JSON             NOT NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

CREATE TABLE tipos_ruta (
  id      TINYINT UNSIGNED NOT NULL,
  nombre  JSON             NOT NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

CREATE TABLE estados_convocatoria (
  id      TINYINT UNSIGNED NOT NULL,
  nombre  JSON             NOT NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

CREATE TABLE estados_reserva (
  id      TINYINT UNSIGNED NOT NULL,
  nombre  JSON             NOT NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 1. Personal de la estación y administración
--    Los visitantes NO tienen cuenta: se identifican por DNI + correo.
-- ---------------------------------------------------------------------
CREATE TABLE usuarios (
  id               BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  nombre           VARCHAR(120)     NOT NULL,
  correo           VARCHAR(190)     NOT NULL,
  contrasena       VARCHAR(255)     NOT NULL,                       -- hash, nunca en claro
  perfil_id        TINYINT UNSIGNED NOT NULL DEFAULT 1,             -- 1 = personal
  activo           BOOLEAN          NOT NULL DEFAULT TRUE,
  token_recordar   VARCHAR(100)     NULL,
  creado_en        TIMESTAMP        NULL,
  actualizado_en   TIMESTAMP        NULL,
  PRIMARY KEY (id),
  UNIQUE KEY usuarios_correo_unico (correo),
  CONSTRAINT usuarios_perfil_fk FOREIGN KEY (perfil_id) REFERENCES perfiles (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. Rutas. El trazado viene de un fichero GPX que se guarda completo;
--    los datos derivados se calculan al subirlo y se guardan para listar
--    y filtrar sin leer el XML.
-- ---------------------------------------------------------------------
CREATE TABLE rutas (
  id                     BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  tipo_ruta_id           TINYINT UNSIGNED NOT NULL,                 -- 1 a pie, 2 a caballo, 3 en bici
  adaptada               BOOLEAN          NOT NULL DEFAULT FALSE,   -- adaptada a movilidad reducida
  restringida            BOOLEAN          NOT NULL DEFAULT FALSE,   -- aforo limitado, requiere reserva
  aforo_por_defecto      SMALLINT UNSIGNED NULL,                    -- aforo que se propone al crear una salida
  activa                 BOOLEAN          NOT NULL DEFAULT TRUE,
  titulo                 JSON             NOT NULL,                 -- {"es":...,"en":...}
  descripcion            JSON             NOT NULL,
  foto_alt               JSON             NOT NULL,                 -- texto alternativo de la foto
  gpx                    LONGTEXT         NOT NULL,                 -- fichero GPX completo (XML)
  distancia_m            INT UNSIGNED     NOT NULL,
  desnivel_positivo_m    SMALLINT UNSIGNED NOT NULL,
  altitud_min_m          SMALLINT         NOT NULL,
  altitud_max_m          SMALLINT         NOT NULL,
  duracion_estimada_min  SMALLINT UNSIGNED NOT NULL,
  latitud_inicio         DECIMAL(9,6)     NOT NULL,
  longitud_inicio        DECIMAL(9,6)     NOT NULL,
  foto                   LONGBLOB         NOT NULL,                 -- foto de la ficha (binario)
  foto_tipo              VARCHAR(20)      NOT NULL,                 -- tipo MIME: image/jpeg, image/png...
  creado_en              TIMESTAMP        NULL,
  actualizado_en         TIMESTAMP        NULL,
  PRIMARY KEY (id),
  KEY rutas_listado_idx (activa, tipo_ruta_id, restringida),
  CONSTRAINT rutas_tipo_ruta_fk FOREIGN KEY (tipo_ruta_id) REFERENCES tipos_ruta (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. Puntos de observación de aves. Las coordenadas sirven para dibujar
--    el punto en un mapa.
-- ---------------------------------------------------------------------
CREATE TABLE puntos_aves (
  id                 BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  latitud            DECIMAL(9,6)     NOT NULL,
  longitud           DECIMAL(9,6)     NOT NULL,
  aforo_por_defecto  SMALLINT UNSIGNED NULL,                        -- aforo que se propone al crear una jornada
  activo             BOOLEAN          NOT NULL DEFAULT TRUE,
  titulo             JSON             NOT NULL,
  descripcion        JSON             NOT NULL,
  especies           JSON             NOT NULL,                     -- {"es":["Collalba gris",...],"en":[...]}
  foto_alt           JSON             NOT NULL,
  foto               LONGBLOB         NOT NULL,
  foto_tipo          VARCHAR(20)      NOT NULL,
  creado_en          TIMESTAMP        NULL,
  actualizado_en     TIMESTAMP        NULL,
  PRIMARY KEY (id),
  KEY puntos_aves_activo_idx (activo)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. Convocatorias: cada fecha y hora en que se celebra una actividad con
--    reserva. Sirve para las SALIDAS de rutas y para las JORNADAS de
--    observación de aves: se rellena ruta_id o punto_ave_id (uno de los dos).
--    El aforo es por convocatoria; plazas_reservadas lo mantiene la aplicación.
-- ---------------------------------------------------------------------
CREATE TABLE convocatorias (
  id                 BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  ruta_id            BIGINT UNSIGNED  NULL,
  punto_ave_id       BIGINT UNSIGNED  NULL,
  inicia_en          DATETIME         NOT NULL,
  aforo              SMALLINT UNSIGNED NOT NULL,
  plazas_reservadas  SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  estado_id          TINYINT UNSIGNED NOT NULL DEFAULT 1,           -- 1 abierta, 2 cerrada, 3 cancelada
  creado_en          TIMESTAMP        NULL,
  actualizado_en     TIMESTAMP        NULL,
  PRIMARY KEY (id),
  KEY convocatorias_ruta_idx (ruta_id, inicia_en),
  KEY convocatorias_punto_idx (punto_ave_id, inicia_en),
  KEY convocatorias_inicia_en_idx (inicia_en),
  CONSTRAINT convocatorias_estado_fk FOREIGN KEY (estado_id)    REFERENCES estados_convocatoria (id),
  CONSTRAINT convocatorias_ruta_fk   FOREIGN KEY (ruta_id)      REFERENCES rutas (id),
  CONSTRAINT convocatorias_punto_fk  FOREIGN KEY (punto_ave_id) REFERENCES puntos_aves (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. Reservas. Sin cuenta de usuario.
--    La consulta exige DNI + correo + código de verificación enviado al
--    correo (el código vive en la caché de la aplicación, no en esta tabla).
--      · dni_hash         HMAC-SHA256 del DNI normalizado: permite buscar sin guardar el DNI.
--      · dni_enmascarado  "*****678Z": lo único que se muestra.
--      El DNI completo NO se guarda en ningún sitio.
--      · borrar_despues_de fecha a partir de la cual se anonimiza la reserva.
-- ---------------------------------------------------------------------
CREATE TABLE reservas (
  id                  BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  codigo              VARCHAR(12)      NOT NULL,                    -- código visible, p. ej. AC-7K3Q9X
  convocatoria_id     BIGINT UNSIGNED  NOT NULL,
  dni_hash            CHAR(64)         NOT NULL,
  dni_enmascarado     VARCHAR(9)       NOT NULL,
  nombre_completo     VARCHAR(160)     NOT NULL,
  telefono            VARCHAR(20)      NOT NULL,
  correo              VARCHAR(190)     NOT NULL,
  plazas              TINYINT UNSIGNED NOT NULL,
  estado_id           TINYINT UNSIGNED NOT NULL DEFAULT 1,          -- 1 confirmada, 2 cancelada
  consentimiento_en   DATETIME         NOT NULL,                    -- aceptación del tratamiento de datos
  cancelada_en        DATETIME         NULL,
  borrar_despues_de   DATE             NULL,
  creado_en           TIMESTAMP        NULL,
  actualizado_en      TIMESTAMP        NULL,
  PRIMARY KEY (id),
  UNIQUE KEY reservas_codigo_unico (codigo),
  KEY reservas_convocatoria_idx (convocatoria_id),
  KEY reservas_consulta_idx (dni_hash, correo),
  KEY reservas_borrado_idx (borrar_despues_de),
  CONSTRAINT reservas_estado_fk       FOREIGN KEY (estado_id)       REFERENCES estados_reserva (id),
  CONSTRAINT reservas_convocatoria_fk FOREIGN KEY (convocatoria_id) REFERENCES convocatorias (id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. Gastronomía: restaurantes y eventos con fecha (independientes entre sí)
-- ---------------------------------------------------------------------
CREATE TABLE restaurantes (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  nombre          VARCHAR(160)    NOT NULL,                         -- nombre propio, no se traduce
  direccion       VARCHAR(255)    NOT NULL,
  telefono        VARCHAR(20)     NOT NULL,
  activo          BOOLEAN         NOT NULL DEFAULT TRUE,
  tipo_cocina     JSON            NOT NULL,
  descripcion     JSON            NOT NULL,
  horario         JSON            NOT NULL,
  creado_en       TIMESTAMP       NULL,
  actualizado_en  TIMESTAMP       NULL,
  PRIMARY KEY (id)
) ENGINE=InnoDB;

CREATE TABLE eventos (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  inicia_en       DATETIME        NOT NULL,
  lugar           VARCHAR(190)    NOT NULL,
  activo          BOOLEAN         NOT NULL DEFAULT TRUE,
  titulo          JSON            NOT NULL,
  descripcion     JSON            NOT NULL,
  creado_en       TIMESTAMP       NULL,
  actualizado_en  TIMESTAMP       NULL,
  PRIMARY KEY (id),
  KEY eventos_inicia_en_idx (inicia_en)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. Ajustes configurables (clave / valor)
-- ---------------------------------------------------------------------
CREATE TABLE ajustes (
  clave           VARCHAR(80)  NOT NULL,
  valor           VARCHAR(255) NOT NULL,
  actualizado_en  TIMESTAMP    NULL,
  PRIMARY KEY (clave)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8. Vista de la agenda: salidas de rutas + jornadas de aves + eventos,
--    solo futuros, activos y no cancelados.
-- ---------------------------------------------------------------------
CREATE VIEW v_agenda AS
SELECT 'salida_ruta'  AS tipo_elemento,
       c.id           AS elemento_id,
       c.inicia_en    AS inicia_en,
       c.ruta_id      AS ruta_id,
       NULL           AS punto_ave_id,
       NULL           AS evento_id,
       (c.aforo - c.plazas_reservadas) AS plazas_libres
FROM convocatorias c
JOIN rutas r ON r.id = c.ruta_id
WHERE r.activa = TRUE AND c.estado_id <> 3 AND c.inicia_en >= NOW()
UNION ALL
SELECT 'jornada_aves', c.id, c.inicia_en, NULL, c.punto_ave_id, NULL, (c.aforo - c.plazas_reservadas)
FROM convocatorias c
JOIN puntos_aves p ON p.id = c.punto_ave_id
WHERE p.activo = TRUE AND c.estado_id <> 3 AND c.inicia_en >= NOW()
UNION ALL
SELECT 'evento', e.id, e.inicia_en, NULL, NULL, e.id, NULL
FROM eventos e
WHERE e.activo = TRUE AND e.inicia_en >= NOW();

-- ---------------------------------------------------------------------
-- 9. Valores de las tablas auxiliares (identificadores fijos)
-- ---------------------------------------------------------------------
INSERT INTO perfiles (id, nombre) VALUES
  (1, JSON_OBJECT('es','Personal de la estación','en','Resort staff')),
  (2, JSON_OBJECT('es','Administración','en','Administration'));

INSERT INTO tipos_ruta (id, nombre) VALUES
  (1, JSON_OBJECT('es','A pie','en','On foot')),
  (2, JSON_OBJECT('es','A caballo','en','Horse riding')),
  (3, JSON_OBJECT('es','En bici','en','Cycling'));

INSERT INTO estados_convocatoria (id, nombre) VALUES
  (1, JSON_OBJECT('es','Abierta','en','Open')),
  (2, JSON_OBJECT('es','Cerrada','en','Closed')),
  (3, JSON_OBJECT('es','Cancelada','en','Cancelled'));

INSERT INTO estados_reserva (id, nombre) VALUES
  (1, JSON_OBJECT('es','Confirmada','en','Confirmed')),
  (2, JSON_OBJECT('es','Cancelada','en','Cancelled'));
