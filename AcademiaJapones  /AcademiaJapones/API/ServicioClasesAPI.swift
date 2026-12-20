import Foundation
@MainActor
enum ServicioClasesAPI {
    static func listar(
        token: String
    ) async throws -> [Clase] {
        let respuesta: [RespuestaClaseAPI] =
            try await ClienteAPI.compartido.obtener(
                "/clases",
                token: token
            )
        return respuesta.map { convertir($0) }
    }
    static func consultar(
        id: UUID,
        token: String
    ) async throws -> Clase {
        let respuesta: RespuestaClaseAPI =
            try await ClienteAPI.compartido.obtener(
                rutaClase(id),
                token: token
            )
        guard respuesta.id == id else {
            throw ErrorAPI.respuestaInvalida
        }
        return convertir(respuesta)
    }
    static func crear(
        datos: PeticionCrearClaseAPI,
        token: String
    ) async throws -> Clase {
        let respuesta: RespuestaClaseAPI =
            try await ClienteAPI.compartido.enviar(
                "/clases",
                cuerpo: datos,
                token: token
            )
        return convertir(respuesta)
    }
    static func actualizar(
        id: UUID,
        datos: PeticionActualizarClaseAPI,
        token: String
    ) async throws -> Clase {
        let respuesta: RespuestaClaseAPI =
            try await ClienteAPI.compartido.enviar(
                rutaClase(id),
                metodo: .put,
                cuerpo: datos,
                token: token
            )
        guard respuesta.id == id else {
            throw ErrorAPI.respuestaInvalida
        }
        return convertir(respuesta)
    }
    static func eliminar(
        id: UUID,
        token: String
    ) async throws {
        try await ClienteAPI.compartido.eliminar(
            rutaClase(id),
            token: token
        )
    }
    static func listarAlumnos(
        claseID: UUID,
        token: String
    ) async throws -> [RespuestaAlumnoMatriculadoAPI] {
        try await ClienteAPI.compartido.obtener(
            "\(rutaClase(claseID))/alumnos",
            token: token
        )
    }
    static func matricularAlumno(
        claseID: UUID,
        alumnoID: UUID,
        token: String
    ) async throws -> RespuestaMatriculaAPI {
        let datos = PeticionMatricularAlumnoAPI(
            alumnoID: alumnoID
        )
        let respuesta: RespuestaMatriculaAPI =
            try await ClienteAPI.compartido.enviar(
                "\(rutaClase(claseID))/matriculas",
                cuerpo: datos,
                token: token
            )
        guard respuesta.claseID == claseID,
              respuesta.alumnoID == alumnoID else {
            throw ErrorAPI.respuestaInvalida
        }
        return respuesta
    }
    static func darDeBajaAlumno(
        claseID: UUID,
        alumnoID: UUID,
        token: String
    ) async throws {
        try await ClienteAPI.compartido.eliminar(
            "\(rutaClase(claseID))/matriculas/\(alumnoID.uuidString.lowercased())",
            token: token
        )
    }
    private static func rutaClase(
        _ id: UUID
    ) -> String {
        "/clases/\(id.uuidString.lowercased())"
    }
    static func convertir(
        _ respuesta: RespuestaClaseAPI
    ) -> Clase {
        Clase(
            id: respuesta.id,
            nombre: respuesta.nombre,
            profesorID: respuesta.profesorID,
            profesor: respuesta.profesor,
            alumnosIDs: respuesta.alumnosIDs,
            descripcion: respuesta.descripcion,
            fechaCreacion: respuesta.fechaCreacion
        )
    }
}
