import Foundation
struct PeticionActualizarUsuarioAPI: Encodable {
    let nombre: String
    let apellidos: String
    let nombreUsuario: String
    let correo: String
}
@MainActor
enum ServicioUsuariosAPI {
    static func listar(token: String) async throws -> [RespuestaUsuarioAPI] {
        try await ClienteAPI.compartido.obtener("/usuarios", token: token)
    }
    static func consultar(id: UUID, token: String) async throws -> RespuestaUsuarioAPI {
        try await ClienteAPI.compartido.obtener("/usuarios/\(id.uuidString.lowercased())", token: token)
    }
    static func crear(datos: PeticionRegistroAPI, rol: RolUsuario, token: String) async throws -> RespuestaUsuarioAPI {
        let ruta: String
        switch rol {
        case .alumno:
            ruta = "/usuarios/alumnos"
        case .profesor:
            ruta = "/usuarios/profesores"
        case .administrador:
            throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil)
        }
        return try await ClienteAPI.compartido.enviar(ruta, cuerpo: datos, token: token)
    }
    static func actualizar(
        id: UUID,
        datos: PeticionActualizarUsuarioAPI,
        token: String
    ) async throws -> RespuestaUsuarioAPI {
        try await ClienteAPI.compartido.enviar(
            "/usuarios/\(id.uuidString.lowercased())",
            metodo: .put,
            cuerpo: datos,
            token: token
        )
    }
    static func consultarFoto(id: UUID, token: String) async throws -> Data? {
        do {
            return try await ClienteAPI.compartido.obtenerFotografia(
                "/usuarios/\(id.uuidString.lowercased())/foto",
                token: token
            )
        } catch ErrorAPI.errorHTTP(let codigo, _) where codigo == 404 {
            return nil
        }
    }
    static func actualizarFoto(_ fotografia: Data, token: String) async throws {
        _ = try await ClienteAPI.compartido.enviarFotografia(
            "/usuarios/me/foto",
            fotografia: fotografia,
            token: token
        )
    }
    static func eliminarFoto(token: String) async throws {
        try await ClienteAPI.compartido.eliminar(
            "/usuarios/me/foto",
            token: token
        )
    }
    static func convertir(_ respuesta: RespuestaUsuarioAPI) throws -> Usuario {
        guard let rol = RolUsuario(rawValue: respuesta.rol) else {
            throw ErrorAPI.respuestaInvalida
        }
        return Usuario(
            id: respuesta.id,
            nombre: respuesta.nombre,
            apellidos: respuesta.apellidos,
            nombreUsuario: respuesta.nombreUsuario,
            correo: respuesta.correo,
            rol: rol,
            nivelJapones: respuesta.nivelJapones,
            cursosMatriculados: 0,
            tareasCompletadas: 0,
            puntos: 0,
            posicionRanking: 0,
            diasConsecutivos: 0,
            kanjisAprendidos: 0
        )
    }
    static var esVistaPrevia: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        #else
        return false
        #endif
    }
}
