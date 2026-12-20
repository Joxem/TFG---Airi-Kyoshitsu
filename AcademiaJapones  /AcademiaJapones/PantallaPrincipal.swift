import SwiftUI
import Combine
struct PantallaPrincipal: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var tokenContador: String?
    @State private var mensajesNoLeidos = 0
    @State private var revisionContador = 0
    private var claveActualizacionContador: String? {
        claveContador.map { "\($0):\(revisionContador)" }
    }
    private var claveContador: String? {
        guard visible, scenePhase == .active, sesionUsuario.accesoCompleto,
              sesionUsuario.esAlumno || sesionUsuario.esProfesor,
              !ServicioUsuariosAPI.esVistaPrevia else { return nil }
        return sesionUsuario.tokenAcceso
    }
    private var clavePrecargaConversaciones: String? {
        claveContador.map { "\($0):\(contadorVisible):\(revisionContador)" }
    }
    private var contadorVisible: Int {
        guard sesionUsuario.accesoCompleto else { return 0 }
        // El resumen de sesión también permite restaurar el contador si SwiftUI
        // recrea el menú o no entrega la notificación a una vista fuera de pantalla.
        if let total = sesionUsuario.cacheTotalMensajeria { return total }
        return tokenContador != nil && tokenContador == sesionUsuario.tokenAcceso ? mensajesNoLeidos : 0
    }
    private let tema = TemaApp()
    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [
                GridItem(.flexible())
            ]
        }
        return [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ]
    }
    private var colorJuegos: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var colorTareas: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.78, blue: 0.60)
            : Color(red: 0.34, green: 0.48, blue: 0.33)
    }
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var colorRanking: Color {
        colorScheme == .dark
            ? Color(red: 0.90, green: 0.74, blue: 0.39)
            : Color(red: 0.64, green: 0.48, blue: 0.16)
    }
    private var colorClases: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var colorUsuarios: Color {
        colorScheme == .dark
            ? Color(red: 0.55, green: 0.76, blue: 0.79)
            : Color(red: 0.30, green: 0.52, blue: 0.55)
    }
    var body: some View {
        Group {
            if let usuario = sesionUsuario.usuarioActual {
                contenidoPrincipal(usuario)
            } else {
                ContentUnavailableView(
                    "common.access_denied",
                    systemImage: "lock.shield",
                    description: Text("common.insufficient_permissions")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationTitle("愛理教室")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .tint(tema.principal)
        .onAppear {
            if let token = sesionUsuario.tokenAcceso, sesionUsuario.accesoCompleto {
                tokenContador = token
                mensajesNoLeidos = sesionUsuario.cacheTotalMensajeria ?? 0
            }
            visible = true
        }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: AvisoLecturaMensajeria.nombre)) { notificacion in
            guard let aviso = notificacion.object as? AvisoLecturaMensajeria,
                  sesionUsuario.accesoCompleto, aviso.usuarioID == sesionUsuario.usuarioID else { return }
            // El total se calcula en la misma transacción de lectura de FastAPI.
            if let total = aviso.totalMensajesNoLeidos, let token = sesionUsuario.tokenAcceso {
                tokenContador = token
                sesionUsuario.cacheTotalMensajeria = max(0, total)
                mensajesNoLeidos = max(0, total)
            }
            // Invalida cualquier consulta previa y revalida al volver al menú.
            revisionContador &+= 1
        }
        .task(id: claveActualizacionContador) { await actualizarContadorMientrasVisible() }
        .task(id: clavePrecargaConversaciones) { await precargarConversaciones() }
    }
    @MainActor private func actualizarContadorMientrasVisible() async {
        guard let token = claveContador, let clave = claveActualizacionContador else { return }
        if tokenContador != token {
            mensajesNoLeidos = sesionUsuario.cacheTotalMensajeria ?? 0
            tokenContador = token
        }
        while !Task.isCancelled, claveActualizacionContador == clave {
            do {
                let estadisticas = try await ServicioMensajeriaAPI.consultarEstadisticas(token: token)
                guard !Task.isCancelled, claveActualizacionContador == clave else { return }
                sesionUsuario.cacheTotalMensajeria = max(0, estadisticas.mensajesNoLeidos)
                mensajesNoLeidos = max(0, estadisticas.mensajesNoLeidos)
            } catch {
                // Conservar el último contador confirmado de esta misma sesión.
                guard !Task.isCancelled, claveActualizacionContador == clave else { return }
            }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }
    // Precarga la primera página mientras se muestra el menú, sin bloquearlo.
    @MainActor private func precargarConversaciones() async {
        guard let token = claveContador, let clave = clavePrecargaConversaciones else { return }
        do {
            let pagina = try await ServicioMensajeriaAPI.listarConversaciones(limite: 100, token: token)
            guard !Task.isCancelled, clavePrecargaConversaciones == clave,
                  sesionUsuario.tokenAcceso == token else { return }
            // Si hay más de 100 conversaciones, conservar las páginas antiguas ya cargadas.
            let ids = Set(pagina.map(\.id))
            let resto = pagina.count == 100
                ? (sesionUsuario.cacheConversacionesMensajeria ?? []).filter { !ids.contains($0.id) }
                : []
            sesionUsuario.cacheConversacionesMensajeria = pagina + resto
        } catch { /* La lista reintentará al abrirse; conservar el último resumen. */ }
    }
    private func contenidoPrincipal(
        _ usuario: Usuario
    ) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                identidadAcademia
                cabeceraUsuario(usuario)
                LazyVGrid(columns: columns, spacing: 16) {
                    switch usuario.rol {
                    case .alumno:
                        menuAlumno
                    case .profesor:
                        menuProfesor
                    case .administrador:
                        menuAdministrador
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
    private var identidadAcademia: some View {
        VStack(spacing: 8) {
            Text("愛理教室")
                .font(.system(size: 36, weight: .bold, design: .serif))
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
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
    private func cabeceraUsuario(
        _ usuario: Usuario
    ) -> some View {
        NavigationLink(value: Ruta.perfil) {
            HStack(spacing: 16) {
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
                distribucion {
                    FotoPerfil(
                        foto: usuario.fotoPerfil,
                        tamaño: 70
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(tema.borde, lineWidth: 2)
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(usuario.nombreCompleto)
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundStyle(tema.texto)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Label(
                            tituloRol(usuario.rol),
                            systemImage: iconoRol(usuario.rol)
                        )
                        .font(.subheadline)
                        .foregroundStyle(tema.textoSecundario)
                        Text("main.view_profile")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(
                                colorScheme == .dark
                                    ? tema.texto
                                    : tema.principal
                            )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tema.principal)
                    .accessibilityHidden(true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(tema.borde, lineWidth: 1)
            }
            .shadow(
                color: tema.sombra,
                radius: 8,
                x: 0,
                y: 4
            )
            .contentShape(RoundedRectangle(cornerRadius: 22))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
    private var menuAlumno: some View {
        Group {
            enlaceTarjeta(
                destino: .juegos,
                titulo: "main.games",
                icono: "gamecontroller.fill",
                color: colorJuegos
            )
            enlaceTarjeta(
                destino: .tareas,
                titulo: "main.tasks",
                icono: "doc.text.fill",
                color: colorTareas
            )
            enlaceTarjeta(
                destino: .chats,
                titulo: "main.chat",
                icono: "message.fill",
                color: colorChats
            )
            enlaceTarjeta(
                destino: .ranking,
                titulo: "main.ranking",
                icono: "trophy.fill",
                color: colorRanking
            )
            enlaceTarjeta(
                destino: .misClases,
                titulo: "main.my_classes",
                icono: "books.vertical.fill",
                color: colorClases
            )
        }
    }
    private var menuProfesor: some View {
        Group {
            enlaceTarjeta(
                destino: .misClases,
                titulo: "main.my_classes",
                icono: "books.vertical.fill",
                color: colorClases
            )
            enlaceTarjeta(
                destino: .tareas,
                titulo: "main.tasks",
                icono: "doc.text.fill",
                color: colorTareas
            )
            enlaceTarjeta(
                destino: .chats,
                titulo: "main.chat",
                icono: "message.fill",
                color: colorChats
            )
        }
    }
    private var menuAdministrador: some View {
        Group {
            enlaceTarjeta(
                destino: .gestionClases,
                titulo: "main.manage_classes",
                icono: "books.vertical.fill",
                color: colorClases
            )
            enlaceTarjeta(
                destino: .gestionUsuarios,
                titulo: "main.manage_users",
                icono: "person.2.fill",
                color: colorUsuarios
            )
        }
    }
    private func enlaceTarjeta(
        destino: Ruta,
        titulo: LocalizedStringKey,
        icono: String,
        color: Color
    ) -> some View {
        NavigationLink(value: destino) {
            tarjeta(
                titulo: titulo,
                icono: icono,
                color: color,
                noLeidos: destino == .chats ? contadorVisible : 0
            )
        }
        .buttonStyle(.plain)
    }
    private func tarjeta(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color,
        noLeidos: Int = 0
    ) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 72, height: 72)
                Image(systemName: icono)
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            if noLeidos > 0 {
                Text(noLeidos.formatted())
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(tema.principal)
                    .clipShape(Capsule())
                    .accessibilityLabel(Text("chat.unread_messages"))
                    .accessibilityValue(Text(noLeidos.formatted()))
            }
            Text(titulo)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(tema.texto)
                .multilineTextAlignment(.center)
                .frame(minHeight: 40)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .shadow(
            color: tema.sombra,
            radius: 6,
            x: 0,
            y: 3
        )
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
    private func tituloRol(
        _ rol: RolUsuario
    ) -> LocalizedStringKey {
        switch rol {
        case .alumno:
            return "common.student"
        case .profesor:
            return "common.teacher"
        case .administrador:
            return "common.administrator"
        }
    }
    private func iconoRol(
        _ rol: RolUsuario
    ) -> String {
        switch rol {
        case .alumno:
            return "graduationcap.fill"
        case .profesor:
            return "person.crop.rectangle"
        case .administrador:
            return "person.badge.key.fill"
        }
    }
}
#Preview("Alumno") {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        PantallaPrincipal()
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        PantallaPrincipal()
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .preferredColorScheme(.dark)
}
#Preview("Profesor") {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        PantallaPrincipal()
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
}
#Preview("Administrador") {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: Usuario.administradorEjemplo)
    return NavigationStack {
        PantallaPrincipal()
            .navigationDestination(for: Ruta.self) { destino in
                switch destino {
                case .gestionClases:
                    ListaClasesAdministrador()
                case .gestionUsuarios:
                    ListaUsuarios()
                case .perfil:
                    Perfil(ruta: .constant([]))
                default:
                    EmptyView()
                }
            }
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
}
#Preview("Alumno - Accesibilidad") {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        PantallaPrincipal()
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Sin sesión") {
    NavigationStack {
        PantallaPrincipal()
    }
    .environmentObject(SesionUsuario())
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
}
