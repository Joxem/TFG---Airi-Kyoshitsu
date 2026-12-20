import re
from dataclasses import dataclass
from fastapi import Depends, HTTPException, status
from fastapi.security import (
    HTTPBearer,
    HTTPAuthorizationCredentials
)
from database import obtener_conexion
from auth import generar_hash_token
from schemas import UsuarioRespuesta, RolUsuario
seguridad = HTTPBearer(
    scheme_name="BearerAuth",
    description="Token obtenido mediante POST /auth/login",
    auto_error=False
)
@dataclass(frozen=True)
class SesionAutenticada:
    id: str
    usuario: UsuarioRespuesta
def error_sesion():
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Sesión inexistente, inválida o expirada",
        headers={
            "WWW-Authenticate": "Bearer",
            "Cache-Control": "no-store"
        }
    )
def error_cambio_contrasena():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="Debes cambiar tu contraseña antes de continuar",
        headers={
            "Cache-Control": "no-store"
        }
    )
def obtener_sesion_autenticada(
    credenciales: HTTPAuthorizationCredentials | None = Depends(seguridad)
) -> SesionAutenticada:
    if credenciales is None:
        raise error_sesion()
    if credenciales.scheme.lower() != "bearer":
        raise error_sesion()
    token = credenciales.credentials
    if re.fullmatch(r"[A-Za-z0-9_-]{43}", token) is None:
        raise error_sesion()
    token_hash = generar_hash_token(token)
    with obtener_conexion() as conexion:
        resultado = conexion.execute("""
            SELECT
                s.id AS sesion_id,
                u.id,
                u.nombre,
                u.apellidos,
                u.nombre_usuario AS nombreUsuario,
                u.correo,
                u.rol,
                u.nivel_japones AS nivelJapones,
                u.fecha_creacion AS fechaCreacion,
                u.debe_cambiar_contrasena AS debeCambiarContrasena
            FROM sesiones s
            INNER JOIN usuarios u
                ON s.usuario_id = u.id
            WHERE s.token_hash = ?
                AND s.fecha_revocacion IS NULL
                AND julianday(s.fecha_expiracion) > julianday('now')
        """, (token_hash,)).fetchone()
        if resultado is None:
            raise error_sesion()
        datos_usuario = dict(resultado)
        sesion_id = datos_usuario.pop("sesion_id")
        return SesionAutenticada(
            id=sesion_id,
            usuario=UsuarioRespuesta(**datos_usuario)
        )
def obtener_sesion_actual(
    sesion: SesionAutenticada = Depends(
        obtener_sesion_autenticada
    )
) -> SesionAutenticada:
    if sesion.usuario.debeCambiarContrasena:
        raise error_cambio_contrasena()
    return sesion
def obtener_usuario_actual(
    sesion: SesionAutenticada = Depends(obtener_sesion_actual)
) -> UsuarioRespuesta:
    return sesion.usuario
def exigir_roles(*roles: RolUsuario):
    def comprobar_roles(
        usuario: UsuarioRespuesta = Depends(obtener_usuario_actual)
    ) -> UsuarioRespuesta:
        if usuario.rol not in roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tienes permisos para realizar esta operación"
            )
        return usuario
    return comprobar_roles