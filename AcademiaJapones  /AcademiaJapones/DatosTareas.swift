import Foundation
import Combine
final class DatosTareas: ObservableObject {
    static let alumnoEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174000")!
    static let profesorEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174001")!
    static let segundoProfesorEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174002")!
    static let segundoAlumnoEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174003")!
    static let tercerAlumnoEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174004")!
    static let cuartoAlumnoEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174005")!
    static let administradorEjemploID = UUID(uuidString: "123e4567-e89b-12d3-a456-426614174006")!
    @Published private(set) var clases: [Clase] = []
    @Published private(set) var tareas: [Tarea] = []
    @Published private(set) var entregas: [EntregaTarea] = []
    @Published private var datosUsuarios: DatosUsuarios
    var alumnosRegistrados: [UUID: String] {
        datosUsuarios.alumnosRegistrados
    }
    var profesoresRegistrados: [UUID: String] {
        datosUsuarios.profesoresRegistrados
    }
    init(cargarEjemplos: Bool = true) {
        datosUsuarios = DatosUsuarios(cargarEjemplos: cargarEjemplos)
        if cargarEjemplos {
            cargarDatosEjemplo()
        }
    }
    func todosLosUsuarios(sesion: SesionUsuario) -> [Usuario] {
        datosUsuarios.todosLosUsuarios(sesion: sesion)
    }
    func obtenerUsuario(
        usuarioID: UUID,
        sesion: SesionUsuario
    ) -> Usuario? {
        datosUsuarios.obtenerUsuario(
            usuarioID: usuarioID,
            sesion: sesion
        )
    }
    func existeUsuario(usuarioID: UUID) -> Bool {
        datosUsuarios.existeUsuario(usuarioID: usuarioID)
    }
    func existeNombreUsuario(
        _ nombreUsuario: String,
        excluirUsuarioID: UUID? = nil
    ) -> Bool {
        datosUsuarios.existeNombreUsuario(
            nombreUsuario,
            excluirUsuarioID: excluirUsuarioID
        )
    }
    func existeCorreo(
        _ correo: String,
        excluirUsuarioID: UUID? = nil
    ) -> Bool {
        datosUsuarios.existeCorreo(
            correo,
            excluirUsuarioID: excluirUsuarioID
        )
    }
    func correoValido(_ correo: String) -> Bool {
        datosUsuarios.correoValido(correo)
    }
    func nombreUsuarioValido(_ nombreUsuario: String) -> Bool {
        datosUsuarios.nombreUsuarioValido(nombreUsuario)
    }
    @discardableResult
    func registrarAlumno(usuario: Usuario) -> Bool {
        datosUsuarios.registrarAlumno(usuario)
    }
    @discardableResult
    func registrarProfesor(
        usuario: Usuario,
        sesion: SesionUsuario
    ) -> Bool {
        datosUsuarios.registrarProfesor(
            usuario,
            sesion: sesion
        )
    }
    @discardableResult
    func actualizarDatosPersonales(
        _ usuario: Usuario,
        sesion: SesionUsuario
    ) -> Bool {
        guard datosUsuarios.actualizarDatosPersonales(
            usuario,
            sesion: sesion
        ),
        let usuarioActualizado = datosUsuarios.obtenerUsuario(
            usuarioID: usuario.id,
            sesion: sesion
        ) else {
            return false
        }
        if usuarioActualizado.esProfesor {
            sincronizarNombreProfesor(
                profesorID: usuarioActualizado.id,
                nombre: usuarioActualizado.nombreCompleto
            )
        }
        if sesion.esUsuarioActual(usuarioActualizado.id) {
            sesion.actualizarUsuario(usuarioActualizado)
        }
        return true
    }
    private func sincronizarNombreProfesor(
        profesorID: UUID,
        nombre: String
    ) {
        clases = clases.map { clase in
            guard clase.profesorID == profesorID else {
                return clase
            }
            var claseActualizada = clase
            claseActualizada.profesor = nombre
            return claseActualizada
        }
    }
    func obtenerClase(claseID: UUID) -> Clase? {
        clases.first { $0.id == claseID }
    }
    func todasLasClases(sesion: SesionUsuario) -> [Clase] {
        guard sesion.puedeGestionarClases else {
            return []
        }
        return clases.sorted {
            $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
        }
    }
    func alumnosParaRanking(
        claseID: UUID,
        sesion: SesionUsuario
    ) -> [UUID: String] {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID,
              alumnosRegistrados[alumnoID] != nil,
              let clase = obtenerClase(claseID: claseID),
              clase.contieneAlumno(alumnoID) else {
            return [:]
        }
        return alumnosRegistrados.filter {
            clase.contieneAlumno($0.key)
        }
    }
    func clasesParaRanking(
        sesion: SesionUsuario
    ) -> [Clase] {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID,
              alumnosRegistrados[alumnoID] != nil else {
            return []
        }
        return clasesDelAlumno(alumnoID: alumnoID)
    }
    func clasesDelProfesor(profesorID: UUID) -> [Clase] {
        clases
            .filter { $0.perteneceAlProfesor(profesorID) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    func clasesDelAlumno(alumnoID: UUID) -> [Clase] {
        clases
            .filter { $0.contieneAlumno(alumnoID) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    func existeClase(
        nombre: String,
        profesorID: UUID,
        excluirClaseID: UUID? = nil
    ) -> Bool {
        let nombreLimpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        return clases.contains { clase in
            clase.profesorID == profesorID &&
            clase.id != excluirClaseID &&
            clase.nombre.localizedCaseInsensitiveCompare(nombreLimpio) == .orderedSame
        }
    }
    @discardableResult
    func crearClase(
        nombre: String,
        descripcion: String,
        profesorID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarClases,
              let profesor = profesoresRegistrados[profesorID] else {
            return false
        }
        let nombreLimpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        let descripcionLimpia = descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombreLimpio.isEmpty,
              !existeClase(
                nombre: nombreLimpio,
                profesorID: profesorID
              ) else {
            return false
        }
        let nuevaClase = Clase(
            nombre: nombreLimpio,
            profesorID: profesorID,
            profesor: profesor,
            descripcion: descripcionLimpia
        )
        clases.append(nuevaClase)
        return true
    }
    @discardableResult
    func actualizarClase(
        claseID: UUID,
        profesorID: UUID,
        nombre: String,
        descripcion: String,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarClases,
              let profesor = profesoresRegistrados[profesorID],
              let indice = clases.firstIndex(where: {
                  $0.id == claseID
              }) else {
            return false
        }
        let nombreLimpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        let descripcionLimpia = descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombreLimpio.isEmpty,
              !existeClase(
                nombre: nombreLimpio,
                profesorID: profesorID,
                excluirClaseID: claseID
              ) else {
            return false
        }
        var claseActualizada = clases[indice]
        claseActualizada.nombre = nombreLimpio
        claseActualizada.descripcion = descripcionLimpia
        claseActualizada.profesorID = profesorID
        claseActualizada.profesor = profesor
        clases[indice] = claseActualizada
        return true
    }
    func puedeEliminarClase(
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarClases,
              let clase = obtenerClase(claseID: claseID),
              clase.alumnosIDs.isEmpty,
              !tareas.contains(where: {
                  $0.claseID == claseID
              }) else {
            return false
        }
        return true
    }
    @discardableResult
    func eliminarClase(
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard puedeEliminarClase(
            claseID: claseID,
            sesion: sesion
        ),
        let indice = clases.firstIndex(where: {
            $0.id == claseID
        }) else {
            return false
        }
        clases.remove(at: indice)
        return true
    }
    func obtenerTarea(tareaID: UUID) -> Tarea? {
        tareas.first { $0.id == tareaID }
    }
    func tareasDeClase(claseID: UUID) -> [Tarea] {
        tareas
            .filter { $0.claseID == claseID }
            .sorted { $0.fechaEntrega < $1.fechaEntrega }
    }
    func obtenerEntrega(entregaID: UUID) -> EntregaTarea? {
        entregas.first { $0.id == entregaID }
    }
    func entregasDeTarea(tareaID: UUID) -> [EntregaTarea] {
        entregas
            .filter { $0.tareaID == tareaID }
            .sorted { $0.fechaEntrega < $1.fechaEntrega }
    }
    func puedeGestionarTareasDeClase(
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarTareas,
              let profesorID = sesion.usuarioID,
              let clase = obtenerClase(claseID: claseID) else {
            return false
        }
        return clase.perteneceAlProfesor(profesorID)
    }
    func puedeGestionarTarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard let tarea = obtenerTarea(tareaID: tareaID) else {
            return false
        }
        return puedeGestionarTareasDeClase(
            claseID: tarea.claseID,
            sesion: sesion
        )
    }
    func puedeCalificarTarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeCalificarEntregas,
              let profesorID = sesion.usuarioID,
              let tarea = obtenerTarea(tareaID: tareaID),
              let clase = obtenerClase(claseID: tarea.claseID) else {
            return false
        }
        return clase.perteneceAlProfesor(profesorID)
    }
    func puedeCalificarEntrega(
        entregaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard let entrega = obtenerEntrega(entregaID: entregaID),
              let tarea = obtenerTarea(tareaID: entrega.tareaID),
              let clase = obtenerClase(claseID: tarea.claseID),
              clase.contieneAlumno(entrega.alumnoID) else {
            return false
        }
        return puedeCalificarTarea(
            tareaID: tarea.id,
            sesion: sesion
        )
    }
    func puedeAccederAClase(
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard let usuario = sesion.usuarioActual,
              let clase = obtenerClase(claseID: claseID) else {
            return false
        }
        switch usuario.rol {
        case .administrador:
            return true
        case .profesor:
            return clase.perteneceAlProfesor(usuario.id)
        case .alumno:
            return clase.contieneAlumno(usuario.id)
        }
    }
    func puedeAccederATarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard let tarea = obtenerTarea(tareaID: tareaID),
              sesion.esAlumno || sesion.esProfesor else {
            return false
        }
        return puedeAccederAClase(
            claseID: tarea.claseID,
            sesion: sesion
        )
    }
    private func documentoValido(
        nombreArchivo: String?,
        contenidoArchivo: Data?
    ) -> Bool {
        switch (nombreArchivo, contenidoArchivo) {
        case (nil, nil):
            return true
        case let (nombre?, contenido?):
            let nombreLimpio = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
            return !nombreLimpio.isEmpty &&
                nombreLimpio != "." &&
                nombreLimpio != ".." &&
                !nombreLimpio.contains("/") &&
                !nombreLimpio.contains("\\") &&
                !contenido.isEmpty
        default:
            return false
        }
    }
    @discardableResult
    func crearTarea(
        claseID: UUID,
        titulo: String,
        descripcion: String,
        fechaEntrega: Date,
        nombreArchivo: String? = nil,
        contenidoArchivo: Data? = nil,
        sesion: SesionUsuario
    ) -> Bool {
        let fechaActual = Date()
        let tituloLimpio = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        let descripcionLimpia = descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard puedeGestionarTareasDeClase(
            claseID: claseID,
            sesion: sesion
        ),
        !tituloLimpio.isEmpty,
        !descripcionLimpia.isEmpty,
        fechaEntrega > fechaActual,
        documentoValido(
            nombreArchivo: nombreArchivo,
            contenidoArchivo: contenidoArchivo
        ) else {
            return false
        }
        let nuevaTarea = Tarea(
            claseID: claseID,
            titulo: tituloLimpio,
            descripcion: descripcionLimpia,
            fechaPublicacion: fechaActual,
            fechaEntrega: fechaEntrega,
            nombreArchivo: nombreArchivo,
            contenidoArchivo: contenidoArchivo
        )
        tareas.append(nuevaTarea)
        return true
    }
    @discardableResult
    func actualizarTarea(
        tareaID: UUID,
        titulo: String,
        descripcion: String,
        fechaEntrega: Date,
        nombreArchivo: String?,
        contenidoArchivo: Data?,
        sesion: SesionUsuario,
        tareaOriginal: Tarea? = nil
    ) -> Bool {
        guard puedeGestionarTarea(
            tareaID: tareaID,
            sesion: sesion
        ),
        let indice = tareas.firstIndex(where: {
            $0.id == tareaID
        }) else {
            return false
        }
        let tareaActual = tareas[indice]
        if let tareaOriginal,
           tareaOriginal != tareaActual {
            return false
        }
        let tituloLimpio = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        let descripcionLimpia = descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tituloLimpio.isEmpty,
              !descripcionLimpia.isEmpty,
              fechaEntrega == tareaActual.fechaEntrega || fechaEntrega > Date(),
              documentoValido(
                nombreArchivo: nombreArchivo,
                contenidoArchivo: contenidoArchivo
              ) else {
            return false
        }
        var tareaActualizada = tareaActual
        tareaActualizada.titulo = tituloLimpio
        tareaActualizada.descripcion = descripcionLimpia
        tareaActualizada.fechaEntrega = fechaEntrega
        tareaActualizada.nombreArchivo = nombreArchivo
        tareaActualizada.contenidoArchivo = contenidoArchivo
        tareas[indice] = tareaActualizada
        return true
    }
    func puedeEliminarTarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        puedeGestionarTarea(
            tareaID: tareaID,
            sesion: sesion
        )
    }
    @discardableResult
    func eliminarTarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard puedeEliminarTarea(
            tareaID: tareaID,
            sesion: sesion
        ),
        let indice = tareas.firstIndex(where: {
            $0.id == tareaID
        }) else {
            return false
        }
        entregas.removeAll {
            $0.tareaID == tareaID
        }
        tareas.remove(at: indice)
        return true
    }
    func entregaDelAlumno(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> EntregaTarea? {
        guard sesion.esAlumno,
              let alumnoID = sesion.usuarioID,
              puedeAccederATarea(
                tareaID: tareaID,
                sesion: sesion
              ) else {
            return nil
        }
        return entregas.first {
            $0.tareaID == tareaID &&
            $0.alumnoID == alumnoID
        }
    }
    func puedeEntregarTarea(
        tareaID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeEntregarTareas,
              let alumnoID = sesion.usuarioID,
              let tarea = obtenerTarea(tareaID: tareaID),
              let clase = obtenerClase(claseID: tarea.claseID),
              clase.contieneAlumno(alumnoID),
              !tarea.plazoVencido else {
            return false
        }
        return !entregas.contains {
            $0.tareaID == tareaID &&
            $0.alumnoID == alumnoID
        }
    }
    @discardableResult
    func entregarTarea(
        tareaID: UUID,
        nombreArchivo: String,
        contenidoArchivo: Data,
        sesion: SesionUsuario
    ) -> Bool {
        guard puedeEntregarTarea(
            tareaID: tareaID,
            sesion: sesion
        ),
        let alumnoID = sesion.usuarioID,
        let tarea = obtenerTarea(tareaID: tareaID),
        documentoValido(
            nombreArchivo: nombreArchivo,
            contenidoArchivo: contenidoArchivo
        ) else {
            return false
        }
        let fechaActual = Date()
        guard fechaActual < tarea.fechaEntrega else {
            return false
        }
        let nuevaEntrega = EntregaTarea(
            tareaID: tareaID,
            alumnoID: alumnoID,
            fechaEntrega: fechaActual,
            nombreArchivo: nombreArchivo,
            contenidoArchivo: contenidoArchivo
        )
        entregas.append(nuevaEntrega)
        return true
    }
    @discardableResult
    func calificarEntrega(
        entregaID: UUID,
        nota: Double,
        comentario: String,
        sesion: SesionUsuario,
        entregaOriginal: EntregaTarea? = nil
    ) -> Bool {
        guard puedeCalificarEntrega(
            entregaID: entregaID,
            sesion: sesion
        ),
        let indice = entregas.firstIndex(where: {
            $0.id == entregaID
        }),
        nota.isFinite,
        (0...10).contains(nota) else {
            return false
        }
        var entregaActualizada = entregas[indice]
        if let entregaOriginal,
           entregaOriginal != entregaActualizada {
            return false
        }
        let notaRedondeada = (nota * 10).rounded() / 10
        guard entregaActualizada.calificar(
            nota: notaRedondeada,
            comentario: comentario
        ) else {
            return false
        }
        entregas[indice] = entregaActualizada
        return true
    }
    @discardableResult
    func registrarAlumno(
        alumnoID: UUID,
        nombre: String
    ) -> Bool {
        guard let usuario = crearUsuarioCompatibilidad(
            id: alumnoID,
            nombreCompleto: nombre,
            rol: .alumno
        ) else {
            return false
        }
        return registrarAlumno(usuario: usuario)
    }
    @discardableResult
    func registrarProfesor(
        profesorID: UUID,
        nombre: String,
        sesion: SesionUsuario
    ) -> Bool {
        guard let usuario = crearUsuarioCompatibilidad(
            id: profesorID,
            nombreCompleto: nombre,
            rol: .profesor
        ) else {
            return false
        }
        return registrarProfesor(
            usuario: usuario,
            sesion: sesion
        )
    }
    private func crearUsuarioCompatibilidad(
        id: UUID,
        nombreCompleto: String,
        rol: RolUsuario
    ) -> Usuario? {
        let nombreLimpio = nombreCompleto.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let partes = nombreLimpio.split(
            maxSplits: 1,
            whereSeparator: { $0.isWhitespace }
        )
        guard partes.count == 2 else {
            return nil
        }
        let identificador = id.uuidString.lowercased()
        return Usuario(
            id: id,
            nombre: String(partes[0]),
            apellidos: String(partes[1]),
            nombreUsuario: "demo-\(identificador)",
            correo: "demo-\(identificador)@example.invalid",
            rol: rol,
            nivelJapones: "",
            cursosMatriculados: 0,
            tareasCompletadas: 0,
            puntos: 0,
            posicionRanking: 0,
            diasConsecutivos: 0,
            kanjisAprendidos: 0
        )
    }
    func nombreAlumno(alumnoID: UUID) -> String? {
        alumnosRegistrados[alumnoID]
    }
    func todosLosAlumnos(
        sesion: SesionUsuario
    ) -> [(id: UUID, nombre: String)] {
        guard sesion.puedeGestionarUsuarios else {
            return []
        }
        return alumnosRegistrados
            .map { (id: $0.key, nombre: $0.value) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    func nombreProfesor(profesorID: UUID) -> String? {
        profesoresRegistrados[profesorID]
    }
    func todosLosProfesores(
        sesion: SesionUsuario
    ) -> [(id: UUID, nombre: String)] {
        guard sesion.puedeGestionarUsuarios else {
            return []
        }
        return profesoresRegistrados
            .map { (id: $0.key, nombre: $0.value) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    func alumnosMatriculados(
        claseID: UUID
    ) -> [(id: UUID, nombre: String)] {
        guard let clase = obtenerClase(claseID: claseID) else {
            return []
        }
        return alumnosRegistrados
            .filter { clase.contieneAlumno($0.key) }
            .map { (id: $0.key, nombre: $0.value) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    func alumnosDisponibles(
        claseID: UUID
    ) -> [(id: UUID, nombre: String)] {
        guard let clase = obtenerClase(claseID: claseID) else {
            return []
        }
        return alumnosRegistrados
            .filter { !clase.contieneAlumno($0.key) }
            .map { (id: $0.key, nombre: $0.value) }
            .sorted {
                $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending
            }
    }
    @discardableResult
    func matricularAlumno(
        alumnoID: UUID,
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarMatriculas,
              alumnosRegistrados[alumnoID] != nil,
              let indice = clases.firstIndex(where: {
                  $0.id == claseID
              }) else {
            return false
        }
        var claseActualizada = clases[indice]
        guard claseActualizada.añadirAlumno(alumnoID) else {
            return false
        }
        clases[indice] = claseActualizada
        return true
    }
    @discardableResult
    func darDeBajaAlumno(
        alumnoID: UUID,
        claseID: UUID,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesion.puedeGestionarMatriculas,
              let indice = clases.firstIndex(where: {
                  $0.id == claseID
              }) else {
            return false
        }
        var claseActualizada = clases[indice]
        guard claseActualizada.eliminarAlumno(alumnoID) else {
            return false
        }
        clases[indice] = claseActualizada
        return true
    }
    private func cargarDatosEjemplo() {
        let alumnoID = Self.alumnoEjemploID
        let profesorID = Self.profesorEjemploID
        let segundoProfesorID = Self.segundoProfesorEjemploID
        guard let nombreProfesor = profesoresRegistrados[profesorID],
              let nombreSegundoProfesor = profesoresRegistrados[segundoProfesorID] else {
            return
        }
        let claseN4 = Clase(
            nombre: "Japonés N4",
            profesorID: profesorID,
            profesor: nombreProfesor,
            alumnosIDs: [
                alumnoID,
                Self.segundoAlumnoEjemploID,
                Self.tercerAlumnoEjemploID
            ],
            descripcion: "Curso de japonés de nivel N4 orientado al aprendizaje de vocabulario, gramática, kanji y comprensión lectora."
        )
        let claseN3 = Clase(
            nombre: "Preparación JLPT N3",
            profesorID: segundoProfesorID,
            profesor: nombreSegundoProfesor,
            alumnosIDs: [
                alumnoID,
                Self.segundoAlumnoEjemploID,
                Self.cuartoAlumnoEjemploID
            ],
            descripcion: "Preparación para el examen oficial de japonés JLPT N3."
        )
        let claseN5 = Clase(
            nombre: "Japonés N5",
            profesorID: profesorID,
            profesor: nombreProfesor,
            descripcion: "Curso de iniciación al japonés, hiragana, katakana y gramática básica."
        )
        clases = [
            claseN4,
            claseN3,
            claseN5
        ]
        let calendario = Calendar.current
        let fechaActual = Date()
        tareas = [
            Tarea(
                claseID: claseN4.id,
                titulo: "Ejercicios de kanji",
                descripcion: "Completar los ejercicios de kanji de la unidad 5.",
                fechaEntrega: calendario.date(
                    byAdding: .day,
                    value: 4,
                    to: fechaActual
                ) ?? fechaActual
            ),
            Tarea(
                claseID: claseN4.id,
                titulo: "Redacción: 私の週末",
                descripcion: "Escribir una redacción sobre las actividades realizadas durante el fin de semana.",
                fechaEntrega: calendario.date(
                    byAdding: .day,
                    value: 7,
                    to: fechaActual
                ) ?? fechaActual
            ),
            Tarea(
                claseID: claseN3.id,
                titulo: "Gramática JLPT N3",
                descripcion: "Resolver los ejercicios de gramática de la unidad 8.",
                fechaEntrega: calendario.date(
                    byAdding: .day,
                    value: 10,
                    to: fechaActual
                ) ?? fechaActual
            ),
            Tarea(
                claseID: claseN5.id,
                titulo: "Práctica de hiragana",
                descripcion: "Completar los ejercicios de hiragana.",
                fechaEntrega: calendario.date(
                    byAdding: .day,
                    value: 5,
                    to: fechaActual
                ) ?? fechaActual
            )
        ]
        entregas = []
    }
}
