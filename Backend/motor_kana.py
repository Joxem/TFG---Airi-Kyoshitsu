from dataclasses import dataclass, replace
from datetime import datetime, timezone
from random import SystemRandom
from uuid import UUID, uuid4
from datos_kana import (
    Kana,
    obtener_kana,
    obtener_romaji
)
from schemas_juegos import (
    ModalidadKana,
    PreguntaKanaRespuesta,
    PartidaActivaRespuesta,
    ResponderPreguntaKana,
    ResultadoPreguntaKanaRespuesta,
    RegistroPartidaKanaRespuesta,
    PREGUNTAS_POR_PARTIDA,
    OPCIONES_POR_PREGUNTA,
    PUNTOS_POR_ACIERTO
)
generador = SystemRandom()
class ErrorPartida(ValueError):
    pass
@dataclass(frozen=True)
class PreguntaKana:
    id: UUID
    numero: int
    kana: Kana
    opciones: tuple[str, ...]
    @property
    def respuesta_correcta(self) -> str:
        return self.kana.romaji
    def respuesta_publica(self) -> PreguntaKanaRespuesta:
        return PreguntaKanaRespuesta(
            id=self.id,
            numeroPregunta=self.numero,
            caracter=self.kana.caracter,
            silabario=self.kana.silabario,
            opciones=list(self.opciones)
        )
@dataclass(frozen=True)
class PartidaKana:
    id: UUID
    alumno_id: UUID
    modalidad: ModalidadKana
    fecha_inicio: datetime
    preguntas: tuple[PreguntaKana, ...]
    indice_actual: int = 0
    aciertos: int = 0
    @property
    def errores(self) -> int:
        return self.indice_actual - self.aciertos
    @property
    def puntos(self) -> int:
        return self.aciertos * PUNTOS_POR_ACIERTO
    @property
    def finalizada(self) -> bool:
        return self.indice_actual == len(self.preguntas)
    @property
    def pregunta_actual(self) -> PreguntaKana | None:
        if self.finalizada:
            return None
        return self.preguntas[self.indice_actual]
    def respuesta_publica(self) -> PartidaActivaRespuesta:
        pregunta = self.pregunta_actual
        if pregunta is None:
            raise ErrorPartida(
                "La partida ya ha finalizado"
            )
        return PartidaActivaRespuesta(
            id=self.id,
            modalidad=self.modalidad,
            fechaInicio=self.fecha_inicio,
            numeroPreguntas=len(self.preguntas),
            aciertos=self.aciertos,
            errores=self.errores,
            puntos=self.puntos,
            pregunta=pregunta.respuesta_publica()
        )
    def generar_registro(self) -> RegistroPartidaKanaRespuesta:
        if not self.finalizada:
            raise ErrorPartida(
                "La partida todavía no ha finalizado"
            )
        return RegistroPartidaKanaRespuesta(
            id=self.id,
            alumnoID=self.alumno_id,
            modalidad=self.modalidad,
            fecha=datetime.now(timezone.utc),
            aciertos=self.aciertos,
            errores=self.errores,
            puntos=self.puntos
        )
def generar_pregunta(
    kana: Kana,
    numero: int,
    lecturas: tuple[str, ...]
) -> PreguntaKana:
    lecturas_incorrectas = [
        lectura
        for lectura in lecturas
        if lectura != kana.romaji
    ]
    opciones = generador.sample(
        lecturas_incorrectas,
        OPCIONES_POR_PREGUNTA - 1
    )
    opciones.append(kana.romaji)
    generador.shuffle(opciones)
    return PreguntaKana(
        id=uuid4(),
        numero=numero,
        kana=kana,
        opciones=tuple(opciones)
    )
def crear_partida(
    alumno_id: UUID,
    modalidad: ModalidadKana
) -> PartidaKana:
    caracteres = obtener_kana(modalidad)
    lecturas = obtener_romaji(modalidad)
    caracteres_seleccionados = generador.sample(
        caracteres,
        PREGUNTAS_POR_PARTIDA
    )
    preguntas = tuple(
        generar_pregunta(
            kana,
            numero,
            lecturas
        )
        for numero, kana in enumerate(
            caracteres_seleccionados,
            start=1
        )
    )
    return PartidaKana(
        id=uuid4(),
        alumno_id=alumno_id,
        modalidad=modalidad,
        fecha_inicio=datetime.now(timezone.utc),
        preguntas=preguntas
    )
def responder_pregunta(
    partida: PartidaKana,
    datos: ResponderPreguntaKana
) -> tuple[PartidaKana, ResultadoPreguntaKanaRespuesta]:
    if partida.finalizada:
        raise ErrorPartida(
            "La partida ya ha finalizado"
        )
    pregunta = partida.pregunta_actual
    if pregunta is None:
        raise ErrorPartida(
            "No existe ninguna pregunta activa"
        )
    if datos.preguntaID != pregunta.id:
        raise ErrorPartida(
            "La pregunta no corresponde a la pregunta activa"
        )
    if datos.respuesta not in pregunta.opciones:
        raise ErrorPartida(
            "La respuesta no pertenece a las opciones disponibles"
        )
    correcta = (
        datos.respuesta == pregunta.respuesta_correcta
    )
    partida_actualizada = replace(
        partida,
        indice_actual=partida.indice_actual + 1,
        aciertos=partida.aciertos + int(correcta)
    )
    siguiente = partida_actualizada.pregunta_actual
    siguiente_pregunta = (
        siguiente.respuesta_publica()
        if siguiente is not None
        else None
    )
    registro = (
        partida_actualizada.generar_registro()
        if partida_actualizada.finalizada
        else None
    )
    resultado = ResultadoPreguntaKanaRespuesta(
        partidaID=partida_actualizada.id,
        preguntaID=pregunta.id,
        correcta=correcta,
        respuestaCorrecta=pregunta.respuesta_correcta,
        aciertos=partida_actualizada.aciertos,
        errores=partida_actualizada.errores,
        puntos=partida_actualizada.puntos,
        finalizada=partida_actualizada.finalizada,
        siguientePregunta=siguiente_pregunta,
        registro=registro
    )
    return partida_actualizada, resultado