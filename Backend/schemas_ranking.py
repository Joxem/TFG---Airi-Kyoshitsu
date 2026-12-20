from uuid import UUID
from pydantic import BaseModel, Field
class EntradaRankingAcademico(BaseModel):
    alumnoID: UUID
    nombre: str
    posicion: int | None = Field(default=None, ge=1)
    puntuacionAcademica: float | None = Field(default=None, ge=0, le=100)
    tareasEvaluables: int | None = Field(default=None, ge=0)
    provisional: bool
class RankingAcademicoRespuesta(BaseModel):
    claseID: UUID | None = None
    numeroAlumnos: int = Field(ge=0)
    alumnosClasificados: int = Field(ge=0)
    entradas: list[EntradaRankingAcademico]
class EntradaRankingJuegos(BaseModel):
    alumnoID: UUID
    nombre: str
    posicion: int | None = Field(default=None, ge=1)
    puntuacionJuegos: float | None = Field(default=None, ge=0, le=100)
    numeroPartidas: int = Field(ge=0)
    provisional: bool
class RankingJuegosRespuesta(BaseModel):
    claseID: UUID | None = None
    numeroAlumnos: int = Field(ge=0)
    alumnosClasificados: int = Field(ge=0)
    entradas: list[EntradaRankingJuegos]
class EntradaRankingCombinado(BaseModel):
    alumnoID: UUID
    nombre: str
    posicion: int | None = Field(default=None, ge=1)
    puntuacionAcademica: float | None = Field(default=None, ge=0, le=100)
    puntuacionJuegos: float | None = Field(default=None, ge=0, le=100)
    puntuacionCombinada: float | None = Field(default=None, ge=0, le=100)
    aportacionAcademica: float | None = Field(default=None, ge=0, le=70)
    aportacionJuegos: float | None = Field(default=None, ge=0, le=30)
    tareasEvaluables: int | None = Field(default=None, ge=0)
    numeroPartidas: int = Field(ge=0)
    provisional: bool
class RankingCombinadoRespuesta(BaseModel):
    claseID: UUID | None = None
    numeroAlumnos: int = Field(ge=0)
    alumnosClasificados: int = Field(ge=0)
    pesoAcademico: float = Field(ge=0, le=1)
    pesoJuegos: float = Field(ge=0, le=1)
    entradas: list[EntradaRankingCombinado]