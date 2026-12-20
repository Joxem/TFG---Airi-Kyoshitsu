from uuid import uuid4
from datetime import datetime, timedelta, timezone
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Response,
    status
)
from database import obtener_conexion
from auth import (
    generar_hash_contrasena,
    verificar_contrasena,
    necesita_actualizar_hash,
    generar_token,
    generar_hash_token,
    DURACION_SESION_HORAS
)
from schemas import (
    InicioSesion,
    CambiarContrasena,
    UsuarioRespuesta,
    SesionRespuesta,
    MensajeRespuesta,
    ErrorRespuesta
)
from dependencias import (
    SesionAutenticada,
    obtener_sesion_autenticada,
    error_sesion
)
router = APIRouter(
    prefix="/auth",
    tags=["Autenticación"]
)
HASH_AUXILIAR = generar_hash_contrasena(generar_token())
def error_credenciales():
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Correo electrónico o contraseña incorrectos",
        headers={
            "WWW-Authenticate": "Bearer",
            "Cache-Control": "no-store"
        }
    )
@router.post(
    "/login",
    response_model=SesionRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def iniciar_sesion(datos: InicioSesion, response: Response):
    correo = str(datos.correo)
    contrasena = datos.contrasena.get_secret_value()
    with obtener_conexion() as conexion:
        usuario = conexion.execute("""
            SELECT
                id,
                contrasena_hash
            FROM usuarios
            WHERE correo = ?
        """, (correo,)).fetchone()
    hash_guardado = (
        usuario["contrasena_hash"]
        if usuario is not None
        else HASH_AUXILIAR
    )
    contrasena_correcta = verificar_contrasena(
        contrasena,
        hash_guardado
    )
    if usuario is None or not contrasena_correcta:
        raise error_credenciales()
    usuario_id = usuario["id"]
    nuevo_hash = None
    if necesita_actualizar_hash(hash_guardado):
        nuevo_hash = generar_hash_contrasena(contrasena)
    sesion_id = str(uuid4())
    token = generar_token()
    token_hash = generar_hash_token(token)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        usuario_actual = conexion.execute("""
            SELECT
                id,
                nombre,
                apellidos,
                nombre_usuario AS nombreUsuario,
                correo,
                contrasena_hash,
                rol,
                nivel_japones AS nivelJapones,
                fecha_creacion AS fechaCreacion,
                debe_cambiar_contrasena AS debeCambiarContrasena
            FROM usuarios
            WHERE id = ?
        """, (usuario_id,)).fetchone()
        if (
            usuario_actual is None
            or usuario_actual["contrasena_hash"] != hash_guardado
            or usuario_actual["correo"] != correo
        ):
            raise error_credenciales()
        if nuevo_hash is not None:
            conexion.execute("""
                UPDATE usuarios
                SET contrasena_hash = ?
                WHERE id = ?
            """, (nuevo_hash, usuario_id))
        fecha_creacion = datetime.now(timezone.utc)
        fecha_expiracion = fecha_creacion + timedelta(
            hours=DURACION_SESION_HORAS
        )
        fecha_creacion_sql = fecha_creacion.isoformat(
            timespec="milliseconds"
        ).replace("+00:00", "Z")
        fecha_expiracion_sql = fecha_expiracion.isoformat(
            timespec="milliseconds"
        ).replace("+00:00", "Z")
        conexion.execute("""
            INSERT INTO sesiones (
                id,
                usuario_id,
                token_hash,
                fecha_creacion,
                fecha_expiracion
            )
            VALUES (?, ?, ?, ?, ?)
        """, (
            sesion_id,
            usuario_id,
            token_hash,
            fecha_creacion_sql,
            fecha_expiracion_sql
        ))
        datos_usuario = dict(usuario_actual)
        datos_usuario.pop("contrasena_hash")
        resultado = SesionRespuesta(
            access_token=token,
            token_type="bearer",
            fechaExpiracion=fecha_expiracion,
            usuario=UsuarioRespuesta(**datos_usuario)
        )
    response.headers["Cache-Control"] = "no-store"
    response.headers["Pragma"] = "no-cache"
    return resultado
@router.get(
    "/me",
    response_model=UsuarioRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta}
    }
)
def consultar_usuario_actual(
    response: Response,
    sesion: SesionAutenticada = Depends(
        obtener_sesion_autenticada
    )
):
    response.headers["Cache-Control"] = "no-store"
    return sesion.usuario
@router.put(
    "/contrasena",
    response_model=MensajeRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def cambiar_contrasena(
    datos: CambiarContrasena,
    response: Response,
    sesion: SesionAutenticada = Depends(
        obtener_sesion_autenticada
    )
):
    usuario_id = str(sesion.usuario.id)
    contrasena_actual = datos.contrasenaActual.get_secret_value()
    contrasena_nueva = datos.contrasenaNueva.get_secret_value()
    with obtener_conexion() as conexion:
        usuario = conexion.execute("""
            SELECT contrasena_hash
            FROM usuarios
            WHERE id = ?
        """, (usuario_id,)).fetchone()
    if usuario is None:
        raise error_sesion()
    hash_guardado = usuario["contrasena_hash"]
    if not verificar_contrasena(
        contrasena_actual,
        hash_guardado
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La contraseña actual es incorrecta"
        )
    if contrasena_actual == contrasena_nueva:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La contraseña nueva debe ser diferente de la actual"
        )
    nuevo_hash = generar_hash_contrasena(
        contrasena_nueva
    )
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        usuario_actual = conexion.execute("""
            SELECT u.contrasena_hash
            FROM usuarios u
            INNER JOIN sesiones s
                ON s.usuario_id = u.id
            WHERE u.id = ?
                AND s.id = ?
                AND s.fecha_revocacion IS NULL
                AND julianday(s.fecha_expiracion) > julianday('now')
        """, (
            usuario_id,
            sesion.id
        )).fetchone()
        if usuario_actual is None:
            raise error_sesion()
        if usuario_actual["contrasena_hash"] != hash_guardado:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Las credenciales han cambiado. Vuelve a intentarlo"
            )
        conexion.execute("""
            UPDATE usuarios
            SET
                contrasena_hash = ?,
                debe_cambiar_contrasena = 0
            WHERE id = ?
        """, (
            nuevo_hash,
            usuario_id
        ))
        conexion.execute("""
            UPDATE sesiones
            SET fecha_revocacion = MAX(
                fecha_creacion,
                strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
            )
            WHERE usuario_id = ?
                AND fecha_revocacion IS NULL
        """, (usuario_id,))
    response.headers["Cache-Control"] = "no-store"
    return MensajeRespuesta(
        mensaje="Contraseña actualizada correctamente. Inicia sesión de nuevo"
    )
@router.post(
    "/logout",
    response_model=MensajeRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta}
    }
)
def cerrar_sesion(
    response: Response,
    sesion: SesionAutenticada = Depends(
        obtener_sesion_autenticada
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        resultado = conexion.execute("""
            UPDATE sesiones
            SET fecha_revocacion = MAX(
                fecha_creacion,
                strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
            )
            WHERE id = ?
                AND usuario_id = ?
                AND fecha_revocacion IS NULL
                AND julianday(fecha_expiracion) > julianday('now')
        """, (
            sesion.id,
            str(sesion.usuario.id)
        ))
        if resultado.rowcount != 1:
            raise error_sesion()
    response.headers["Cache-Control"] = "no-store"
    return MensajeRespuesta(
        mensaje="Sesión cerrada correctamente"
    )