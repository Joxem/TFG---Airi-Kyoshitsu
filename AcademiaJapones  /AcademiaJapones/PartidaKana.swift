import Foundation
struct PreguntaKana: Identifiable, Hashable {
    let id: UUID
    let kana: Kana
    let opciones: [String]
    init(id: UUID = UUID(), kana: Kana, opciones: [String]) {
        self.id = id
        self.kana = kana
        self.opciones = opciones
    }
    init(publica: RespuestaPreguntaKanaAPI, solucion: String = "") {
        self.init(id: publica.id,
                  kana: Kana(caracter: publica.caracter, romaji: solucion,
                             silabario: publica.silabario),
                  opciones: publica.opciones)
    }
    var respuestaCorrecta: String {
        kana.romaji
    }
    func esCorrecta(_ respuesta: String) -> Bool {
        respuesta == respuestaCorrecta
    }
}
struct RespuestaKana: Identifiable, Hashable {
    let pregunta: PreguntaKana
    let respuestaSeleccionada: String
    var id: UUID {
        pregunta.id
    }
    var esCorrecta: Bool {
        pregunta.esCorrecta(respuestaSeleccionada)
    }
}
struct PartidaKana: Identifiable {
    static let numeroPreguntas = 10
    static let opcionesPorPregunta = 4
    static let puntosPorAcierto = 10
    let id: UUID
    let modalidad: ModalidadKana
    let fechaInicio: Date
    let preguntas: [PreguntaKana]
    private(set) var respuestas: [RespuestaKana] = []
    private(set) var fechaFinalizacion: Date?
    // La partida remota contiene únicamente la pregunta pública actual.
    private var totalServidor: Int?
    private var preguntaServidor: PreguntaKana?
    private var aciertosServidor = 0
    private var erroresServidor = 0
    private var puntosServidor = 0
    var esRemota: Bool { totalServidor != nil }
    var repasoCompleto: Bool { respuestas.count == preguntasRespondidas }

    init(servidor: RespuestaPartidaActivaKanaAPI) {
        id = servidor.id
        modalidad = servidor.modalidad
        fechaInicio = servidor.fechaInicio
        preguntas = []
        totalServidor = servidor.numeroPreguntas
        sincronizar(servidor)
    }

    mutating func sincronizar(_ servidor: RespuestaPartidaActivaKanaAPI) {
        guard esRemota, id == servidor.id else { return }
        preguntaServidor = PreguntaKana(publica: servidor.pregunta)
        aciertosServidor = servidor.aciertos
        erroresServidor = servidor.errores
        puntosServidor = servidor.puntos
    }

    mutating func aplicar(_ resultado: RespuestaResultadoPreguntaKanaAPI,
                          opcion: String) -> RespuestaKana? {
        guard esRemota, resultado.partidaID == id,
              let pregunta = preguntaServidor, pregunta.id == resultado.preguntaID,
              pregunta.opciones.contains(opcion),
              pregunta.opciones.contains(resultado.respuestaCorrecta),
              resultado.correcta == (opcion == resultado.respuestaCorrecta),
              resultado.aciertos + resultado.errores == preguntasRespondidas + 1,
              resultado.finalizada == (resultado.aciertos + resultado.errores == totalPreguntas)
        else { return nil }
        let corregida = PreguntaKana(id: pregunta.id,
            kana: Kana(caracter: pregunta.kana.caracter,
                       romaji: resultado.respuestaCorrecta,
                       silabario: pregunta.kana.silabario), opciones: pregunta.opciones)
        let respuesta = RespuestaKana(pregunta: corregida, respuestaSeleccionada: opcion)
        respuestas.append(respuesta)
        aciertosServidor = resultado.aciertos
        erroresServidor = resultado.errores
        puntosServidor = resultado.puntos
        preguntaServidor = resultado.siguientePregunta.map { PreguntaKana(publica: $0) }
        fechaFinalizacion = resultado.registro?.fecha
        return respuesta
    }

    mutating func recuperarFinal(_ registro: RespuestaRegistroPartidaKanaAPI) {
        guard esRemota, registro.id == id else { return }
        aciertosServidor = registro.aciertos
        erroresServidor = registro.errores
        puntosServidor = registro.puntos
        preguntaServidor = nil
        fechaFinalizacion = registro.fecha
    }
    init(modalidad: ModalidadKana) {
        self.id = UUID()
        self.modalidad = modalidad
        self.fechaInicio = Date()
        self.preguntas = Self.generarPreguntas(
            modalidad: modalidad
        )
    }
    var preguntaActual: PreguntaKana? {
        guard !finalizada else {
            return nil
        }
        if esRemota { return preguntaServidor }
        return preguntas[respuestas.count]
    }
    var numeroPreguntaActual: Int {
        min(preguntasRespondidas + 1, totalPreguntas)
    }
    var totalPreguntas: Int {
        totalServidor ?? preguntas.count
    }
    var preguntasRespondidas: Int {
        esRemota ? aciertosServidor + erroresServidor : respuestas.count
    }
    var preguntasPendientes: Int {
        max(0, totalPreguntas - preguntasRespondidas)
    }
    var aciertos: Int {
        esRemota ? aciertosServidor : respuestas.filter(\.esCorrecta).count
    }
    var errores: Int {
        esRemota ? erroresServidor : respuestas.count - aciertos
    }
    var puntos: Int {
        esRemota ? puntosServidor : aciertos * Self.puntosPorAcierto
    }
    var puntosMaximos: Int {
        totalPreguntas * Self.puntosPorAcierto
    }
    var progreso: Double {
        guard totalPreguntas > 0 else {
            return 0
        }
        return Double(preguntasRespondidas) / Double(totalPreguntas)
    }
    var porcentajeAciertos: Double {
        guard preguntasRespondidas > 0 else {
            return 0
        }
        return Double(aciertos) / Double(preguntasRespondidas) * 100
    }
    var finalizada: Bool {
        preguntasRespondidas >= totalPreguntas
    }
    var ultimaRespuesta: RespuestaKana? {
        respuestas.last
    }
    @discardableResult
    mutating func responder(
        preguntaID: UUID,
        respuesta: String
    ) -> RespuestaKana? {
        guard !esRemota, !finalizada,
              let pregunta = preguntaActual,
              pregunta.id == preguntaID,
              pregunta.opciones.contains(respuesta) else {
            return nil
        }
        let nuevaRespuesta = RespuestaKana(
            pregunta: pregunta,
            respuestaSeleccionada: respuesta
        )
        respuestas.append(nuevaRespuesta)
        if finalizada {
            fechaFinalizacion = Date()
        }
        return nuevaRespuesta
    }
    private static func generarPreguntas(
        modalidad: ModalidadKana
    ) -> [PreguntaKana] {
        let caracteres = DatosKana.obtenerCaracteres(
            modalidad: modalidad
        )
        let lecturas = DatosKana.obtenerLecturas(
            modalidad: modalidad
        )
        guard lecturas.count >= opcionesPorPregunta else {
            return []
        }
        let caracteresSeleccionados = caracteres
            .shuffled()
            .prefix(numeroPreguntas)
        return caracteresSeleccionados.map { kana in
            let opcionesIncorrectas = lecturas
                .filter { $0 != kana.romaji }
                .shuffled()
                .prefix(opcionesPorPregunta - 1)
            let opciones = (
                Array(opcionesIncorrectas) + [kana.romaji]
            ).shuffled()
            return PreguntaKana(
                kana: kana,
                opciones: opciones
            )
        }
    }
}
