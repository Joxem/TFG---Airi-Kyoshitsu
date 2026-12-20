import Foundation
import Security
struct CredencialSesionAPI: Codable {
    let token: String
    let fechaExpiracion: Date
}
enum ErrorAlmacenSesion: LocalizedError {
    case operacionFallida(OSStatus)
    case datosInvalidos
    var errorDescription: String? {
        switch self {
        case .operacionFallida(let codigo):
            return TraduccionErroresAPI.texto("No se pudo acceder al almacenamiento seguro") + " (\(codigo))."
        case .datosInvalidos:
            return TraduccionErroresAPI.texto("La credencial almacenada no es válida.")
        }
    }
}
enum AlmacenSesionAPI {
    private static let servicio =
        Bundle.main.bundleIdentifier ?? "AiriKyoshitsu"
    private static let cuenta = "sesion.api"
    private static var consultaBase: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta
        ]
    }
    static func guardar(
        _ credencial: CredencialSesionAPI
    ) throws {
        let datos = try JSONEncoder().encode(credencial)
        let atributos: [String: Any] = [
            kSecValueData as String: datos
        ]
        let resultado = SecItemUpdate(
            consultaBase as CFDictionary,
            atributos as CFDictionary
        )
        if resultado == errSecSuccess {
            return
        }
        guard resultado == errSecItemNotFound else {
            throw ErrorAlmacenSesion.operacionFallida(resultado)
        }
        var nuevaConsulta = consultaBase
        nuevaConsulta[kSecValueData as String] = datos
        nuevaConsulta[kSecAttrAccessible as String] =
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let resultadoCreacion = SecItemAdd(
            nuevaConsulta as CFDictionary,
            nil
        )
        guard resultadoCreacion == errSecSuccess else {
            throw ErrorAlmacenSesion.operacionFallida(
                resultadoCreacion
            )
        }
    }
    static func recuperar() throws -> CredencialSesionAPI? {
        var consulta = consultaBase
        consulta[kSecReturnData as String] = true
        consulta[kSecMatchLimit as String] = kSecMatchLimitOne
        var resultado: CFTypeRef?
        let estado = SecItemCopyMatching(
            consulta as CFDictionary,
            &resultado
        )
        if estado == errSecItemNotFound {
            return nil
        }
        guard estado == errSecSuccess else {
            throw ErrorAlmacenSesion.operacionFallida(estado)
        }
        guard let datos = resultado as? Data,
              let credencial = try? JSONDecoder().decode(
                CredencialSesionAPI.self,
                from: datos
              ) else {
            throw ErrorAlmacenSesion.datosInvalidos
        }
        return credencial
    }
    static func eliminar() throws {
        let estado = SecItemDelete(
            consultaBase as CFDictionary
        )
        guard estado == errSecSuccess ||
              estado == errSecItemNotFound else {
            throw ErrorAlmacenSesion.operacionFallida(estado)
        }
    }
}
