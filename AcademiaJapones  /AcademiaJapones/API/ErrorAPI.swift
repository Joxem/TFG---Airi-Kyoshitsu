import Foundation

// El idioma de la aplicación puede ser distinto al del sistema operativo.
// La búsqueda explícita en el catálogo compilado evita esa discrepancia.
enum TraduccionErroresAPI {
    static var idioma: String {
        let seleccionado = UserDefaults.standard.string(forKey: "idioma") ?? "es"
        return ["es", "en", "ja"].contains(seleccionado) ? seleccionado : "es"
    }

    static func buscar(_ texto: String, idioma: String, bundle: Bundle = .main) -> String? {
        guard let ruta = bundle.path(forResource: idioma, ofType: "lproj"),
              let recursos = Bundle(path: ruta) else { return nil }
        let ausente = "__airi_traduccion_ausente__"
        // Las variantes con/sin punto generan el mismo símbolo en Xcode.
        // El backend puede devolver las claves sin punto: usamos una sola clave del catálogo.
        let clave: String
        switch texto {
        case "El formato del archivo no está permitido",
             "La contraseña nueva debe ser diferente de la actual",
             "No tienes permisos para realizar esta operación":
            clave = texto + "."
        default:
            clave = texto
        }
        let traduccion = recursos.localizedString(forKey: clave, value: ausente, table: "Localizable")
        return traduccion == ausente ? nil : traduccion
    }

    static func texto(_ clave: String, idioma: String = idioma, bundle: Bundle = .main) -> String {
        buscar(clave, idioma: idioma, bundle: bundle) ?? clave
    }
}
enum ErrorAPI: LocalizedError {
    case urlInvalida
    case respuestaInvalida
    case decodificacion
    case conexion(codigo: URLError.Code)
    case errorHTTP(codigo: Int, detalle: String?)
    var errorDescription: String? {
        mensaje(idioma: TraduccionErroresAPI.idioma)
    }

    // Conservamos el código HTTP y el detalle original para la lógica de negocio.
    func mensaje(idioma: String, bundle: Bundle = .main) -> String {
        func traducir(_ clave: String) -> String {
            TraduccionErroresAPI.texto(clave, idioma: idioma, bundle: bundle)
        }
        switch self {
        case .urlInvalida:
            return traducir("La dirección del servidor no es válida.")
        case .respuestaInvalida:
            return traducir("El servidor ha devuelto una respuesta no válida.")
        case .decodificacion:
            return traducir("No se han podido interpretar los datos del servidor.")
        case .conexion(let codigo):
            switch codigo {
            case .timedOut: return traducir("api.network.timeout")
            case .notConnectedToInternet, .dataNotAllowed: return traducir("api.network.offline")
            case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed: return traducir("api.network.unreachable")
            default: return traducir("api.network.failed")
            }
        case .errorHTTP(let codigo, let detalle):
            if let detalle, !detalle.isEmpty {
                if let traducido = TraduccionErroresAPI.buscar(detalle, idioma: idioma, bundle: bundle) {
                    return traducido
                }
                if idioma == "es", codigo < 500 { return detalle }
            }
            switch codigo {
            case 400:
                return traducir("La petición no es válida.")
            case 401:
                return traducir("La sesión no es válida o ha caducado.")
            case 403:
                return traducir("No tienes permisos para realizar esta operación.")
            case 404:
                return traducir("No se ha encontrado el recurso solicitado.")
            case 409:
                return traducir("Existe un conflicto con los datos actuales.")
            case 413:
                return traducir("El archivo supera el tamaño máximo permitido.")
            case 415:
                return traducir("El formato del archivo no está permitido.")
            case 422:
                return traducir("Los datos proporcionados no son válidos.")
            case 500...599:
                return traducir("Se ha producido un error en el servidor.")
            default:
                return traducir("Error HTTP") + " \(codigo)."
            }
        }
    }
}
