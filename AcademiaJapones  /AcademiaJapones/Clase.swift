import Foundation

struct Clase: Identifiable, Hashable, Codable {
    let id: UUID
    var nombre: String
    var descripcion: String
    let fechaCreacion: Date
    var profesorID: UUID
    var profesor: String
    var alumnosIDs: [UUID]
    var numeroAlumnos: Int {
        Set(alumnosIDs).count
    }
    var tieneAlumnos: Bool {
        !alumnosIDs.isEmpty
    }
    init(
        id: UUID = UUID(),
        nombre: String,
        profesorID: UUID,
        profesor: String,
        alumnosIDs: [UUID] = [],
        descripcion: String = "",
        fechaCreacion: Date = Date()
    ) {
        self.id = id
        self.nombre = nombre
        self.profesorID = profesorID
        self.profesor = profesor
        self.descripcion = descripcion
        self.fechaCreacion = fechaCreacion
        var alumnosUnicos = Set<UUID>()
        self.alumnosIDs = alumnosIDs.filter {
            alumnosUnicos.insert($0).inserted
        }
    }
    func perteneceAlProfesor(_ profesorID: UUID) -> Bool {
        self.profesorID == profesorID
    }
    func contieneAlumno(_ alumnoID: UUID) -> Bool {
        alumnosIDs.contains(alumnoID)
    }
    @discardableResult
    mutating func añadirAlumno(_ alumnoID: UUID) -> Bool {
        guard !contieneAlumno(alumnoID) else {
            return false
        }
        alumnosIDs.append(alumnoID)
        return true
    }
    @discardableResult
    mutating func eliminarAlumno(_ alumnoID: UUID) -> Bool {
        guard contieneAlumno(alumnoID) else {
            return false
        }
        alumnosIDs.removeAll { $0 == alumnoID }
        return true
    }
}
