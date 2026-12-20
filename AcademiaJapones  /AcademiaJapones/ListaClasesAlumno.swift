import SwiftUI

struct ListaClasesAlumno: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var busqueda = ""
    @State private var clasesServidor: [Clase] = []
    @State private var tareasServidor: [TareaConsultaAlumnoAPI]?
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    private let tema = TemaApp()
    private var colorClases: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var colorPendiente: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var colorCompletada: Color {
        colorScheme == .dark
            ? Color(red: 0.60, green: 0.80, blue: 0.55)
            : Color(red: 0.25, green: 0.47, blue: 0.25)
    }
    private var colorVencida: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var alumnoID: UUID? {
        guard sesionUsuario.esAlumno else {
            return nil
        }
        return sesionUsuario.usuarioID
    }
    private var accesoPermitido: Bool {
        alumnoID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var clases: [Clase] {
        guard accesoPermitido, let alumnoID else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.clasesDelAlumno(alumnoID: alumnoID)
        }
        return clasesServidor.filter { $0.contieneAlumno(alumnoID) }
    }
    @MainActor
    private func cargarDatos() async {
        guard accesoPermitido, let alumnoID else { return }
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
            async let tareasPendientes = ServicioTareasAPI.listarAlumno(token: token, alumnoID: alumnoID)
            let respuesta = try await clasesPendientes
            let respuestaTareas = try? await tareasPendientes
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID,
                  accesoPermitido else { return }
            clasesServidor = respuesta.filter { $0.contieneAlumno(alumnoID) }
            let idsClases = Set(clasesServidor.map(\.id))
            tareasServidor = respuestaTareas.flatMap { tareas in
                tareas.allSatisfy { idsClases.contains($0.tarea.claseID) } ? tareas : nil
            }
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID,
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
                .accessibilityHidden(true)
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
            ) != nil ||
            clase.profesor.range(
                of: busquedaLimpia,
                options: [.caseInsensitive, .diacriticInsensitive]
            ) != nil
        }
    }
    private var tareasDelAlumno: [Tarea] {
        if !ServicioUsuariosAPI.esVistaPrevia { return tareasServidor?.map(\.tarea) ?? [] }
        let clasesIDs = Set(clases.map(\.id))
        return datosTareas.tareas.filter {
            clasesIDs.contains($0.claseID)
        }
    }
    private var numeroTareasPendientes: Int {
        tareasDelAlumno.filter {
            estadoTarea($0) == .pendiente
        }.count
    }
    private var numeroTareasCompletadas: Int {
        tareasDelAlumno.filter {
            estadoTarea($0) == .terminada
        }.count
    }
    private func estadoTarea(
        _ tarea: Tarea
    ) -> EstadoTarea {
        guard let alumnoID else {
            return .pendiente
        }
        if !ServicioUsuariosAPI.esVistaPrevia {
            return tareasServidor?.first { $0.tarea.id == tarea.id }?.estadoActual ?? .pendiente
        }
        return Tareas.estadoTarea(
            alumnoID: alumnoID,
            tarea: tarea,
            entregas: datosTareas.entregas
        )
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
                        prompt: Text("classes.search_classes")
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
        .task(id: accesoPermitido ? sesionUsuario.tokenAcceso : nil) {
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
                if ServicioUsuariosAPI.esVistaPrevia {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        VStack(alignment: .leading, spacing: 20) {
                            resumenAlumno
                            seccionClases
                        }
                    }
                } else {
                    resumenAlumno
                    seccionClases
                }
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
        Text("classes.student_classes_description")
            .font(.subheadline)
            .foregroundStyle(tema.textoSecundario)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
    private var resumenAlumno: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.academic_progress",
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
                        titulo: "tasks.pending",
                        valor: (ServicioUsuariosAPI.esVistaPrevia || tareasServidor != nil) ? numeroTareasPendientes : nil,
                        icono: "clock.fill",
                        color: colorPendiente
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.completed",
                        valor: (ServicioUsuariosAPI.esVistaPrevia || tareasServidor != nil) ? numeroTareasCompletadas : nil,
                        icono: "checkmark.circle.fill",
                        color: colorCompletada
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
                    titulo: "classes.my_enrolled_classes",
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
                            DetalleClaseAlumno(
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
        let tareas: [Tarea] = ServicioUsuariosAPI.esVistaPrevia
            ? datosTareas.tareasDeClase(claseID: clase.id)
            : (tareasServidor?.map(\.tarea).filter { $0.claseID == clase.id } ?? [])
        let completadas = tareas.filter {
            estadoTarea($0) == .terminada
        }.count
        let pendientes = tareas.filter {
            estadoTarea($0) == .pendiente
        }.count
        let vencidas = tareas.filter {
            estadoTarea($0) == .vencida
        }.count
        return tarjetaBase {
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
                        VStack(alignment: .leading, spacing: 6) {
                            Text(clase.nombre)
                                .font(.headline)
                                .foregroundStyle(tema.texto)
                                .fixedSize(
                                    horizontal: false,
                                    vertical: true
                                )
                            Label(
                                clase.profesor,
                                systemImage: "person.fill"
                            )
                            .font(.subheadline)
                            .foregroundStyle(tema.textoSecundario)
                            .fixedSize(
                                horizontal: false,
                                vertical: true
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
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
                if !ServicioUsuariosAPI.esVistaPrevia && tareasServidor == nil {
                    let distribucionIndicadores = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    distribucionIndicadores {
                        indicadorClase(titulo: "tasks.pending", valor: nil,
                                       icono: "clock.fill", color: colorPendiente)
                        indicadorClase(titulo: "tasks.completed", valor: nil,
                                       icono: "checkmark.circle.fill", color: colorCompletada)
                        indicadorClase(titulo: "tasks.expired", valor: nil,
                                       icono: "exclamationmark.circle.fill", color: colorVencida)
                    }
                } else if tareas.isEmpty {
                    Label(
                        "classes.no_tasks",
                        systemImage: "doc.text"
                    )
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .padding(.vertical, 4)
                } else {
                    let distribucionIndicadores = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    distribucionIndicadores {
                        indicadorClase(
                            titulo: "tasks.pending",
                            valor: pendientes,
                            icono: "clock.fill",
                            color: colorPendiente
                        )
                        indicadorClase(
                            titulo: "tasks.completed",
                            valor: completadas,
                            icono: "checkmark.circle.fill",
                            color: colorCompletada
                        )
                        indicadorClase(
                            titulo: "tasks.expired",
                            valor: vencidas,
                            icono: "exclamationmark.circle.fill",
                            color: colorVencida
                        )
                    }
                    separador
                        .padding(.vertical, 2)
                    progresoClase(
                        completadas: completadas,
                        total: tareas.count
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.13))
                        .frame(width: 28, height: 28)
                    Image(systemName: icono)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(color)
                }
                .accessibilityHidden(true)
                Text(verbatim: valor?.formatted() ?? "—")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(tema.texto)
            }
            Text(titulo)
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private func progresoClase(
        completadas: Int,
        total: Int
    ) -> some View {
        let progreso = total > 0
            ? Double(completadas) / Double(total)
            : 0
        return VStack(alignment: .leading, spacing: 8) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 10))
            distribucion {
                Label(
                    "classes.task_progress",
                    systemImage: "chart.bar.fill"
                )
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Text(
                    progreso,
                    format: .percent.precision(
                        .fractionLength(0)
                    )
                )
                .font(.subheadline)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(colorCompletada)
            }
            ProgressView(value: progreso)
                .progressViewStyle(.linear)
                .tint(colorCompletada)
                .accessibilityHidden(true)
            Text(
                "classes.completed_tasks_progress \(completadas) \(total)"
            )
            .font(.caption)
            .foregroundStyle(tema.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
    private var avisoSinClases: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoAviso("books.vertical")
                Text("classes.no_enrolled_classes")
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                Text("classes.no_enrolled_classes_description")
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
#Preview("Alumno matriculado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    return NavigationStack {
        ListaClasesAlumno()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    return NavigationStack {
        ListaClasesAlumno()
    }
    .environmentObject(DatosTareas())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Alumno sin clases") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    var alumno = Usuario.ejemplo
    alumno.id = UUID()
    datosTareas.registrarAlumno(
        alumnoID: alumno.id,
        nombre: alumno.nombreCompleto
    )
    sesionUsuario.iniciarSesion(usuario: alumno)
    return NavigationStack {
        ListaClasesAlumno()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    return NavigationStack {
        ListaClasesAlumno()
    }
    .environmentObject(DatosTareas())
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaClasesAlumno()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
