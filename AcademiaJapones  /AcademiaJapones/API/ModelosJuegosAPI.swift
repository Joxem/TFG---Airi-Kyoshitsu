import Foundation

struct PeticionIniciarPartidaKanaAPI: Encodable {
    let modalidad: ModalidadKana
}

struct PeticionResponderPreguntaKanaAPI: Encodable {
    let preguntaID: UUID
    let respuesta: String
}

struct RespuestaPreguntaKanaAPI: Decodable, Identifiable {
    let id: UUID
    let numeroPregunta: Int
    let caracter: String
    let silabario: Silabario
    let opciones: [String]
}

struct RespuestaPartidaActivaKanaAPI: Decodable, Identifiable {
    let id: UUID
    let modalidad: ModalidadKana
    let fechaInicio: Date
    let numeroPreguntas: Int
    let aciertos: Int
    let errores: Int
    let puntos: Int
    let pregunta: RespuestaPreguntaKanaAPI
}

struct RespuestaRegistroPartidaKanaAPI: Decodable, Identifiable {
    let id: UUID
    let alumnoID: UUID
    let modalidad: ModalidadKana
    let fecha: Date
    let aciertos: Int
    let errores: Int
    let puntos: Int

    func convertir() -> RegistroPartidaKana {
        RegistroPartidaKana(
            id: id,
            alumnoID: alumnoID,
            modalidad: modalidad,
            fecha: fecha,
            aciertos: aciertos,
            errores: errores,
            puntos: puntos
        )
    }
}

struct RespuestaResultadoPreguntaKanaAPI: Decodable {
    let partidaID: UUID
    let preguntaID: UUID
    let correcta: Bool
    let respuestaCorrecta: String
    let aciertos: Int
    let errores: Int
    let puntos: Int
    let finalizada: Bool
    let siguientePregunta: RespuestaPreguntaKanaAPI?
    let registro: RespuestaRegistroPartidaKanaAPI?
}

struct RespuestaEstadisticasJuegosAPI: Decodable {
    let numeroPartidas: Int
    let puntosAcumulados: Int
    let mejorPuntuacion: Int
    let puntuacionMedia: Double
    let aciertosTotales: Int
    let erroresTotales: Int
    let porcentajeAciertos: Double
}
