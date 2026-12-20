from datetime import datetime, timezone
from decimal import Decimal, ROUND_HALF_UP
from typing import Literal
from uuid import UUID
from pydantic import (
    BaseModel,
    AwareDatetime,
    Field,
    field_validator
)
from schemas import PeticionBase
EstadoTarea = Literal[
    "pendiente",
    "terminada",
    "vencida"
]
class DatosTarea(PeticionBase):
    titulo: str = Field(
        min_length=1,
        max_length=150
    )
    descripcion: str = Field(
        min_length=1,
        max_length=5000
    )
    fechaEntrega: AwareDatetime
    @field_validator("titulo", "descripcion", mode="before")
    @classmethod
    def limpiar_texto(cls, valor):
        if isinstance(valor, str):
            return valor.strip()
        return valor
    @field_validator("fechaEntrega")
    @classmethod
    def normalizar_fecha(cls, valor: datetime) -> datetime:
        return valor.astimezone(timezone.utc)
class CrearTarea(DatosTarea):
    pass
class ActualizarTarea(DatosTarea):
    pass
class TareaRespuesta(BaseModel):
    id: UUID
    claseID: UUID
    titulo: str
    descripcion: str
    fechaPublicacion: datetime
    fechaEntrega: datetime
    nombreArchivo: str | None = None
class EntregaRespuesta(BaseModel):
    id: UUID
    tareaID: UUID
    alumnoID: UUID
    fechaEntrega: datetime
    nombreArchivo: str
    calificacion: float | None = None
    comentarioProfesor: str | None = None
    fechaCalificacion: datetime | None = None
class CalificarEntrega(PeticionBase):
    calificacion: float = Field(
        ge=0,
        le=10,
        allow_inf_nan=False
    )
    comentarioProfesor: str | None = Field(
        default=None,
        max_length=2000
    )
    @field_validator("calificacion")
    @classmethod
    def normalizar_calificacion(cls, valor: float) -> float:
        nota = Decimal(str(valor)).quantize(
            Decimal("0.1"),
            rounding=ROUND_HALF_UP
        )
        return float(nota)
    @field_validator("comentarioProfesor", mode="before")
    @classmethod
    def limpiar_comentario(cls, valor):
        if isinstance(valor, str):
            return valor.strip() or None
        return valor
class TareaAlumnoRespuesta(TareaRespuesta):
    estado: EstadoTarea
    entrega: EntregaRespuesta | None = None
class EntregaAlumnoRespuesta(EntregaRespuesta):
    nombreAlumno: str
class EstadisticasAcademicasRespuesta(BaseModel):
    cursosMatriculados: int = Field(ge=0)
    tareasTotales: int = Field(ge=0)
    tareasCompletadas: int = Field(ge=0)
    tareasPendientes: int = Field(ge=0)
    tareasVencidas: int = Field(ge=0)
    tareasCalificadas: int = Field(ge=0)
    notaMedia: float | None = Field(
        default=None,
        ge=0,
        le=10
    )
class EstadisticasTareaClaseRespuesta(BaseModel):
    tareaID: UUID
    entregas: int = Field(ge=0)
    calificadas: int = Field(ge=0)
    entregasMatriculados: int = Field(ge=0)


class EstadisticasClaseRespuesta(BaseModel):
    claseID: UUID
    tareas: list[EstadisticasTareaClaseRespuesta]