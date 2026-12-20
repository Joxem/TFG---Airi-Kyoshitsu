import Foundation
enum MetodoHTTP: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}
@MainActor
final class ClienteAPI {
    static let compartido = ClienteAPI()
    private let sesion: URLSession
    private init() {
        let configuracion = URLSessionConfiguration.ephemeral
        configuracion.timeoutIntervalForRequest = ConfiguracionAPI.tiempoEspera
        configuracion.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuracion.httpShouldSetCookies = false
        sesion = URLSession(configuration: configuracion)
    }
    private func crearDecodificador() -> JSONDecoder {
        let decodificador = JSONDecoder()
        decodificador.dateDecodingStrategy = .custom { decoder in
            let contenedor = try decoder.singleValueContainer()
            let texto = try contenedor.decode(String.self)
            let formato = ISO8601DateFormatter()
            formato.formatOptions = [
                .withInternetDateTime,
                .withFractionalSeconds
            ]
            if let fecha = formato.date(from: texto) {
                return fecha
            }
            formato.formatOptions = [.withInternetDateTime]
            if let fecha = formato.date(from: texto) {
                return fecha
            }
            throw DecodingError.dataCorruptedError(
                in: contenedor,
                debugDescription: "Formato de fecha no válido."
            )
        }
        return decodificador
    }
    private func crearCodificador() -> JSONEncoder {
        let codificador = JSONEncoder()
        codificador.dateEncodingStrategy = .iso8601
        return codificador
    }
    private func construirURL(
        ruta: String,
        parametros: [URLQueryItem]
    ) throws -> URL {
        var url = ConfiguracionAPI.urlBase
        for componente in ruta.split(separator: "/") {
            url = url.appendingPathComponent(String(componente))
        }
        guard var componentes = URLComponents(
            url: url,
            resolvingAgainstBaseURL: false
        ) else {
            throw ErrorAPI.urlInvalida
        }
        if !parametros.isEmpty {
            componentes.queryItems = parametros
        }
        guard let urlFinal = componentes.url else {
            throw ErrorAPI.urlInvalida
        }
        return urlFinal
    }
    private func ejecutar(
        ruta: String,
        metodo: MetodoHTTP,
        parametros: [URLQueryItem] = [],
        cuerpo: Data? = nil,
        token: String? = nil,
        tipoContenido: String = "application/json",
        aceptar: String = "application/json",
        tipoRespuestaEsperado: String? = nil
    ) async throws -> Data {
        let url = try construirURL(
            ruta: ruta,
            parametros: parametros
        )
        var peticion = URLRequest(url: url)
        peticion.httpMethod = metodo.rawValue
        peticion.timeoutInterval = ConfiguracionAPI.tiempoEspera
        peticion.cachePolicy = .reloadIgnoringLocalCacheData
        peticion.setValue(
            aceptar,
            forHTTPHeaderField: "Accept"
        )
        if let cuerpo {
            peticion.httpBody = cuerpo
            peticion.setValue(
                tipoContenido,
                forHTTPHeaderField: "Content-Type"
            )
        }
        if let token, !token.isEmpty {
            peticion.setValue(
                "Bearer \(token)",
                forHTTPHeaderField: "Authorization"
            )
        }
        let datos: Data
        let respuesta: URLResponse
        do {
            try Task.checkCancellation()
            (datos, respuesta) = try await sesion.data(for: peticion)
            try Task.checkCancellation()
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled {
                throw CancellationError()
            }
            throw ErrorAPI.conexion(codigo: error.code)
        }
        guard let respuestaHTTP = respuesta as? HTTPURLResponse else {
            throw ErrorAPI.respuestaInvalida
        }
        guard (200...299).contains(respuestaHTTP.statusCode) else {
            let errorServidor = try? crearDecodificador().decode(
                RespuestaErrorAPI.self,
                from: datos
            )
            throw ErrorAPI.errorHTTP(
                codigo: respuestaHTTP.statusCode,
                detalle: errorServidor?.detail
            )
        }
        if let tipoRespuestaEsperado {
            let tipoRecibido = respuestaHTTP.mimeType?.lowercased()
            guard tipoRecibido == tipoRespuestaEsperado.lowercased(),
                  !datos.isEmpty else {
                throw ErrorAPI.respuestaInvalida
            }
        }
        return datos
    }
    private func decodificar<T: Decodable>(
        _ tipo: T.Type,
        datos: Data
    ) throws -> T {
        do {
            return try crearDecodificador().decode(
                tipo,
                from: datos
            )
        } catch {
            throw ErrorAPI.decodificacion
        }
    }
    func obtener<T: Decodable>(
        _ ruta: String,
        parametros: [URLQueryItem] = [],
        token: String? = nil
    ) async throws -> T {
        let datos = try await ejecutar(
            ruta: ruta,
            metodo: .get,
            parametros: parametros,
            token: token
        )
        return try decodificar(T.self, datos: datos)
    }
    func enviar<Cuerpo: Encodable, Respuesta: Decodable>(
        _ ruta: String,
        metodo: MetodoHTTP = .post,
        cuerpo: Cuerpo,
        token: String? = nil
    ) async throws -> Respuesta {
        let cuerpoJSON = try crearCodificador().encode(cuerpo)
        let datos = try await ejecutar(
            ruta: ruta,
            metodo: metodo,
            cuerpo: cuerpoJSON,
            token: token
        )
        return try decodificar(Respuesta.self, datos: datos)
    }
    func obtenerFotografia(
        _ ruta: String,
        token: String
    ) async throws -> Data {
        try await ejecutar(
            ruta: ruta,
            metodo: .get,
            token: token,
            aceptar: "image/jpeg",
            tipoRespuestaEsperado: "image/jpeg"
        )
    }
    func enviarFotografia(
        _ ruta: String,
        fotografia: Data,
        token: String
    ) async throws -> RespuestaMensajeAPI {
        guard !fotografia.isEmpty,
              fotografia.count <= 2 * 1024 * 1024 else {
            throw ErrorAPI.errorHTTP(
                codigo: 400,
                detalle: "La fotografía debe ocupar entre 1 byte y 2 MiB."
            )
        }
        let separador = "Airi-\(UUID().uuidString)"
        var cuerpo = Data()
        cuerpo.append(Data("--\(separador)\r\n".utf8))
        cuerpo.append(Data("Content-Disposition: form-data; name=\"archivo\"; filename=\"perfil.jpg\"\r\n".utf8))
        cuerpo.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        cuerpo.append(fotografia)
        cuerpo.append(Data("\r\n--\(separador)--\r\n".utf8))
        let datos = try await ejecutar(
            ruta: ruta,
            metodo: .put,
            cuerpo: cuerpo,
            token: token,
            tipoContenido: "multipart/form-data; boundary=\(separador)"
        )
        return try decodificar(RespuestaMensajeAPI.self, datos: datos)
    }
    func enviarArchivo<Respuesta: Decodable>(
        _ ruta: String,
        nombre: String,
        contenido: Data,
        token: String,
        metodo: MetodoHTTP = .put,
        texto: String? = nil
    ) async throws -> Respuesta {
        guard !contenido.isEmpty, contenido.count <= 10 * 1024 * 1024 else {
            throw ErrorAPI.errorHTTP(codigo: 413, detalle: nil)
        }
        guard !nombre.isEmpty, nombre.unicodeScalars.count <= 180,
              !nombre.contains("/"), !nombre.contains("\\"),
              !nombre.contains(":"), !nombre.contains("\""),
              nombre.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw ErrorAPI.errorHTTP(codigo: 400, detalle: nil)
        }
        let separador = "Airi-\(UUID().uuidString)"
        var cuerpo = Data()
        cuerpo.append(Data("--\(separador)\r\n".utf8))
        if let texto {
            cuerpo.append(Data("Content-Disposition: form-data; name=\"texto\"\r\n\r\n".utf8))
            cuerpo.append(Data(texto.utf8))
            cuerpo.append(Data("\r\n--\(separador)\r\n".utf8))
        }
        cuerpo.append(Data("Content-Disposition: form-data; name=\"archivo\"; filename=\"\(nombre)\"\r\n".utf8))
        cuerpo.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        cuerpo.append(contenido)
        cuerpo.append(Data("\r\n--\(separador)--\r\n".utf8))
        let datos = try await ejecutar(
            ruta: ruta,
            metodo: metodo,
            cuerpo: cuerpo,
            token: token,
            tipoContenido: "multipart/form-data; boundary=\(separador)"
        )
        return try decodificar(Respuesta.self, datos: datos)
    }
    func obtenerArchivo(_ ruta: String, token: String) async throws -> Data {
        let datos = try await ejecutar(ruta: ruta, metodo: .get, token: token,
                                       aceptar: "application/octet-stream",
                                       tipoRespuestaEsperado: "application/octet-stream")
        guard !datos.isEmpty else { throw ErrorAPI.respuestaInvalida }
        return datos
    }
    func eliminar(
        _ ruta: String,
        token: String? = nil
    ) async throws {
        _ = try await ejecutar(
            ruta: ruta,
            metodo: .delete,
            token: token
        )
    }
}
