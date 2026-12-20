import Foundation

enum ConfiguracionAPI {

    #if targetEnvironment(simulator)
    static let urlBase = URL(string: "http://127.0.0.1:8000")!
    #else
    static let urlBase = URL(string: "http://127.0.0.1:8000")!
    #endif

    static let tiempoEspera: TimeInterval = 15
}
