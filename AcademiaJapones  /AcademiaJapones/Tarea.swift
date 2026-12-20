import Foundation

struct Tarea: Identifiable, Hashable, Codable {
    let id: UUID
    var claseID: UUID
    var titulo: String
    var descripcion: String
    var fechaPublicacion: Date
    var fechaEntrega: Date
    var nombreArchivo: String?
    var contenidoArchivo: Data?
    var plazoVencido: Bool {
        Date() >= fechaEntrega
    }
    var plazoAbierto: Bool {
        !plazoVencido
    }
    var tiempoRestante: TimeInterval {
        max(0, fechaEntrega.timeIntervalSinceNow)
    }
    init(
        id: UUID = UUID(),
        claseID: UUID,
        titulo: String,
        descripcion: String,
        fechaPublicacion: Date = Date(),
        fechaEntrega: Date,
        nombreArchivo: String? = nil,
        contenidoArchivo: Data? = nil
    ) {
        self.id = id
        self.claseID = claseID
        self.titulo = titulo
        self.descripcion = descripcion
        self.fechaPublicacion = fechaPublicacion
        self.fechaEntrega = fechaEntrega
        self.nombreArchivo = nombreArchivo
        self.contenidoArchivo = contenidoArchivo
    }
}
enum EstadoTarea: String, CaseIterable, Codable {
    case pendiente
    case terminada
    case vencida
}
