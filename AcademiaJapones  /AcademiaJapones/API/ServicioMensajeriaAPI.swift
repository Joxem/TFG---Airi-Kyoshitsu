import Foundation

@MainActor
enum ServicioMensajeriaAPI {
    static let longitudMaximaMensaje = 4000
    static let limiteMaximoPagina = 100
    static let maximoMensajesPorLectura = 100

    private static let rutaBase = "/mensajeria"

    static func listarContactos(
        rol: RolMensajeriaAPI? = nil,
        busqueda: String? = nil,
        limite: Int = 50,
        desplazamiento: Int = 0,
        token: String
    ) async throws -> [RespuestaContactoAPI] {
        var parametros = try parametrosPagina(limite: limite, desplazamiento: desplazamiento)
        if let rol {
            parametros.append(URLQueryItem(name: "rol", value: rol.rawValue))
        }
        if let busqueda {
            let texto = busqueda.trimmingCharacters(in: .whitespacesAndNewlines)
            guard texto.unicodeScalars.count <= 150 else {
                throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
            }
            if !texto.isEmpty {
                parametros.append(URLQueryItem(name: "busqueda", value: texto))
            }
        }
        return try await ClienteAPI.compartido.obtener(
            "\(rutaBase)/contactos", parametros: parametros, token: token
        )
    }

