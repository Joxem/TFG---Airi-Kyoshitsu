import Foundation
import Combine
struct RegistroPartidaKana: Identifiable, Codable, Hashable {
    let id: UUID
    let alumnoID: UUID
    let modalidad: ModalidadKana
    let fecha: Date
    let aciertos: Int
    let errores: Int
    let puntos: Int
}
struct EntradaRanking: Identifiable {
    let alumnoID: UUID
    let nombre: String
    let puntos: Int
    let posicion: Int
    var id: UUID {
        alumnoID
    }
}
final class DatosJuegos: ObservableObject {
    @Published private(set) var partidas: [RegistroPartidaKana] = []
    private var partidasActivas: [UUID: UUID] = [:]
    func iniciarPartida(
        modalidad: ModalidadKana,
        sesion: SesionUsuario
    ) -> PartidaKana? {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID else {
            return nil
        }
        let partida = PartidaKana(modalidad: modalidad)
        guard partida.totalPreguntas == PartidaKana.numeroPreguntas else {
            return nil
        }
        partidasActivas[alumnoID] = partida.id
        return partida
    }
    @discardableResult
    func registrarPartida(
        _ partida: PartidaKana,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID,
              partidasActivas[alumnoID] == partida.id,
              partida.finalizada,
              partida.totalPreguntas == PartidaKana.numeroPreguntas,
              partida.preguntasRespondidas == partida.totalPreguntas,
              let fechaFinalizacion = partida.fechaFinalizacion,
              !partidas.contains(where: { $0.id == partida.id }) else {
            return false
        }
        let registro = RegistroPartidaKana(
            id: partida.id,
            alumnoID: alumnoID,
            modalidad: partida.modalidad,
            fecha: fechaFinalizacion,
            aciertos: partida.aciertos,
            errores: partida.errores,
            puntos: partida.puntos
        )
        partidas.append(registro)
        partidasActivas.removeValue(forKey: alumnoID)
        return true
    }
    func abandonarPartida(
        partidaID: UUID,
        sesion: SesionUsuario
    ) {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID,
              partidasActivas[alumnoID] == partidaID else {
            return
        }
        partidasActivas.removeValue(forKey: alumnoID)
    }
    func partidaActiva(
        partidaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID else {
            return false
        }
        return partidasActivas[alumnoID] == partidaID
    }
    func partidaRegistrada(
        partidaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID else {
            return false
        }
        return partidas.contains {
            $0.id == partidaID && $0.alumnoID == alumnoID
        }
    }
    func partidasDelAlumno(alumnoID: UUID) -> [RegistroPartidaKana] {
        partidas
            .filter { $0.alumnoID == alumnoID }
            .sorted { $0.fecha > $1.fecha }
    }
    func puntosDelAlumno(alumnoID: UUID) -> Int {
        partidasDelAlumno(alumnoID: alumnoID)
            .reduce(0) { $0 + $1.puntos }
    }
    func numeroPartidas(alumnoID: UUID) -> Int {
        partidasDelAlumno(alumnoID: alumnoID).count
    }
    func mejorPuntuacion(alumnoID: UUID) -> Int {
        partidasDelAlumno(alumnoID: alumnoID)
            .map(\.puntos)
            .max() ?? 0
    }
    func obtenerRanking(
        alumnos: [UUID: String]
    ) -> [EntradaRanking] {
        let puntuaciones = Dictionary(
            grouping: partidas,
            by: \.alumnoID
        ).mapValues { registros in
            registros.reduce(0) { $0 + $1.puntos }
        }
        let clasificacion = alumnos.map { alumno in
            (
                id: alumno.key,
                nombre: alumno.value,
                puntos: puntuaciones[alumno.key] ?? 0
            )
        }.sorted { primero, segundo in
            if primero.puntos != segundo.puntos {
                return primero.puntos > segundo.puntos
            }
            let comparacion = primero.nombre.localizedCaseInsensitiveCompare(
                segundo.nombre
            )
            if comparacion != .orderedSame {
                return comparacion == .orderedAscending
            }
            return primero.id.uuidString < segundo.id.uuidString
        }
        var posicion = 0
        var puntosAnteriores: Int?
        return clasificacion.enumerated().map { indice, alumno in
            if puntosAnteriores != alumno.puntos {
                posicion = indice + 1
            }
            puntosAnteriores = alumno.puntos
            return EntradaRanking(
                alumnoID: alumno.id,
                nombre: alumno.nombre,
                puntos: alumno.puntos,
                posicion: posicion
            )
        }
    }
}
