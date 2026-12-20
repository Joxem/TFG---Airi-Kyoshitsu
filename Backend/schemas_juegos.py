from datetime import datetime
from typing import Literal
from uuid import UUID
from pydantic import (
    BaseModel,
    Field,
    field_validator
)
from schemas import PeticionBase
PREGUNTAS_POR_PARTIDA = 10
OPCIONES_POR_PREGUNTA = 4
PUNTOS_POR_ACIERTO = 10
PUNTUACION_MAXIMA = (
    PREGUNTAS_POR_PARTIDA * PUNTOS_POR_ACIERTO
)
Silabario = Literal[
    "hiragana",
    "katakana"
]
ModalidadKana = Literal[
    "hiragana",
    "katakana",
    "mixto"
]
class IniciarPartidaKana(PeticionBase):
    modalidad: ModalidadKana
class PreguntaKanaRespuesta(BaseModel):
    id: UUID
    numeroPregunta: int = Field(
        ge=1,
        le=PREGUNTAS_POR_PARTIDA
    )
    caracter: str = Field(
        min_length=1,
        max_length=1
    )
    silabario: Silabario
    opciones: list[str] = Field(
        min_length=OPCIONES_POR_PREGUNTA,
        max_length=OPCIONES_POR_PREGUNTA
    )
    @field_validator("opciones")
    @classmethod
    def validar_opciones(cls, valor: list[str]) -> list[str]:
        if len(set(valor)) != OPCIONES_POR_PREGUNTA:
            raise ValueError(
                "Las opciones de respuesta deben ser diferentes"
            )
        return valor
class PartidaActivaRespuesta(BaseModel):
    id: UUID
    modalidad: ModalidadKana
    fechaInicio: datetime
    numeroPreguntas: int = PREGUNTAS_POR_PARTIDA
    aciertos: int = Field(
        default=0,
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    errores: int = Field(
        default=0,
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    puntos: int = Field(
        default=0,
        ge=0,
        le=PUNTUACION_MAXIMA
    )
    pregunta: PreguntaKanaRespuesta
class ResponderPreguntaKana(PeticionBase):
    preguntaID: UUID
    respuesta: str = Field(
        min_length=1,
        max_length=10,
        pattern=r"^[a-z]+$"
    )
    @field_validator("respuesta", mode="before")
    @classmethod
    def normalizar_respuesta(cls, valor):
        if isinstance(valor, str):
            return valor.strip().lower()
        return valor
class RegistroPartidaKanaRespuesta(BaseModel):
    id: UUID
    alumnoID: UUID
    modalidad: ModalidadKana
    fecha: datetime
    aciertos: int = Field(
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    errores: int = Field(
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    puntos: int = Field(
        ge=0,
        le=PUNTUACION_MAXIMA
    )
class ResultadoPreguntaKanaRespuesta(BaseModel):
    partidaID: UUID
    preguntaID: UUID
    correcta: bool
    respuestaCorrecta: str
    aciertos: int = Field(
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    errores: int = Field(
        ge=0,
        le=PREGUNTAS_POR_PARTIDA
    )
    puntos: int = Field(
        ge=0,
        le=PUNTUACION_MAXIMA
    )
    finalizada: bool
    siguientePregunta: PreguntaKanaRespuesta | None = None
    registro: RegistroPartidaKanaRespuesta | None = None
class EstadisticasJuegosRespuesta(BaseModel):
    numeroPartidas: int = Field(ge=0)
    puntosAcumulados: int = Field(ge=0)
    mejorPuntuacion: int = Field(
        ge=0,
        le=PUNTUACION_MAXIMA
    )
    puntuacionMedia: float = Field(
        ge=0,
        le=PUNTUACION_MAXIMA
    )
    aciertosTotales: int = Field(ge=0)
    erroresTotales: int = Field(ge=0)
    porcentajeAciertos: float = Field(
        ge=0,
        le=100
    )