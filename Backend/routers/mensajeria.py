from pathlib import PurePath
from unicodedata import category
from datetime import datetime, timedelta, timezone
from uuid import UUID, uuid4
from fastapi import (
    APIRouter,
    File,
    Form,
    UploadFile,
    Depends,
    HTTPException,
    Query,
    Response,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_mensajeria import (
    RolMensajeria,
    LONGITUD_MAXIMA_MENSAJE,
    ContactoRespuesta,
    CrearConversacion,
    ConversacionRespuesta,
    MensajeChatRespuesta,
    EnviarMensaje,
    HistorialMensajesRespuesta,
    MarcarMensajesLeidos,
    LecturaMensajesRespuesta,
    EstadisticasMensajeriaRespuesta,
    ConsultarEstadoMensajes,
    EstadoMensajesRespuesta
)
from dependencias import exigir_roles
from routers.tareas import fecha_sql
from routers.archivos import (leer_archivo, respuesta_archivo, TAMANO_MAXIMO_ARCHIVO, error_formato_archivo)
router = APIRouter(
    prefix="/mensajeria",
    tags=["Mensajería"]
)
CAMPOS_MENSAJE = """
    m.id,
    m.conversacion_id AS conversacionID,
    m.remitente_id AS remitenteID,
    m.texto,
    m.fecha_envio AS fechaEnvio,
    m.fecha_lectura AS fechaLectura,
    (SELECT a.nombre FROM adjuntos_mensajes a WHERE a.mensaje_id = m.id) AS adjuntoNombre,
    (SELECT length(a.contenido) FROM adjuntos_mensajes a WHERE a.mensaje_id = m.id) AS adjuntoTamano
"""
def error_conversacion_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="La conversación no existe"
    )
def error_mensaje_no_encontrado():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="El mensaje no existe en esta conversación"
    )
def buscar_contacto(conexion, usuario_id: str):
    return conexion.execute("""
        SELECT
            id,
            nombre,
            apellidos,
            rol
        FROM usuarios
        WHERE id = ?
    """, (usuario_id,)).fetchone()
CONDICION_CONTACTO_AUTORIZADO = """
    u.id != :usuario_id
    AND u.rol IN ('alumno', 'profesor')
    AND NOT (:rol_usuario = 'profesor' AND u.rol = 'profesor')
    AND EXISTS (
        SELECT 1 FROM clases c
        WHERE (
            (:rol_usuario = 'profesor' AND c.profesor_id = :usuario_id)
            OR (:rol_usuario = 'alumno' AND EXISTS (
                SELECT 1 FROM matriculas ma
                WHERE ma.clase_id = c.id AND ma.alumno_id = :usuario_id
            ))
        ) AND (
            (u.rol = 'profesor' AND c.profesor_id = u.id)
            OR (u.rol = 'alumno' AND EXISTS (
                SELECT 1 FROM matriculas mb
                WHERE mb.clase_id = c.id AND mb.alumno_id = u.id
            ))
        )
    )
"""

def puede_comunicarse(conexion, usuario: UsuarioRespuesta, contacto_id: str) -> bool:
    return conexion.execute(f"""
        SELECT 1 FROM usuarios u
        WHERE u.id = :contacto_id AND ({CONDICION_CONTACTO_AUTORIZADO})
    """, {"contacto_id": contacto_id, "usuario_id": str(usuario.id),
          "rol_usuario": usuario.rol}).fetchone() is not None


def exigir_contacto_autorizado(conexion, usuario, contacto_id):
    if not puede_comunicarse(conexion, usuario, contacto_id):
        raise HTTPException(status_code=403,
            detail="No compartes ninguna clase que permita comunicarte con este usuario")

def buscar_conversacion(conexion, conversacion_id: str):
    return conexion.execute("""
        SELECT
            id,
            usuario1_id,
            usuario2_id,
            fecha_creacion
        FROM conversaciones
        WHERE id = ?
    """, (conversacion_id,)).fetchone()
def buscar_conversacion_entre_usuarios(
    conexion,
    usuario1_id: str,
    usuario2_id: str
):
    participantes = sorted([
        usuario1_id,
        usuario2_id
    ])
    return conexion.execute("""
        SELECT
            id,
            usuario1_id,
            usuario2_id,
            fecha_creacion
        FROM conversaciones
        WHERE usuario1_id = ?
            AND usuario2_id = ?
    """, tuple(participantes)).fetchone()
