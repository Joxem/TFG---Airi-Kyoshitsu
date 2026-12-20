import SwiftUI
struct DetalleClaseAlumno: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let claseID: UUID
    private let tema = TemaApp()
    @State private var claseServidor: Clase?
    @State private var respuestasServidor: [TareaConsultaAlumnoAPI] = []
    @State private var accesoRechazado = false
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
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
    private var clase: Clase? {
        guard accesoPermitido, let alumnoID else { return nil }
        let resultado = ServicioUsuariosAPI.esVistaPrevia
            ? datosTareas.obtenerClase(claseID: claseID) : claseServidor
        guard let resultado, resultado.contieneAlumno(alumnoID) else { return nil }
        return resultado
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
        accesoRechazado = false
        do {
            let respuesta = try await ServicioClasesAPI.consultar(id: claseID, token: token)
            let respuestas = try await ServicioTareasAPI.listarAlumno(token: token, alumnoID: alumnoID, claseID: claseID)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID,
                  accesoPermitido else { return }
            guard respuesta.contieneAlumno(alumnoID) else {
                throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil)
            }
            claseServidor = respuesta
            respuestasServidor = respuestas
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID,
                  accesoPermitido else { return }
            claseServidor = nil
            respuestasServidor = []
            cargaCompletada = false
            if let errorAPI = error as? ErrorAPI,
               case .errorHTTP(let codigo, _) = errorAPI {
                if codigo == 403 {
                    accesoRechazado = true
                    cargaCompletada = true
                    return
                }
                if codigo == 404 {
                    cargaCompletada = true
                    return
                }
            }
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
            Button("common.retry") {
                Task { await cargarDatos() }
            }
            .buttonStyle(.bordered)
        }
        .padding(24)
    }
    private var tareas: [Tarea] {
        guard clase != nil else {
            return []
        }
        if !ServicioUsuariosAPI.esVistaPrevia { return respuestasServidor.map(\.tarea) }
        return datosTareas.tareasDeClase(
            claseID: claseID
        )
    }
    private func estadoTarea(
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
    private var tareasPendientes: [Tarea] {
        tareas.filter {
            estadoTarea($0) == .pendiente
        }
    }
    private var tareasCompletadas: [Tarea] {
        tareas.filter {
            estadoTarea($0) == .terminada
        }
    }
    private var tareasVencidas: [Tarea] {
        tareas.filter {
            estadoTarea($0) == .vencida
        }
    }
    private var progreso: Double {
        guard !tareas.isEmpty else {
            return 0
        }
        return Double(tareasCompletadas.count) /
            Double(tareas.count)
    }
    var body: some View {
        Group {
            if !accesoPermitido || accesoRechazado {
                accesoDenegado
            } else if detalleError != nil {
                vistaError
            } else if !cargaCompletada && !ServicioUsuariosAPI.esVistaPrevia {
                ProgressView()
            } else if let clase {
                contenidoPrincipal(clase)
            } else if ServicioUsuariosAPI.esVistaPrevia,
                      datosTareas.obtenerClase(claseID: claseID) != nil {
                accesoDenegado
            } else {
                ContentUnavailableView(
                    "classes.not_available",
                    systemImage: "exclamationmark.circle"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationTitle("classes.details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: accesoPermitido ? sesionUsuario.tokenAcceso : nil) {
            idCarga = UUID()
            claseServidor = nil
            respuestasServidor = []
            cargaCompletada = false
            detalleError = nil
            accesoRechazado = false
            await cargarDatos()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            idCarga = UUID()
            claseServidor = nil
            respuestasServidor = []
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                idCarga = UUID()
                claseServidor = nil
                respuestasServidor = []
                dismiss()
            }
        }
    }
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private func contenidoPrincipal(
        _ clase: Clase
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabeceraClase(clase)
                informacionClase(clase)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    VStack(alignment: .leading, spacing: 20) {
                        resumenAcademico
                        seccionTareas
                    }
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
    private func cabeceraClase(
        _ clase: Clase
    ) -> some View {
        tarjetaBase {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            distribucion {
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(colorClases.opacity(0.13))
                        .frame(width: 72, height: 72)
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(colorClases)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(clase.nombre)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Label(
                        "classes.enrolled",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(colorCompletada)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(colorCompletada.opacity(0.12))
                    .clipShape(Capsule())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func informacionClase(
        _ clase: Clase
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 8) {
                encabezadoSeccion(
                    titulo: "classes.information",
                    icono: "info.circle.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                HStack(spacing: 10) {
                    iconoCircular(
                        "person.fill",
                        color: colorClases,
                        tamaño: 32
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("classes.responsible_teacher")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                        Text(clase.profesor)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(tema.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
                if !clase.descripcion.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty {
                    separador
                    VStack(alignment: .leading, spacing: 6) {
                        Label(
                            "classes.description",
                            systemImage: "text.alignleft"
                        )
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(tema.texto)
                        Text(clase.descripcion)
                            .font(.subheadline)
                            .foregroundStyle(tema.textoSecundario)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
    private var notasDeClase: [Double] {
        if !ServicioUsuariosAPI.esVistaPrevia {
            return respuestasServidor.compactMap { $0.entrega?.calificacion }
        }
        guard let alumnoID else { return [] }
        let ids = Set(tareas.map(\.id))
        return datosTareas.entregas.filter {
            $0.alumnoID == alumnoID && ids.contains($0.tareaID)
        }.compactMap(\.calificacion)
    }
    private var notaMediaDeClase: String {
        let notas = notasDeClase
        guard !notas.isEmpty else { return "—" }
        let media = notas.reduce(0, +) / Double(notas.count)
        return media.formatted(.number.precision(.fractionLength(0...2))) + " / 10"
    }
    private var resumenCalificaciones: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("tasks.graded", systemImage: "checkmark.seal.fill")
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
            Text(verbatim: notasDeClase.count.formatted())
                .font(.headline)
                .foregroundStyle(tema.texto)
            separador
            Label("stats.average_grade", systemImage: "chart.bar.fill")
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
            Text(verbatim: notaMediaDeClase)
                .font(.headline)
                .foregroundStyle(tema.texto)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private var resumenAcademico: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.academic_progress",
                    icono: "chart.bar.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                LazyVGrid(
                    columns: dynamicTypeSize.isAccessibilitySize
                        ? [GridItem(.flexible())]
                        : [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)
                        ],
                    spacing: 10
                ) {
                    tarjetaEstadistica(
                        titulo: "classes.assigned_tasks",
                        valor: tareas.count,
                        icono: "doc.text.fill",
                        color: colorClases
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.pending",
                        valor: tareasPendientes.count,
                        icono: "clock.fill",
                        color: colorPendiente
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.completed",
                        valor: tareasCompletadas.count,
                        icono: "checkmark.circle.fill",
                        color: colorCompletada
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.expired",
                        valor: tareasVencidas.count,
                        icono: "exclamationmark.circle.fill",
                        color: colorVencida
                    )
                }
                separador
                    .padding(.vertical, 4)
                resumenCalificaciones
                if !tareas.isEmpty {
                    separador
                        .padding(.vertical, 4)
                    tarjetaProgreso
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
            iconoCircular(
                icono,
                color: color,
                tamaño: 42
            )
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
                .frame(minHeight: 34)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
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
    private var tarjetaProgreso: some View {
        VStack(alignment: .leading, spacing: 10) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 10))
            distribucion {
                Label(
                    "classes.task_progress",
                    systemImage: "chart.bar.fill"
                )
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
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
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(colorCompletada)
            }
            ProgressView(value: progreso)
                .progressViewStyle(.linear)
                .tint(colorCompletada)
                .accessibilityHidden(true)
            Text(
                "classes.completed_tasks_progress \(tareasCompletadas.count) \(tareas.count)"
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
    private var seccionTareas: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                encabezadoSeccion(
                    titulo: "classes.assigned_tasks",
                    icono: "doc.text.fill"
                )
                Text(verbatim: tareas.count.formatted())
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
            if tareas.isEmpty {
                avisoSinTareas
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(tareas) { tarea in
                        NavigationLink {
                            DetalleTarea(tareaID: tarea.id, alActualizar: { Task { await cargarDatos() } })
                        } label: {
                            tarjetaTarea(tarea)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func tarjetaTarea(
        _ tarea: Tarea
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    let distribucion = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                    distribucion {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(colorClases.opacity(0.13))
                                .frame(width: 48, height: 48)
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 23, weight: .medium))
                                .foregroundStyle(colorClases)
                        }
                        .accessibilityHidden(true)
                        Text(tarea.titulo)
                            .font(.headline)
                            .foregroundStyle(tema.texto)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                    }
                    if let nombreArchivo = tarea.nombreArchivo,
                       tarea.contenidoArchivo != nil {
                        Image(systemName: "paperclip")
                            .font(.subheadline)
                            .foregroundStyle(colorClases)
                            .accessibilityLabel(
                                Text(verbatim: nombreArchivo)
                            )
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colorClases)
                        .accessibilityHidden(true)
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
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                }
                separador
                    .padding(.vertical, 2)
                fechaLimite(tarea)
                etiquetasTarea(tarea)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private func fechaLimite(
        _ tarea: Tarea
    ) -> some View {
        HStack(spacing: 10) {
            iconoCircular(
                "calendar",
                color: colorClases,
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
        _ tarea: Tarea
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return distribucion {
            etiquetaEstado(tarea)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            if let calificacion = calificacionDeTarea(tarea) {
                etiquetaCalificacion(calificacion)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func calificacionDeTarea(_ tarea: Tarea) -> Double? {
        if !ServicioUsuariosAPI.esVistaPrevia {
            return respuestasServidor.first { $0.tarea.id == tarea.id }?.entrega?.calificacion
        }
        guard let alumnoID else { return nil }
        return Tareas.entregaDelAlumno(alumnoID: alumnoID, tareaID: tarea.id,
                                        entregas: datosTareas.entregas)?.calificacion
    }
    private func etiquetaEstado(
        _ tarea: Tarea
    ) -> some View {
        let estado = estadoTarea(tarea)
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
        _ calificacion: Double
    ) -> some View {
        let color = colorCalificacion(calificacion)
        return HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill")
                .accessibilityHidden(true)
            Text(
                calificacion,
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
        .accessibilityElement(children: .combine)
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
        _ calificacion: Double
    ) -> Color {
        if calificacion < 5 {
            return colorVencida
        } else if calificacion < 7 {
            return colorPendiente
        } else {
            return colorCompletada
        }
    }
    private var avisoSinTareas: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoCircular(
                    "doc.text",
                    color: tema.textoSecundario,
                    tamaño: 64
                )
                Text("classes.no_tasks")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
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
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        if let clase = datosTareas.clasesDelAlumno(
            alumnoID: DatosTareas.alumnoEjemploID
        ).first {
            DetalleClaseAlumno(claseID: clase.id)
        }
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
        if let clase = datosTareas.clasesDelAlumno(
            alumnoID: DatosTareas.alumnoEjemploID
        ).first {
            DetalleClaseAlumno(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        if let clase = datosTareas.clasesDelAlumno(
            alumnoID: DatosTareas.alumnoEjemploID
        ).first {
            DetalleClaseAlumno(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Alumno no matriculado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        if let clase = datosTareas.clases.first(
            where: {
                !$0.contieneAlumno(
                    DatosTareas.alumnoEjemploID
                )
            }
        ) {
            DetalleClaseAlumno(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            DetalleClaseAlumno(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
