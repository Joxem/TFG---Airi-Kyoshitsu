import SwiftUI
import Foundation

struct CambiarContrasena: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Binding var ruta: [Ruta]
    @State private var contrasenaActual = ""
    @State private var contrasenaNueva = ""
    @State private var repetirContrasena = ""
    @State private var cargando = false
    @State private var mostrarConfirmacion = false
    @State private var mostrarError = false
    @State private var detalleError: LocalizedStringKey = "account.password_change.failed"
    private let tema = TemaApp()
    private var obligatorio: Bool {
        sesionUsuario.debeCambiarContrasena
    }
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var contrasenaValida: Bool {
        (8...128).contains(contrasenaNueva.unicodeScalars.count) &&
        !contrasenaNueva.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }
    private var contrasenasDiferentes: Bool {
        contrasenaActual != contrasenaNueva
    }
    private var contrasenasCoinciden: Bool {
        contrasenaNueva == repetirContrasena
    }
    private var formularioValido: Bool {
        sesionUsuario.tokenAcceso != nil &&
        !contrasenaActual.isEmpty &&
        contrasenaActual.unicodeScalars.count <= 128 &&
        contrasenaValida &&
        contrasenasDiferentes &&
        contrasenasCoinciden &&
        !cargando
    }
    var body: some View {
        vistaConAlertas
    }
    private var formulario: some View {
        Form {
            seccionCabecera
            seccionSeguridad
            seccionConfirmacion
            if obligatorio {
                seccionCerrarSesion
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .disabled(cargando)
    }
    private var vistaConNavegacion: some View {
        formulario
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(obligatorio || cargando)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
    }
    private var vistaConAlertas: some View {
        vistaConNavegacion
            .alert(
                "Confirmar cambio de contraseña",
                isPresented: $mostrarConfirmacion
            ) {
                Button("Cambiar contraseña") {
                    solicitarCambio()
                }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("Se cerrarán todas tus sesiones y deberás volver a iniciar sesión con tu nueva contraseña.")
            }
            .alert(
                "Error al cambiar la contraseña",
                isPresented: $mostrarError
            ) {
                Button("common.close", role: .cancel) {}
            } message: {
                Text(detalleError)
            }
    }
    private var seccionCabecera: some View {
        Section {
            VStack(spacing: 14) {
                Text("愛理教室")
                    .font(.system(
                        size: 34,
                        weight: .bold,
                        design: .serif
                    ))
                    .foregroundStyle(tema.principal)
                Text("AIRI KYOSHITSU")
                    .font(.system(
                        size: 12,
                        weight: .semibold
                    ))
                    .tracking(4)
                    .foregroundStyle(tema.textoSecundario)
                separadorDecorativo
                Text("Cambiar contraseña")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if obligatorio {
                    Text("Por seguridad, debes establecer una contraseña personal antes de continuar.")
                        .font(.subheadline)
                        .foregroundStyle(tema.textoSecundario)
                        .multilineTextAlignment(.center)
                }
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
    private var seccionSeguridad: some View {
        Section {
            Group {
                campoContrasenaActual
                campoContrasenaNueva
                validacionContrasenaNueva
                campoRepetirContrasena
                validacionCoincidencia
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            Label(
                "account.security",
                systemImage: "lock.shield"
            )
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(tema.textoSecundario)
            .textCase(nil)
        } footer: {
            Text("La contraseña debe tener entre 8 y 128 caracteres y ser diferente de la actual.")
                .foregroundStyle(tema.textoSecundario)
        }
    }
    private var campoContrasenaActual: some View {
        campo(icono: "lock.fill") {
            SecureField(
                "Contraseña actual",
                text: $contrasenaActual
            )
            .textContentType(.password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }
    private var campoContrasenaNueva: some View {
        campo(icono: "lock.rotation") {
            SecureField(
                "Nueva contraseña",
                text: $contrasenaNueva
            )
            .textContentType(.newPassword)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }
    private var campoRepetirContrasena: some View {
        campo(icono: "lock.shield.fill") {
            SecureField(
                "Repetir nueva contraseña",
                text: $repetirContrasena
            )
            .textContentType(.newPassword)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }
    @ViewBuilder
    private var validacionContrasenaNueva: some View {
        if !contrasenaNueva.isEmpty {
            if !contrasenaValida {
                mensajeValidacion(
                    "Introduce una contraseña válida de entre 8 y 128 caracteres."
                )
            } else if !contrasenasDiferentes {
                mensajeValidacion(
                    "La contraseña nueva debe ser diferente de la actual."
                )
            }
        }
    }
    @ViewBuilder
    private var validacionCoincidencia: some View {
        if !repetirContrasena.isEmpty &&
            !contrasenasCoinciden {
            mensajeValidacion(
                "account.passwords_do_not_match"
            )
        }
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
    private func mensajeValidacion(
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
    private var seccionConfirmacion: some View {
        Section {
            botonCambiarContrasena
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
    private var botonCambiarContrasena: some View {
        Button {
            mostrarConfirmacion = true
        } label: {
            HStack(spacing: 12) {
                if cargando {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "lock.shield")
                        .accessibilityHidden(true)
                }
                Text("Cambiar contraseña")
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
            .background(tema.principal)
            .clipShape(
                RoundedRectangle(cornerRadius: 18)
            )
            .opacity(formularioValido || cargando ? 1 : 0.45)
            .shadow(
                color: formularioValido ? tema.sombra : .clear,
                radius: 6,
                x: 0,
                y: 3
            )
        }
        .buttonStyle(.plain)
        .disabled(!formularioValido)
    }
    private var seccionCerrarSesion: some View {
        Section {
            Button(role: .destructive) {
                limpiarCampos()
                sesionUsuario.cerrarSesion()
                ruta = [.iniciarSesion]
            } label: {
                Label(
                    "Cerrar sesión",
                    systemImage: "rectangle.portrait.and.arrow.right"
                )
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(tema.tarjeta)
        }
    }
    private func solicitarCambio() {
        guard formularioValido else {
            return
        }
        cargando = true
        detalleError = "account.password_change.failed"
        Task {
            await cambiarContrasena()
        }
    }
    @MainActor
    private func cambiarContrasena() async {
        defer {
            cargando = false
        }
        do {
            try await sesionUsuario.cambiarContrasena(
                contrasenaActual: contrasenaActual,
                contrasenaNueva: contrasenaNueva
            )
            limpiarCampos()
            ruta = [.iniciarSesion]
        } catch {
            if !sesionUsuario.sesionIniciada {
                limpiarCampos()
                ruta = [.iniciarSesion]
            } else {
                detalleError = mensajeErrorCambio(error)
                mostrarError = true
            }
        }
    }
    private func mensajeErrorCambio(_ error: Error) -> LocalizedStringKey {
        if let errorAPI = error as? ErrorAPI {
            switch errorAPI {
            case .errorHTTP(let codigo, let detalle):
                switch codigo {
                case 400:
                    switch detalle {
                    case "La contraseña actual es incorrecta":
                        return "account.password_change.incorrect_current"
                    case "La contraseña nueva debe ser diferente de la actual":
                        return "La contraseña nueva debe ser diferente de la actual."
                    default:
                        return "account.password_change.invalid_request"
                    }
                case 403:
                    return "account.password_change.forbidden"
                case 409:
                    return "account.password_change.conflict"
                case 422:
                    return "account.password_change.invalid_request"
                default:
                    return "account.password_change.failed"
                }
            case .urlInvalida, .respuestaInvalida, .decodificacion:
                return "account.password_change.failed"
            case .conexion:
                return "account.password_change.connection"
            }
        }
        if error is URLError {
            return "account.password_change.connection"
        }
        return "account.password_change.failed"
    }
    private func limpiarCampos() {
        contrasenaActual = ""
        contrasenaNueva = ""
        repetirContrasena = ""
    }
}
#Preview("Modo claro") {
    NavigationStack {
        CambiarContrasena(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        CambiarContrasena(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    NavigationStack {
        CambiarContrasena(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .environment(\.dynamicTypeSize, .accessibility3)
}
