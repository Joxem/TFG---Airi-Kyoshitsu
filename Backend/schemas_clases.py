from datetime import datetime
from uuid import UUID
from pydantic import BaseModel, Field, field_validator
from schemas import PeticionBase
class DatosClase(PeticionBase):
    nombre: str = Field(min_length=1, max_length=100)
    descripcion: str = Field(default="", max_length=2000)
    profesorID: UUID
    @field_validator("nombre", "descripcion", mode="before")
    @classmethod
    def limpiar_texto(cls, valor):
        if isinstance(valor, str):
            return valor.strip()
        return valor
class CrearClase(DatosClase):
    pass
class ActualizarClase(DatosClase):
    pass
class ClaseRespuesta(BaseModel):
    id: UUID
    nombre: str
    descripcion: str
    profesorID: UUID
    profesor: str
    alumnosIDs: list[UUID]
    fechaCreacion: datetime
class MatricularAlumno(PeticionBase):
    alumnoID: UUID
class MatriculaRespuesta(BaseModel):
    alumnoID: UUID
    claseID: UUID
    fechaMatricula: datetime
class AlumnoMatriculadoRespuesta(BaseModel):
    id: UUID
    nombre: str
    apellidos: str
    nombreUsuario: str
    fechaMatricula: datetime