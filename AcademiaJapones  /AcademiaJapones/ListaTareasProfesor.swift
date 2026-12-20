import SwiftUI

struct ListaTareasProfesor: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tema = TemaApp()
    @State private var clasesServidor: [Clase] = []
    @State private var tareasServidor: [Tarea] = []
    @State private var estadisticasPorTarea: [UUID: EstadisticasTareaClaseAPI] = [:]
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    @State private var tokenCargado: String?
    @State private var profesorCargadoID: UUID?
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
    private var colorEntregadas: Color {
        colorScheme == .dark
            ? Color(red: 0.60, green: 0.80, blue: 0.55)
            : Color(red: 0.25, green: 0.47, blue: 0.25)
    }
    private var colorPendientes: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var profesorID: UUID? {
        guard sesionUsuario.esProfesor else {
            return nil
        }
        return sesionUsuario.usuarioID
    }
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarTareas &&
        profesorID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var clasesProfesor: [Clase] {
        guard accesoPermitido,
              let profesorID else {
            return []
        }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.clasesDelProfesor(profesorID: profesorID)
        }
        guard tokenCargado == sesionUsuario.tokenAcceso,
              profesorCargadoID == profesorID else { return [] }
        return clasesServidor
    }
    @MainActor
    private func cargarDatos() async {
        guard accesoPermitido, let profesorID else { return }
        if ServicioUsuariosAPI.esVistaPrevia { return }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        detalleError = nil
        do {
            // Consultas independientes, con las mismas comprobaciones de sesión.
            async let clasesPendientes = ServicioClasesAPI.listar(token: token)
            async let tareasPendientes = ServicioTareasAPI.listar(token: token)
            let (clases, tareas) = try await (clasesPendientes, tareasPendientes)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            let clasesIDs = Set(clases.map(\.id))
            guard clases.allSatisfy({ $0.profesorID == profesorID }),
                  tareas.allSatisfy({ clasesIDs.contains($0.claseID) }) else {
                throw ErrorAPI.respuestaInvalida
            }
            var estadisticas: [UUID: EstadisticasTareaClaseAPI] = [:]
            let clasesConTareas = Set(tareas.map(\.claseID))
            for clase in clases where clasesConTareas.contains(clase.id) {
                guard !Task.isCancelled, idCarga == identificador,
                      sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                if let resumen = try? await ServicioTareasAPI.estadisticasClase(claseID: clase.id, token: token) {
                    for fila in resumen.tareas {
                        estadisticas[fila.tareaID] = fila
                    }
                }
            }
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
            estadisticasPorTarea = estadisticas
            clasesServidor = clases
            tareasServidor = tareas
            tokenCargado = token
            profesorCargadoID = profesorID
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            clasesServidor = []
            tareasServidor = []
            estadisticasPorTarea = [:]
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
            Button("common.retry") {
                Task { await cargarDatos() }
            }
            .buttonStyle(.bordered)
        }
        .padding(24)
    }
    var body: some View {
        Group {
            if accesoPermitido {
                if ServicioUsuariosAPI.esVistaPrevia {
                    contenidoPrincipal
                } else if detalleError != nil {
                    vistaError
                } else if !cargaCompletada ||
                            tokenCargado != sesionUsuario.tokenAcceso ||
                            profesorCargadoID != profesorID {
                    ProgressView()
                } else {
                    contenidoPrincipal
                }
            } else {
                accesoDenegado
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
        .task(id: sesionUsuario.tokenAcceso) {
            idCarga = UUID()
            clasesServidor = []
            tareasServidor = []
            estadisticasPorTarea = [:]
            cargaCompletada = false
            detalleError = nil
            tokenCargado = nil
            profesorCargadoID = nil
            await cargarDatos()
        }
        .toolbar {
            if accesoPermitido {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        CrearTarea(alPublicar: {
                            Task { await cargarDatos() }
                        })
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(
                                clasesProfesor.isEmpty
                                    ? tema.textoSecundario
                                    : tema.texto
                            )
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text("tasks.create"))
                    .disabled(clasesProfesor.isEmpty)
                }
            }
        }
    }
    private var contenidoPrincipal: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if clasesProfesor.isEmpty {
                    avisoSinClases
                } else {
                    ForEach(clasesProfesor) { clase in
                        seccionClase(clase)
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
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private func seccionClase(
        _ clase: Clase
    ) -> some View {
        let tareas = tareasDeClase(clase)
        return VStack(alignment: .leading, spacing: 12) {
            cabeceraClase(
                clase,
                numeroTareas: tareas.count
            )
            separador
                .padding(.bottom, 2)
            if tareas.isEmpty {
                avisoSinTareas
            } else {
                ForEach(tareas) { tarea in
                    NavigationLink {
                        DetalleTareaProfesor(tareaID: tarea.id, alActualizar: {
                            Task { await cargarDatos() }
                        })
                    } label: {
                        tarjetaTarea(tarea, clase: clase)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func cabeceraClase(
        _ clase: Clase,
        numeroTareas: Int
    ) -> some View {
        HStack(spacing: 12) {
            iconoCircular(
                "books.vertical.fill",
                color: colorClases,
                tamaño: 42
            )
            VStack(alignment: .leading, spacing: 6) {
                Text(clase.nombre)
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 12))
                distribucion {
                    Label(
                        "tasks.student_count \(clase.numeroAlumnos)",
                        systemImage: "person.2.fill"
                    )
                    Label(
                        "tasks.task_count \(numeroTareas)",
                        systemImage: "doc.text.fill"
                    )
                }
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private func tarjetaTarea(
        _ tarea: Tarea,
        clase: Clase
    ) -> some View {
        let totalAlumnos = clase.numeroAlumnos
        let entregadas = numeroEntregas(
            tarea: tarea,
            clase: clase
        )
        return tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                cabeceraTarea(tarea)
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
                if let entregadas, entregadas <= totalAlumnos {
                    progresoEntregas(
                        entregadas: entregadas,
                        pendientes: totalAlumnos - entregadas,
                        totalAlumnos: totalAlumnos
                    )
                } else {
                    Text("stats.unavailable")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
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
            if tarea.nombreArchivo != nil {
                Image(systemName: "paperclip")
                    .font(.subheadline)
                    .foregroundStyle(colorTareas)
                    .accessibilityLabel(Text("tasks.attached_material"))
            }
            if ServicioUsuariosAPI.esVistaPrevia {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(colorTareas)
                    .accessibilityHidden(true)
            }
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
    private func progresoEntregas(
        entregadas: Int,
        pendientes: Int,
        totalAlumnos: Int
    ) -> some View {
        let todasEntregadas = totalAlumnos > 0 &&
            entregadas == totalAlumnos
        let colorProgreso = todasEntregadas
            ? colorEntregadas
            : colorClases
        return VStack(alignment: .leading, spacing: 10) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            distribucion {
                indicadorEntregadas(entregadas)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                indicadorPendientes(pendientes)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if totalAlumnos > 0 {
                ProgressView(
                    value: Double(entregadas),
                    total: Double(totalAlumnos)
                )
                .progressViewStyle(.linear)
                .tint(colorProgreso)
                .accessibilityHidden(true)
            }
            Text(
                "tasks.submission_progress \(entregadas) \(totalAlumnos)"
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
    private func indicadorEntregadas(
        _ cantidad: Int
    ) -> some View {
        Label(
            "tasks.submitted_count \(cantidad)",
            systemImage: "checkmark.circle.fill"
        )
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(colorEntregadas)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(colorEntregadas.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .fixedSize(horizontal: false, vertical: true)
    }
    private func indicadorPendientes(
        _ cantidad: Int
    ) -> some View {
        Label(
            "tasks.pending_count \(cantidad)",
            systemImage: "clock.fill"
        )
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(
            cantidad == 0
                ? tema.textoSecundario
                : colorPendientes
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            cantidad == 0
                ? tema.destacado
                : colorPendientes.opacity(0.12)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .fixedSize(horizontal: false, vertical: true)
    }
    private func tareasDeClase(
        _ clase: Clase
    ) -> [Tarea] {
        if !ServicioUsuariosAPI.esVistaPrevia {
            return tareasServidor.filter { $0.claseID == clase.id }
        }
        guard datosTareas.puedeGestionarTareasDeClase(
            claseID: clase.id,
            sesion: sesionUsuario
        ) else {
            return []
        }
        return datosTareas.tareasDeClase(
            claseID: clase.id
        )
    }
    private func numeroEntregas(
        tarea: Tarea,
        clase: Clase
    ) -> Int? {
        if !ServicioUsuariosAPI.esVistaPrevia {
            return estadisticasPorTarea[tarea.id]?.entregasMatriculados
        }
        let entregas = Tareas.entregasDeTarea(
            tareaID: tarea.id,
            entregas: datosTareas.entregas
        )
        let alumnosMatriculados = Set(clase.alumnosIDs)
        let alumnosQueHanEntregado = Set(
            entregas.map(\.alumnoID)
        )
        return alumnosMatriculados
            .intersection(alumnosQueHanEntregado)
            .count
    }
    private var avisoSinClases: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoCircular(
                    "books.vertical",
                    color: colorClases,
                    tamaño: 64
                )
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
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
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
#Preview("Profesor") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaTareasProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Profesor - Modo oscuro") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaTareasProfesor()
    }
    .environmentObject(datosTareas)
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
        ListaTareasProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        ListaTareasProfesor()
    }
    .environmentObject(datosTareas)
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
        ListaTareasProfesor()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
