import SwiftUI
import Foundation
private enum FiltroUsuarios: String, CaseIterable {
    case todos
    case alumnos
    case profesores
    case administradores
    var titulo: LocalizedStringKey {
        switch self {
        case .todos:
            return "users.all"
        case .alumnos:
            return "users.students"
        case .profesores:
            return "users.teachers"
        case .administradores:
            return "users.administrators"
        }
    }
    func admite(_ usuario: Usuario) -> Bool {
        switch self {
        case .todos:
            return true
        case .alumnos:
            return usuario.esAlumno
        case .profesores:
            return usuario.esProfesor
        case .administradores:
            return usuario.esAdministrador
        }
    }
}
struct ListaUsuarios: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @EnvironmentObject private var datosTareas: DatosTareas
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @State private var busqueda = ""
    @State private var filtroSeleccionado: FiltroUsuarios = .todos
    @State private var mostrarCrearUsuario = false
    @State private var usuarios: [Usuario] = []
    @State private var cargando = false
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    private let tema = TemaApp()
    private var colorUsuarios: Color {
        colorScheme == .dark
            ? Color(red: 0.55, green: 0.76, blue: 0.79)
            : Color(red: 0.30, green: 0.52, blue: 0.55)
    }
    private var colorAlumnos: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.78, blue: 0.60)
            : Color(red: 0.34, green: 0.48, blue: 0.33)
    }
    private var colorProfesores: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarUsuarios &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    @MainActor
    private func cargarUsuarios() async {
        guard accesoPermitido else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            usuarios = [DatosTareas.alumnoEjemploID, DatosTareas.profesorEjemploID, DatosTareas.administradorEjemploID]
                .compactMap { datosTareas.obtenerUsuario(usuarioID: $0, sesion: sesionUsuario) }
            cargaCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        cargando = true
        detalleError = nil
        defer {
            if idCarga == identificador { cargando = false }
        }
        do {
            let respuesta = try await ServicioUsuariosAPI.listar(token: token)
            let resultado = try respuesta.map { try ServicioUsuariosAPI.convertir($0) }
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            usuarios = resultado
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            detalleError = error.localizedDescription
        }
    }
    private var numeroAlumnos: Int {
        usuarios.filter { $0.esAlumno }.count
    }
    private var numeroProfesores: Int {
        usuarios.filter { $0.esProfesor }.count
    }
    private var numeroAdministradores: Int {
        usuarios.filter { $0.esAdministrador }.count
    }
    private var usuariosFiltrados: [Usuario] {
        let texto = busqueda.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return usuarios.filter { usuario in
            let coincideBusqueda = texto.isEmpty ||
                usuario.nombreCompleto.localizedStandardContains(texto) ||
                usuario.nombreUsuario.localizedStandardContains(texto) ||
                usuario.correo.localizedStandardContains(texto)
            return coincideBusqueda &&
                filtroSeleccionado.admite(usuario)
        }
    }
    var body: some View {
        vistaConEventos
            .sheet(isPresented: $mostrarCrearUsuario, onDismiss: {
                Task { await cargarUsuarios() }
            }) {
                NavigationStack {
                    CrearUsuario()
                }
                .environmentObject(sesionUsuario)
            }
    }
    private var vistaConEventos: some View {
        vistaConNavegacion
            .task(id: sesionUsuario.tokenAcceso) {
                idCarga = UUID()
                usuarios = []
                cargaCompletada = false
                cargando = false
                detalleError = nil
                await cargarUsuarios()
            }
            .onChange(of: sesionUsuario.usuarioID) { _, _ in
                busqueda = ""
                filtroSeleccionado = .todos
                mostrarCrearUsuario = false
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    mostrarCrearUsuario = false
                    idCarga = UUID()
                    usuarios = []
                    cargaCompletada = false
                    cargando = false
                    detalleError = nil
                }
            }
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle("main.manage_users")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .toolbar {
                if accesoPermitido {
                    ToolbarItem(placement: .topBarTrailing) {
                        botonCrearUsuario
                    }
                }
            }
    }
    private var botonCrearUsuario: some View {
        Button {
            guard accesoPermitido else {
                return
            }
            mostrarCrearUsuario = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(colorUsuarios)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Crear usuario"))
    }
    private var contenidoPrincipal: some View {
        Group {
            if accesoPermitido {
                contenidoAutorizado
            } else {
                avisoAccesoDenegado
            }
        }
    }
    private var contenidoAutorizado: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                descripcionModulo
                if let detalleError {
                    VStack(alignment: .leading, spacing: 10) {
                        Label {
                            Text(verbatim: detalleError)
                        } icon: {
                            Image(systemName: "exclamationmark.circle")
                        }
                        .font(.subheadline)
                        .foregroundStyle(tema.texto)
                        Button("Reintentar") {
                            Task { await cargarUsuarios() }
                        }
                        .disabled(cargando)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(tema.tarjeta)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                if cargando && !cargaCompletada {
                    ProgressView("Cargando usuarios...")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                if cargaCompletada {
                    resumenUsuarios
                    selectorFiltro
                    listadoUsuarios
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await cargarUsuarios() }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .searchable(
            text: $busqueda,
            placement: .navigationBarDrawer(
                displayMode: .always
            ),
            prompt: Text("users.search")
        )
    }
    private var descripcionModulo: some View {
        Text("users.description")
            .font(.subheadline)
            .foregroundStyle(tema.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var resumenUsuarios: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return distribucion {
            tarjetaEstadistica(
                titulo: "users.students",
                valor: numeroAlumnos,
                icono: "graduationcap.fill",
                color: colorAlumnos
            )
            tarjetaEstadistica(
                titulo: "users.teachers",
                valor: numeroProfesores,
                icono: "person.crop.rectangle.fill",
                color: colorProfesores
            )
            tarjetaEstadistica(
                titulo: "users.administrators",
                valor: numeroAdministradores,
                icono: "person.badge.key.fill",
                color: colorUsuarios
            )
        }
    }
    private func tarjetaEstadistica(
        titulo: LocalizedStringKey,
        valor: Int,
        icono: String,
        color: Color
    ) -> some View {
        VStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 42, height: 42)
                Image(systemName: icono)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(valor.formatted(.number.locale(locale)))
                .font(.title2)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tema.texto)
            Text(titulo)
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    minHeight: dynamicTypeSize.isAccessibilitySize
                        ? nil
                        : 30
                )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
    private var selectorFiltro: some View {
        // Las cuatro opciones permanecen visibles en todos los idiomas.
        // Con tamaños de accesibilidad se disponen en vertical para
        // respetar el tamaño de letra, sin recurrir a un menú desplegable.
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 3))
            : AnyLayout(HStackLayout(spacing: 0))
        return distribucion {
            ForEach(FiltroUsuarios.allCases, id: \.self) { filtro in
                botonFiltro(filtro)
            }
        }
        .padding(3)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07),
            in: RoundedRectangle(cornerRadius: dynamicTypeSize.isAccessibilitySize ? 14 : 28)
        )
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("users.filter"))
    }
    private func botonFiltro(_ filtro: FiltroUsuarios) -> some View {
        let seleccionado = filtroSeleccionado == filtro
        return Button {
            filtroSeleccionado = filtro
        } label: {
            Text(filtro.titulo)
                .font(dynamicTypeSize.isAccessibilitySize ? .body : .caption)
                .fontWeight(seleccionado ? .semibold : .regular)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                .foregroundStyle(tema.texto)
                .padding(.horizontal, 2)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if seleccionado {
                        RoundedRectangle(cornerRadius: dynamicTypeSize.isAccessibilitySize ? 11 : 24)
                            .fill(colorScheme == .dark ? Color.white.opacity(0.24) : Color.white)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(seleccionado ? .isSelected : [])
    }
    private var listadoUsuarios: some View {
        let resultados = usuariosFiltrados
        return VStack(alignment: .leading, spacing: 12) {
            encabezadoListado(total: resultados.count)
            if usuarios.isEmpty {
                avisoVacio(
                    titulo: "users.no_users",
                    icono: "person.2"
                )
            } else if resultados.isEmpty {
                avisoVacio(
                    titulo: "users.no_search_results",
                    icono: "magnifyingglass"
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(resultados) { usuario in
                        enlaceUsuario(usuario)
                    }
                }
            }
        }
    }
    private func encabezadoListado(total: Int) -> some View {
        HStack(spacing: 10) {
            Text("users.registered_users")
                .font(.headline)
                .foregroundStyle(tema.texto)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text(total.formatted(.number.locale(locale)))
                .font(.subheadline)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(colorUsuarios)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(colorUsuarios.opacity(0.12))
                .clipShape(Capsule())
                .accessibilityLabel(Text("users.results"))
                .accessibilityValue(
                    Text(total.formatted(.number.locale(locale)))
                )
        }
    }
    private func enlaceUsuario(
        _ usuario: Usuario
    ) -> some View {
        NavigationLink {
            DetalleUsuario(usuarioID: usuario.id, alEditar: {
                Task { await cargarUsuarios() }
            })
        } label: {
            filaUsuario(usuario)
        }
        .buttonStyle(.plain)
    }
    private func filaUsuario(_ usuario: Usuario) -> some View {
        HStack(alignment: .center, spacing: 12) {
            contenidoFilaUsuario(usuario)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tema.textoSecundario)
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .shadow(
            color: tema.sombra,
            radius: 5,
            x: 0,
            y: 2
        )
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private func contenidoFilaUsuario(
        _ usuario: Usuario
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return distribucion {
            FotoPerfil(
                foto: usuario.fotoPerfil,
                tamaño: 52
            )
            .accessibilityHidden(true)
            informacionUsuario(usuario)
        }
    }
    private func informacionUsuario(
        _ usuario: Usuario
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: usuario.nombreCompleto)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "@\(usuario.nombreUsuario)")
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .lineLimit(
                    dynamicTypeSize.isAccessibilitySize ? nil : 1
                )
            Text(verbatim: usuario.correo)
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .lineLimit(
                    dynamicTypeSize.isAccessibilitySize ? nil : 2
                )
            etiquetaRol(usuario)
                .padding(.top, 3)
            if sesionUsuario.esUsuarioActual(usuario.id) {
                Label(
                    "users.current_user",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(colorUsuarios)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func etiquetaRol(_ usuario: Usuario) -> some View {
        let color = colorRol(usuario.rol)
        return Label(
            tituloRol(usuario.rol),
            systemImage: iconoRol(usuario.rol)
        )
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    private func tituloRol(
        _ rol: RolUsuario
    ) -> LocalizedStringKey {
        switch rol {
        case .alumno:
            return "users.student"
        case .profesor:
            return "users.teacher"
        case .administrador:
            return "users.administrator"
        }
    }
    private func iconoRol(_ rol: RolUsuario) -> String {
        switch rol {
        case .alumno:
            return "graduationcap.fill"
        case .profesor:
            return "person.crop.rectangle.fill"
        case .administrador:
            return "person.badge.key.fill"
        }
    }
    private func colorRol(_ rol: RolUsuario) -> Color {
        switch rol {
        case .alumno:
            return colorAlumnos
        case .profesor:
            return colorProfesores
        case .administrador:
            return colorUsuarios
        }
    }
    private func avisoVacio(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(colorUsuarios.opacity(0.12))
                    .frame(width: 64, height: 64)
                Image(systemName: icono)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(colorUsuarios)
            }
            .accessibilityHidden(true)
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(tema.borde, lineWidth: 1)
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
private func previewListaUsuarios(
    usuario: Usuario?
) -> some View {
    let sesion = SesionUsuario()
    if let usuario {
        sesion.iniciarSesion(usuario: usuario)
    }
    return NavigationStack {
        ListaUsuarios()
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
}
#Preview("Administrador") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado - Alumno") {
    previewListaUsuarios(usuario: .ejemplo)
}
#Preview("Acceso denegado - Profesor") {
    previewListaUsuarios(usuario: .profesorEjemplo)
}
#Preview("Sin sesión") {
    previewListaUsuarios(usuario: nil)
}

#Preview("Filtro - Español") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .environment(\.locale, Locale(identifier: "es"))
}
#Preview("Filtro - English") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .environment(\.locale, Locale(identifier: "en"))
}
#Preview("Filtro - 日本語") {
    previewListaUsuarios(usuario: .administradorEjemplo)
        .environment(\.locale, Locale(identifier: "ja"))
}