def comprobar_acceso_conversacion(
    conexion,
    conversacion_id: str,
    usuario: UsuarioRespuesta
):
    if usuario.rol not in ("alumno", "profesor"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No tienes permisos para utilizar la mensajería"
        )
    conversacion = buscar_conversacion(
        conexion,
        conversacion_id
    )
    if conversacion is None:
        raise error_conversacion_no_encontrada()
    participantes = (
        conversacion["usuario1_id"],
        conversacion["usuario2_id"]
    )
    if str(usuario.id) not in participantes:
        raise error_conversacion_no_encontrada()
    return conversacion
def obtener_contacto_id(
    conversacion,
    usuario_id: str
) -> str:
    if conversacion["usuario1_id"] == usuario_id:
        return conversacion["usuario2_id"]
    if conversacion["usuario2_id"] == usuario_id:
        return conversacion["usuario1_id"]
    raise error_conversacion_no_encontrada()
def buscar_mensaje(
    conexion,
    conversacion_id: str,
    mensaje_id: str
):
    return conexion.execute(f"""
        SELECT {CAMPOS_MENSAJE}
        FROM mensajes m
        WHERE m.id = ?
            AND m.conversacion_id = ?
    """, (
        mensaje_id,
        conversacion_id
    )).fetchone()
def obtener_ultimo_mensaje(
    conexion,
    conversacion_id: str
):
    return conexion.execute(f"""
        SELECT {CAMPOS_MENSAJE}
        FROM mensajes m
        WHERE m.conversacion_id = ?
        ORDER BY
            m.fecha_envio DESC,
            m.id DESC
        LIMIT 1
    """, (conversacion_id,)).fetchone()
def generar_fecha_envio(
    conexion,
    conversacion_id: str
) -> str:
    ahora = datetime.now(timezone.utc)
    ultimo_mensaje = obtener_ultimo_mensaje(
        conexion,
        conversacion_id
    )
    if ultimo_mensaje is not None:
        ultima_fecha = datetime.fromisoformat(
            ultimo_mensaje["fechaEnvio"]
        )
        fecha_minima = ultima_fecha + timedelta(
            milliseconds=1
        )
        ahora = max(ahora, fecha_minima)
    return fecha_sql(ahora)
def contar_mensajes_no_leidos(
    conexion,
    conversacion_id: str,
    usuario_id: str
) -> int:
    resultado = conexion.execute("""
        SELECT COUNT(*) AS cantidad
        FROM mensajes
        WHERE conversacion_id = ?
            AND remitente_id != ?
            AND fecha_lectura IS NULL
    """, (
        conversacion_id,
        usuario_id
    )).fetchone()
    return resultado["cantidad"]
def construir_respuesta_conversacion(
    conexion,
    conversacion,
    usuario: UsuarioRespuesta
) -> ConversacionRespuesta:
    usuario_id = str(usuario.id)
    conversacion_id = conversacion["id"]
    contacto_id = obtener_contacto_id(
        conversacion,
        usuario_id
    )
    contacto = buscar_contacto(
        conexion,
        contacto_id
    )
    if contacto is None:
        raise error_conversacion_no_encontrada()
    ultimo_mensaje = obtener_ultimo_mensaje(
        conexion,
        conversacion_id
    )
    mensajes_no_leidos = contar_mensajes_no_leidos(
        conexion,
        conversacion_id,
        usuario_id
    )
    return ConversacionRespuesta(
        id=conversacion_id,
        contacto=ContactoRespuesta(
            **dict(contacto)
        ),
        fechaCreacion=conversacion["fecha_creacion"],
        ultimoMensaje=(
            MensajeChatRespuesta(**dict(ultimo_mensaje))
            if ultimo_mensaje is not None
            else None
        ),
        mensajesNoLeidos=mensajes_no_leidos,
        puedeEnviar=puede_comunicarse(conexion, usuario, contacto_id)
    )
