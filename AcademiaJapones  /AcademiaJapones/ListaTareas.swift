import SwiftUI

enum OrganizacionTareas: String, CaseIterable {
    case clases
    case estado
    var titulo: LocalizedStringKey {
        switch self {
        case .clases:
            return "tasks.by_class"
        case .estado:
            return "tasks.by_status"
        }
    }
}
struct ListaTareas: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var organizacion: OrganizacionTareas = .clases
    private let tema = TemaApp()
    @State private var clasesServidor: [Clase] = []
    @State private var respuestasServidor: [TareaConsultaAlumnoAPI] = []
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    @State private var tokenCargado: String?
    @State private var alumnoCargadoID: UUID?
    private var colorTareas: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.78, blue: 0.60)
            : Color(red: 0.34, green: 0.48, blue: 0.33)
    }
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
    private var clasesAlumno: [Clase] {
        guard let alumnoID else {
            return []
        }
        if !ServicioUsuariosAPI.esVistaPrevia { return clasesServidor }
        return datosTareas.clasesDelAlumno(
            alumnoID: alumnoID
        )
    }
    private var tareasAlumno: [Tarea] {
        guard let alumnoID else {
            return []
        }
        if !ServicioUsuariosAPI.esVistaPrevia { return respuestasServidor.map(\.tarea) }
        return Tareas.tareasDelAlumno(
            alumnoID: alumnoID,
            clases: datosTareas.clases,
            tareas: datosTareas.tareas
        )
    }
    @MainActor
    private func cargarDatos() async {
        guard accesoPermitido, let alumnoID, !ServicioUsuariosAPI.esVistaPrevia,
              let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        detalleError = nil
        do {
            let clases = try await ServicioClasesAPI.listar(token: token)
            let respuestas = try await ServicioTareasAPI.listarAlumno(token: token, alumnoID: alumnoID)
            guard !Task.isCancelled, idCarga == identificador, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID, accesoPermitido else { return }
            let ids = Set(clases.map(\.id))
            guard clases.allSatisfy({ $0.contieneAlumno(alumnoID) }),
                  respuestas.allSatisfy({ ids.contains($0.tarea.claseID) }) else { throw ErrorAPI.respuestaInvalida }
            clasesServidor = clases
            respuestasServidor = respuestas
            tokenCargado = token
            alumnoCargadoID = alumnoID
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID, accesoPermitido else { return }
            clasesServidor = []
            respuestasServidor = []
            cargaCompletada = false
            detalleError = error.localizedDescription
        }
    }
    private var vistaError: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle").font(.largeTitle)
            Text(verbatim: detalleError ?? "").multilineTextAlignment(.center)
            Button("common.retry") { Task { await cargarDatos() } }.buttonStyle(.bordered)
        }
        .padding(24)
        .foregroundStyle(tema.textoSecundario)
    }
    var body: some View {
        Group {
            if !accesoPermitido {
                accesoDenegado
            } else if ServicioUsuariosAPI.esVistaPrevia {
                contenidoPrincipal
            } else if detalleError != nil {
                vistaError
            } else if !cargaCompletada || tokenCargado != sesionUsuario.tokenAcceso || alumnoCargadoID != alumnoID {
                ProgressView()
            } else {
                contenidoPrincipal
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationTitle("main.tasks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: accesoPermitido ? sesionUsuario.tokenAcceso : nil) {
            idCarga = UUID()
            clasesServidor = []
            respuestasServidor = []
            cargaCompletada = false
            detalleError = nil
            tokenCargado = nil
            alumnoCargadoID = nil
            await cargarDatos()
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            organizacion = .clases
        }
    }
    private var contenidoPrincipal: some View {
        Group {
            if clasesAlumno.isEmpty {
                VStack(spacing: 12) {
                    ContentUnavailableView(
                        "classes.no_enrolled_classes",
                        systemImage: "books.vertical",
                        description: Text("classes.no_enrolled_classes_description")
                    )
                    if !ServicioUsuariosAPI.esVistaPrevia {
                        Button("common.retry") { Task { await cargarDatos() } }
                            .buttonStyle(.bordered)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    selectorOrganizacion
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                        .frame(maxWidth: 650)
                        .frame(maxWidth: .infinity)
                    ScrollView {
                        TimelineView(
                            .periodic(from: .now, by: 1)
                        ) { _ in
                            VStack(alignment: .leading, spacing: 20) {
                                switch organizacion {
                                case .clases:
                                    vistaPorClases
                                case .estado:
                                    vistaPorEstado
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .padding(.bottom, 24)
                            .frame(maxWidth: 650)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .scrollIndicators(.hidden)
                    .refreshable { await cargarDatos() }
                }
            }
        }
    }
    private var selectorOrganizacion: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                selectorMenu
            } else {
                Picker(
                    "tasks.organization",
                    selection: $organizacion
                ) {
                    ForEach(
                        OrganizacionTareas.allCases,
                        id: \.self
                    ) { opcion in
                        Text(opcion.titulo)
                            .tag(opcion)
                    }
                }
                .pickerStyle(.segmented)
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
    private var selectorMenu: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                "tasks.organization",
                systemImage: "line.3.horizontal.decrease"
            )
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundStyle(tema.texto)
            .accessibilityHidden(true)
            Picker(
                "tasks.organization",
                selection: $organizacion
            ) {
                ForEach(
                    OrganizacionTareas.allCases,
                    id: \.self
                ) { opcion in
                    Text(opcion.titulo)
                        .tag(opcion)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(tema.texto)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("tasks.organization"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private var vistaPorClases: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(clasesAlumno) { clase in
                grupoClase(clase)
            }
        }
    }
    private func grupoClase(
        _ clase: Clase
    ) -> some View {
        let tareas = tareasDeClase(clase)
        return VStack(alignment: .leading, spacing: 12) {
            cabeceraGrupo(
                titulo: Text(verbatim: clase.nombre),
                subtitulo: clase.profesor,
                icono: "books.vertical.fill",
                cantidad: tareas.count,
                color: colorClases
            )
            separador
                .padding(.bottom, 2)
            if tareas.isEmpty {
                avisoSinTareas
            } else {
                ForEach(tareas) { tarea in
                    enlaceTarea(tarea)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var vistaPorEstado: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            grupoEstado(estado: .pendiente)
            grupoEstado(estado: .terminada)
            grupoEstado(estado: .vencida)
        }
    }
    private func grupoEstado(
        estado: EstadoTarea
    ) -> some View {
        let tareas = tareasAlumno
            .filter { estadoDeTarea($0) == estado }
            .sorted { $0.fechaEntrega < $1.fechaEntrega }
        return VStack(alignment: .leading, spacing: 12) {
            cabeceraGrupo(
                titulo: Text(tituloEstado(estado)),
                icono: iconoEstado(estado),
                cantidad: tareas.count,
                color: colorEstado(estado)
            )
            separador
                .padding(.bottom, 2)
            if tareas.isEmpty {
                avisoSinTareas
            } else {
                ForEach(tareas) { tarea in
                    enlaceTarea(tarea)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func cabeceraGrupo(
        titulo: Text,
        subtitulo: String? = nil,
        icono: String,
        cantidad: Int,
        color: Color
    ) -> some View {
        HStack(spacing: 12) {
            iconoCircular(
                icono,
                color: color,
                tamaño: 42
            )
            VStack(alignment: .leading, spacing: 5) {
                titulo
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitulo {
                    Text(verbatim: subtitulo)
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(cantidad.formatted())
                .font(.subheadline)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(color.opacity(0.13))
                .clipShape(Capsule())
        }
        .accessibilityElement(children: .combine)
    }
    private var avisoSinTareas: some View {
        tarjetaBase {
            HStack(spacing: 12) {
                iconoCircular(
                    "doc.text",
                    color: tema.textoSecundario,
                    tamaño: 40
                )
                Text("classes.no_tasks")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }
    private func enlaceTarea(
        _ tarea: Tarea
    ) -> some View {
        NavigationLink {
            DetalleTarea(tareaID: tarea.id, alActualizar: { Task { await cargarDatos() } })
        } label: {
            tarjetaTarea(tarea)
        }
        .buttonStyle(.plain)
    }
    private func tarjetaTarea(
        _ tarea: Tarea
    ) -> some View {
        let estado = estadoDeTarea(tarea)
        return tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                cabeceraTarea(tarea)
                if organizacion == .estado,
                   let clase = clasesAlumno.first(where: {
                       $0.id == tarea.claseID
                   }) {
                    Label(
                        clase.nombre,
                        systemImage: "books.vertical"
                    )
                    .font(.caption)
                    .foregroundStyle(colorClases)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if !tarea.descripcion.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty {
                    Text(tarea.descripcion)
                        .font(.subheadline)
                        .foregroundStyle(tema.textoSecundario)
                        .lineLimit(
                            dynamicTypeSize.isAccessibilitySize ? nil : 2
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                separador
                    .padding(.vertical, 2)
                fechaLimite(tarea)
                etiquetasTarea(
                    tarea,
                    estado: estado
                )
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private func cabeceraTarea(
        _ tarea: Tarea
    ) -> some View {
        HStack(spacing: 10) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            distribucion {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(colorTareas.opacity(0.13))
                        .frame(width: 48, height: 48)
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(colorTareas)
                }
                .accessibilityHidden(true)
                Text(tarea.titulo)
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if tarea.nombreArchivo != nil &&
                tarea.contenidoArchivo != nil {
                Image(systemName: "paperclip")
                    .font(.subheadline)
                    .foregroundStyle(colorTareas)
                    .accessibilityLabel(Text("tasks.attached_material"))
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(colorTareas)
                .accessibilityHidden(true)
        }
    }
    private func fechaLimite(
        _ tarea: Tarea
    ) -> some View {
        HStack(spacing: 10) {
            iconoCircular(
                "calendar",
                color: colorTareas,
                tamaño: 32
            )
            VStack(alignment: .leading, spacing: 4) {
                Text("tasks.deadline")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Text(
                    tarea.fechaEntrega,
                    format: .dateTime
                        .day()
                        .month(.abbreviated)
                        .year()
                        .hour()
                        .minute()
                )
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
    private func etiquetasTarea(
        _ tarea: Tarea,
        estado: EstadoTarea
    ) -> some View {
        let nota = calificacionDeTarea(tarea)
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return distribucion {
            etiquetaEstado(estado)
            if let nota {
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                etiquetaCalificacion(nota)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func etiquetaEstado(
        _ estado: EstadoTarea
    ) -> some View {
        let color = colorEstado(estado)
        return Label(
            tituloEstado(estado),
            systemImage: iconoEstado(estado)
        )
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
        .fixedSize(horizontal: false, vertical: true)
    }
    private func etiquetaCalificacion(
        _ nota: Double
    ) -> some View {
        let color = colorCalificacion(nota)
        return HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill")
                .accessibilityHidden(true)
            Text(
                nota,
                format: .number.precision(
                    .fractionLength(1)
                )
            )
            Text(verbatim: "/ 10")
        }
        .font(.caption)
        .fontWeight(.semibold)
        .monospacedDigit()
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("tasks.grade"))
        .accessibilityValue(
            Text(verbatim: "\(nota.formatted(.number.precision(.fractionLength(1)))) / 10")
        )
    }
    private func tituloEstado(
        _ estado: EstadoTarea
    ) -> LocalizedStringKey {
        switch estado {
        case .pendiente:
            return "tasks.pending"
        case .terminada:
            return "tasks.completed"
        case .vencida:
            return "tasks.expired"
        }
    }
    private func iconoEstado(
        _ estado: EstadoTarea
    ) -> String {
        switch estado {
        case .pendiente:
            return "clock.fill"
        case .terminada:
            return "checkmark.circle.fill"
        case .vencida:
            return "exclamationmark.circle.fill"
        }
    }
    private func colorEstado(
        _ estado: EstadoTarea
    ) -> Color {
        switch estado {
        case .pendiente:
            return colorPendiente
        case .terminada:
            return colorCompletada
        case .vencida:
            return colorVencida
        }
    }
    private func colorCalificacion(
        _ nota: Double
    ) -> Color {
        if nota < 5 {
            return colorVencida
        } else if nota < 7 {
            return colorPendiente
        } else {
            return colorCompletada
        }
    }
    private func tareasDeClase(
        _ clase: Clase
    ) -> [Tarea] {
        tareasAlumno
            .filter { $0.claseID == clase.id }
            .sorted { $0.fechaEntrega < $1.fechaEntrega }
    }
    private func estadoDeTarea(
        _ tarea: Tarea
    ) -> EstadoTarea {
        guard let alumnoID else {
            return .pendiente
        }
        if !ServicioUsuariosAPI.esVistaPrevia {
            return respuestasServidor.first { $0.tarea.id == tarea.id }?.estadoActual ?? .pendiente
        }
        return Tareas.estadoTarea(
            alumnoID: alumnoID,
            tarea: tarea,
            entregas: datosTareas.entregas
        )
    }
    private func calificacionDeTarea(
        _ tarea: Tarea
    ) -> Double? {
        guard let alumnoID else {
            return nil
        }
        if !ServicioUsuariosAPI.esVistaPrevia {
            return respuestasServidor.first { $0.tarea.id == tarea.id }?.entrega?.calificacion
        }
        return Tareas.entregaDelAlumno(
            alumnoID: alumnoID,
            tareaID: tarea.id,
            entregas: datosTareas.entregas
        )?.calificacion
    }
    private func iconoCircular(
        _ icono: String,
        color: Color,
        tamaño: CGFloat
    ) -> some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.13))
                .frame(width: tamaño, height: tamaño)
            Image(systemName: icono)
                .font(.system(
                    size: tamaño * 0.46,
                    weight: .medium
                ))
                .foregroundStyle(color)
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
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
#Preview("Alumno") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        ListaTareas()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        ListaTareas()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Alumno sin clases") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    var alumno = Usuario.ejemplo
    alumno.id = UUID()
    _ = datosTareas.registrarAlumno(
        alumnoID: alumno.id,
        nombre: alumno.nombreCompleto
    )
    sesionUsuario.iniciarSesion(usuario: alumno)
    return NavigationStack {
        ListaTareas()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        ListaTareas()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        ListaTareas()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
