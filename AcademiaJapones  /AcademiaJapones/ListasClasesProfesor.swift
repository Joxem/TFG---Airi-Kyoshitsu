import SwiftUI

struct ListaClasesProfesor: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var busqueda = ""
    @State private var clasesServidor: [Clase] = []
    @State private var tareasServidor: [Tarea]?
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    private let tema = TemaApp()
    private var colorClases: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var colorAlumnos: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.78, blue: 0.60)
            : Color(red: 0.34, green: 0.48, blue: 0.33)
    }
    private var colorTareas: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var accesoPermitido: Bool {
        sesionUsuario.esProfesor &&
        sesionUsuario.usuarioID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var clases: [Clase] {
        guard accesoPermitido, let profesorID = sesionUsuario.usuarioID else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.clasesDelProfesor(profesorID: profesorID)
        }
        return clasesServidor
    }
    @MainActor
    private func cargarDatos() async {
        guard accesoPermitido, let profesorID = sesionUsuario.usuarioID else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            cargaCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        detalleError = nil
        do {
            // Consultas independientes, con las mismas comprobaciones de sesión.
            async let clasesPendientes = ServicioClasesAPI.listar(token: token)
            async let tareasPendientes = ServicioTareasAPI.listar(token: token)
            let respuesta = try await clasesPendientes
            let respuestaTareas = try? await tareasPendientes
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            guard respuesta.allSatisfy({ $0.profesorID == profesorID }) else {
                throw ErrorAPI.respuestaInvalida
            }
            clasesServidor = respuesta
            let idsClases = Set(clasesServidor.map(\.id))
            tareasServidor = respuestaTareas.flatMap { tareas in
                tareas.allSatisfy { idsClases.contains($0.claseID) } ? tareas : nil
            }
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            clasesServidor = []
            tareasServidor = nil
            cargaCompletada = false
            detalleError = error.localizedDescription
        }
    }
    private var vistaError: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle")
                .font(.largeTitle)
                .foregroundStyle(colorClases)
            Text(verbatim: detalleError ?? "")
                .multilineTextAlignment(.center)
                .foregroundStyle(tema.textoSecundario)
            Button("Reintentar") {
                Task { await cargarDatos() }
            }
            .buttonStyle(.bordered)
        }
        .padding(24)
    }
    private var busquedaLimpia: String {
        busqueda.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var clasesFiltradas: [Clase] {
        guard !busquedaLimpia.isEmpty else {
            return clases
        }
        return clases.filter { clase in
            clase.nombre.range(
                of: busquedaLimpia,
                options: [.caseInsensitive, .diacriticInsensitive]
            ) != nil
        }
    }
    private var numeroAlumnos: Int {
        Set(clases.flatMap { $0.alumnosIDs }).count
    }
    private var tareasDelProfesor: [Tarea] {
        if !ServicioUsuariosAPI.esVistaPrevia { return tareasServidor ?? [] }
        let clasesIDs = Set(clases.map(\.id))
        return datosTareas.tareas.filter {
            clasesIDs.contains($0.claseID)
        }
    }
    private var numeroTareas: Int {
        tareasDelProfesor.count
    }
    var body: some View {
        Group {
            if accesoPermitido {
                if detalleError != nil {
                    vistaError
                } else if !cargaCompletada && !ServicioUsuariosAPI.esVistaPrevia {
                    ProgressView()
                } else {
                    contenidoPrincipal
                    .searchable(
                        text: $busqueda,
                        placement: .navigationBarDrawer(
                            displayMode: .always
                        ),
                        prompt: Text("classes.search_classes_by_name")
                    )
                }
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
        .navigationTitle("main.my_classes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: sesionUsuario.tokenAcceso) {
            idCarga = UUID()
            clasesServidor = []
            tareasServidor = nil
            cargaCompletada = false
            detalleError = nil
            await cargarDatos()
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            busqueda = ""
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                idCarga = UUID()
                clasesServidor = []
                tareasServidor = nil
                cargaCompletada = false
                detalleError = nil
                busqueda = ""
            }
        }
    }
    private var contenidoPrincipal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabecera
                if cargaCompletada && !ServicioUsuariosAPI.esVistaPrevia && tareasServidor == nil {
                    Text("stats.unavailable")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
                resumenProfesor
                seccionClases
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable { await cargarDatos() }
    }
    private var cabecera: some View {
        Text("classes.teacher_classes_description")
            .font(.subheadline)
            .foregroundStyle(tema.textoSecundario)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
    private var resumenProfesor: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.summary",
                    icono: "chart.bar.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "classes.total_classes",
                        valor: clases.count,
                        icono: "books.vertical.fill",
                        color: colorClases
                    )
                    tarjetaEstadistica(
                        titulo: "classes.enrolled_students",
                        valor: numeroAlumnos,
                        icono: "person.2.fill",
                        color: colorAlumnos
                    )
                    tarjetaEstadistica(
                        titulo: "classes.assigned_tasks",
                        valor: (ServicioUsuariosAPI.esVistaPrevia || tareasServidor != nil) ? numeroTareas : nil,
                        icono: "doc.text.fill",
                        color: colorTareas
                    )
                }
            }
        }
    }
    private func tarjetaEstadistica(
        titulo: LocalizedStringKey,
        valor: Int?,
        icono: String,
        color: Color
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 42, height: 42)
                Image(systemName: icono)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(verbatim: valor?.formatted() ?? "—")
                .font(.title2)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tema.texto)
            Text(titulo)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .frame(minHeight: 40)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
    private var seccionClases: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.my_assigned_classes",
                    icono: "books.vertical.fill"
                )
                Text(clasesFiltradas.count.formatted())
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(colorClases)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(colorClases.opacity(0.13))
                    .clipShape(Capsule())
            }
            separador
                .padding(.top, 2)
                .padding(.bottom, 4)
            if clases.isEmpty {
                avisoSinClases
            } else if clasesFiltradas.isEmpty {
                avisoSinResultados
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(clasesFiltradas) { clase in
                        NavigationLink {
                            DetalleClaseProfesor(
                                claseID: clase.id
                            )
                        } label: {
                            tarjetaClase(clase)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func tarjetaClase(
        _ clase: Clase
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    let distribucion = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                    distribucion {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(colorClases.opacity(0.13))
                                .frame(width: 52, height: 52)
                            Image(systemName: "books.vertical.fill")
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(colorClases)
                        }
                        .accessibilityHidden(true)
                        Text(clase.nombre)
                            .font(.headline)
                            .foregroundStyle(tema.texto)
                            .fixedSize(
                                horizontal: false,
                                vertical: true
                            )
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colorClases)
                        .accessibilityHidden(true)
                }
                if !clase.descripcion.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty {
                    Text(clase.descripcion)
                        .font(.subheadline)
                        .foregroundStyle(tema.textoSecundario)
                        .lineLimit(
                            dynamicTypeSize.isAccessibilitySize ? nil : 2
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                separador
                    .padding(.vertical, 2)
                let distribucionIndicadores = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                distribucionIndicadores {
                    indicadorClase(
                        titulo: "classes.enrolled_students",
                        valor: clase.numeroAlumnos,
                        icono: "person.2.fill",
                        color: colorAlumnos
                    )
                    indicadorClase(
                        titulo: "classes.assigned_tasks",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? datosTareas.tareasDeClase(claseID: clase.id).count
                            : tareasServidor?.filter { $0.claseID == clase.id }.count,
                        icono: "doc.text.fill",
                        color: colorTareas
                    )
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private func indicadorClase(
        titulo: LocalizedStringKey,
        valor: Int?,
        icono: String,
        color: Color
    ) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 32, height: 32)
                Image(systemName: icono)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: valor?.formatted() ?? "—")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(tema.texto)
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private var avisoSinClases: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoAviso("books.vertical")
                Text("classes.no_assigned_classes")
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                Text("classes.no_assigned_classes_description")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
    }
    private var avisoSinResultados: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoAviso("magnifyingglass")
                Text("classes.no_search_results")
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                Button {
                    busqueda = ""
                } label: {
                    Label(
                        "classes.clear_search",
                        systemImage: "xmark.circle"
                    )
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.texto)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(tema.destacado)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
    }
    private func iconoAviso(
        _ icono: String
    ) -> some View {
        ZStack {
            Circle()
                .fill(colorClases.opacity(0.13))
                .frame(width: 64, height: 64)
            Image(systemName: icono)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(colorClases)
        }
        .accessibilityHidden(true)
    }
    private func tarjetaBase<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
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
    }
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colorClases)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
#Preview("Profesor") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaClasesProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Profesor - Modo oscuro") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaClasesProfesor()
    }
    .environmentObject(DatosTareas())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Profesor sin clases") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    var profesor = Usuario.profesorEjemplo
    profesor.id = UUID()
    datosTareas.registrarProfesor(
        profesorID: profesor.id,
        nombre: profesor.nombreCompleto,
        sesion: sesionUsuario
    )
    sesionUsuario.iniciarSesion(usuario: profesor)
    return NavigationStack {
        ListaClasesProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaClasesProfesor()
    }
    .environmentObject(DatosTareas())
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    return NavigationStack {
        ListaClasesProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
