BEGIN IMMEDIATE;
CREATE TABLE IF NOT EXISTS usuarios (
    id TEXT NOT NULL PRIMARY KEY,
    nombre TEXT NOT NULL CHECK (length(trim(nombre)) > 0),
    apellidos TEXT NOT NULL CHECK (length(trim(apellidos)) > 0),
    nombre_usuario TEXT NOT NULL COLLATE NOCASE UNIQUE,
    correo TEXT NOT NULL COLLATE NOCASE UNIQUE,
    contrasena_hash TEXT NOT NULL,
    debe_cambiar_contrasena INTEGER NOT NULL DEFAULT 0
        CHECK (debe_cambiar_contrasena IN (0, 1)),
    rol TEXT NOT NULL CHECK (
        rol IN ('alumno', 'profesor', 'administrador')
    ),
    nivel_japones TEXT NOT NULL DEFAULT '',
    foto_perfil BLOB,
    fecha_creacion TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    CHECK (length(trim(nombre_usuario)) > 0),
    CHECK (length(trim(correo)) > 0),
    CHECK (length(contrasena_hash) > 0)
);
CREATE TABLE IF NOT EXISTS clases (
    id TEXT NOT NULL PRIMARY KEY,
    profesor_id TEXT NOT NULL,
    nombre TEXT NOT NULL COLLATE NOCASE,
    descripcion TEXT NOT NULL DEFAULT '',
    fecha_creacion TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    FOREIGN KEY (profesor_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    UNIQUE (profesor_id, nombre),
    CHECK (length(trim(nombre)) > 0)
);
CREATE TABLE IF NOT EXISTS matriculas (
    alumno_id TEXT NOT NULL,
    clase_id TEXT NOT NULL,
    fecha_matricula TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    PRIMARY KEY (alumno_id, clase_id),
    FOREIGN KEY (alumno_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    FOREIGN KEY (clase_id)
        REFERENCES clases(id)
        ON DELETE RESTRICT
);
CREATE TABLE IF NOT EXISTS tareas (
    id TEXT NOT NULL PRIMARY KEY,
    clase_id TEXT NOT NULL,
    titulo TEXT NOT NULL CHECK (length(trim(titulo)) > 0),
    descripcion TEXT NOT NULL CHECK (
        length(trim(descripcion)) > 0
    ),
    fecha_publicacion TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    fecha_entrega TEXT NOT NULL,
    nombre_archivo TEXT,
    contenido_archivo BLOB,
    FOREIGN KEY (clase_id)
        REFERENCES clases(id)
        ON DELETE RESTRICT,
    CHECK (
        (nombre_archivo IS NULL AND contenido_archivo IS NULL)
        OR
        (
            nombre_archivo IS NOT NULL
            AND contenido_archivo IS NOT NULL
            AND length(trim(nombre_archivo)) > 0
            AND length(contenido_archivo) > 0
        )
    )
);
CREATE TABLE IF NOT EXISTS entregas (
    id TEXT NOT NULL PRIMARY KEY,
    tarea_id TEXT NOT NULL,
    alumno_id TEXT NOT NULL,
    fecha_entrega TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    nombre_archivo TEXT NOT NULL CHECK (
        length(trim(nombre_archivo)) > 0
    ),
    contenido_archivo BLOB NOT NULL CHECK (
        length(contenido_archivo) > 0
    ),
    calificacion REAL CHECK (
        calificacion IS NULL
        OR calificacion BETWEEN 0 AND 10
    ),
    comentario_profesor TEXT,
    fecha_calificacion TEXT,
    FOREIGN KEY (tarea_id)
        REFERENCES tareas(id)
        ON DELETE CASCADE,
    FOREIGN KEY (alumno_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    UNIQUE (tarea_id, alumno_id),
    CHECK (
        (
            calificacion IS NULL
            AND fecha_calificacion IS NULL
            AND comentario_profesor IS NULL
        )
        OR
        (
            calificacion IS NOT NULL
            AND fecha_calificacion IS NOT NULL
        )
    )
);
CREATE TABLE IF NOT EXISTS partidas (
    id TEXT NOT NULL PRIMARY KEY,
    alumno_id TEXT NOT NULL,
    modalidad TEXT NOT NULL CHECK (
        modalidad IN ('hiragana', 'katakana', 'mixto')
    ),
    fecha TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    aciertos INTEGER NOT NULL CHECK (
        typeof(aciertos) = 'integer'
        AND aciertos BETWEEN 0 AND 10
    ),
    errores INTEGER NOT NULL CHECK (
        typeof(errores) = 'integer'
        AND errores BETWEEN 0 AND 10
    ),
    puntos INTEGER NOT NULL CHECK (
        typeof(puntos) = 'integer'
        AND puntos BETWEEN 0 AND 100
    ),
    FOREIGN KEY (alumno_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    CHECK (aciertos + errores = 10),
    CHECK (puntos = aciertos * 10)
);
CREATE TABLE IF NOT EXISTS conversaciones (
    id TEXT NOT NULL PRIMARY KEY,
    usuario1_id TEXT NOT NULL,
    usuario2_id TEXT NOT NULL,
    fecha_creacion TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    FOREIGN KEY (usuario1_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    FOREIGN KEY (usuario2_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT,
    UNIQUE (usuario1_id, usuario2_id),
    CHECK (usuario1_id < usuario2_id)
);
CREATE TABLE IF NOT EXISTS mensajes (
    id TEXT NOT NULL PRIMARY KEY,
    conversacion_id TEXT NOT NULL,
    remitente_id TEXT NOT NULL,
    texto TEXT NOT NULL CHECK (
        length(trim(texto)) BETWEEN 1 AND 4000
    ),
    fecha_envio TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    fecha_lectura TEXT,
    FOREIGN KEY (conversacion_id)
        REFERENCES conversaciones(id)
        ON DELETE CASCADE,
    FOREIGN KEY (remitente_id)
        REFERENCES usuarios(id)
        ON DELETE RESTRICT
);
-- Adjuntos de mensajería: migración aditiva para instalaciones existentes.
CREATE TABLE IF NOT EXISTS adjuntos_mensajes (
    mensaje_id TEXT PRIMARY KEY NOT NULL REFERENCES mensajes(id) ON DELETE CASCADE,
    nombre TEXT NOT NULL CHECK (length(nombre) BETWEEN 1 AND 180),
    contenido BLOB NOT NULL CHECK (length(contenido) BETWEEN 1 AND 10485760)
);
CREATE TABLE IF NOT EXISTS sesiones (
    id TEXT NOT NULL PRIMARY KEY,
    usuario_id TEXT NOT NULL,
    token_hash TEXT NOT NULL UNIQUE,
    fecha_creacion TEXT NOT NULL DEFAULT (
        strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
    ),
    fecha_expiracion TEXT NOT NULL,
    fecha_revocacion TEXT,
    FOREIGN KEY (usuario_id)
        REFERENCES usuarios(id)
        ON DELETE CASCADE,
    CHECK (
        length(token_hash) = 64
        AND token_hash NOT GLOB '*[^0-9a-f]*'
    ),
    CHECK (
        julianday(fecha_creacion) IS NOT NULL
        AND julianday(fecha_expiracion) IS NOT NULL
        AND julianday(fecha_expiracion) >
            julianday(fecha_creacion)
    ),
    CHECK (
        fecha_revocacion IS NULL
        OR (
            julianday(fecha_revocacion) IS NOT NULL
            AND julianday(fecha_revocacion) >=
                julianday(fecha_creacion)
        )
    )
);
CREATE TRIGGER IF NOT EXISTS validar_participantes_conversacion
BEFORE INSERT ON conversaciones
FOR EACH ROW
WHEN (
    NOT EXISTS (
        SELECT 1
        FROM usuarios
        WHERE id = NEW.usuario1_id
        AND rol IN ('alumno', 'profesor')
    )
    OR NOT EXISTS (
        SELECT 1
        FROM usuarios
        WHERE id = NEW.usuario2_id
        AND rol IN ('alumno', 'profesor')
    )
)
BEGIN
    SELECT RAISE(
        ABORT,
        'Participantes de conversación no válidos'
    );
END;
CREATE TRIGGER IF NOT EXISTS proteger_participantes_conversacion
BEFORE UPDATE OF usuario1_id, usuario2_id ON conversaciones
FOR EACH ROW
WHEN (
    NEW.usuario1_id != OLD.usuario1_id
    OR NEW.usuario2_id != OLD.usuario2_id
)
BEGIN
    SELECT RAISE(
        ABORT,
        'No se pueden cambiar los participantes'
    );
END;
CREATE TRIGGER IF NOT EXISTS validar_remitente_mensaje
BEFORE INSERT ON mensajes
FOR EACH ROW
WHEN NOT EXISTS (
    SELECT 1
    FROM conversaciones
    WHERE id = NEW.conversacion_id
    AND (
        usuario1_id = NEW.remitente_id
        OR usuario2_id = NEW.remitente_id
    )
)
BEGIN
    SELECT RAISE(
        ABORT,
        'El remitente no pertenece a la conversación'
    );
END;
CREATE TRIGGER IF NOT EXISTS proteger_identidad_mensaje
BEFORE UPDATE OF conversacion_id, remitente_id ON mensajes
FOR EACH ROW
WHEN (
    NEW.conversacion_id != OLD.conversacion_id
    OR NEW.remitente_id != OLD.remitente_id
)
BEGIN
    SELECT RAISE(
        ABORT,
        'No se puede cambiar el origen del mensaje'
    );
END;
CREATE INDEX IF NOT EXISTS idx_usuarios_rol
    ON usuarios(rol);
CREATE INDEX IF NOT EXISTS idx_matriculas_clase
    ON matriculas(clase_id);
CREATE INDEX IF NOT EXISTS idx_tareas_clase_fecha
    ON tareas(clase_id, fecha_entrega);
CREATE INDEX IF NOT EXISTS idx_entregas_alumno
    ON entregas(alumno_id);
CREATE INDEX IF NOT EXISTS idx_partidas_alumno_fecha
    ON partidas(alumno_id, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_conversaciones_usuario2
    ON conversaciones(usuario2_id);
CREATE INDEX IF NOT EXISTS idx_mensajes_conversacion_fecha
    ON mensajes(conversacion_id, fecha_envio);
CREATE INDEX IF NOT EXISTS idx_mensajes_remitente
    ON mensajes(remitente_id);
CREATE INDEX IF NOT EXISTS idx_mensajes_no_leidos
    ON mensajes(conversacion_id, remitente_id)
    WHERE fecha_lectura IS NULL;
CREATE INDEX IF NOT EXISTS idx_sesiones_usuario
    ON sesiones(usuario_id);
CREATE INDEX IF NOT EXISTS idx_sesiones_expiracion
    ON sesiones(fecha_expiracion);
COMMIT;