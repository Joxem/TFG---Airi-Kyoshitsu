import SwiftUI
struct IniciarSesion: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Binding var ruta: [Ruta]
    @State private var correo = ""
    @State private var contrasena = ""
    @State private var cargando = false
    @State private var mensajeError: String?
    private let tema = TemaApp()
    private var correoLimpio: String {
        correo.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
    private var formularioValido: Bool {
        !correoLimpio.isEmpty &&
        !contrasena.isEmpty &&
        !cargando
    }
    var body: some View {
        GeometryReader { geometria in
            ScrollView {
                VStack(spacing: 36) {
                    cabecera
                    formularioAcceso
                }
                .padding(.horizontal, 28)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: 450)
                .frame(maxWidth: .infinity)
                .frame(
                    minHeight: geometria.size.height,
                    alignment: .top
                )
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(cargando)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
    }
    private var cabecera: some View {
        VStack(spacing: 14) {
            Text("愛理教室")
                .font(.system(size: 34, weight: .bold, design: .serif))
                .foregroundStyle(tema.principal)
            Text("AIRI KYOSHITSU")
                .font(.system(size: 12, weight: .semibold))
                .tracking(4)
                .foregroundStyle(tema.textoSecundario)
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
            Text("account.log_in")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundStyle(tema.texto)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
    }
    private var formularioAcceso: some View {
        VStack(spacing: 16) {
            campoCorreo
            campoContrasena
            botonIniciarSesion
            if let mensajeError {
                Label {
                    Text(verbatim: mensajeError)
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                }
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: 360)
    }
    private var campoCorreo: some View {
        campo(icono: "envelope.fill") {
            TextField("account.email", text: $correo)
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .disabled(cargando)
    }
    private var campoContrasena: some View {
        campo(icono: "lock.fill") {
            SecureField("account.password", text: $contrasena)
                .textContentType(.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit {
                    solicitarInicioSesion()
                }
        }
        .disabled(cargando)
    }
    private func campo<Contenido: View>(
        icono: String,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icono)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tema.principal)
                .frame(width: 28)
                .accessibilityHidden(true)
            contenido()
                .foregroundStyle(tema.texto)
        }
        .padding(18)
        .frame(minHeight: 60)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .shadow(
            color: tema.sombra,
            radius: 4,
            x: 0,
            y: 2
        )
    }
    private var botonIniciarSesion: some View {
        Button {
            solicitarInicioSesion()
        } label: {
            HStack(spacing: 12) {
                if cargando {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .accessibilityHidden(true)
                }
                Text("account.log_in")
                    .font(.headline)
            }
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
        .buttonStyle(.plain)
        .disabled(!formularioValido)
    }
    private func solicitarInicioSesion() {
        guard formularioValido else {
            return
        }
        cargando = true
        mensajeError = nil
        Task {
            await iniciarSesion()
        }
    }
    @MainActor
    private func iniciarSesion() async {
        defer {
            cargando = false
        }
        do {
            try await sesionUsuario.iniciarSesion(
                correo: correoLimpio,
                contrasena: contrasena
            )
            contrasena = ""
            ruta = [.principal]
        } catch {
            mensajeError = error.localizedDescription
        }
    }
}
#Preview("Modo claro") {
    NavigationStack {
        IniciarSesion(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        IniciarSesion(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    NavigationStack {
        IniciarSesion(ruta: .constant([]))
    }
    .environmentObject(SesionUsuario())
    .environment(\.dynamicTypeSize, .accessibility3)
}
