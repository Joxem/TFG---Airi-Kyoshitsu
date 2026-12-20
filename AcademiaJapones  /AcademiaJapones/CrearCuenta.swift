import SwiftUI
import Foundation

struct CrearCuenta: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Binding var ruta: [Ruta]
    @State private var nombre = ""
    @State private var apellidos = ""
    @State private var correo = ""
    @State private var numeroEstudiante = ""
    @State private var contrasena = ""
    @State private var repetirContrasena = ""
    @State private var cargando = false
    @State private var cuentaCreada = false
    @State private var detalleError: String?
    @State private var mostrarConfirmacion = false
    @State private var mostrarError = false
    private let tema = TemaApp()
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var nombreLimpio: String {
        nombre.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var apellidosLimpios: String {
        apellidos.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var correoLimpio: String {
        correo.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
    private var numeroEstudianteLimpio: String {
        numeroEstudiante.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var correoValido: Bool {
        let patron = #"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return correoLimpio.range(
            of: patron,
            options: .regularExpression
        ) != nil
    }
    private var numeroEstudianteValido: Bool {
        !numeroEstudianteLimpio.isEmpty &&
        numeroEstudianteLimpio.count <= 50 &&
        numeroEstudianteLimpio.allSatisfy {
            "0123456789".contains($0)
        }
    }
    private var contrasenaValida: Bool {
        (8...128).contains(contrasena.unicodeScalars.count) &&
        !contrasena.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }
    private var contrasenasCoinciden: Bool {
        contrasena == repetirContrasena
    }
    private var formularioValido: Bool {
        !sesionUsuario.sesionIniciada &&
        !cargando &&
        !cuentaCreada &&
        !nombreLimpio.isEmpty &&
        !apellidosLimpios.isEmpty &&
        correoValido &&
        numeroEstudianteValido &&
        contrasenaValida &&
        contrasenasCoinciden
    }
    var body: some View {
        vistaConAlertas
    }
    private var formulario: some View {
        Form {
            seccionCabecera
            informacionPersonal
            seguridad
            seccionCrearCuenta
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .disabled(cargando || cuentaCreada)
    }
    private var vistaConNavegacion: some View {
        formulario
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .tint(tema.principal)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(cargando)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
    private var vistaConAlertas: some View {
        vistaConNavegacion
            .alert(
                "account.confirm_creation_title",
                isPresented: $mostrarConfirmacion
            ) {
                Button("account.create_account") {
                    crearCuenta()
                }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("account.confirm_creation_message")
            }
            .alert(
                "account.creation_error_title",
                isPresented: $mostrarError
            ) {
                if cuentaCreada {
                    Button("account.log_in") {
                        ruta = [.iniciarSesion]
                    }
                } else {
                    Button("common.close", role: .cancel) {}
                }
            } message: {
                if let detalleError {
                    Text(verbatim: detalleError)
                } else {
                    Text("account.creation_error_message")
                }
            }
    }
    private var seccionCabecera: some View {
        Section {
            VStack(spacing: 14) {
                Text("愛理教室")
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .foregroundStyle(tema.principal)
                Text("AIRI KYOSHITSU")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(tema.textoSecundario)
                separadorDecorativo
                Text("account.create_account")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
    private var separadorDecorativo: some View {
        HStack(spacing: 12) {
            Capsule()
                .fill(tema.borde)
                .frame(width: 50, height: 1)
            Text(verbatim: "❀")
                .font(.system(size: 26))
                .foregroundStyle(tema.principal)
            Capsule()
                .fill(tema.borde)
                .frame(width: 50, height: 1)
        }
        .accessibilityHidden(true)
    }
    private var informacionPersonal: some View {
        Section {
            Group {
                campoNombre
                campoApellidos
                campoCorreo
                validacionCorreo
                campoNumeroEstudiante
                validacionNumeroEstudiante
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "account.personal_information",
                icono: "person.crop.circle"
            )
        }
    }
    private var campoNombre: some View {
        campo(icono: "person.fill") {
            TextField("account.name", text: $nombre)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoApellidos: some View {
        campo(icono: "person.fill") {
            TextField("account.surname", text: $apellidos)
                .textContentType(.familyName)
                .textInputAutocapitalization(.words)
        }
    }
    private var campoCorreo: some View {
        campo(icono: "envelope.fill") {
            TextField("account.email", text: $correo)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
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
    private var campoNumeroEstudiante: some View {
        campo(icono: "number") {
            TextField(
                "account.student_number",
                text: $numeroEstudiante
            )
            .keyboardType(.numberPad)
            .textContentType(.username)
            .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionNumeroEstudiante: some View {
        if !numeroEstudianteLimpio.isEmpty &&
            !numeroEstudianteValido {
            mensajeError("account.invalid_student_number")
        }
    }
    private var seguridad: some View {
        Section {
            Group {
                campoContrasena
                if !contrasena.isEmpty && !contrasenaValida {
                    if contrasena.unicodeScalars.count < 8 {
                        mensajeError("account.password_minimum_length")
                    } else {
                        mensajeError(
                            "La contraseña debe tener entre 8 y 128 caracteres y no puede contener solamente espacios."
                        )
                    }
                }
                campoRepetirContrasena
                if !repetirContrasena.isEmpty &&
                    !contrasenasCoinciden {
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
        }
    }
    private var campoContrasena: some View {
        campo(icono: "lock.fill") {
            SecureField(
                "account.password",
                text: $contrasena
            )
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
                .foregroundStyle(tema.principal)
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
    private var seccionCrearCuenta: some View {
        Section {
            botonCrearCuenta
                .listRowBackground(Color.clear)
                .listRowInsets(
                    EdgeInsets(
                        top: 8,
                        leading: 0,
                        bottom: 8,
                        trailing: 0
                    )
                )
                .listRowSeparator(.hidden)
        }
    }
    private var botonCrearCuenta: some View {
        Button {
            guard formularioValido else {
                return
            }
            mostrarConfirmacion = true
        } label: {
            etiquetaCrearCuenta
        }
        .buttonStyle(.plain)
        .disabled(!formularioValido)
    }
    private var etiquetaCrearCuenta: some View {
        HStack(spacing: 12) {
            if cargando {
                ProgressView()
                    .tint(.white)
            } else {
                Image(systemName: "person.badge.plus")
                    .accessibilityHidden(true)
            }
            Text("account.create_account")
        }
        .font(.headline)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 12)
        .background(tema.principal)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .opacity(formularioValido || cargando ? 1 : 0.45)
        .shadow(
            color: formularioValido ? tema.sombra : .clear,
            radius: 6,
            x: 0,
            y: 3
        )
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
    @MainActor
    private func crearCuenta() {
        guard formularioValido else {
            return
        }
        cargando = true
        detalleError = nil
        let peticion = PeticionRegistroAPI(
            nombre: nombreLimpio,
            apellidos: apellidosLimpios,
            nombreUsuario: numeroEstudianteLimpio,
            correo: correoLimpio,
            contrasena: contrasena
        )
        Task {
            await registrarCuenta(peticion)
        }
    }
    @MainActor
    private func registrarCuenta(
        _ peticion: PeticionRegistroAPI
    ) async {
        defer {
            cargando = false
        }
        do {
            let _: RespuestaUsuarioAPI =
                try await ClienteAPI.compartido.enviar(
                    "/auth/registro",
                    cuerpo: peticion
                )
            cuentaCreada = true
        } catch {
            detalleError = error.localizedDescription
            mostrarError = true
            return
        }
        do {
            try await sesionUsuario.iniciarSesion(
                correo: peticion.correo,
                contrasena: peticion.contrasena
            )
            contrasena = ""
            repetirContrasena = ""
            ruta = [.principal]
        } catch {
            contrasena = ""
            repetirContrasena = ""
            detalleError = "La cuenta se ha creado correctamente, pero no se ha podido iniciar sesión automáticamente. Accede con tus credenciales."
            mostrarError = true
        }
    }
}
#Preview("Modo claro") {
    NavigationStack {
        CrearCuenta(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        CrearCuenta(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    NavigationStack {
        CrearCuenta(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .environment(\.dynamicTypeSize, .accessibility3)
}