def obtener_conversaciones_usuario(
    conexion,
    usuario_id: str,
    limite: int,
    desplazamiento: int
):
    return conexion.execute("""
        SELECT
            c.id,
            c.usuario1_id,
            c.usuario2_id,
            c.fecha_creacion,
            COALESCE(
                (
                    SELECT m.fecha_envio
                    FROM mensajes m
                    WHERE m.conversacion_id = c.id
                    ORDER BY
                        m.fecha_envio DESC,
                        m.id DESC
                    LIMIT 1
                ),
                c.fecha_creacion
            ) AS ultima_actividad
        FROM conversaciones c
        WHERE c.usuario1_id = ?
            OR c.usuario2_id = ?
        ORDER BY
            ultima_actividad DESC,
            c.id DESC
        LIMIT ? OFFSET ?
    """, (
        usuario_id,
        usuario_id,
        limite,
        desplazamiento
    )).fetchall()
def obtener_historial_mensajes(
    conexion,
    conversacion_id: str,
    limite: int,
    antes_de: UUID | None,
    despues_de: UUID | None
) -> HistorialMensajesRespuesta:
    if antes_de is not None and despues_de is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No puedes utilizar antes_de y despues_de simultáneamente"
        )
    condiciones = [
        "m.conversacion_id = ?"
    ]
    parametros = [
        conversacion_id
    ]
    direccion = "DESC"
    referencia_id = (
        antes_de
        if antes_de is not None
        else despues_de
    )
    if referencia_id is not None:
        referencia = buscar_mensaje(
            conexion,
            conversacion_id,
            str(referencia_id)
        )
        if referencia is None:
            raise error_mensaje_no_encontrado()
        if antes_de is not None:
            condiciones.append(
                "(m.fecha_envio, m.id) < (?, ?)"
            )
        else:
            condiciones.append(
                "(m.fecha_envio, m.id) > (?, ?)"
            )
            direccion = "ASC"
        parametros.extend([
            referencia["fechaEnvio"],
            referencia["id"]
        ])
    parametros.append(limite + 1)
    registros = conexion.execute(f"""
        SELECT {CAMPOS_MENSAJE}
        FROM mensajes m
        WHERE {" AND ".join(condiciones)}
        ORDER BY
            m.fecha_envio {direccion},
            m.id {direccion}
        LIMIT ?
    """, tuple(parametros)).fetchall()
    hay_mas = len(registros) > limite
    registros = registros[:limite]
    if direccion == "DESC":
        registros.reverse()
    mensajes = [
        MensajeChatRespuesta(**dict(registro))
        for registro in registros
    ]
    return HistorialMensajesRespuesta(
        conversacionID=conversacion_id,
        mensajes=mensajes,
        hayMas=hay_mas
    )
def validar_mensajes_lectura(
    conexion,
    conversacion_id: str,
    usuario_id: str,
    mensaje_ids: list[UUID]
):
    identificadores = [
        str(mensaje_id)
        for mensaje_id in mensaje_ids
    ]
    marcadores = ", ".join(
        "?" for _ in identificadores
    )
    mensajes = conexion.execute(f"""
        SELECT {CAMPOS_MENSAJE}
        FROM mensajes m
        WHERE m.conversacion_id = ?
            AND m.id IN ({marcadores})
    """, (
        conversacion_id,
        *identificadores
    )).fetchall()
    if len(mensajes) != len(identificadores):
        raise error_mensaje_no_encontrado()
    if any(
        mensaje["remitenteID"] == usuario_id
        for mensaje in mensajes
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No puedes marcar como leídos tus propios mensajes"
        )
    return mensajes
