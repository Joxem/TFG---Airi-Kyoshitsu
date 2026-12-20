import Foundation

struct DatosUsuarios: Codable {
    private var usuarios: [UUID: Usuario] = [:]
    init(cargarEjemplos: Bool = true) {
        if cargarEjemplos {
            cargarDatosEjemplo()
        }
    }
    var alumnosRegistrados: [UUID: String] {
        usuarios
            .filter { $0.value.esAlumno }
            .mapValues { $0.nombreCompleto }
    }
    var profesoresRegistrados: [UUID: String] {
        usuarios
            .filter { $0.value.esProfesor }
            .mapValues { $0.nombreCompleto }
    }
    private func sesionValida(_ sesion: SesionUsuario) -> Bool {
        guard let usuarioConectado = sesion.usuarioActual,
              let usuarioRegistrado = usuarios[usuarioConectado.id] else {
            return false
        }
        return usuarioRegistrado.rol == usuarioConectado.rol
    }
    private func puedeGestionarUsuarios(_ sesion: SesionUsuario) -> Bool {
        sesionValida(sesion) &&
        sesion.puedeGestionarUsuarios
    }
    func todosLosUsuarios(sesion: SesionUsuario) -> [Usuario] {
        guard puedeGestionarUsuarios(sesion) else {
            return []
        }
        return usuarios.values.sorted {
            let comparacion = $0.nombreCompleto.localizedStandardCompare(
                $1.nombreCompleto
            )
            if comparacion == .orderedSame {
                return $0.id.uuidString < $1.id.uuidString
            }
            return comparacion == .orderedAscending
        }
    }
    func obtenerUsuario(
        usuarioID: UUID,
        sesion: SesionUsuario
    ) -> Usuario? {
        guard sesionValida(sesion),
              sesion.puedeGestionarUsuarios ||
              sesion.esUsuarioActual(usuarioID) else {
            return nil
        }
        return usuarios[usuarioID]
    }
    func existeUsuario(usuarioID: UUID) -> Bool {
        usuarios[usuarioID] != nil
    }
    private func textoLimpio(_ texto: String) -> String {
        texto.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private func textoNormalizado(_ texto: String) -> String {
        textoLimpio(texto).lowercased()
    }
    func existeNombreUsuario(
        _ nombreUsuario: String,
        excluirUsuarioID: UUID? = nil
    ) -> Bool {
        let nombreNormalizado = textoNormalizado(nombreUsuario)
        return usuarios.values.contains { usuario in
            usuario.id != excluirUsuarioID &&
            textoNormalizado(usuario.nombreUsuario) == nombreNormalizado
        }
    }
    func existeCorreo(
        _ correo: String,
        excluirUsuarioID: UUID? = nil
    ) -> Bool {
        let correoNormalizado = textoNormalizado(correo)
        return usuarios.values.contains { usuario in
            usuario.id != excluirUsuarioID &&
            textoNormalizado(usuario.correo) == correoNormalizado
        }
    }
    func correoValido(_ correo: String) -> Bool {
        let patron = #"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return textoLimpio(correo).range(
            of: patron,
            options: .regularExpression
        ) != nil
    }
    func nombreUsuarioValido(_ nombreUsuario: String) -> Bool {
        let nombre = textoLimpio(nombreUsuario)
        return !nombre.isEmpty &&
        nombre.rangeOfCharacter(
            from: .whitespacesAndNewlines
        ) == nil
    }
    private func normalizarUsuario(_ usuario: Usuario) -> Usuario {
        var usuarioNormalizado = usuario
        usuarioNormalizado.nombre = textoLimpio(usuario.nombre)
        usuarioNormalizado.apellidos = textoLimpio(usuario.apellidos)
        usuarioNormalizado.nombreUsuario = textoLimpio(usuario.nombreUsuario)
        usuarioNormalizado.correo = textoNormalizado(usuario.correo)
        usuarioNormalizado.nivelJapones = textoLimpio(usuario.nivelJapones)
        return usuarioNormalizado
    }
    private func datosPersonalesValidos(
        _ usuario: Usuario,
        excluirUsuarioID: UUID? = nil
    ) -> Bool {
        guard !textoLimpio(usuario.nombre).isEmpty,
              !textoLimpio(usuario.apellidos).isEmpty,
              nombreUsuarioValido(usuario.nombreUsuario),
              correoValido(usuario.correo),
              !existeNombreUsuario(
                usuario.nombreUsuario,
                excluirUsuarioID: excluirUsuarioID
              ),
              !existeCorreo(
                usuario.correo,
                excluirUsuarioID: excluirUsuarioID
              ) else {
            return false
        }
        return true
    }
    private func prepararUsuarioNuevo(_ usuario: Usuario) -> Usuario {
        var nuevoUsuario = normalizarUsuario(usuario)
        nuevoUsuario.nivelJapones = ""
        nuevoUsuario.cursosMatriculados = 0
        nuevoUsuario.tareasCompletadas = 0
        nuevoUsuario.puntos = 0
        nuevoUsuario.posicionRanking = 0
        nuevoUsuario.diasConsecutivos = 0
        nuevoUsuario.kanjisAprendidos = 0
        return nuevoUsuario
    }
    private mutating func registrarUsuario(_ usuario: Usuario) -> Bool {
        let nuevoUsuario = prepararUsuarioNuevo(usuario)
        guard !existeUsuario(usuarioID: nuevoUsuario.id),
              datosPersonalesValidos(nuevoUsuario) else {
            return false
        }
        usuarios[nuevoUsuario.id] = nuevoUsuario
        return true
    }
    @discardableResult
    mutating func registrarAlumno(_ usuario: Usuario) -> Bool {
        guard usuario.esAlumno,
              usuario.id != DatosTareas.administradorEjemploID else {
            return false
        }
        return registrarUsuario(usuario)
    }
    @discardableResult
    mutating func registrarProfesor(
        _ usuario: Usuario,
        sesion: SesionUsuario
    ) -> Bool {
        guard puedeGestionarUsuarios(sesion),
              usuario.esProfesor,
              usuario.id != DatosTareas.administradorEjemploID else {
            return false
        }
        return registrarUsuario(usuario)
    }
    @discardableResult
    mutating func actualizarDatosPersonales(
        _ usuario: Usuario,
        sesion: SesionUsuario
    ) -> Bool {
        guard sesionValida(sesion),
              let usuarioOriginal = usuarios[usuario.id],
              usuarioOriginal.rol == usuario.rol else {
            return false
        }
        let esUsuarioActual = sesion.esUsuarioActual(usuario.id)
        let puedeEditarOtroUsuario =
            puedeGestionarUsuarios(sesion) &&
            !usuarioOriginal.esAdministrador
        guard esUsuarioActual || puedeEditarOtroUsuario else {
            return false
        }
        let datosNormalizados = normalizarUsuario(usuario)
        guard datosPersonalesValidos(
            datosNormalizados,
            excluirUsuarioID: usuario.id
        ) else {
            return false
        }
        var usuarioActualizado = usuarioOriginal
        usuarioActualizado.nombre = datosNormalizados.nombre
        usuarioActualizado.apellidos = datosNormalizados.apellidos
        usuarioActualizado.nombreUsuario = datosNormalizados.nombreUsuario
        usuarioActualizado.correo = datosNormalizados.correo
        usuarioActualizado.fotoPerfil = datosNormalizados.fotoPerfil
        usuarios[usuario.id] = usuarioActualizado
        return true
    }
    private mutating func cargarDatosEjemplo() {
        let usuariosEjemplo: [Usuario] = [
            Usuario.ejemplo,
            Usuario.profesorEjemplo,
            Usuario.administradorEjemplo,
            crearUsuarioEjemplo(
                id: DatosTareas.segundoProfesorEjemploID,
                nombre: "美咲",
                apellidos: "佐藤",
                nombreUsuario: "sato",
                correo: "sato@example.invalid",
                rol: .profesor,
                nivelJapones: "Nativo"
            ),
            crearUsuarioEjemplo(
                id: DatosTareas.segundoAlumnoEjemploID,
                nombre: "Hana",
                apellidos: "Suzuki",
                nombreUsuario: "hana",
                correo: "hana@example.invalid",
                rol: .alumno,
                nivelJapones: "N4"
            ),
            crearUsuarioEjemplo(
                id: DatosTareas.tercerAlumnoEjemploID,
                nombre: "Daniel",
                apellidos: "García",
                nombreUsuario: "daniel",
                correo: "daniel@example.invalid",
                rol: .alumno,
                nivelJapones: "N4"
            ),
            crearUsuarioEjemplo(
                id: DatosTareas.cuartoAlumnoEjemploID,
                nombre: "Sofía",
                apellidos: "Martínez",
                nombreUsuario: "sofia",
                correo: "sofia@example.invalid",
                rol: .alumno,
                nivelJapones: "N3"
            )
        ]
        for usuario in usuariosEjemplo {
            usuarios[usuario.id] = usuario
        }
    }
    private func crearUsuarioEjemplo(
        id: UUID,
        nombre: String,
        apellidos: String,
        nombreUsuario: String,
        correo: String,
        rol: RolUsuario,
        nivelJapones: String
    ) -> Usuario {
        Usuario(
            id: id,
            nombre: nombre,
            apellidos: apellidos,
            nombreUsuario: nombreUsuario,
            correo: correo,
            rol: rol,
            nivelJapones: nivelJapones,
            cursosMatriculados: 0,
            tareasCompletadas: 0,
            puntos: 0,
            posicionRanking: 0,
            diasConsecutivos: 0,
            kanjisAprendidos: 0
        )
    }
}
