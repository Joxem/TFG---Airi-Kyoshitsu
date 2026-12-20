import Foundation
struct RespuestaEstadoAPI: Decodable {
    let estado: String
    let servidor: String
    let baseDatos: String
    let motorBaseDatos: String
    let numeroTablas: Int
}
struct RespuestaUsuarioAPI: Decodable {
    let id: UUID
    let nombre: String
    let apellidos: String
    let nombreUsuario: String
    let correo: String
    let rol: String
    let nivelJapones: String
    let fechaCreacion: Date
    let debeCambiarContrasena: Bool
}
struct RespuestaSesionAPI: Decodable {
    let accessToken: String
    let tokenType: String
    let fechaExpiracion: Date
    let usuario: RespuestaUsuarioAPI
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case fechaExpiracion
        case usuario
    }
}
struct PeticionInicioSesionAPI: Encodable {
    let correo: String
    let contrasena: String
}
struct PeticionRegistroAPI: Encodable {
    let nombre: String
    let apellidos: String
    let nombreUsuario: String
    let correo: String
    let contrasena: String
}
struct PeticionCambiarContrasenaAPI: Encodable {
    let contrasenaActual: String
    let contrasenaNueva: String
}
struct RespuestaMensajeAPI: Decodable {
    let mensaje: String
}
struct RespuestaErrorAPI: Decodable {
    let detail: String
}
struct RespuestaClaseAPI: Decodable {
    let id: UUID
    let nombre: String
    let descripcion: String
    let profesorID: UUID
    let profesor: String
    let alumnosIDs: [UUID]
    let fechaCreacion: Date
}
struct PeticionCrearClaseAPI: Encodable {
    let nombre: String
    let descripcion: String
    let profesorID: UUID
}
struct PeticionActualizarClaseAPI: Encodable {
    let nombre: String
    let descripcion: String
    let profesorID: UUID
}
struct PeticionMatricularAlumnoAPI: Encodable {
    let alumnoID: UUID
}
struct RespuestaMatriculaAPI: Decodable {
    let alumnoID: UUID
    let claseID: UUID
    let fechaMatricula: Date
}
struct RespuestaAlumnoMatriculadoAPI: Decodable, Identifiable {
    let id: UUID
    let nombre: String
    let apellidos: String
    let nombreUsuario: String
    let fechaMatricula: Date
    var nombreCompleto: String {
        "\(nombre) \(apellidos)"
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
    }
}