def actualizar_lectura_mensajes(
    conexion,
    conversacion_id: str,
    usuario_id: str,
    mensaje_ids: list[UUID]
) -> LecturaMensajesRespuesta:
    mensajes = validar_mensajes_lectura(
        conexion,
        conversacion_id,
        usuario_id,
        mensaje_ids
    )
    pendientes = [
        mensaje
        for mensaje in mensajes
        if mensaje["fechaLectura"] is None
    ]
    mensajes_marcados = 0
    if pendientes:
        ahora = datetime.now(timezone.utc)
        fecha_lectura = fecha_sql(
            max(
                [ahora] + [
                    datetime.fromisoformat(
                        mensaje["fechaEnvio"]
                    )
                    for mensaje in pendientes
                ]
            )
        )
        identificadores = [
            mensaje["id"]
            for mensaje in pendientes
        ]
        marcadores = ", ".join(
            "?" for _ in identificadores
        )
        cursor = conexion.execute(f"""
            UPDATE mensajes
            SET fecha_lectura = ?
            WHERE conversacion_id = ?
                AND remitente_id != ?
                AND fecha_lectura IS NULL
                AND id IN ({marcadores})
        """, (
            fecha_lectura,
            conversacion_id,
            usuario_id,
            *identificadores
        ))
        mensajes_marcados = cursor.rowcount
    mensajes_no_leidos = contar_mensajes_no_leidos(
        conexion,
        conversacion_id,
        usuario_id
    )
    return LecturaMensajesRespuesta(
        conversacionID=conversacion_id,
        mensajesMarcados=mensajes_marcados,
        mensajesNoLeidos=mensajes_no_leidos,
        totalMensajesNoLeidos=calcular_estadisticas_mensajeria(
            conexion, usuario_id
        ).mensajesNoLeidos
    )
def calcular_estadisticas_mensajeria(
    conexion,
    usuario_id: str
) -> EstadisticasMensajeriaRespuesta:
    resultado = conexion.execute("""
        SELECT
            COUNT(DISTINCT c.id) AS numeroConversaciones,
            COUNT(
                DISTINCT CASE
                    WHEN m.id IS NOT NULL
                    THEN c.id
                END
            ) AS conversacionesNoLeidas,
            COUNT(m.id) AS mensajesNoLeidos
        FROM conversaciones c
        LEFT JOIN mensajes m
            ON m.conversacion_id = c.id
            AND m.remitente_id != ?
            AND m.fecha_lectura IS NULL
        WHERE c.usuario1_id = ?
            OR c.usuario2_id = ?
    """, (
        usuario_id,
        usuario_id,
        usuario_id
    )).fetchone()
    return EstadisticasMensajeriaRespuesta(
        **dict(resultado)
    )
