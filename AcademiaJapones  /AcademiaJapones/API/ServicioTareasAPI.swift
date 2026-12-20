import Foundation

struct EntregaConsultaAlumnoAPI: Decodable {
    let id: UUID
    let tareaID: UUID
    let alumnoID: UUID
    let fechaEntrega: Date
    let nombreArchivo: String
    let calificacion: Double?
    let comentarioProfesor: String?
    let fechaCalificacion: Date?

    func convertir(contenido: Data) -> EntregaTarea {
        EntregaTarea(id: id, tareaID: tareaID, alumnoID: alumnoID,
                     fechaEntrega: fechaEntrega, nombreArchivo: nombreArchivo,
                     contenidoArchivo: contenido, calificacion: calificacion,
                     comentarioProfesor: comentarioProfesor, fechaCalificacion: fechaCalificacion)
    }
}

struct TareaConsultaAlumnoAPI: Decodable {
    var tarea: Tarea
    let entrega: EntregaConsultaAlumnoAPI?
    private enum CodingKeys: String, CodingKey { case estado, entrega }

    init(from decoder: Decoder) throws {
        tarea = try Tarea(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let estado = try c.decode(EstadoTarea.self, forKey: .estado)
        entrega = try c.decodeIfPresent(EntregaConsultaAlumnoAPI.self, forKey: .entrega)
        guard (estado == .terminada) == (entrega != nil),
              entrega.map({ $0.tareaID == tarea.id }) ?? true else {
            throw ErrorAPI.respuestaInvalida
        }
    }

    // El plazo puede vencer mientras la pantalla está abierta.
    var estadoActual: EstadoTarea {
        if entrega != nil { return .terminada }
        return tarea.plazoVencido ? .vencida : .pendiente
    }
}

struct EntregaProfesorAPI: Decodable {
    let entrega: EntregaConsultaAlumnoAPI
    let nombreAlumno: String
    private enum CodingKeys: String, CodingKey { case nombreAlumno }

    init(from decoder: Decoder) throws {
        entrega = try EntregaConsultaAlumnoAPI(from: decoder)
        nombreAlumno = try decoder.container(keyedBy: CodingKeys.self)
            .decode(String.self, forKey: .nombreAlumno)
    }
}

struct EstadisticasAcademicasAPI: Decodable {
    let cursosMatriculados: Int
    let tareasTotales: Int
    let tareasCompletadas: Int
    let tareasPendientes: Int
    let tareasVencidas: Int
    let tareasCalificadas: Int
    let notaMedia: Double?
}

struct EstadisticasTareaClaseAPI: Decodable {
    let tareaID: UUID
    let entregas: Int
    let calificadas: Int
    let entregasMatriculados: Int
}

struct EstadisticasClaseAPI: Decodable {
    let claseID: UUID
    let tareas: [EstadisticasTareaClaseAPI]
    var numeroEntregas: Int { tareas.reduce(0) { $0 + $1.entregas } }
    var numeroCalificadas: Int { tareas.reduce(0) { $0 + $1.calificadas } }
}

@MainActor
enum ServicioTareasAPI {
    static func estadisticasAlumno(alumnoID: UUID? = nil, token: String) async throws -> EstadisticasAcademicasAPI {
        let ruta = alumnoID.map { "/estadisticas/academicas/alumnos/\($0.uuidString.lowercased())" }
            ?? "/estadisticas/academicas"
        let datos: EstadisticasAcademicasAPI = try await ClienteAPI.compartido.obtener(
            ruta, token: token)
        guard [datos.cursosMatriculados, datos.tareasTotales, datos.tareasCompletadas,
               datos.tareasPendientes, datos.tareasVencidas, datos.tareasCalificadas].allSatisfy({ $0 >= 0 }),
              datos.tareasCompletadas <= datos.tareasTotales,
              datos.tareasCalificadas <= datos.tareasCompletadas,
              datos.tareasPendientes == datos.tareasTotales - datos.tareasCompletadas - datos.tareasVencidas,
              datos.notaMedia.map({ (0...10).contains($0) }) ?? (datos.tareasCalificadas == 0),
              (datos.notaMedia != nil) == (datos.tareasCalificadas > 0) else {
            throw ErrorAPI.respuestaInvalida
        }
        return datos
    }

