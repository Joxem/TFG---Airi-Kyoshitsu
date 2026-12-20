import Foundation
import Combine
enum EstadoRecuperacionSesion: Equatable {
    case pendiente
    case recuperando
    case listo
    case error(String)
}
enum EstadoFotoPerfilAPI: Equatable {
    case pendiente
    case cargando
    case listo
    case error(String)
}
final class SesionUsuario: ObservableObject {
    @Published private(set) var usuarioActual: Usuario?
    // Resumen temporal de mensajería: únicamente en memoria y para el token actual.
    // Se descarta en cada cambio de sesión, incluso al cerrar sesión.
    var cacheConversacionesMensajeria: [RespuestaConversacionAPI]? = nil
    var cacheTotalMensajeria: Int? = nil
    @Published private(set) var tokenAcceso: String? {
        didSet {
            if oldValue != tokenAcceso {
                cacheConversacionesMensajeria = nil
                cacheTotalMensajeria = nil
            }
        }
    }
    @Published private(set) var fechaExpiracion: Date?
    @Published private(set) var debeCambiarContrasena = false
    @Published private(set) var errorCierreSesion: String?
    @Published private(set) var estadoRecuperacion:
        EstadoRecuperacionSesion = .pendiente
    @Published private(set) var estadoFotoPerfil: EstadoFotoPerfilAPI = .pendiente
    @Published private(set) var guardandoFotoPerfil = false
    private var tareaFotoPerfil: Task<Void, Never>?
    private var idCargaFotoPerfil = UUID()
    private let claveEliminacionPendiente =
        "AiriKyoshitsu.sesion.eliminacionPendiente"
    var sesionIniciada: Bool {
        usuarioActual != nil
    }
    var accesoCompleto: Bool {
        guard usuarioActual != nil,
              tokenAcceso != nil,
              let fechaExpiracion else {
            return false
        }
        return !debeCambiarContrasena &&
            fechaExpiracion > Date()
    }
    var usuarioID: UUID? {
        usuarioActual?.id
    }
    var rol: RolUsuario? {
        usuarioActual?.rol
    }
    var esAlumno: Bool {
        usuarioActual?.esAlumno ?? false
    }
    var esProfesor: Bool {
        usuarioActual?.esProfesor ?? false
    }
    var esAdministrador: Bool {
        usuarioActual?.esAdministrador ?? false
    }
    var puedeGestionarUsuarios: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeGestionarUsuarios ?? false)
    }
    var puedeGestionarClases: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeGestionarClases ?? false)
    }
    var puedeGestionarMatriculas: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeGestionarMatriculas ?? false)
    }
    var puedeGestionarTareas: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeGestionarTareas ?? false)
    }
    var puedeCalificarEntregas: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeCalificarEntregas ?? false)
    }
    var puedeEntregarTareas: Bool {
        !debeCambiarContrasena &&
        (usuarioActual?.puedeEntregarTareas ?? false)
    }
    private func convertirUsuario(
        _ respuesta: RespuestaUsuarioAPI
    ) throws -> Usuario {
        guard let rol = RolUsuario(rawValue: respuesta.rol) else {
            throw ErrorAPI.respuestaInvalida
        }
        return Usuario(
            id: respuesta.id,
            nombre: respuesta.nombre,
            apellidos: respuesta.apellidos,
            nombreUsuario: respuesta.nombreUsuario,
            correo: respuesta.correo,
            rol: rol,
            nivelJapones: respuesta.nivelJapones,
            cursosMatriculados: 0,
            tareasCompletadas: 0,
            puntos: 0,
            posicionRanking: 0,
            diasConsecutivos: 0,
            kanjisAprendidos: 0
        )
    }
    @MainActor
    func iniciarSesion(
        correo: String,
        contrasena: String
    ) async throws {
        let peticion = PeticionInicioSesionAPI(
            correo: correo.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).lowercased(),
            contrasena: contrasena
        )
        let respuesta: RespuestaSesionAPI =
            try await ClienteAPI.compartido.enviar(
                "/auth/login",
                cuerpo: peticion
            )
        do {
            guard respuesta.tokenType.lowercased() == "bearer",
                  !respuesta.accessToken.isEmpty,
                  respuesta.fechaExpiracion > Date() else {
                throw ErrorAPI.respuestaInvalida
            }
            let usuario = try convertirUsuario(
                respuesta.usuario
            )
            let credencial = CredencialSesionAPI(
                token: respuesta.accessToken,
                fechaExpiracion: respuesta.fechaExpiracion
            )
            try AlmacenSesionAPI.guardar(credencial)
            UserDefaults.standard.removeObject(
                forKey: claveEliminacionPendiente
            )
            tokenAcceso = credencial.token
            fechaExpiracion = credencial.fechaExpiracion
            debeCambiarContrasena =
                respuesta.usuario.debeCambiarContrasena
            errorCierreSesion = nil
            reiniciarEstadoFotoPerfil()
            usuarioActual = usuario
            estadoRecuperacion = .listo
            programarCargaFotoPerfil()
        } catch {
            try? await Self.revocarSesion(
                token: respuesta.accessToken
            )
            throw error
        }
    }
    @MainActor
    func recuperarSesion() async {
        guard !sesionIniciada else {
            estadoRecuperacion = .listo
            return
        }
        switch estadoRecuperacion {
        case .pendiente, .error:
            break
        case .recuperando, .listo:
            return
        }
        estadoRecuperacion = .recuperando
        // Impedir recuperar una sesión que el usuario
        // había solicitado eliminar anteriormente.
        if UserDefaults.standard.bool(
            forKey: claveEliminacionPendiente
        ) {
            descartarSesionGuardada()
            return
        }
        do {
            guard let credencial =
                try AlmacenSesionAPI.recuperar() else {
                estadoRecuperacion = .listo
                return
            }
            guard !credencial.token.isEmpty,
                  credencial.fechaExpiracion > Date() else {
                limpiarSesionLocal()
                return
            }
            let respuesta: RespuestaUsuarioAPI =
                try await ClienteAPI.compartido.obtener(
                    "/auth/me",
                    token: credencial.token
                )
            try Task.checkCancellation()
            guard credencial.fechaExpiracion > Date() else {
                limpiarSesionLocal()
                return
            }
            let usuario = try convertirUsuario(respuesta)
            tokenAcceso = credencial.token
            fechaExpiracion = credencial.fechaExpiracion
            debeCambiarContrasena =
                respuesta.debeCambiarContrasena
            errorCierreSesion = nil
            reiniciarEstadoFotoPerfil()
            usuarioActual = usuario
            estadoRecuperacion = .listo
            programarCargaFotoPerfil()
        } catch ErrorAPI.errorHTTP(let codigo, _)
            where codigo == 401 {
            limpiarSesionLocal()
        } catch ErrorAlmacenSesion.datosInvalidos {
            limpiarSesionLocal()
        } catch {
            if Task.isCancelled {
                estadoRecuperacion = .pendiente
            } else {
                estadoRecuperacion = .error(
                    error.localizedDescription
                )
            }
        }
    }
    func iniciarSesion(usuario: Usuario) {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1",
              tokenAcceso == nil else { return }
        reiniciarEstadoFotoPerfil()
        usuarioActual = usuario
        debeCambiarContrasena = false
        estadoFotoPerfil = .listo
        #endif
    }
    private func reiniciarEstadoFotoPerfil() {
        tareaFotoPerfil?.cancel()
        tareaFotoPerfil = nil
        idCargaFotoPerfil = UUID()
        guardandoFotoPerfil = false
        estadoFotoPerfil = .pendiente
    }
    @MainActor
    private func programarCargaFotoPerfil() {
        guard accesoCompleto, let token = tokenAcceso else { return }
        tareaFotoPerfil?.cancel()
        tareaFotoPerfil = Task { @MainActor [weak self] in
            guard let self, self.tokenAcceso == token,
                  !Task.isCancelled else { return }
            await self.cargarFotoPerfil()
        }
    }
    @MainActor
    func cargarFotoPerfil() async {
        guard accesoCompleto,
              let token = tokenAcceso,
              let id = usuarioID,
              !guardandoFotoPerfil,
              estadoFotoPerfil != .cargando else { return }
        let identificador = UUID()
        idCargaFotoPerfil = identificador
        estadoFotoPerfil = .cargando
        do {
            let fotografia = try await ServicioUsuariosAPI.consultarFoto(
                id: id,
                token: token
            )
            try Task.checkCancellation()
            guard idCargaFotoPerfil == identificador,
                  tokenAcceso == token,
                  accesoCompleto,
                  var usuario = usuarioActual,
                  usuario.id == id else { return }
            usuario.fotoPerfil = fotografia
            usuarioActual = usuario
            estadoFotoPerfil = .listo
        } catch {
            guard idCargaFotoPerfil == identificador,
                  tokenAcceso == token,
                  usuarioID == id else { return }
            estadoFotoPerfil = Task.isCancelled
                ? .pendiente
                : .error(error.localizedDescription)
        }
    }
    @MainActor
    func guardarFotoPerfil(_ fotografia: Data?) async throws {
        guard accesoCompleto,
              let token = tokenAcceso,
              let id = usuarioID,
              estadoFotoPerfil == .listo,
              !guardandoFotoPerfil else {
            throw ErrorAPI.errorHTTP(
                codigo: 409,
                detalle: "La fotografía todavía no está disponible para su edición."
            )
        }
        guardandoFotoPerfil = true
        defer {
            if tokenAcceso == token && usuarioID == id {
                guardandoFotoPerfil = false
            }
        }
        if let fotografia {
            try await ServicioUsuariosAPI.actualizarFoto(
                fotografia,
                token: token
            )
        } else {
            try await ServicioUsuariosAPI.eliminarFoto(token: token)
        }
        guard tokenAcceso == token,
              accesoCompleto,
              var usuario = usuarioActual,
              usuario.id == id else {
            throw CancellationError()
        }
        // El servidor ha confirmado el guardado o la eliminación.
        usuario.fotoPerfil = fotografia
        usuarioActual = usuario
        if fotografia != nil {
            // Recuperar la versión JPEG procesada por FastAPI.
            estadoFotoPerfil = .pendiente
            programarCargaFotoPerfil()
        } else {
            estadoFotoPerfil = .listo
        }
    }
    @MainActor
    func cambiarContrasena(
        contrasenaActual: String,
        contrasenaNueva: String
    ) async throws {
        guard let token = tokenAcceso else {
            throw ErrorAPI.errorHTTP(
                codigo: 401,
                detalle: "No hay una sesión activa."
            )
        }
        let peticion = PeticionCambiarContrasenaAPI(
            contrasenaActual: contrasenaActual,
            contrasenaNueva: contrasenaNueva
        )
        do {
            let _: RespuestaMensajeAPI =
                try await ClienteAPI.compartido.enviar(
                    "/auth/contrasena",
                    metodo: .put,
                    cuerpo: peticion,
                    token: token
                )
            if tokenAcceso == token {
                limpiarSesionLocal()
            }
        } catch ErrorAPI.errorHTTP(let codigo, let detalle)
            where codigo == 401 {
            if tokenAcceso == token {
                limpiarSesionLocal()
            }
            throw ErrorAPI.errorHTTP(
                codigo: codigo,
                detalle: detalle
            )
        }
    }
    @discardableResult
    func comprobarCaducidad() -> Bool {
        guard tokenAcceso != nil,
              let fechaExpiracion,
              fechaExpiracion <= Date() else {
            return false
        }
        limpiarSesionLocal()
        return true
    }
    private struct CuerpoVacio: Encodable {}
    @MainActor
    private static func revocarSesion(
        token: String
    ) async throws {
        let _: RespuestaMensajeAPI =
            try await ClienteAPI.compartido.enviar(
                "/auth/logout",
                cuerpo: CuerpoVacio(),
                token: token
            )
    }
    private func limpiarSesionLocal() {
        UserDefaults.standard.set(
            true,
            forKey: claveEliminacionPendiente
        )
        reiniciarEstadoFotoPerfil()
        usuarioActual = nil
        tokenAcceso = nil
        fechaExpiracion = nil
        debeCambiarContrasena = false
        errorCierreSesion = nil
        do {
            try AlmacenSesionAPI.eliminar()
            UserDefaults.standard.removeObject(
                forKey: claveEliminacionPendiente
            )
            estadoRecuperacion = .listo
        } catch {
            estadoRecuperacion = .error(
                TraduccionErroresAPI.texto("No se pudo eliminar la sesión guardada.") + " "
                + error.localizedDescription
            )
        }
    }
    @MainActor
    func descartarSesionGuardada() {
        let credencial = try? AlmacenSesionAPI.recuperar()
        let token = tokenAcceso ?? credencial?.token
        limpiarSesionLocal()
        solicitarRevocacion(token: token)
    }
    func cerrarSesion() {
        let token = tokenAcceso
        limpiarSesionLocal()
        solicitarRevocacion(token: token)
    }
    private func solicitarRevocacion(token: String?) {
        guard let token, !token.isEmpty else {
            return
        }
        Task { @MainActor [weak self] in
            do {
                try await Self.revocarSesion(token: token)
            } catch ErrorAPI.errorHTTP(let codigo, _)
                where codigo == 401 {
                // La sesión ya no es válida.
            } catch {
                guard let self,
                      self.tokenAcceso == nil,
                      !self.sesionIniciada else {
                    return
                }
                self.errorCierreSesion =
                    TraduccionErroresAPI.texto("La sesión local se ha cerrado, pero no se ha podido confirmar su revocación en el servidor.")
            }
        }
    }
    func limpiarAvisoCierreSesion() {
        errorCierreSesion = nil
    }
    func actualizarUsuario(_ usuario: Usuario) {
        guard let usuarioConectado = usuarioActual,
              usuarioConectado.id == usuario.id,
              usuarioConectado.rol == usuario.rol else {
            return
        }
        usuarioActual = usuario
    }
    func esUsuarioActual(_ id: UUID) -> Bool {
        usuarioActual?.id == id
    }
    func tieneRol(_ rol: RolUsuario) -> Bool {
        usuarioActual?.rol == rol
    }
}
