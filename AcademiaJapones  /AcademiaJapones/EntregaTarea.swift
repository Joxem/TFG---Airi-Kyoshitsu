import Foundation

struct EntregaTarea: Identifiable, Hashable, Codable {
    let id: UUID
    let tareaID: UUID
    let alumnoID: UUID
    var fechaEntrega: Date
    var nombreArchivo: String
    var contenidoArchivo: Data
    var calificacion: Double?
    var comentarioProfesor: String?
    var fechaCalificacion: Date?
    var estaCalificada: Bool {
        calificacion != nil
    }
    init(
        id: UUID = UUID(),
        tareaID: UUID,
        alumnoID: UUID,
        fechaEntrega: Date = Date(),
        nombreArchivo: String,
        contenidoArchivo: Data,
        calificacion: Double? = nil,
        comentarioProfesor: String? = nil,
        fechaCalificacion: Date? = nil
    ) {
        self.id = id
        self.tareaID = tareaID
        self.alumnoID = alumnoID
        self.fechaEntrega = fechaEntrega
        self.nombreArchivo = nombreArchivo
        self.contenidoArchivo = contenidoArchivo
        self.calificacion = calificacion
        self.comentarioProfesor = comentarioProfesor
        self.fechaCalificacion = fechaCalificacion
    }
    @discardableResult
    mutating func calificar(
        nota: Double,
        comentario: String
    ) -> Bool {
        guard nota.isFinite,
              (0...10).contains(nota) else {
            return false
        }
        let comentarioLimpio = comentario
            .trimmingCharacters(in: .whitespacesAndNewlines)
        calificacion = nota
        comentarioProfesor = comentarioLimpio.isEmpty
            ? nil
            : comentarioLimpio
        fechaCalificacion = Date()
        return true
    }
}
