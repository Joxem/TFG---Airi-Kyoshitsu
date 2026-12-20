import secrets
import hashlib
from argon2 import PasswordHasher, Type
from argon2.exceptions import (
    VerificationError,
    InvalidHashError
)
DURACION_SESION_HORAS = 24
LONGITUD_TOKEN_BYTES = 32
gestor_contrasenas = PasswordHasher(type=Type.ID)
def generar_hash_contrasena(contrasena: str) -> str:
    return gestor_contrasenas.hash(contrasena)
def verificar_contrasena(
    contrasena: str,
    contrasena_hash: str
) -> bool:
    try:
        return gestor_contrasenas.verify(
            contrasena_hash,
            contrasena
        )
    except (VerificationError, InvalidHashError):
        return False
def necesita_actualizar_hash(contrasena_hash: str) -> bool:
    return gestor_contrasenas.check_needs_rehash(
        contrasena_hash
    )
def generar_token() -> str:
    return secrets.token_urlsafe(LONGITUD_TOKEN_BYTES)
def generar_hash_token(token: str) -> str:
    return hashlib.sha256(
        token.encode("utf-8")
    ).hexdigest()