import SwiftUI
import Foundation
struct CrearUsuario: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var nombre = ""
    @State private var apellidos = ""
    @State private var nombreUsuario = ""
    @State private var correo = ""
    @State private var rol: RolUsuario = .alumno
    @State private var contrasena = ""
    @State private var repetirContrasena = ""
    @State private var cargando = false
    @State private var detalleError = ""
    @State private var mostrarConfirmacion = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarError = false
    private let tema = TemaApp()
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
    private var nombreLimpio: String {
        nombre.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var apellidosLimpios: String {
        apellidos.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var nombreUsuarioLimpio: String {
        nombreUsuario.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
    private var correoLimpio: String {
        correo.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
    private var nombreUsuarioValido: Bool {
        guard !nombreUsuarioLimpio.isEmpty,
              nombreUsuarioLimpio.unicodeScalars.count <= 50 else {
            return false
        }
        switch rol {
        case .alumno:
            return nombreUsuarioLimpio.allSatisfy {
                "0123456789".contains($0)
            }
        case .profesor:
            return !nombreUsuarioLimpio.contains(where: {
                $0.isWhitespace
            })
        case .administrador:
            return false
        }
    }
    private var correoValido: Bool {
        correoLimpio.range(
            of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#,
            options: .regularExpression
        ) != nil
    }
    private var contrasenaValida: Bool {
        (8...128).contains(contrasena.unicodeScalars.count) &&
        !contrasena.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }
    private var hayCambios: Bool {
        !nombre.isEmpty ||
        !apellidos.isEmpty ||
        !nombreUsuario.isEmpty ||
        !correo.isEmpty ||
        !contrasena.isEmpty ||
        !repetirContrasena.isEmpty ||
        rol != .alumno
    }
    private var formularioValido: Bool {
        accesoPermitido &&
        !cargando &&
        (1...100).contains(nombreLimpio.unicodeScalars.count) &&
        (1...150).contains(apellidosLimpios.unicodeScalars.count) &&
        nombreUsuarioValido &&
        correoValido &&
        contrasenaValida &&
        contrasena == repetirContrasena
    }
    private var tituloCreacion: LocalizedStringKey {
        rol == .alumno ? "Crear alumno" : "users.create_teacher"
    }
    var body: some View {
        vistaConAlertas
    }
    private var contenidoPrincipal: some View {
        Group {
            if accesoPermitido {
                formulario
            } else {
                avisoAccesoDenegado
            }
        }
    }
    private var formulario: some View {
        Form {
            seccionRol
            seccionDatosPersonales
            seccionSeguridad
            seccionCrearUsuario
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .disabled(cargando)
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle("Crear usuario")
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
            .interactiveDismissDisabled(hayCambios || cargando)
    }
    private var vistaConEventos: some View {
        vistaConNavegacion
            .onChange(of: sesionUsuario.usuarioID) { _, _ in
                dismiss()
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    dismiss()
                }
            }
    }
    private var vistaConAlertas: some View {
        vistaConEventos
            .alert(
                "Confirmar creación de usuario",
                isPresented: $mostrarConfirmacion
            ) {
                Button(tituloCreacion) {
                    solicitarCreacion()
                }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("Se creará la cuenta con una contraseña temporal. El usuario deberá cambiarla al iniciar sesión.")
            }
            .alert(
                "users.discard_creation_title",
                isPresented: $mostrarConfirmacionCancelar
            ) {
                Button("profile.discard_changes", role: .destructive) {
                    dismiss()
                }
                Button("profile.continue_editing", role: .cancel) {}
            } message: {
                Text("users.discard_creation_message")
            }
            .alert(
                "Error al crear el usuario",
                isPresented: $mostrarError
            ) {
                Button("common.close", role: .cancel) {}
            } message: {
                Text(verbatim: detalleError)
            }
    }
    private var seccionRol: some View {
        Section {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(colorUsuarios.opacity(0.13))
                        .frame(width: 72, height: 72)
                    Image(systemName: "person.crop.rectangle.badge.plus")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(colorUsuarios)
                }
                .accessibilityHidden(true)
                Picker("Tipo de usuario", selection: $rol) {
                    Text("users.student")
                        .tag(RolUsuario.alumno)
                    Text("users.teacher")
                        .tag(RolUsuario.profesor)
                }
                .pickerStyle(.segmented)
                Text("La academia asigna el identificador y la contraseña inicial del usuario.")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .listRowBackground(tema.tarjeta)
            .listRowSeparator(.hidden)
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
            encabezadoSeccion(
                titulo: "profile.personal_info",
                icono: "person.crop.circle"
            )
        }
    }
    private var campoNombre: some View {
        campo(icono: "person.fill") {
            TextField("profile.first_name", text: $nombre)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoApellidos: some View {
        campo(icono: "person.fill") {
            TextField("profile.last_name", text: $apellidos)
                .textContentType(.familyName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoNombreUsuario: some View {
        campo(icono: rol == .alumno ? "number" : "at") {
            TextField(
                rol == .alumno
                    ? LocalizedStringKey("account.student_number")
                    : LocalizedStringKey("profile.username"),
                text: $nombreUsuario
            )
            .keyboardType(rol == .alumno ? .numberPad : .default)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionNombreUsuario: some View {
        if !nombreUsuarioLimpio.isEmpty &&
            !nombreUsuarioValido {
            mensajeError(
                rol == .alumno
                    ? "account.invalid_student_number"
                    : "profile.invalid_username"
            )
        }
    }
    private var campoCorreo: some View {
        campo(icono: "envelope.fill") {
            TextField("profile.email", text: $correo)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionCorreo: some View {
        if !correoLimpio.isEmpty && !correoValido {
            mensajeError("account.invalid_email")
        }
    }
    private var seccionSeguridad: some View {
        Section {
            Group {
                campoContrasena
                if !contrasena.isEmpty && !contrasenaValida {
                    mensajeError("La contraseña debe tener entre 8 y 128 caracteres y no puede contener solamente espacios.")
                }
                campoRepetirContrasena
                if !repetirContrasena.isEmpty &&
                    contrasena != repetirContrasena {
                    mensajeError("account.passwords_do_not_match")
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "account.security",
                icono: "lock.shield"
            )
        } footer: {
            Text("El usuario deberá cambiar su contraseña en el primer inicio de sesión.")
                .foregroundStyle(tema.textoSecundario)
        }
    }
    private var campoContrasena: some View {
        campo(icono: "lock.fill") {
            SecureField("Contraseña temporal", text: $contrasena)
                .textContentType(.newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    private var campoRepetirContrasena: some View {
        campo(icono: "lock.shield.fill") {
            SecureField(
                "account.repeat_password",
                text: $repetirContrasena
            )
            .textContentType(.newPassword)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        Label(titulo, systemImage: icono)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(tema.textoSecundario)
            .textCase(nil)
    }
    private func campo<Contenido: View>(
        icono: String,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(colorUsuarios)
                .frame(width: 24)
                .accessibilityHidden(true)
            contenido()
                .foregroundStyle(tema.texto)
        }
        .padding(.vertical, 7)
    }
    private func mensajeError(
        _ mensaje: LocalizedStringKey
    ) -> some View {
        Label(
            mensaje,
            systemImage: "exclamationmark.circle.fill"
        )
        .font(.caption)
        .foregroundStyle(colorError)
        .fixedSize(horizontal: false, vertical: true)
    }
    private var seccionCrearUsuario: some View {
        Section {
            botonCrearUsuario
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
    private var botonCrearUsuario: some View {
        Button {
            guard formularioValido else {
                return
            }
            mostrarConfirmacion = true
        } label: {
            HStack(spacing: 12) {
                if cargando {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "person.badge.plus")
                }
                Text(tituloCreacion)
            }
            .font(.headline)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 18)
            .background(tema.principal)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .opacity(formularioValido || cargando ? 1 : 0.45)
            .shadow(
                color: formularioValido ? tema.sombra : .clear,
                radius: 5,
                x: 0,
                y: 2
            )
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(!formularioValido)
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
        .disabled(cargando)
    }
    @MainActor
    private func solicitarCreacion() {
        guard formularioValido,
              sesionUsuario.accesoCompleto,
              let token = sesionUsuario.tokenAcceso,
              !ServicioUsuariosAPI.esVistaPrevia else {
            return
        }
        let rolSeleccionado = rol
        let datos = PeticionRegistroAPI(
            nombre: nombreLimpio,
            apellidos: apellidosLimpios,
            nombreUsuario: nombreUsuarioLimpio,
            correo: correoLimpio,
            contrasena: contrasena
        )
        cargando = true
        detalleError = ""
        Task {
            defer {
                cargando = false
            }
            do {
                let _: RespuestaUsuarioAPI =
                    try await ServicioUsuariosAPI.crear(
                        datos: datos,
                        rol: rolSeleccionado,
                        token: token
                    )
                guard sesionUsuario.tokenAcceso == token else {
                    return
                }
                contrasena = ""
                repetirContrasena = ""
                dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token,
                      !Task.isCancelled else {
                    return
                }
                detalleError = error.localizedDescription
                mostrarError = true
            }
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
}
private func previewCrearUsuario(
    usuario: Usuario?
) -> some View {
    let sesion = SesionUsuario()
    if let usuario {
        sesion.iniciarSesion(usuario: usuario)
    }
    return NavigationStack {
        CrearUsuario()
    }
    .environmentObject(sesion)
}
#Preview("Crear usuario") {
    previewCrearUsuario(usuario: .administradorEjemplo)
        .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    previewCrearUsuario(usuario: .administradorEjemplo)
        .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    previewCrearUsuario(usuario: .administradorEjemplo)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado - Alumno") {
    previewCrearUsuario(usuario: .ejemplo)
}
#Preview("Acceso denegado - Profesor") {
    previewCrearUsuario(usuario: .profesorEjemplo)
}
#Preview("Sin sesión") {
    previewCrearUsuario(usuario: nil)
}
