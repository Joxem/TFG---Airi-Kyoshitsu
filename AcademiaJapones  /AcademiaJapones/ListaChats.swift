import SwiftUI
import Combine

enum TipoUsuario {
    case profesor
    case alumno
    var titulo: LocalizedStringKey {
        switch self {
        case .profesor:
            return "chat.teacher"
        case .alumno:
            return "chat.student"
        }
    }
}
struct Contacto: Identifiable, Hashable {
    let id: UUID
    let nombre: String
    let tipo: TipoUsuario
    let ultimoMensaje: String
    let fechaUltimoMensaje: Date?
    var mensajesNoLeidos: Int
    let colorAvatar: Color
    let conversacionID: UUID?
    let fechaCreacion: Date?
    let puedeEnviar: Bool
    init(
        id: UUID = UUID(),
        nombre: String,
        tipo: TipoUsuario,
        ultimoMensaje: String = "",
        fechaUltimoMensaje: Date? = nil,
        mensajesNoLeidos: Int = 0,
        colorAvatar: Color = .blue,
        conversacionID: UUID? = nil,
        fechaCreacion: Date? = nil,
        puedeEnviar: Bool = true
    ) {
        self.id = id
        self.nombre = nombre
        self.tipo = tipo
        self.ultimoMensaje = ultimoMensaje
        self.fechaUltimoMensaje = fechaUltimoMensaje
        self.mensajesNoLeidos = mensajesNoLeidos
        self.colorAvatar = colorAvatar
        self.conversacionID = conversacionID
        self.fechaCreacion = fechaCreacion
        self.puedeEnviar = puedeEnviar
    }
    init(api: RespuestaContactoAPI, conversacion: RespuestaConversacionAPI? = nil) {
        self.init(
            id: api.id,
            nombre: api.nombreCompleto,
            tipo: api.rol == .profesor ? .profesor : .alumno,
            ultimoMensaje: conversacion?.ultimoMensaje?.texto ?? "",
            fechaUltimoMensaje: conversacion?.ultimoMensaje?.fechaEnvio,
            mensajesNoLeidos: conversacion?.mensajesNoLeidos ?? 0,
            colorAvatar: api.rol == .profesor ? .blue : .purple,
            conversacionID: conversacion?.id,
            fechaCreacion: conversacion?.fechaCreacion,
            puedeEnviar: conversacion?.puedeEnviar ?? true
        )
    }
    static func == (lhs: Contacto, rhs: Contacto) -> Bool {
        lhs.id == rhs.id
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
enum FiltroChat: String, CaseIterable {
    case todos
    case profesores
    case alumnos
    var titulo: LocalizedStringKey {
        switch self {
        case .todos:
            return "chat.all"
        case .profesores:
            return "chat.teachers"
        case .alumnos:
            return "chat.students"
        }
    }
    func admite(_ contacto: Contacto) -> Bool {
        switch self {
        case .todos:
            return true
        case .profesores:
            return contacto.tipo == .profesor
        case .alumnos:
            return contacto.tipo == .alumno
        }
    }
}
enum DatosChat {
    static let contactos: [Contacto] = [
        Contacto(
            nombre: "田中先生",
            tipo: .profesor,
            ultimoMensaje: "明日の授業について",
            fechaUltimoMensaje: Date().addingTimeInterval(-1800),
            mensajesNoLeidos: 2,
            colorAvatar: .blue
        ),
        Contacto(
            nombre: "María García",
            tipo: .alumno,
            ultimoMensaje: "¡Muchas gracias!",
            fechaUltimoMensaje: Date().addingTimeInterval(-7200),
            mensajesNoLeidos: 0,
            colorAvatar: .purple
        ),
        Contacto(
            nombre: "佐藤先生",
            tipo: .profesor,
            ultimoMensaje: "宿題を確認しました",
            fechaUltimoMensaje: Calendar.current.date(
                byAdding: .day,
                value: -1,
                to: Date()
            ),
            mensajesNoLeidos: 1,
            colorAvatar: .orange
        ),
        Contacto(
            nombre: "Carlos López",
            tipo: .alumno,
            ultimoMensaje: "¿Cuándo es el examen?",
            fechaUltimoMensaje: Calendar.current.date(
                byAdding: .day,
                value: -2,
                to: Date()
            ),
            mensajesNoLeidos: 0,
            colorAvatar: .green
        ),
        Contacto(
            nombre: "山田花子",
            tipo: .alumno,
            ultimoMensaje: "ありがとうございます！",
            fechaUltimoMensaje: Calendar.current.date(
                byAdding: .month,
                value: -1,
                to: Date()
            ),
            mensajesNoLeidos: 0,
            colorAvatar: .pink
        ),
        Contacto(
            nombre: "鈴木先生",
            tipo: .profesor,
            colorAvatar: .indigo
        ),
        Contacto(
            nombre: "Lucía Fernández",
            tipo: .alumno,
            colorAvatar: .teal
        )
    ]
}
struct ListaChats: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var busqueda = ""
    @State private var filtroSeleccionado: FiltroChat = .todos
    @State private var mostrarNuevaConversacion = false
    @EnvironmentObject private var sesion: SesionUsuario
    @Environment(\.scenePhase) private var scenePhase
    @State private var contactos: [Contacto] = []
    @State private var propietarioToken: String?
    @State private var cargando = false
    @State private var errorCarga = false
    @State private var cargaInicialRealizada = false
    @State private var visible = false
    @State private var revisionLectura = 0
    @State private var idCarga = UUID()
    private var vistaPrevia: Bool { ServicioUsuariosAPI.esVistaPrevia }
    @State private var conversacionesIniciadas: Set<UUID> = []
    private var claveSincronizacion: String? {
        guard visible, scenePhase == .active, !mostrarNuevaConversacion, sesion.accesoCompleto, !vistaPrevia else { return nil }
        return sesion.tokenAcceso
    }
    private let tema = TemaApp()
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var conversacionesExistentes: [Contacto] {
        if vistaPrevia {
            return DatosChat.contactos.filter {
                $0.fechaUltimoMensaje != nil || conversacionesIniciadas.contains($0.id)
            }
        }
        guard sesion.accesoCompleto, let token = sesion.tokenAcceso else { return [] }
        if propietarioToken == token { return contactos }
        return (sesion.cacheConversacionesMensajeria ?? []).map { Contacto(api: $0.contacto, conversacion: $0) }
    }
    private var cargaConfirmada: Bool {
        vistaPrevia || (sesion.accesoCompleto && propietarioToken != nil &&
                        propietarioToken == sesion.tokenAcceso && cargaInicialRealizada)
    }
    private var conversaciones: [Contacto] {
        let texto = busqueda.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return conversacionesExistentes
            .filter { contacto in
                let coincideBusqueda = texto.isEmpty ||
                    contacto.nombre.localizedStandardContains(texto)
                return coincideBusqueda &&
                    filtroSeleccionado.admite(contacto)
            }
            .sorted {
                let primeraFecha = $0.fechaUltimoMensaje ?? $0.fechaCreacion ?? .distantPast
                let segundaFecha = $1.fechaUltimoMensaje ?? $1.fechaCreacion ?? .distantPast
                if primeraFecha == segundaFecha {
                    return $0.nombre.localizedStandardCompare(
                        $1.nombre
                    ) == .orderedAscending
                }
                return primeraFecha > segundaFecha
            }
    }
    var body: some View {
        vistaConNavegacion
            .sheet(isPresented: $mostrarNuevaConversacion) {
                NuevaConversacion(
                    contactos: vistaPrevia ? DatosChat.contactos : [],
                    conversacionesIniciadas: $conversacionesIniciadas
                )
                .id(sesion.tokenAcceso)
            }
            .onAppear {
                if !vistaPrevia, sesion.accesoCompleto, let token = sesion.tokenAcceso {
                    if let resumen = sesion.cacheConversacionesMensajeria {
                        contactos = resumen.map { Contacto(api: $0.contacto, conversacion: $0) }
                    } else if propietarioToken != token {
                        contactos = []
                    }
                    propietarioToken = token
                    cargaInicialRealizada = false
                    errorCarga = false
                }
                visible = true
            }
            .onDisappear {
                visible = false
                idCarga = UUID()
                cargando = false
            }
            .onChange(of: mostrarNuevaConversacion) { _, abierta in
                if abierta { idCarga = UUID(); cargando = false }
            }
            .onReceive(NotificationCenter.default.publisher(for: AvisoLecturaMensajeria.nombre)) { notificacion in
                guard let aviso = notificacion.object as? AvisoLecturaMensajeria,
                      sesion.accesoCompleto, aviso.usuarioID == sesion.usuarioID,
                      propietarioToken != nil, propietarioToken == sesion.tokenAcceso else { return }
                revisionLectura &+= 1
                // El total procede de FastAPI: puede seguir siendo mayor que cero
                // si quedan mensajes antiguos todavía no cargados en el historial.
                if let indice = contactos.firstIndex(where: { $0.conversacionID == aviso.conversacionID }) {
                    contactos[indice].mensajesNoLeidos = aviso.mensajesNoLeidos
                }
            }
            .task(id: claveSincronizacion) { await sincronizarMientrasVisible() }

    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle("main.chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .searchable(
                text: $busqueda,
                placement: .navigationBarDrawer(
                    displayMode: .always
                ),
                prompt: Text("chat.search")
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    botonNuevaConversacion
                }
            }
    }
    private var contenidoPrincipal: some View {
        VStack(spacing: 0) {
            SelectorFiltroChat(
                filtroSeleccionado: $filtroSeleccionado,
                tema: tema
            )
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
            ScrollView {
                contenidoConversaciones
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
            }
            .refreshable { await cargarConversaciones() }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }
    @MainActor private func sincronizarMientrasVisible() async {
        guard let token = claveSincronizacion else { return }
        while !Task.isCancelled, claveSincronizacion == token {
            await cargarConversaciones()
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }
    @MainActor private func cargarConversaciones() async {
        guard visible, !mostrarNuevaConversacion, !vistaPrevia, scenePhase == .active else { return }
        guard let token = sesion.tokenAcceso, sesion.accesoCompleto else {
            contactos = []; propietarioToken = nil; errorCarga = false; cargaInicialRealizada = false; return
        }
        if propietarioToken != token {
            contactos = (sesion.cacheConversacionesMensajeria ?? []).map { Contacto(api: $0.contacto, conversacion: $0) }
            propietarioToken = token; cargando = false; cargaInicialRealizada = false; errorCarga = false
        }
        guard !cargando else { return }
        cargando = true
        let peticion = UUID()
        idCarga = peticion
        let revisionInicial = revisionLectura
        defer { if propietarioToken == token && idCarga == peticion { cargando = false } }
        do {
            var resultado: [RespuestaConversacionAPI] = []
            var offset = 0
            while true {
                let pagina = try await ServicioMensajeriaAPI.listarConversaciones(
                    limite: 100, desplazamiento: offset, token: token)
                guard !Task.isCancelled, claveSincronizacion == token,
                      idCarga == peticion, revisionLectura == revisionInicial else { return }
                resultado.append(contentsOf: pagina)
                if pagina.count < 100 { break }
                offset += pagina.count
            }
            var vistos = Set<UUID>()
            let unicas = resultado.filter { vistos.insert($0.id).inserted }
            contactos = unicas.map { Contacto(api: $0.contacto, conversacion: $0) }
            sesion.cacheConversacionesMensajeria = unicas
            cargaInicialRealizada = true; errorCarga = false
        } catch {
            if !Task.isCancelled, claveSincronizacion == token, idCarga == peticion { errorCarga = true }
        }
    }
    private var contenidoConversaciones: some View {
        Group {
            if errorCarga && propietarioToken == sesion.tokenAcceso {
                VStack(spacing: 12) {
                    Text("chat.load_error")
                    Button("chat.retry") { Task { await cargarConversaciones() } }
                    if !conversacionesExistentes.isEmpty { listadoConversaciones }
                }
                .modifier(TarjetaChat(tema: tema))
            } else if !cargaConfirmada && conversacionesExistentes.isEmpty {
                // No mostrar «sin conversaciones» hasta tener una respuesta real.
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if conversacionesExistentes.isEmpty {
                avisoSinConversaciones
            } else if conversaciones.isEmpty && !cargaConfirmada {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if conversaciones.isEmpty {
                avisoSinResultados
            } else {
                listadoConversaciones
            }
        }
    }
    private var listadoConversaciones: some View {
        LazyVStack(spacing: 10) {
            ForEach(conversaciones) { contacto in
                enlaceConversacion(contacto)
            }
        }
    }
    private func enlaceConversacion(
        _ contacto: Contacto
    ) -> some View {
        NavigationLink {
            ChatView(contacto: contacto)
        } label: {
            FilaConversacion(
                contacto: contacto,
                tema: tema,
                idioma: locale.identifier
            )
        }
        .buttonStyle(.plain)
    }
    private var botonNuevaConversacion: some View {
        Button {
            mostrarNuevaConversacion = true
        } label: {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(colorChats)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("chat.new_conversation"))
    }
    private var avisoSinConversaciones: some View {
        VStack(spacing: 16) {
            AvisoVacioChat(
                titulo: "chat.no_conversations",
                icono: "bubble.left.and.bubble.right",
                tema: tema
            )
            Button {
                mostrarNuevaConversacion = true
            } label: {
                Label(
                    "chat.new_conversation",
                    systemImage: "square.and.pencil"
                )
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 16)
                .background(tema.principal)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .modifier(TarjetaChat(tema: tema, margen: 0))
    }
    private var avisoSinResultados: some View {
        AvisoVacioChat(
            titulo: "chat.no_search_results",
            icono: "magnifyingglass",
            tema: tema
        )
        .modifier(TarjetaChat(tema: tema))
    }
}
private struct SelectorFiltroChat: View {
    @Binding var filtroSeleccionado: FiltroChat
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tema: TemaApp
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                selectorMenu
            } else {
                selectorSegmentado
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private var selectorSegmentado: some View {
        Picker(
            "chat.filter",
            selection: $filtroSeleccionado
        ) {
            opciones
        }
        .pickerStyle(.segmented)
    }
    private var selectorMenu: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                "chat.filter",
                systemImage: "line.3.horizontal.decrease"
            )
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(tema.texto)
            .accessibilityHidden(true)
            Picker(
                "chat.filter",
                selection: $filtroSeleccionado
            ) {
                opciones
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(tema.texto)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("chat.filter"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var opciones: some View {
        ForEach(FiltroChat.allCases, id: \.self) { filtro in
            Text(filtro.titulo)
                .tag(filtro)
        }
    }
}
struct FilaConversacion: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let contacto: Contacto
    let tema: TemaApp
    let idioma: String
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var tieneMensajesNoLeidos: Bool {
        contacto.mensajesNoLeidos > 0
    }
    var body: some View {
        contenidoFila
            .modifier(TarjetaChat(
                tema: tema,
                margen: 14,
                colorBorde: tieneMensajesNoLeidos
                    ? colorChats.opacity(0.55)
                    : tema.borde
            ))
            .contentShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .combine)
    }
    private var contenidoFila: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return distribucion {
            AvatarContacto(
                contacto: contacto,
                tamaño: 52
            )
            .accessibilityHidden(true)
            informacionConversacion
        }
    }
    private var informacionConversacion: some View {
        VStack(alignment: .leading, spacing: 7) {
            cabeceraConversacion
            ultimaLinea
            if !contacto.puedeEnviar {
                Label("chat.read_only", systemImage: "lock")
                    .font(.caption).foregroundStyle(tema.textoSecundario)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var cabeceraConversacion: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return distribucion {
            Text(verbatim: contacto.nombre)
                .font(.headline)
                .fontWeight(
                    tieneMensajesNoLeidos
                        ? .bold
                        : .semibold
                )
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            if let fecha = contacto.fechaUltimoMensaje {
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Text(verbatim: textoFecha(fecha))
                    .font(.caption2)
                    .fontWeight(
                        tieneMensajesNoLeidos
                            ? .semibold
                            : .regular
                    )
                    .foregroundStyle(
                        tieneMensajesNoLeidos
                            ? colorChats
                            : tema.textoSecundario
                    )
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
    private var ultimaLinea: some View {
        HStack(alignment: .center, spacing: 8) {
            textoUltimoMensaje
                .font(.subheadline)
                .fontWeight(
                    tieneMensajesNoLeidos
                        ? .medium
                        : .regular
                )
                .foregroundStyle(
                    tieneMensajesNoLeidos
                        ? tema.texto
                        : tema.textoSecundario
                )
                .lineLimit(
                    dynamicTypeSize.isAccessibilitySize ? nil : 1
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            if tieneMensajesNoLeidos {
                contadorNoLeidos
            }
        }
    }
    private var textoUltimoMensaje: Text {
        if contacto.ultimoMensaje.isEmpty {
            return Text("chat.new_conversation")
        }
        return Text(verbatim: contacto.ultimoMensaje)
    }
    private var contadorNoLeidos: some View {
        Text(contacto.mensajesNoLeidos.formatted())
            .font(.caption2)
            .fontWeight(.bold)
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .frame(minWidth: 24, minHeight: 24)
            .background(tema.principal)
            .clipShape(Capsule())
            .accessibilityLabel(Text("chat.unread_messages"))
            .accessibilityValue(
                Text(contacto.mensajesNoLeidos.formatted())
            )
    }
    private func textoFecha(_ fecha: Date) -> String {
        if Calendar.current.isDateInToday(fecha) {
            return fecha.formatted(
                .dateTime
                    .hour()
                    .minute()
                    .locale(Locale(identifier: idioma))
            )
        }
        return FechaChat.texto(
            para: fecha,
            idioma: idioma
        )
    }
}
struct AvatarContacto: View {
    let contacto: Contacto
    let tamaño: CGFloat
    private var inicial: String {
        let nombre = contacto.nombre.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return nombre.isEmpty
            ? "?"
            : String(nombre.prefix(1))
    }
    var body: some View {
        ZStack {
            Circle()
                .fill(contacto.colorAvatar.gradient)
            Circle()
                .fill(Color.black.opacity(0.25))
            Text(verbatim: inicial)
                .font(.system(
                    size: tamaño * 0.4,
                    weight: .semibold,
                    design: .rounded
                ))
                .foregroundStyle(.white)
        }
        .frame(width: tamaño, height: tamaño)
        .overlay {
            Circle()
                .strokeBorder(
                    Color.white.opacity(0.18),
                    lineWidth: 1
                )
        }
        .accessibilityLabel(Text(verbatim: contacto.nombre))
    }
}
struct NuevaConversacion: View {
    let contactos: [Contacto]
    @Binding var conversacionesIniciadas: Set<UUID>
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sesion: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var busqueda = ""
    @State private var filtroSeleccionado: FiltroChat = .todos
    @State private var contactoSeleccionado: Contacto?
    @State private var contactosAPI: [Contacto] = []
    @State private var propietarioToken: String?
    @State private var cargando = false
    @State private var cargaContactosConfirmada = false
    @State private var creando = false
    @State private var errorCarga = false
    @State private var errorCreacion = false
    private var vistaPrevia: Bool { ServicioUsuariosAPI.esVistaPrevia }
    private var contactosDisponibles: [Contacto] {
        vistaPrevia ? contactos : (propietarioToken != nil && propietarioToken == sesion.tokenAcceso ? contactosAPI : [])
    }
    private let tema = TemaApp()
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var contactosFiltrados: [Contacto] {
        let texto = busqueda.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return contactosDisponibles.filter { contacto in
            let coincideBusqueda = texto.isEmpty ||
                contacto.nombre.localizedStandardContains(texto)
            return coincideBusqueda &&
                filtroSeleccionado.admite(contacto)
        }
    }
    var body: some View {
        NavigationStack {
            vistaConNavegacion
        }
        .task(id: sesion.tokenAcceso) { await cargarContactos() }
        .alert("chat.create_error", isPresented: $errorCreacion) {
            Button("chat.close", role: .cancel) { }
        }
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle("chat.new_conversation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .searchable(
                text: $busqueda,
                placement: .navigationBarDrawer(
                    displayMode: .always
                ),
                prompt: Text("chat.search")
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    botonCerrar
                }
            }
            .navigationDestination(
                item: $contactoSeleccionado
            ) { contacto in
                ChatView(contacto: contacto)
            }
    }
    private var contenidoPrincipal: some View {
        VStack(spacing: 0) {
            SelectorFiltroChat(
                filtroSeleccionado: $filtroSeleccionado,
                tema: tema
            )
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
            ScrollView {
                contenidoContactos
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
            }
            .refreshable { await cargarContactos() }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }
    private var contenidoContactos: some View {
        Group {
            if !vistaPrevia && !errorCarga && (!cargaContactosConfirmada || propietarioToken != sesion.tokenAcceso) && contactosDisponibles.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if errorCarga {
                VStack(spacing: 12) {
                    Text("chat.load_error")
                    Button("chat.retry") { Task { await cargarContactos() } }
                }
                .modifier(TarjetaChat(tema: tema))
            } else if contactosDisponibles.isEmpty {
                AvisoVacioChat(
                    titulo: "chat.no_contacts",
                    icono: "person.2",
                    tema: tema
                )
                .modifier(TarjetaChat(tema: tema))
            } else if contactosFiltrados.isEmpty {
                AvisoVacioChat(
                    titulo: "chat.no_search_results",
                    icono: "magnifyingglass",
                    tema: tema
                )
                .modifier(TarjetaChat(tema: tema))
            } else {
                listadoContactos
            }
        }
    }
    private var listadoContactos: some View {
        VStack(spacing: 0) {
            ForEach(contactosFiltrados) { contacto in
                botonContacto(contacto)
                if contacto.id != contactosFiltrados.last?.id {
                    Rectangle()
                        .fill(tema.borde)
                        .frame(height: 1)
                        .padding(.leading, 14)
                        .padding(.trailing, 14)
                        .accessibilityHidden(true)
                }
            }
        }
        .modifier(TarjetaChat(tema: tema, margen: 0))
    }
    private func botonContacto(
        _ contacto: Contacto
    ) -> some View {
        Button {
            if vistaPrevia {
                conversacionesIniciadas.insert(contacto.id)
                contactoSeleccionado = contacto
            } else {
                Task { await crearConversacion(contacto) }
            }
        } label: {
            filaContacto(contacto)
        }
        .buttonStyle(.plain)
        .disabled(creando)
        .accessibilityElement(children: .combine)
    }
    @MainActor private func cargarContactos() async {
        guard !vistaPrevia else { return }
        guard let token = sesion.tokenAcceso, sesion.accesoCompleto else {
            contactosAPI = []; propietarioToken = nil; cargaContactosConfirmada = false; return
        }
        if propietarioToken != token {
            contactosAPI = []; contactoSeleccionado = nil; propietarioToken = token; cargando = false; cargaContactosConfirmada = false
        }
        guard !cargando else { return }
        cargando = true; errorCarga = false
        defer { if propietarioToken == token { cargando = false } }
        do {
            var resultado: [RespuestaContactoAPI] = []
            var offset = 0
            while true {
                let pagina = try await ServicioMensajeriaAPI.listarContactos(
                    limite: 100, desplazamiento: offset, token: token)
                guard !Task.isCancelled, sesion.tokenAcceso == token else { return }
                resultado.append(contentsOf: pagina)
                if pagina.count < 100 { break }
                offset += pagina.count
            }
            var vistos = Set<UUID>()
            contactosAPI = resultado.filter { vistos.insert($0.id).inserted }.map { Contacto(api: $0) }
            cargaContactosConfirmada = true
        } catch {
            if !Task.isCancelled, sesion.tokenAcceso == token { errorCarga = true }
        }
    }
    @MainActor private func crearConversacion(_ contacto: Contacto) async {
        guard !creando, let token = sesion.tokenAcceso, sesion.accesoCompleto,
              propietarioToken == token else { return }
        creando = true
        defer { creando = false }
        do {
            let respuesta = try await ServicioMensajeriaAPI.crearConversacion(destinatarioID: contacto.id, token: token)
            guard !Task.isCancelled, sesion.tokenAcceso == token else { return }
            contactoSeleccionado = Contacto(api: respuesta.contacto, conversacion: respuesta)
        } catch {
            guard !Task.isCancelled, sesion.tokenAcceso == token else { return }
            errorCreacion = true
            await cargarContactos()
        }
    }
    private func filaContacto(
        _ contacto: Contacto
    ) -> some View {
        HStack(spacing: 12) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            distribucion {
                AvatarContacto(
                    contacto: contacto,
                    tamaño: 46
                )
                .accessibilityHidden(true)
                informacionContacto(contacto)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(colorChats)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
    private func informacionContacto(
        _ contacto: Contacto
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: contacto.nombre)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Label(
                contacto.tipo.titulo,
                systemImage: contacto.tipo == .profesor
                    ? "person.crop.rectangle"
                    : "graduationcap.fill"
            )
            .font(.caption)
            .foregroundStyle(tema.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var botonCerrar: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tema.texto)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("chat.close"))
    }
}
private struct TarjetaChat: ViewModifier {
    let tema: TemaApp
    var margen: CGFloat = 16
    var colorBorde: Color? = nil
    func body(content: Content) -> some View {
        content
            .padding(margen)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(
                        colorBorde ?? tema.borde,
                        lineWidth: 1
                    )
            }
            .shadow(
                color: tema.sombra,
                radius: 5,
                x: 0,
                y: 2
            )
    }
}
private struct AvisoVacioChat: View {
    @Environment(\.colorScheme) private var colorScheme
    let titulo: LocalizedStringKey
    let icono: String
    let tema: TemaApp
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(colorChats.opacity(0.13))
                    .frame(width: 60, height: 60)
                Image(systemName: icono)
                    .font(.system(size: 27, weight: .medium))
                    .foregroundStyle(colorChats)
            }
            .accessibilityHidden(true)
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }
}
#Preview("Conversaciones") {
    NavigationStack {
        ListaChats()
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        ListaChats()
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    NavigationStack {
        ListaChats()
    }
    .environmentObject(SesionUsuario())
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Nueva conversación") {
    NuevaConversacion(
        contactos: DatosChat.contactos,
        conversacionesIniciadas: .constant(Set<UUID>())
    )
    .environmentObject(SesionUsuario())
}
#Preview("Sin contactos") {
    NuevaConversacion(
        contactos: [],
        conversacionesIniciadas: .constant(Set<UUID>())
    )
    .environmentObject(SesionUsuario())
}
#Preview("Nueva conversación - Modo oscuro") {
    NuevaConversacion(
        contactos: DatosChat.contactos,
        conversacionesIniciadas: .constant(Set<UUID>())
    )
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
