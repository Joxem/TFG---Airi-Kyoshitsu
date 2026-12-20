from datetime import datetime
from typing import Literal
from uuid import UUID
from pydantic import (
    BaseModel,
    ConfigDict,
    EmailStr,
    Field,
    SecretStr,
    field_validator
)
RolUsuario = Literal[
    "alumno",
    "profesor",
    "administrador"
]
class PeticionBase(BaseModel):
    model_config = ConfigDict(
        extra="forbid",
        hide_input_in_errors=True
    )
class DatosPersonales(PeticionBase):
    nombre: str = Field(min_length=1, max_length=100)
    apellidos: str = Field(min_length=1, max_length=150)
    nombreUsuario: str = Field(min_length=1, max_length=50)
    correo: EmailStr
    @field_validator("nombre", "apellidos", mode="before")
    @classmethod
    def limpiar_texto(cls, valor):
        if isinstance(valor, str):
            return valor.strip()
        return valor
    @field_validator("nombreUsuario", mode="before")
    @classmethod
    def normalizar_nombre_usuario(cls, valor):
        if isinstance(valor, str):
            return valor.strip().lower()
        return valor
    @field_validator("nombreUsuario")
    @classmethod
    def validar_nombre_usuario(cls, valor: str) -> str:
        if any(caracter.isspace() for caracter in valor):
            raise ValueError(
                "El nombre de usuario no puede contener espacios"
            )
        return valor
    @field_validator("correo", mode="before")
    @classmethod
    def normalizar_correo(cls, valor):
        if isinstance(valor, str):
            return valor.strip().lower()
        return valor
class CrearCuenta(DatosPersonales):
    contrasena: SecretStr = Field(
        min_length=8,
        max_length=128
    )
    @field_validator("contrasena")
    @classmethod
    def validar_contrasena(cls, valor: SecretStr) -> SecretStr:
        if not valor.get_secret_value().strip():
            raise ValueError(
                "La contraseña no puede estar vacía"
            )
        return valor
class RegistroAlumno(CrearCuenta):
    @field_validator("nombreUsuario")
    @classmethod
    def validar_numero_estudiante(cls, valor: str) -> str:
        if not valor.isascii() or not valor.isdigit():
            raise ValueError(
                "El número de estudiante debe contener solo dígitos"
            )
        return valor
class RegistroProfesor(CrearCuenta):
    pass
class RegistroAdministrador(CrearCuenta):
    pass
class InicioSesion(PeticionBase):
    correo: EmailStr
    contrasena: SecretStr = Field(
        min_length=1,
        max_length=128
    )
    @field_validator("correo", mode="before")
    @classmethod
    def normalizar_correo(cls, valor):
        if isinstance(valor, str):
            return valor.strip().lower()
        return valor
class CambiarContrasena(PeticionBase):
    contrasenaActual: SecretStr = Field(
        min_length=1,
        max_length=128
    )
    contrasenaNueva: SecretStr = Field(
        min_length=8,
        max_length=128
    )
    @field_validator("contrasenaNueva")
    @classmethod
    def validar_contrasena_nueva(
        cls,
        valor: SecretStr
    ) -> SecretStr:
        if not valor.get_secret_value().strip():
            raise ValueError(
                "La contraseña no puede estar vacía"
            )
        return valor
class ActualizarUsuario(DatosPersonales):
    pass
class UsuarioRespuesta(BaseModel):
    id: UUID
    nombre: str
    apellidos: str
    nombreUsuario: str
    correo: EmailStr
    rol: RolUsuario
    nivelJapones: str
    fechaCreacion: datetime
    debeCambiarContrasena: bool
class SesionRespuesta(BaseModel):
    access_token: str
    token_type: Literal["bearer"] = "bearer"
    fechaExpiracion: datetime
    usuario: UsuarioRespuesta
class MensajeRespuesta(BaseModel):
    mensaje: str
class ErrorRespuesta(BaseModel):
    detail: str