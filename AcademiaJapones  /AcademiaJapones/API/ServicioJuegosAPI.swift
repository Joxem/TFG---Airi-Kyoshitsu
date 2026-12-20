import Foundation

@MainActor
enum ServicioJuegosAPI {
    private static let rutaBase = "/juegos/kana"
    private static let rutaPartidas = "\(rutaBase)/partidas"

    static func iniciarPartida(
        modalidad: ModalidadKana,
        token: String
    ) async throws -> RespuestaPartidaActivaKanaAPI {
        let partida: RespuestaPartidaActivaKanaAPI =
            try await ClienteAPI.compartido.enviar(
                rutaPartidas,
                cuerpo: PeticionIniciarPartidaKanaAPI(modalidad: modalidad),
                token: token
            )
        guard partida.modalidad == modalidad else {
            throw ErrorAPI.respuestaInvalida
        }
        return partida
    }

    // HTTP 404 indica que no existe ninguna partida activa.
    static func consultarPartidaActiva(
        token: String
    ) async throws -> RespuestaPartidaActivaKanaAPI {
        try await ClienteAPI.compartido.obtener(
            "\(rutaPartidas)/activa",
            token: token
        )
    }

    // La puntuación y la solución proceden únicamente del servidor.
    static func responder(
        partidaID: UUID,
        preguntaID: UUID,
        respuesta: String,
        token: String
    ) async throws -> RespuestaResultadoPreguntaKanaAPI {
        let datos = PeticionResponderPreguntaKanaAPI(
            preguntaID: preguntaID,
            respuesta: respuesta.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        )
        let resultado: RespuestaResultadoPreguntaKanaAPI =
            try await ClienteAPI.compartido.enviar(
                "\(rutaPartida(partidaID))/respuestas",
                cuerpo: datos,
                token: token
            )
        guard resultado.partidaID == partidaID,
              resultado.preguntaID == preguntaID else {
            throw ErrorAPI.respuestaInvalida
        }
        if resultado.finalizada {
            guard let registro = resultado.registro,
                  registro.id == partidaID,
                  resultado.siguientePregunta == nil,
                  registro.aciertos == resultado.aciertos,
                  registro.errores == resultado.errores,
                  registro.puntos == resultado.puntos else {
                throw ErrorAPI.respuestaInvalida
            }
        } else {
            guard resultado.siguientePregunta != nil,
                  resultado.registro == nil else {
                throw ErrorAPI.respuestaInvalida
            }
        }
        return resultado
    }

    static func abandonarPartida(
        partidaID: UUID,
        token: String
    ) async throws {
        try await ClienteAPI.compartido.eliminar(
            rutaPartida(partidaID),
            token: token
        )
    }

    // Útil para recuperar el resultado si se pierde la respuesta final.
    static func consultarPartidaFinalizada(
        partidaID: UUID,
        token: String
    ) async throws -> RespuestaRegistroPartidaKanaAPI {
        let registro: RespuestaRegistroPartidaKanaAPI =
            try await ClienteAPI.compartido.obtener(
                rutaPartida(partidaID),
                token: token
            )
        guard registro.id == partidaID else {
            throw ErrorAPI.respuestaInvalida
        }
        return registro
    }

    static func listarPartidas(
        modalidad: ModalidadKana? = nil,
        limite: Int = 50,
        desplazamiento: Int = 0,
        token: String
    ) async throws -> [RespuestaRegistroPartidaKanaAPI] {
        guard (1...100).contains(limite),
              (0...2_147_483_647).contains(desplazamiento) else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        var parametros = [
            URLQueryItem(name: "limite", value: String(limite)),
            URLQueryItem(name: "desplazamiento", value: String(desplazamiento))
        ]
        if let modalidad {
            parametros.append(URLQueryItem(name: "modalidad", value: modalidad.rawValue))
        }
        return try await ClienteAPI.compartido.obtener(
            rutaPartidas,
            parametros: parametros,
            token: token
        )
    }

    static func consultarEstadisticas(
        token: String
    ) async throws -> RespuestaEstadisticasJuegosAPI {
        try await ClienteAPI.compartido.obtener(
            "\(rutaBase)/estadisticas",
            token: token
        )
    }

    // Se cuentan días naturales del calendario del dispositivo, no partidas.
    // La racha sigue vigente si la última actividad fue ayer.
    static func consultarRacha(
        alumnoID: UUID,
        token: String,
        calendario: Calendar = .current,
        ahora: Date = Date()
    ) async throws -> Int {
        var racha = CalculadorRachaKana(calendario: calendario, ahora: ahora)
        let limite = 100
        var desplazamiento = 0
        while true {
            try Task.checkCancellation()
            let pagina = try await listarPartidas(
                limite: limite, desplazamiento: desplazamiento, token: token
            )
            try Task.checkCancellation()
            guard pagina.allSatisfy({ $0.alumnoID == alumnoID }) else {
                throw ErrorAPI.respuestaInvalida
            }
            for partida in pagina {
                if !racha.incorporar(fecha: partida.fecha) {
                    return racha.dias
                }
            }
            if pagina.count < limite { return racha.dias }
            guard desplazamiento <= 2_147_483_647 - pagina.count else {
                throw ErrorAPI.respuestaInvalida
            }
            desplazamiento += pagina.count
        }
    }

    private static func rutaPartida(_ id: UUID) -> String {
        "\(rutaPartidas)/\(id.uuidString.lowercased())"
    }
}

struct CalculadorRachaKana {
    private let calendario: Calendar
    private let hoy: Date
    private var ultimoDia: Date?
    private(set) var dias = 0

    init(calendario: Calendar, ahora: Date) {
        self.calendario = calendario
        self.hoy = calendario.startOfDay(for: ahora)
    }

    // Devuelve false al encontrar un hueco: no hace falta seguir paginando.
    mutating func incorporar(fecha: Date) -> Bool {
        let dia = calendario.startOfDay(for: fecha)
        if dia > hoy { return true }
        if let ultimoDia {
            if dia == ultimoDia { return true }
            guard let anterior = calendario.date(byAdding: .day, value: -1, to: ultimoDia),
                  dia == anterior else { return false }
        } else {
            let ayer = calendario.date(byAdding: .day, value: -1, to: hoy)
            guard dia == hoy || dia == ayer else { return false }
        }
        ultimoDia = dia
        dias += 1
        return true
    }
}
