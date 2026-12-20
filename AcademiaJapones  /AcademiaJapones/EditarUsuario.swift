import SwiftUI
import Foundation

struct EditarUsuario: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let usuarioID: UUID
    var alGuardar: () -> Void = {}
    private let tema = TemaApp()
    @State private var usuarioOriginal: Usuario?
    @State private var usuarioServidor: Usuario?
    @State private var cargando = false
    @State private var guardando = false
    @State private var cargaCompletada = false
    @State private var errorCarga: String?
    @State private var errorGuardar: String?
    @State private var idCarga = UUID()
    @State private var nombre = ""
    @State private var apellidos = ""
    @State private var nombreUsuario = ""
    @State private var correo = ""
    @State private var mostrarConfirmacionGuardar = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarError = false
    private var colorUsuarios: Color {
        colorScheme == .dark
            ? Color(red: 0.55, green: 0.76, blue: 0.79)
            : Color(red: 0.30, green: 0.52, blue: 0.55)
    }
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarUsuarios &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var usuarioRegistrado: Usuario? {
        guard accesoPermitido else {
            return nil
        }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.obtenerUsuario(usuarioID: usuarioID, sesion: sesionUsuario)
        }
        return usuarioServidor
    }
    private var puedeEditarUsuario: Bool {
        guard let usuarioRegistrado else {
            return false
        }
        return !usuarioRegistrado.esAdministrador
    }
    private var nombreLimpio: String {
        nombre.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var apellidosLimpios: String {
        apellidos.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var nombreUsuarioLimpio: String {
        nombreUsuario.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var correoLimpio: String {
        correo.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
    private var nombreUsuarioValido: Bool {
        guard nombreUsuarioLimpio.count <= 50,
              datosTareas.nombreUsuarioValido(nombreUsuarioLimpio) else { return false }
        if !ServicioUsuariosAPI.esVistaPrevia && usuarioRegistrado?.esAlumno == true {
            return nombreUsuarioLimpio.allSatisfy { "0123456789".contains($0) }
        }
        return true
    }
    private var correoValido: Bool {
        datosTareas.correoValido(correoLimpio)
    }
    private var nombreUsuarioDuplicado: Bool {
        ServicioUsuariosAPI.esVistaPrevia && nombreUsuarioValido &&
        datosTareas.existeNombreUsuario(
            nombreUsuarioLimpio,
            excluirUsuarioID: usuarioID
        )
    }
    private var correoDuplicado: Bool {
        ServicioUsuariosAPI.esVistaPrevia && correoValido &&
        datosTareas.existeCorreo(
            correoLimpio,
            excluirUsuarioID: usuarioID
        )
    }
    private var hayCambios: Bool {
        guard let usuarioOriginal else {
            return false
        }
        return nombreLimpio != usuarioOriginal.nombre ||
            apellidosLimpios != usuarioOriginal.apellidos ||
            nombreUsuarioLimpio != usuarioOriginal.nombreUsuario ||
            correoLimpio != usuarioOriginal.correo.lowercased()
    }
    private var hayCambiosExternos: Bool {
        guard let usuarioOriginal else {
            return false
        }
        return usuarioRegistrado != usuarioOriginal
    }
    private var formularioValido: Bool {
        puedeEditarUsuario && !guardando &&
        usuarioOriginal != nil &&
        !hayCambiosExternos &&
        !nombreLimpio.isEmpty && nombreLimpio.count <= 100 &&
        !apellidosLimpios.isEmpty && apellidosLimpios.count <= 150 &&
        nombreUsuarioValido &&
        !nombreUsuarioDuplicado &&
        correoValido &&
        !correoDuplicado &&
        hayCambios
    }
    var body: some View {
        vistaConAlertas
    }
    private var contenidoPrincipal: some View {
        Group {
            if !accesoPermitido {
                avisoAccesoDenegado
            } else if !ServicioUsuariosAPI.esVistaPrevia && (cargando || !cargaCompletada) {
                ProgressView("Cargando usuario...")
            } else if let errorCarga {
                VStack(spacing: 12) {
                    Text(verbatim: errorCarga).multilineTextAlignment(.center)
                    Button("Reintentar") { Task { await cargarUsuario() } }
                }
                .padding(20)
            } else if let usuarioRegistrado {
                if usuarioRegistrado.esAdministrador {
                    avisoAdministradorProtegido
                } else {
                    formulario(usuarioRegistrado)
                }
            } else {
                avisoUsuarioNoDisponible
            }
        }
    }
    private func formulario(_ usuario: Usuario) -> some View {
        Form {
            if hayCambiosExternos {
                avisoCambiosExternos
            }
            seccionUsuario(usuario)
            seccionDatosPersonales
            seccionGuardar
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .disabled(usuarioOriginal == nil || guardando)
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle("users.edit_user")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    botonCancelar
                }
            }
            .interactiveDismissDisabled(hayCambios || guardando)
    }
    private var vistaConEventos: some View {
        vistaConNavegacion
            .task(id: sesionUsuario.tokenAcceso) {
                idCarga = UUID()
                usuarioOriginal = nil
                usuarioServidor = nil
                errorCarga = nil
                errorGuardar = nil
                cargaCompletada = false
                guardando = false
                await cargarUsuario()
            }
            .onChange(of: sesionUsuario.usuarioID) { _, _ in
                dismiss()
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    dismiss()
                }
            }
    }
    private var vistaConConfirmaciones: some View {
        vistaConEventos
            .alert(
                "users.confirm_edit_title",
                isPresented: $mostrarConfirmacionGuardar
            ) {
                Button("common.save") {
                    Task { await guardarCambios() }
                }
                Button("profile.continue_editing", role: .cancel) {}
            } message: {
                Text("users.confirm_edit_message")
            }
            .alert(
                "profile.confirm_cancel_title",
                isPresented: $mostrarConfirmacionCancelar
            ) {
                Button("profile.discard_changes", role: .destructive) {
                    dismiss()
                }
                Button("profile.continue_editing", role: .cancel) {}
            } message: {
                Text("profile.confirm_cancel_message")
            }
    }
    private var vistaConAlertas: some View {
        vistaConConfirmaciones
            .alert(
                "users.edit_error_title",
                isPresented: $mostrarError
            ) {
                Button("common.close", role: .cancel) {}
            } message: {
                if let errorGuardar {
                    Text(verbatim: errorGuardar)
                } else {
                    Text("users.edit_error_message")
                }
            }
    }
    private var avisoCambiosExternos: some View {
        Section {
            Label(
                "users.external_changes_warning",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.subheadline)
            .foregroundStyle(colorError)
            .fixedSize(horizontal: false, vertical: true)
            .listRowBackground(tema.tarjeta)
        }
    }
    private func seccionUsuario(_ usuario: Usuario) -> some View {
        Section {
            VStack(spacing: 10) {
                FotoPerfil(
                    foto: usuario.fotoPerfil,
                    tamaño: 80
                )
                .accessibilityHidden(true)
                Text(verbatim: usuario.nombreCompleto)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                etiquetaRol(usuario)
                Text("users.edit_user_description")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(tema.tarjeta)
            .listRowSeparator(.hidden)
        }
    }
    private func etiquetaRol(_ usuario: Usuario) -> some View {
        Label(
            tituloRol(usuario.rol),
            systemImage: "lock.fill"
        )
        .font(.subheadline)
        .fontWeight(.semibold)
        .foregroundStyle(colorUsuarios)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(colorUsuarios.opacity(0.12))
        .clipShape(Capsule())
    }
    private func tituloRol(_ rol: RolUsuario) -> LocalizedStringKey {
        switch rol {
        case .alumno:
            return "users.student"
        case .profesor:
            return "users.teacher"
        case .administrador:
            return "users.administrator"
        }
    }
    private var seccionDatosPersonales: some View {
        Section {
            Group {
                campoNombre
                campoApellidos
                campoNombreUsuario
                validacionNombreUsuario
                campoCorreo
                validacionCorreo
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            Label(
                "profile.personal_info",
                systemImage: "person.crop.circle"
            )
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(tema.textoSecundario)
            .textCase(nil)
        }
    }
    private var campoNombre: some View {
        campo(
            titulo: "profile.first_name",
            icono: "person.fill"
        ) {
            TextField("profile.first_name", text: $nombre)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoApellidos: some View {
        campo(
            titulo: "profile.last_name",
            icono: "person.fill"
        ) {
            TextField("profile.last_name", text: $apellidos)
                .textContentType(.familyName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoNombreUsuario: some View {
        campo(
            titulo: "profile.username",
            icono: "at"
        ) {
            TextField("profile.username", text: $nombreUsuario)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionNombreUsuario: some View {
        if !nombreUsuarioLimpio.isEmpty {
            if !nombreUsuarioValido {
                mensajeError("profile.invalid_username")
            } else if nombreUsuarioDuplicado {
                mensajeError("profile.username_already_registered")
            }
        }
    }
    private var campoCorreo: some View {
        campo(
            titulo: "profile.email",
            icono: "envelope.fill"
        ) {
            TextField("profile.email", text: $correo)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionCorreo: some View {
        if !correoLimpio.isEmpty {
            if !correoValido {
                mensajeError("account.invalid_email")
            } else if correoDuplicado {
                mensajeError("account.email_already_registered")
            }
        }
    }
    private func campo<Contenido: View>(
        titulo: LocalizedStringKey,
        icono: String,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(colorUsuarios)
                .frame(width: 24)
                .padding(.top, 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .accessibilityHidden(true)
                contenido()
                    .foregroundStyle(tema.texto)
                    .accessibilityLabel(Text(titulo))
            }
        }
        .padding(.vertical, 6)
    }
    private func mensajeError(_ mensaje: LocalizedStringKey) -> some View {
        Label(
            mensaje,
            systemImage: "exclamationmark.circle.fill"
        )
        .font(.caption)
        .foregroundStyle(colorError)
        .fixedSize(horizontal: false, vertical: true)
    }
    private var seccionGuardar: some View {
        Section {
            botonGuardar
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(
                    EdgeInsets(
                        top: 8,
                        leading: 0,
                        bottom: 8,
                        trailing: 0
                    )
                )
        }
    }
    private var botonGuardar: some View {
        Button {
            guard formularioValido else {
                mostrarError = true
                return
            }
            mostrarConfirmacionGuardar = true
        } label: {
            etiquetaGuardar
        }
        .buttonStyle(.plain)
        .disabled(!formularioValido)
    }
    private var etiquetaGuardar: some View {
        Label(
            "common.save",
            systemImage: "checkmark.circle.fill"
        )
        .font(.headline)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 18)
        .background(tema.principal)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .opacity(formularioValido ? 1 : 0.45)
        .shadow(
            color: formularioValido ? tema.sombra : .clear,
            radius: 5,
            x: 0,
            y: 2
        )
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
    private var botonCancelar: some View {
        Button("common.cancel") {
            if hayCambios && accesoPermitido {
                mostrarConfirmacionCancelar = true
            } else {
                dismiss()
            }
        }
        .foregroundStyle(tema.texto)
        .disabled(guardando)
    }
    @MainActor
    private func cargarUsuario() async {
        guard accesoPermitido else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            cargarDatos()
            cargaCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        cargando = true
        errorCarga = nil
        defer {
            if idCarga == identificador {
                cargando = false
                cargaCompletada = true
            }
        }
        do {
            let respuesta = try await ServicioUsuariosAPI.consultar(id: usuarioID, token: token)
            let usuario = try ServicioUsuariosAPI.convertir(respuesta)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            usuarioServidor = usuario
            cargarDatos()
        } catch ErrorAPI.errorHTTP(let codigo, _) where codigo == 404 {
            // El usuario ya no está disponible.
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            errorCarga = error.localizedDescription
        }
    }
    private func cargarDatos() {
        guard usuarioOriginal == nil,
              puedeEditarUsuario,
              let usuarioRegistrado else {
            return
        }
        usuarioOriginal = usuarioRegistrado
        nombre = usuarioRegistrado.nombre
        apellidos = usuarioRegistrado.apellidos
        nombreUsuario = usuarioRegistrado.nombreUsuario
        correo = usuarioRegistrado.correo
    }
    @MainActor
    private func guardarCambios() async {
        errorGuardar = nil
        guard formularioValido,
              var usuarioActualizado = usuarioRegistrado else {
            mostrarError = true
            return
        }
        usuarioActualizado.nombre = nombreLimpio
        usuarioActualizado.apellidos = apellidosLimpios
        usuarioActualizado.nombreUsuario = nombreUsuarioLimpio
        usuarioActualizado.correo = correoLimpio
        if ServicioUsuariosAPI.esVistaPrevia {
            guard datosTareas.actualizarDatosPersonales(usuarioActualizado, sesion: sesionUsuario) else {
                mostrarError = true
                return
            }
            usuarioOriginal = datosTareas.obtenerUsuario(usuarioID: usuarioID, sesion: sesionUsuario)
            alGuardar()
            dismiss()
            return
        }
        guard let token = sesionUsuario.tokenAcceso, let original = usuarioOriginal else { return }
        let identificador = idCarga
        guardando = true
        defer { if idCarga == identificador { guardando = false } }
        do {
            let actual = try await ServicioUsuariosAPI.consultar(id: usuarioID, token: token)
            let usuarioActual = try ServicioUsuariosAPI.convertir(actual)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            guard usuarioActual == original else {
                usuarioServidor = usuarioActual
                return
            }
            let datos = PeticionActualizarUsuarioAPI(nombre: nombreLimpio, apellidos: apellidosLimpios,
                nombreUsuario: nombreUsuarioLimpio, correo: correoLimpio)
            let respuesta = try await ServicioUsuariosAPI.actualizar(id: usuarioID, datos: datos, token: token)
            let actualizado = try ServicioUsuariosAPI.convertir(respuesta)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            usuarioServidor = actualizado
            usuarioOriginal = actualizado
            alGuardar()
            dismiss()
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            errorGuardar = error.localizedDescription
            mostrarError = true
        }
    }
    private var avisoAccesoDenegado: some View {
        ContentUnavailableView(
            "users.access_denied",
            systemImage: "lock.shield",
            description: Text("users.access_denied_description")
        )
        .foregroundStyle(tema.textoSecundario)
    }
    private var avisoAdministradorProtegido: some View {
        ContentUnavailableView(
            "users.administrator_protected",
            systemImage: "person.badge.key.fill",
            description: Text("users.administrator_protected_description")
        )
        .foregroundStyle(tema.textoSecundario)
    }
    private var avisoUsuarioNoDisponible: some View {
        ContentUnavailableView(
            "users.not_available",
            systemImage: "person.crop.circle.badge.questionmark",
            description: Text("users.not_available_description")
        )
        .foregroundStyle(tema.textoSecundario)
    }
}
private func previewEditarUsuario(
    usuarioID: UUID,
    administrador: Bool = true
) -> some View {
    let datosTareas = DatosTareas()
    let sesion = SesionUsuario()
    sesion.iniciarSesion(
        usuario: administrador
            ? .administradorEjemplo
            : .ejemplo
    )
    return NavigationStack {
        EditarUsuario(usuarioID: usuarioID)
    }
    .environmentObject(datosTareas)
    .environmentObject(sesion)
}
#Preview("Editar alumno") {
    previewEditarUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .preferredColorScheme(.light)
}
#Preview("Editar profesor") {
    previewEditarUsuario(
        usuarioID: DatosTareas.profesorEjemploID
    )
}
#Preview("Modo oscuro") {
    previewEditarUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    previewEditarUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Administrador protegido") {
    previewEditarUsuario(
        usuarioID: DatosTareas.administradorEjemploID
    )
}
#Preview("Usuario no disponible") {
    previewEditarUsuario(
        usuarioID: UUID()
    )
}
#Preview("Acceso denegado") {
    previewEditarUsuario(
        usuarioID: DatosTareas.alumnoEjemploID,
        administrador: false
    )
}
