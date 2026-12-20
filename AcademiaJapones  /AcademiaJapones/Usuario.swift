import Foundation

enum RolUsuario: String, Codable, CaseIterable {
    case alumno
    case profesor
    case administrador
}
struct Usuario: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var nombre: String
    var apellidos: String
    var nombreUsuario: String
    var correo: String
    var rol: RolUsuario
    var nivelJapones: String
    var cursosMatriculados: Int
    var tareasCompletadas: Int
    var puntos: Int
    var posicionRanking: Int
    var diasConsecutivos: Int
    var kanjisAprendidos: Int
    var fotoPerfil: Data? = nil
    var nombreCompleto: String {
        "\(nombre) \(apellidos)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var esAlumno: Bool {
        rol == .alumno
    }
    var esProfesor: Bool {
        rol == .profesor
    }
    var esAdministrador: Bool {
        rol == .administrador
    }
    var puedeGestionarUsuarios: Bool {
        esAdministrador
    }
    var puedeGestionarClases: Bool {
        esAdministrador
    }
    var puedeGestionarMatriculas: Bool {
        esAdministrador
    }
    var puedeGestionarTareas: Bool {
        esProfesor
    }
    var puedeCalificarEntregas: Bool {
        esProfesor
    }
    var puedeEntregarTareas: Bool {
        esAlumno
    }
    static let ejemplo = Usuario(
        id: DatosTareas.alumnoEjemploID,
        nombre: "Akira",
        apellidos: "Sato",
        nombreUsuario: "akira",
        correo: "akira@example.invalid",
        rol: .alumno,
        nivelJapones: "N1",
        cursosMatriculados: 3,
        tareasCompletadas: 15,
        puntos: 850,
        posicionRanking: 5,
        diasConsecutivos: 7,
        kanjisAprendidos: 120
    )
    static let profesorEjemplo = Usuario(
        id: DatosTareas.profesorEjemploID,
        nombre: "健太",
        apellidos: "田中",
        nombreUsuario: "tanaka",
        correo: "tanaka@example.invalid",
        rol: .profesor,
        nivelJapones: "Nativo",
        cursosMatriculados: 0,
        tareasCompletadas: 0,
        puntos: 0,
        posicionRanking: 0,
        diasConsecutivos: 0,
        kanjisAprendidos: 0
    )
    static let administradorEjemplo = Usuario(
        id: DatosTareas.administradorEjemploID,
        nombre: "Laura",
        apellidos: "Martínez",
        nombreUsuario: "admin",
        correo: "admin@example.invalid",
        rol: .administrador,
        nivelJapones: "",
        cursosMatriculados: 0,
        tareasCompletadas: 0,
        puntos: 0,
        posicionRanking: 0,
        diasConsecutivos: 0,
        kanjisAprendidos: 0
    )
}