    static func estadisticasClase(claseID: UUID, token: String) async throws -> EstadisticasClaseAPI {
        let datos: EstadisticasClaseAPI = try await ClienteAPI.compartido.obtener(
            "/estadisticas/clases/\(claseID.uuidString.lowercased())", token: token)
        guard datos.claseID == claseID,
              Set(datos.tareas.map(\.tareaID)).count == datos.tareas.count,
              datos.tareas.allSatisfy({ $0.entregas >= 0 && $0.calificadas >= 0 &&
                  $0.calificadas <= $0.entregas && $0.entregasMatriculados >= 0 &&
                  $0.entregasMatriculados <= $0.entregas }) else {
            throw ErrorAPI.respuestaInvalida
        }
        return datos
    }

    static func listar(token: String) async throws -> [Tarea] {
        try await ClienteAPI.compartido.obtener("/tareas", token: token)
    }

    private struct DatosCreacion: Encodable {
        let titulo: String
        let descripcion: String
        let fechaEntrega: Date
    }

    static func crear(
        claseID: UUID, titulo: String, descripcion: String,
        fechaEntrega: Date, token: String
    ) async throws -> Tarea {
        let tarea: Tarea = try await ClienteAPI.compartido.enviar(
            "/clases/\(claseID.uuidString.lowercased())/tareas",
            cuerpo: DatosCreacion(titulo: titulo, descripcion: descripcion, fechaEntrega: fechaEntrega),
            token: token
        )
        guard tarea.claseID == claseID else { throw ErrorAPI.respuestaInvalida }
        return tarea
    }

    static func subirArchivo(
        tareaID: UUID, nombre: String, contenido: Data, token: String
    ) async throws -> Tarea {
        let tarea: Tarea = try await ClienteAPI.compartido.enviarArchivo(
            "/tareas/\(tareaID.uuidString.lowercased())/archivo",
            nombre: nombre, contenido: contenido, token: token
        )
        guard tarea.id == tareaID else { throw ErrorAPI.respuestaInvalida }
        return tarea
    }
    static func quitarArchivoSiExiste(tareaID: UUID, token: String) async throws {
        let ruta = "/tareas/\(tareaID.uuidString.lowercased())"
        let tarea: Tarea = try await ClienteAPI.compartido.obtener(ruta, token: token)
        guard tarea.id == tareaID else { throw ErrorAPI.respuestaInvalida }
        if tarea.nombreArchivo != nil {
            try await ClienteAPI.compartido.eliminar("\(ruta)/archivo", token: token)
        }
    }
    static func listar(claseID: UUID, token: String) async throws -> [Tarea] {
        let tareas: [Tarea] = try await ClienteAPI.compartido.obtener(
            "/clases/\(claseID.uuidString.lowercased())/tareas", token: token)
        guard tareas.allSatisfy({ $0.claseID == claseID }) else { throw ErrorAPI.respuestaInvalida }
        return tareas
    }

    private static func ruta(_ id: UUID) -> String {
        "/tareas/\(id.uuidString.lowercased())"
    }

    static func consultar(id: UUID, token: String, incluirArchivo: Bool = false) async throws -> Tarea {
        var tarea: Tarea = try await ClienteAPI.compartido.obtener(ruta(id), token: token)
        guard tarea.id == id else { throw ErrorAPI.respuestaInvalida }
        if incluirArchivo, tarea.nombreArchivo != nil {
            tarea.contenidoArchivo = try await ClienteAPI.compartido.obtenerArchivo("\(ruta(id))/archivo", token: token)
        }
        return tarea
    }

    static func actualizar(id: UUID, titulo: String, descripcion: String,
                           fechaEntrega: Date, token: String) async throws -> Tarea {
        let tarea: Tarea = try await ClienteAPI.compartido.enviar(
            ruta(id), metodo: .put,
            cuerpo: DatosCreacion(titulo: titulo, descripcion: descripcion, fechaEntrega: fechaEntrega), token: token)
        guard tarea.id == id else { throw ErrorAPI.respuestaInvalida }
        return tarea
    }