@router.get(
    "/contactos",
    response_model=list[ContactoRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_contactos(
    response: Response,
    rol: RolMensajeria | None = Query(default=None),
    busqueda: str | None = Query(default=None, max_length=150),
    limite: int = Query(default=50, ge=1, le=100),
    desplazamiento: int = Query(default=0, ge=0, le=2147483647),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    texto_busqueda = (
        busqueda.strip().casefold()
        if busqueda is not None
        else ""
    )
    with obtener_conexion() as conexion:
        conexion.create_function(
            "normalizar_texto",
            1,
            lambda valor: valor.casefold(),
            deterministic=True
        )
        contactos = conexion.execute(f"""
            SELECT u.id, u.nombre, u.apellidos, u.rol
            FROM usuarios u
            WHERE ({CONDICION_CONTACTO_AUTORIZADO})
                AND (:rol IS NULL OR u.rol = :rol)
                AND (:busqueda = ''
                    OR instr(normalizar_texto(u.nombre || ' ' || u.apellidos), :busqueda) > 0
                    OR instr(normalizar_texto(u.apellidos || ' ' || u.nombre), :busqueda) > 0)
            ORDER BY normalizar_texto(u.nombre), normalizar_texto(u.apellidos), u.id
            LIMIT :limite OFFSET :desplazamiento
        """, {"usuario_id": str(usuario.id), "rol_usuario": usuario.rol,
               "rol": rol, "busqueda": texto_busqueda,
               "limite": limite, "desplazamiento": desplazamiento}).fetchall()
        resultado = [
            ContactoRespuesta(**dict(contacto))
            for contacto in contactos
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/conversaciones",
    response_model=ConversacionRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        200: {
            "model": ConversacionRespuesta,
            "description": "Conversación existente recuperada"
        },
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def crear_conversacion(
    datos: CrearConversacion,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    usuario_id = str(usuario.id)
    destinatario_id = str(datos.destinatarioID)
    if usuario_id == destinatario_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No puedes iniciar una conversación contigo mismo"
        )
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        destinatario = buscar_contacto(
            conexion,
            destinatario_id
        )
        if destinatario is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="El destinatario no existe"
            )
        if destinatario["rol"] not in ("alumno", "profesor"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No puedes iniciar una conversación con este usuario"
            )
        exigir_contacto_autorizado(conexion, usuario, destinatario_id)
        conversacion = buscar_conversacion_entre_usuarios(
            conexion,
            usuario_id,
            destinatario_id
        )
        if conversacion is not None:
            response.status_code = status.HTTP_200_OK
        else:
            conversacion_id = str(uuid4())
            usuario1_id, usuario2_id = sorted([
                usuario_id,
                destinatario_id
            ])
            fecha_creacion = fecha_sql(
                datetime.now(timezone.utc)
            )
            conexion.execute("""
                INSERT INTO conversaciones (
                    id,
                    usuario1_id,
                    usuario2_id,
                    fecha_creacion
                )
                VALUES (?, ?, ?, ?)
            """, (
                conversacion_id,
                usuario1_id,
                usuario2_id,
                fecha_creacion
            ))
            conversacion = buscar_conversacion(
                conexion,
                conversacion_id
            )
            response.status_code = status.HTTP_201_CREATED
        resultado = construir_respuesta_conversacion(
            conexion,
            conversacion,
            usuario
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/conversaciones",
    response_model=list[ConversacionRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_conversaciones(
    response: Response,
    limite: int = Query(default=50, ge=1, le=100),
    desplazamiento: int = Query(default=0, ge=0, le=2147483647),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        conversaciones = obtener_conversaciones_usuario(
            conexion,
            str(usuario.id),
            limite,
            desplazamiento
        )
        resultado = [
            construir_respuesta_conversacion(
                conexion,
                conversacion,
                usuario
            )
            for conversacion in conversaciones
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/conversaciones/{conversacion_id}",
    response_model=ConversacionRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_conversacion(
    conversacion_id: UUID,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        conversacion = comprobar_acceso_conversacion(
            conexion,
            str(conversacion_id),
            usuario
        )
        resultado = construir_respuesta_conversacion(
            conexion,
            conversacion,
            usuario
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/conversaciones/{conversacion_id}/mensajes",
    response_model=MensajeChatRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def enviar_mensaje(
    conversacion_id: UUID,
    datos: EnviarMensaje,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    identificador_conversacion = str(conversacion_id)
    identificador_remitente = str(usuario.id)
    identificador_mensaje = str(datos.idMensaje or uuid4())
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        conversacion = comprobar_acceso_conversacion(
            conexion, identificador_conversacion, usuario
        )
        exigir_contacto_autorizado(
            conexion, usuario, obtener_contacto_id(conversacion, identificador_remitente)
        )
        # El UUID del cliente no autoriza el acceso ni permite alterar mensajes.
        # La transacción serializa los reintentos concurrentes.
        existente = conexion.execute(f"""
            SELECT {CAMPOS_MENSAJE}
            FROM mensajes m WHERE m.id = ?
        """, (identificador_mensaje,)).fetchone()
        if existente is not None:
            if (existente["conversacionID"] != identificador_conversacion
                    or existente["remitenteID"] != identificador_remitente
                    or existente["texto"] != datos.texto
                    or existente["adjuntoNombre"] is not None):
                raise HTTPException(status_code=409, detail="Identificador de mensaje no disponible")
            response.headers["Cache-Control"] = "no-store"
            return MensajeChatRespuesta(**dict(existente))
        fecha_envio = generar_fecha_envio(
            conexion,
            identificador_conversacion
        )
        conexion.execute("""
            INSERT INTO mensajes (
                id,
                conversacion_id,
                remitente_id,
                texto,
                fecha_envio,
                fecha_lectura
            )
            VALUES (?, ?, ?, ?, ?, NULL)
        """, (
            identificador_mensaje,
            identificador_conversacion,
            identificador_remitente,
            datos.texto,
            fecha_envio
        ))
        mensaje = buscar_mensaje(
            conexion,
            identificador_conversacion,
            identificador_mensaje
        )
        resultado = MensajeChatRespuesta(
            **dict(mensaje)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
def leer_adjunto_mensajeria(archivo: UploadFile) -> tuple[str, bytes]:
    nombre = (archivo.filename or "").strip()
    extension = PurePath(nombre).suffix.lower()
    if extension not in {".mp4", ".mov"}:
        return leer_archivo(archivo)
    if (not nombre or len(nombre) > 180 or any(c in nombre for c in '/\\:"')
            or any(category(c).startswith("C") for c in nombre)):
        raise HTTPException(status_code=400, detail="El nombre del archivo no es válido")
    datos = archivo.file.read(TAMANO_MAXIMO_ARCHIVO + 1)
    if not datos:
        raise HTTPException(status_code=400, detail="El archivo está vacío")
    if len(datos) > TAMANO_MAXIMO_ARCHIVO:
        raise HTTPException(status_code=413, detail="El archivo supera el tamaño máximo de 10 MiB")
    # Comprobar la estructura superior ISO BMFF/QuickTime; no es un análisis de códecs ni antimalware.
    offset = 0
    marcas = None
    tiene_moov = tiene_mdat = False
    cajas = 0
    while offset < len(datos):
        cajas += 1
        if cajas > 10000 or len(datos) - offset < 8:
            raise error_formato_archivo()
        longitud = int.from_bytes(datos[offset:offset+4], "big")
        tipo = datos[offset+4:offset+8]
        cabecera = 8
        if longitud == 1:
            if len(datos) - offset < 16:
                raise error_formato_archivo()
            longitud = int.from_bytes(datos[offset+8:offset+16], "big")
            cabecera = 16
        elif longitud == 0:
            longitud = len(datos) - offset
        if longitud < cabecera or offset + longitud > len(datos):
            raise error_formato_archivo()
        cuerpo = offset + cabecera
        fin = offset + longitud
        if tipo == b"ftyp":
            if marcas is not None or longitud < cabecera + 8 or (fin - cuerpo - 8) % 4:
                raise error_formato_archivo()
            marcas = {datos[cuerpo:cuerpo+4]} | {datos[i:i+4] for i in range(cuerpo+8, fin, 4)}
        elif tipo == b"moov":
            tiene_moov = tiene_moov or fin - cuerpo >= 8
        elif tipo == b"mdat":
            tiene_mdat = tiene_mdat or fin > cuerpo
        offset = fin
    marcas_mp4 = {b"isom", b"iso2", b"iso4", b"iso5", b"iso6", b"mp41", b"mp42", b"avc1", b"M4V "}
    formato = marcas is not None and (b"qt  " in marcas if extension == ".mov" else bool(marcas & marcas_mp4))
    if not (formato and tiene_moov and tiene_mdat):
        raise error_formato_archivo()
    return nombre, datos

@router.post("/conversaciones/{conversacion_id}/adjuntos/{mensaje_id}",
             response_model=MensajeChatRespuesta, status_code=201)
def enviar_adjunto(conversacion_id: UUID, mensaje_id: UUID, response: Response,
                   archivo: UploadFile = File(...),
                   texto: str = Form(default=""),
                   usuario: UsuarioRespuesta = Depends(exigir_roles("alumno", "profesor"))):
    cid, mid, uid = str(conversacion_id), str(mensaje_id), str(usuario.id)
    # Comprobar antes de leer el archivo y repetir dentro de la transacción.
    with obtener_conexion() as conexion:
        conversacion = comprobar_acceso_conversacion(conexion, cid, usuario)
        exigir_contacto_autorizado(conexion, usuario, obtener_contacto_id(conversacion, uid))
    texto = texto.strip()
    if len(texto) > LONGITUD_MAXIMA_MENSAJE or "\x00" in texto:
        raise HTTPException(status_code=422, detail="El texto del adjunto no es válido")
    nombre, contenido = leer_adjunto_mensajeria(archivo)
    # Mantener el contrato y el CHECK de SQLite: sin texto, el nombre es el resumen.
    texto_mensaje = texto or nombre
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        conversacion = comprobar_acceso_conversacion(conexion, cid, usuario)
        exigir_contacto_autorizado(conexion, usuario, obtener_contacto_id(conversacion, uid))
        existente = conexion.execute("SELECT id, conversacion_id, remitente_id, texto FROM mensajes WHERE id = ?", (mid,)).fetchone()
        if existente is not None:
            if existente["conversacion_id"] != cid or existente["remitente_id"] != uid:
                raise HTTPException(status_code=409, detail="Identificador de mensaje no disponible")
            adjunto = conexion.execute("SELECT nombre, contenido FROM adjuntos_mensajes WHERE mensaje_id = ?", (mid,)).fetchone()
            if (adjunto is None or adjunto["nombre"] != nombre or adjunto["contenido"] != contenido
                    or existente["texto"] != texto_mensaje):
                raise HTTPException(status_code=409, detail="Identificador de mensaje no disponible")
        else:
            conexion.execute("INSERT INTO mensajes (id, conversacion_id, remitente_id, texto, fecha_envio) VALUES (?, ?, ?, ?, ?)",
                             (mid, cid, uid, texto_mensaje, generar_fecha_envio(conexion, cid)))
            conexion.execute("INSERT INTO adjuntos_mensajes (mensaje_id, nombre, contenido) VALUES (?, ?, ?)", (mid, nombre, contenido))
        resultado = MensajeChatRespuesta(**dict(buscar_mensaje(conexion, cid, mid)))
    response.headers["Cache-Control"] = "no-store"
    return resultado

@router.get("/conversaciones/{conversacion_id}/adjuntos/{mensaje_id}")
def descargar_adjunto(conversacion_id: UUID, mensaje_id: UUID,
                      usuario: UsuarioRespuesta = Depends(exigir_roles("alumno", "profesor"))):
    with obtener_conexion() as conexion:
        comprobar_acceso_conversacion(conexion, str(conversacion_id), usuario)
        adjunto = conexion.execute("""
            SELECT a.nombre, a.contenido FROM adjuntos_mensajes a
            JOIN mensajes m ON m.id = a.mensaje_id
            WHERE m.conversacion_id = ? AND m.id = ?
        """, (str(conversacion_id), str(mensaje_id))).fetchone()
        if adjunto is None:
            raise error_mensaje_no_encontrado()
        return respuesta_archivo(adjunto["nombre"], adjunto["contenido"])

@router.get(
    "/conversaciones/{conversacion_id}/mensajes",
    response_model=HistorialMensajesRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_historial_mensajes(
    conversacion_id: UUID,
    response: Response,
    limite: int = Query(default=50, ge=1, le=100),
    antes_de: UUID | None = Query(default=None),
    despues_de: UUID | None = Query(default=None),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        comprobar_acceso_conversacion(
            conexion,
            str(conversacion_id),
            usuario
        )
        resultado = obtener_historial_mensajes(
            conexion,
            str(conversacion_id),
            limite,
            antes_de,
            despues_de
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/conversaciones/{conversacion_id}/lectura",
    response_model=LecturaMensajesRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def marcar_mensajes_leidos(
    conversacion_id: UUID,
    datos: MarcarMensajesLeidos,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        comprobar_acceso_conversacion(
            conexion,
            str(conversacion_id),
            usuario
        )
        resultado = actualizar_lectura_mensajes(
            conexion,
            str(conversacion_id),
            str(usuario.id),
            datos.mensajeIDs
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/conversaciones/{conversacion_id}/estado-mensajes",
    response_model=EstadoMensajesRespuesta,
    status_code=status.HTTP_200_OK
)
def consultar_estado_mensajes(
    conversacion_id: UUID,
    datos: ConsultarEstadoMensajes,
    response: Response,
    usuario: UsuarioRespuesta = Depends(exigir_roles("alumno", "profesor"))
):
    with obtener_conexion() as conexion:
        comprobar_acceso_conversacion(conexion, str(conversacion_id), usuario)
        identificadores = [str(id_mensaje) for id_mensaje in datos.mensajeIDs]
        marcadores = ", ".join("?" for _ in identificadores)
        filas = conexion.execute(f"""
            SELECT id, fecha_lectura AS fechaLectura
            FROM mensajes
            WHERE conversacion_id = ? AND id IN ({marcadores})
        """, (str(conversacion_id), *identificadores)).fetchall()
        if len(filas) != len(identificadores):
            raise error_mensaje_no_encontrado()
        resultado = EstadoMensajesRespuesta(
            conversacionID=conversacion_id,
            mensajes=[dict(fila) for fila in filas]
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado

@router.get(
    "/estadisticas",
    response_model=EstadisticasMensajeriaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta}
    }
)
def consultar_estadisticas_mensajeria(
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        resultado = calcular_estadisticas_mensajeria(
            conexion,
            str(usuario.id)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado