from datetime import datetime
from typing import Literal
from uuid import UUID
from pydantic import (
    BaseModel,
    Field,
    field_validator
)
from schemas import PeticionBase
LONGITUD_MAXIMA_MENSAJE = 4000
MAXIMO_MENSAJES_POR_LECTURA = 100
RolMensajeria = Literal[
    "alumno",
    "profesor"
]
class ContactoRespuesta(BaseModel):
    id: UUID
    nombre: str
    apellidos: str
    rol: RolMensajeria
class CrearConversacion(PeticionBase):
    destinatarioID: UUID
class EnviarMensaje(PeticionBase):
    # Identificador opcional para reintentos idempotentes.
    idMensaje: UUID | None = None
    texto: str = Field(
        min_length=1,
        max_length=LONGITUD_MAXIMA_MENSAJE
    )
    @field_validator("texto", mode="before")
    @classmethod
    def limpiar_texto(cls, valor):
        if isinstance(valor, str):
            valor = valor.strip()
            if "\x00" in valor:
                raise ValueError(
                    "El mensaje contiene caracteres no permitidos"
                )
        return valor
class MensajeChatRespuesta(BaseModel):
    id: UUID
    conversacionID: UUID
    remitenteID: UUID
    texto: str = Field(
        min_length=1,
        max_length=LONGITUD_MAXIMA_MENSAJE
    )
    fechaEnvio: datetime
    fechaLectura: datetime | None = None
    adjuntoNombre: str | None = None
    adjuntoTamano: int | None = None
class ConversacionRespuesta(BaseModel):
    id: UUID
    contacto: ContactoRespuesta
    fechaCreacion: datetime
    puedeEnviar: bool
    ultimoMensaje: MensajeChatRespuesta | None = None
    mensajesNoLeidos: int = Field(
        default=0,
        ge=0
    )
class HistorialMensajesRespuesta(BaseModel):
    conversacionID: UUID
    mensajes: list[MensajeChatRespuesta]
    hayMas: bool
class MarcarMensajesLeidos(PeticionBase):
    mensajeIDs: list[UUID] = Field(
        min_length=1,
        max_length=MAXIMO_MENSAJES_POR_LECTURA
    )
    @field_validator("mensajeIDs")
    @classmethod
    def validar_identificadores(
        cls,
        valor: list[UUID]
    ) -> list[UUID]:
        if len(set(valor)) != len(valor):
            raise ValueError(
                "Los identificadores de mensajes deben ser únicos"
            )
        return valor
class ConsultarEstadoMensajes(MarcarMensajesLeidos):
    pass

class EstadoMensajeRespuesta(BaseModel):
    id: UUID
    fechaLectura: datetime | None = None

class EstadoMensajesRespuesta(BaseModel):
    conversacionID: UUID
    mensajes: list[EstadoMensajeRespuesta]

class LecturaMensajesRespuesta(BaseModel):
    conversacionID: UUID
    mensajesMarcados: int = Field(ge=0)
    mensajesNoLeidos: int = Field(ge=0)
    totalMensajesNoLeidos: int = Field(ge=0)
class EstadisticasMensajeriaRespuesta(BaseModel):
    numeroConversaciones: int = Field(ge=0)
    conversacionesNoLeidas: int = Field(ge=0)
    mensajesNoLeidos: int = Field(ge=0)