    static func eliminar(id: UUID, token: String) async throws {
        try await ClienteAPI.compartido.eliminar(ruta(id), token: token)
    }
    static func listarAlumno(token: String, alumnoID: UUID, claseID: UUID? = nil) async throws -> [TareaConsultaAlumnoAPI] {
        let ruta = claseID.map { "/clases/\($0.uuidString.lowercased())/tareas" } ?? "/tareas"
        let respuestas: [TareaConsultaAlumnoAPI] = try await ClienteAPI.compartido.obtener(ruta, token: token)
        guard respuestas.allSatisfy({ respuesta in
            (claseID == nil || respuesta.tarea.claseID == claseID) &&
            (respuesta.entrega == nil || respuesta.entrega?.alumnoID == alumnoID)
        }), Set(respuestas.map { $0.tarea.id }).count == respuestas.count else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuestas
    }

    static func consultarAlumno(id: UUID, alumnoID: UUID, token: String) async throws -> TareaConsultaAlumnoAPI {
        var respuesta: TareaConsultaAlumnoAPI = try await ClienteAPI.compartido.obtener(ruta(id), token: token)
        guard respuesta.tarea.id == id,
              respuesta.entrega == nil || respuesta.entrega?.alumnoID == alumnoID else {
            throw ErrorAPI.respuestaInvalida
        }
        if respuesta.tarea.nombreArchivo != nil {
            respuesta.tarea.contenidoArchivo = try await ClienteAPI.compartido.obtenerArchivo("\(ruta(id))/archivo", token: token)
        }
        return respuesta
    }

    static func descargarEntrega(_ entrega: EntregaConsultaAlumnoAPI, token: String) async throws -> EntregaTarea {
        let contenido = try await ClienteAPI.compartido.obtenerArchivo("/entregas/\(entrega.id.uuidString.lowercased())/archivo", token: token)
        return entrega.convertir(contenido: contenido)
    }

    static func entregar(tareaID: UUID, alumnoID: UUID, nombre: String, contenido: Data, token: String) async throws -> EntregaTarea {
        let respuesta: EntregaConsultaAlumnoAPI = try await ClienteAPI.compartido.enviarArchivo(
            "\(ruta(tareaID))/entregas", nombre: nombre, contenido: contenido, token: token, metodo: .post)
        guard respuesta.tareaID == tareaID, respuesta.alumnoID == alumnoID else { throw ErrorAPI.respuestaInvalida }
        return respuesta.convertir(contenido: contenido)
    }
    static func listarEntregas(tareaID: UUID, token: String) async throws -> [EntregaProfesorAPI] {
        let respuestas: [EntregaProfesorAPI] = try await ClienteAPI.compartido.obtener(
            "\(ruta(tareaID))/entregas", token: token)
        guard respuestas.allSatisfy({ $0.entrega.tareaID == tareaID }),
              Set(respuestas.map { $0.entrega.id }).count == respuestas.count,
              Set(respuestas.map { $0.entrega.alumnoID }).count == respuestas.count else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuestas
    }

    private struct DatosCalificacion: Encodable {
        let calificacion: Double
        let comentarioProfesor: String
    }

    static func calificar(entrega: EntregaTarea, nota: Double, comentario: String,
                         token: String) async throws -> EntregaConsultaAlumnoAPI {
        let respuesta: EntregaConsultaAlumnoAPI = try await ClienteAPI.compartido.enviar(
            "/entregas/\(entrega.id.uuidString.lowercased())/calificacion", metodo: .put,
            cuerpo: DatosCalificacion(calificacion: nota, comentarioProfesor: comentario), token: token)
        guard respuesta.id == entrega.id, respuesta.tareaID == entrega.tareaID,
              respuesta.alumnoID == entrega.alumnoID, respuesta.calificacion == nota else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }
}