    static func crearConversacion(
        destinatarioID: UUID,
        token: String
    ) async throws -> RespuestaConversacionAPI {
        let respuesta: RespuestaConversacionAPI = try await ClienteAPI.compartido.enviar(
            "\(rutaBase)/conversaciones",
            cuerpo: PeticionCrearConversacionAPI(destinatarioID: destinatarioID),
            token: token
        )
        guard respuesta.contacto.id == destinatarioID else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static func listarConversaciones(
        limite: Int = 50,
        desplazamiento: Int = 0,
        token: String
    ) async throws -> [RespuestaConversacionAPI] {
        let parametros = try parametrosPagina(limite: limite, desplazamiento: desplazamiento)
        return try await ClienteAPI.compartido.obtener(
            "\(rutaBase)/conversaciones", parametros: parametros, token: token
        )
    }

    static func consultarConversacion(
        id: UUID,
        token: String
    ) async throws -> RespuestaConversacionAPI {
        let respuesta: RespuestaConversacionAPI = try await ClienteAPI.compartido.obtener(
            rutaConversacion(id), token: token
        )
        guard respuesta.id == id else { throw ErrorAPI.respuestaInvalida }
        return respuesta
    }

    // Reutilizar idMensaje al reintentar exactamente el mismo envío.
    static func enviarMensaje(
        conversacionID: UUID,
        texto: String,
        idMensaje: UUID = UUID(),
        token: String
    ) async throws -> RespuestaMensajeChatAPI {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !limpio.isEmpty,
              limpio.unicodeScalars.count <= longitudMaximaMensaje,
              !limpio.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        let respuesta: RespuestaMensajeChatAPI = try await ClienteAPI.compartido.enviar(
            "\(rutaConversacion(conversacionID))/mensajes",
            cuerpo: PeticionEnviarMensajeAPI(texto: limpio, idMensaje: idMensaje),
            token: token
        )
        guard respuesta.conversacionID == conversacionID, respuesta.id == idMensaje,
              respuesta.texto == limpio else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static let tamanoMaximoAdjunto = 10 * 1024 * 1024
    static func enviarAdjunto(conversacionID: UUID, idMensaje: UUID, nombre: String,
                              contenido: Data, texto: String = "", token: String) async throws -> RespuestaMensajeChatAPI {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limpio.unicodeScalars.count <= longitudMaximaMensaje,
              !limpio.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        let respuesta: RespuestaMensajeChatAPI = try await ClienteAPI.compartido.enviarArchivo(
            "\(rutaConversacion(conversacionID))/adjuntos/\(idMensaje.uuidString.lowercased())",
            nombre: nombre, contenido: contenido, token: token, metodo: .post, texto: limpio)
        guard respuesta.id == idMensaje, respuesta.conversacionID == conversacionID,
              respuesta.adjuntoNombre == nombre, respuesta.adjuntoTamano == contenido.count,
              respuesta.texto == (limpio.isEmpty ? nombre : limpio) else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static func descargarAdjunto(conversacionID: UUID, mensajeID: UUID, token: String) async throws -> Data {
        try await ClienteAPI.compartido.obtenerArchivo(
            "\(rutaConversacion(conversacionID))/adjuntos/\(mensajeID.uuidString.lowercased())", token: token)
    }

    static func listarMensajes(
        conversacionID: UUID,
        limite: Int = 50,
        cursor: CursorMensajesAPI? = nil,
        token: String
    ) async throws -> RespuestaHistorialMensajesAPI {
        guard (1...limiteMaximoPagina).contains(limite) else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        var parametros = [URLQueryItem(name: "limite", value: String(limite))]
        if let cursor {
            switch cursor {
            case .antesDe(let id):
                parametros.append(URLQueryItem(name: "antes_de", value: id.uuidString.lowercased()))
            case .despuesDe(let id):
                parametros.append(URLQueryItem(name: "despues_de", value: id.uuidString.lowercased()))
            }
        }
        let respuesta: RespuestaHistorialMensajesAPI = try await ClienteAPI.compartido.obtener(
            "\(rutaConversacion(conversacionID))/mensajes", parametros: parametros, token: token
        )
        guard respuesta.conversacionID == conversacionID,
              respuesta.mensajes.allSatisfy({ $0.conversacionID == conversacionID }) else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static func marcarMensajesLeidos(
        conversacionID: UUID,
        mensajeIDs: [UUID],
        token: String
    ) async throws -> RespuestaLecturaMensajesAPI {
        guard (1...maximoMensajesPorLectura).contains(mensajeIDs.count),
              Set(mensajeIDs).count == mensajeIDs.count else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        let respuesta: RespuestaLecturaMensajesAPI = try await ClienteAPI.compartido.enviar(
            "\(rutaConversacion(conversacionID))/lectura",
            cuerpo: PeticionMarcarMensajesLeidosAPI(mensajeIDs: mensajeIDs),
            token: token
        )
        guard respuesta.conversacionID == conversacionID else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static func consultarEstadoMensajes(
        conversacionID: UUID, mensajeIDs: [UUID], token: String
    ) async throws -> RespuestaEstadoMensajesAPI {
        guard (1...maximoMensajesPorLectura).contains(mensajeIDs.count),
              Set(mensajeIDs).count == mensajeIDs.count else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        let respuesta: RespuestaEstadoMensajesAPI = try await ClienteAPI.compartido.enviar(
            "\(rutaConversacion(conversacionID))/estado-mensajes",
            cuerpo: PeticionConsultarEstadoMensajesAPI(mensajeIDs: mensajeIDs), token: token
        )
        guard respuesta.conversacionID == conversacionID,
              respuesta.mensajes.count == mensajeIDs.count,
              Set(respuesta.mensajes.map(\.id)) == Set(mensajeIDs) else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }

    static func consultarEstadisticas(
        token: String
    ) async throws -> RespuestaEstadisticasMensajeriaAPI {
        try await ClienteAPI.compartido.obtener("\(rutaBase)/estadisticas", token: token)
    }

    private static func rutaConversacion(_ id: UUID) -> String {
        "\(rutaBase)/conversaciones/\(id.uuidString.lowercased())"
    }

    private static func parametrosPagina(
        limite: Int,
        desplazamiento: Int
    ) throws -> [URLQueryItem] {
        guard (1...limiteMaximoPagina).contains(limite),
              (0...Int(Int32.max)).contains(desplazamiento) else {
            throw ErrorAPI.errorHTTP(codigo: 422, detalle: nil)
        }
        return [
            URLQueryItem(name: "limite", value: String(limite)),
            URLQueryItem(name: "desplazamiento", value: String(desplazamiento))
        ]
    }
}
