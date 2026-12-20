import Foundation

enum RolMensajeriaAPI: String, Codable, Hashable {
    case alumno
    case profesor
}

struct RespuestaContactoAPI: Decodable, Identifiable {
    let id: UUID
    let nombre: String
    let apellidos: String
    let rol: RolMensajeriaAPI

    var nombreCompleto: String {
        "\(nombre) \(apellidos)".trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct PeticionCrearConversacionAPI: Encodable {
    let destinatarioID: UUID
}

struct PeticionEnviarMensajeAPI: Encodable {
    let texto: String
    let idMensaje: UUID
}

struct RespuestaMensajeChatAPI: Decodable, Identifiable {
    let id: UUID
    let conversacionID: UUID
    let remitenteID: UUID
    let texto: String
    let fechaEnvio: Date
    let fechaLectura: Date?
    let adjuntoNombre: String?
    let adjuntoTamano: Int?

    var estaLeido: Bool { fechaLectura != nil }

    func enviadoPor(usuarioID: UUID) -> Bool {
        remitenteID == usuarioID
    }
}

struct RespuestaConversacionAPI: Decodable, Identifiable {
    let id: UUID
    let contacto: RespuestaContactoAPI
    let fechaCreacion: Date
    let puedeEnviar: Bool
    let ultimoMensaje: RespuestaMensajeChatAPI?
    var mensajesNoLeidos: Int

    var ultimaActividad: Date {
        ultimoMensaje?.fechaEnvio ?? fechaCreacion
    }
}

struct RespuestaHistorialMensajesAPI: Decodable {
    let conversacionID: UUID
    let mensajes: [RespuestaMensajeChatAPI]
    let hayMas: Bool
}

enum CursorMensajesAPI {
    case antesDe(UUID)
    case despuesDe(UUID)
}

struct PeticionMarcarMensajesLeidosAPI: Encodable {
    let mensajeIDs: [UUID]
}

struct RespuestaLecturaMensajesAPI: Decodable {
    let conversacionID: UUID
    let mensajesMarcados: Int
    let mensajesNoLeidos: Int
    let totalMensajesNoLeidos: Int?
}

struct PeticionConsultarEstadoMensajesAPI: Encodable {
    let mensajeIDs: [UUID]
}
struct RespuestaEstadoMensajeAPI: Decodable, Identifiable {
    let id: UUID
    let fechaLectura: Date?
}
struct RespuestaEstadoMensajesAPI: Decodable {
    let conversacionID: UUID
    let mensajes: [RespuestaEstadoMensajeAPI]
}

struct RespuestaEstadisticasMensajeriaAPI: Decodable {
    let numeroConversaciones: Int
    let conversacionesNoLeidas: Int
    let mensajesNoLeidos: Int
}
