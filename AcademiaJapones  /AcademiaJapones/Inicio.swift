import SwiftUI
enum Ruta: Hashable {
    case iniciarSesion
    case principal
    case chats
    case perfil
    case tareas
    case gestionClases
    case gestionUsuarios
    case misClases
    case juegos
    case ranking
}
@main
struct Inicio: App {
    @StateObject private var datosTareas = DatosTareas(cargarEjemplos: false)
    @StateObject private var sesionUsuario = SesionUsuario()
    @StateObject private var datosJuegos = DatosJuegos()
    var body: some Scene {
        WindowGroup {
            VistaRaiz()
                .environmentObject(datosTareas)
                .environmentObject(sesionUsuario)
                .environmentObject(datosJuegos)
        }
    }
}
struct VistaRaiz: View {
    @AppStorage("idioma") private var idioma = "es"
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.scenePhase) private var scenePhase
    @State private var ruta: [Ruta] = []
    private let tema = TemaApp()
    var body: some View {
        contenidoRaiz
            .environment(
                \.locale,
                Locale(identifier: idioma)
            )
            .tint(tema.principal)
            .task {
                await recuperarSesionGuardada()
            }
            .task(id: sesionUsuario.fechaExpiracion) {
                await vigilarCaducidad()
            }
            .onChange(of: scenePhase) { _, fase in
                if fase == .active {
                    comprobarCaducidad()
                }
            }
            .alert(
                "Aviso de cierre de sesión",
                isPresented: Binding(
                    get: {
                        sesionUsuario.errorCierreSesion != nil
                    },
                    set: { presentado in
                        if !presentado {
                            sesionUsuario.limpiarAvisoCierreSesion()
                        }
                    }
                )
            ) {
                Button("common.close", role: .cancel) {
                    sesionUsuario.limpiarAvisoCierreSesion()
                }
            } message: {
                Text(
                    verbatim: sesionUsuario.errorCierreSesion ?? ""
                )
            }
    }
    @ViewBuilder
    private var contenidoRaiz: some View {
        switch sesionUsuario.estadoRecuperacion {
        case .pendiente, .recuperando:
            pantallaCarga
        case .error(let detalle):
            pantallaError(detalle)
        case .listo:
            if sesionUsuario.sesionIniciada &&
                sesionUsuario.debeCambiarContrasena {
                navegacionRestringida
            } else {
                navegacionPrincipal
            }
        }
    }
    @MainActor
    private func recuperarSesionGuardada() async {
        await sesionUsuario.recuperarSesion()
        if sesionUsuario.sesionIniciada {
            ruta = [.principal]
        }
    }
    private func comprobarCaducidad() {
        if sesionUsuario.comprobarCaducidad() {
            ruta = [.iniciarSesion]
        }
    }
    @MainActor
    private func vigilarCaducidad() async {
        guard let fecha = sesionUsuario.fechaExpiracion else {
            return
        }
        let segundos = fecha.timeIntervalSinceNow
        if segundos > 0 {
            do {
                try await Task.sleep(
                    for: .seconds(segundos)
                )
            } catch {
                return
            }
        }
        guard !Task.isCancelled,
              sesionUsuario.fechaExpiracion == fecha else {
            return
        }
        comprobarCaducidad()
    }
    private var pantallaCarga: some View {
        VStack(spacing: 18) {
            identidadAcademia
            ProgressView()
                .tint(tema.principal)
                .padding(.top, 16)
            Text("Comprobando sesión...")
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo.ignoresSafeArea()
        }
    }
    private func pantallaError(
        _ detalle: String
    ) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                identidadAcademia
                Image(systemName: "exclamationmark.shield")
                    .font(.system(size: 42, weight: .medium))
                    .foregroundStyle(tema.principal)
                    .padding(.top, 12)
                    .accessibilityHidden(true)
                Text("No se pudo recuperar la sesión")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                Text(verbatim: detalle)
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task {
                        await recuperarSesionGuardada()
                    }
                } label: {
                    Label(
                        "Reintentar",
                        systemImage: "arrow.clockwise"
                    )
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(tema.principal)
                    .clipShape(
                        RoundedRectangle(cornerRadius: 18)
                    )
                }
                .buttonStyle(.plain)
                Button {
                    sesionUsuario.descartarSesionGuardada()
                    ruta = [.iniciarSesion]
                } label: {
                    Label(
                        "Iniciar otra sesión",
                        systemImage: "person.crop.circle"
                    )
                    .font(.subheadline)
                    .foregroundStyle(tema.principal)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                Text("Se necesita una conexión con el servidor para validar la sesión.")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                SelectorIdioma()
            }
            .padding(28)
            .frame(maxWidth: 450)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo.ignoresSafeArea()
        }
    }
    private var identidadAcademia: some View {
        VStack(spacing: 12) {
            Text("愛理教室")
                .font(.system(
                    size: 38,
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
            Text(verbatim: "❀")
                .font(.system(size: 28))
                .foregroundStyle(tema.principal)
                .accessibilityHidden(true)
        }
    }
    private var navegacionRestringida: some View {
        NavigationStack {
            CambiarContrasena(ruta: $ruta)
                .navigationBarBackButtonHidden(true)
        }
    }
    private var navegacionPrincipal: some View {
        NavigationStack(path: $ruta) {
            ContentView()
                .navigationDestination(for: Ruta.self) { destino in
                    vistaDestino(destino)
                }
        }
    }
    @ViewBuilder
    private func vistaDestino(
        _ destino: Ruta
    ) -> some View {
        switch destino {
        case .iniciarSesion:
            IniciarSesion(ruta: $ruta)
        default:
            if sesionUsuario.accesoCompleto {
                destinoProtegido(destino)
            } else {
                IniciarSesion(ruta: $ruta)
            }
        }
    }
    @ViewBuilder
    private func destinoProtegido(
        _ destino: Ruta
    ) -> some View {
        switch destino {
        case .iniciarSesion:
            IniciarSesion(ruta: $ruta)
        case .principal:
            PantallaPrincipal()
                .navigationBarBackButtonHidden(true)
        case .chats:
            destinoChats
        case .perfil:
            Perfil(ruta: $ruta)
        case .tareas:
            destinoTareas
        case .gestionClases:
            destinoGestionClases
        case .gestionUsuarios:
            destinoGestionUsuarios
        case .misClases:
            destinoMisClases
        case .juegos:
            destinoJuegos
        case .ranking:
            destinoRanking
        }
    }
    @ViewBuilder
    private var destinoChats: some View {
        if sesionUsuario.esAlumno ||
            sesionUsuario.esProfesor {
            ListaChats()
        } else {
            accesoNoPermitido
        }
    }
    @ViewBuilder
    private var destinoTareas: some View {
        if let usuario = sesionUsuario.usuarioActual {
            switch usuario.rol {
            case .alumno:
                ListaTareas()
            case .profesor:
                ListaTareasProfesor()
            case .administrador:
                accesoNoPermitido
            }
        } else {
            IniciarSesion(ruta: $ruta)
        }
    }
    @ViewBuilder
    private var destinoGestionClases: some View {
        if sesionUsuario.puedeGestionarClases {
            ListaClasesAdministrador()
        } else {
            accesoNoPermitido
        }
    }
    @ViewBuilder
    private var destinoGestionUsuarios: some View {
        if sesionUsuario.accesoCompleto &&
            sesionUsuario.puedeGestionarUsuarios {
            ListaUsuarios()
        } else {
            accesoNoPermitido
        }
    }
    @ViewBuilder
    private var destinoMisClases: some View {
        if let usuario = sesionUsuario.usuarioActual {
            switch usuario.rol {
            case .alumno:
                ListaClasesAlumno()
            case .profesor:
                ListaClasesProfesor()
            case .administrador:
                accesoNoPermitido
            }
        } else {
            IniciarSesion(ruta: $ruta)
        }
    }
    @ViewBuilder
    private var destinoJuegos: some View {
        if sesionUsuario.esAlumno,
           sesionUsuario.usuarioID != nil {
            Juegos()
        } else {
            accesoNoPermitido
        }
    }
    @ViewBuilder
    private var destinoRanking: some View {
        if sesionUsuario.esAlumno,
           sesionUsuario.usuarioID != nil {
            Ranking()
        } else {
            accesoNoPermitido
        }
    }
    private var accesoNoPermitido: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo.ignoresSafeArea()
        }
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}
