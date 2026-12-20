import SwiftUI

struct DetalleClaseProfesor: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let claseID: UUID
    private let tema = TemaApp()
    @State private var claseServidor: Clase?
    @State private var estadisticasServidor: EstadisticasClaseAPI?
    @State private var tareasServidor: [Tarea] = []
    @State private var alumnosServidor: [RespuestaAlumnoMatriculadoAPI] = []
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var idCarga = UUID()
    private var accesoPermitido: Bool {
        sesionUsuario.esProfesor &&
        sesionUsuario.usuarioID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }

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
    private var colorCalificaciones: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var clase: Clase? {
        guard accesoPermitido, let profesorID = sesionUsuario.usuarioID else { return nil }
        let resultado = ServicioUsuariosAPI.esVistaPrevia
            ? datosTareas.obtenerClase(claseID: claseID) : claseServidor
        guard let resultado, resultado.perteneceAlProfesor(profesorID) else { return nil }
        return resultado
    }
    private var alumnos: [(id: UUID, nombre: String)] {
        guard clase != nil else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.alumnosMatriculados(claseID: claseID)
        }
        return alumnosServidor.map { (id: $0.id, nombre: $0.nombreCompleto) }
    }
    private var tareas: [Tarea] {
        guard clase != nil else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia { return datosTareas.tareasDeClase(claseID: claseID) }
        return tareasServidor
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
            let respuestaClase = try await ServicioClasesAPI.consultar(id: claseID, token: token)
            guard respuestaClase.profesorID == profesorID else {
                throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil)
            }
            let respuestaAlumnos = try await ServicioClasesAPI.listarAlumnos(claseID: claseID, token: token)
            let respuestaEstadisticas = try? await ServicioTareasAPI.estadisticasClase(claseID: claseID, token: token)
            let respuestaTareas = try await ServicioTareasAPI.listar(claseID: claseID, token: token)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            claseServidor = respuestaClase
            alumnosServidor = respuestaAlumnos
            estadisticasServidor = respuestaEstadisticas
            tareasServidor = respuestaTareas
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID,
                  accesoPermitido else { return }
            claseServidor = nil
            estadisticasServidor = nil
            alumnosServidor = []
            tareasServidor = []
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
    private var entregasDeClase: [EntregaTarea] {
        guard ServicioUsuariosAPI.esVistaPrevia else { return [] }
        let tareasIDs = Set(tareas.map(\.id))
        return datosTareas.entregas.filter {
            tareasIDs.contains($0.tareaID)
        }
    }
    private var numeroEntregas: Int {
        entregasDeClase.count
    }
    private var numeroEntregasCalificadas: Int {
        entregasDeClase.filter {
            $0.estaCalificada
        }.count
    }
    var body: some View {
        Group {
            if !accesoPermitido {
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
        .task(id: sesionUsuario.tokenAcceso) {
            idCarga = UUID()
            claseServidor = nil
            estadisticasServidor = nil
            alumnosServidor = []
            tareasServidor = []
            cargaCompletada = false
            detalleError = nil
            await cargarDatos()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in dismiss() }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido { dismiss() }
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
                resumenClase(clase)
                if !ServicioUsuariosAPI.esVistaPrevia && estadisticasServidor == nil {
                    Text("stats.unavailable")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
                seccionAlumnos
                seccionTareas(clase)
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
                        "common.teacher",
                        systemImage: "person.crop.rectangle"
                    )
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(colorClases)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(colorClases.opacity(0.10))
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
                        "calendar.badge.plus",
                        color: colorClases,
                        tamaño: 32
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("classes.creation_date")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                        Text(
                            clase.fechaCreacion,
                            format: .dateTime
                                .day()
                                .month(.abbreviated)
                                .year()
                        )
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(tema.texto)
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
    private func resumenClase(
        _ clase: Clase
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.summary",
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
                        titulo: "classes.enrolled_students",
                        valor: clase.numeroAlumnos,
                        icono: "person.2.fill",
                        color: colorAlumnos
                    )
                    tarjetaEstadistica(
                        titulo: "classes.assigned_tasks",
                        valor: tareas.count,
                        icono: "doc.text.fill",
                        color: colorTareas
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.received_submissions",
                        valor: ServicioUsuariosAPI.esVistaPrevia ? numeroEntregas : estadisticasServidor?.numeroEntregas,
                        icono: "tray.full.fill",
                        color: colorClases
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.graded",
                        valor: ServicioUsuariosAPI.esVistaPrevia ? numeroEntregasCalificadas : estadisticasServidor?.numeroCalificadas,
                        icono: "checkmark.seal.fill",
                        color: colorCalificaciones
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
    private var seccionAlumnos: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 8) {
                encabezadoConContador(
                    titulo: "classes.enrolled_students",
                    icono: "person.2.fill",
                    cantidad: alumnos.count,
                    color: colorAlumnos
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                if alumnos.isEmpty {
                    avisoSinContenido(
                        titulo: "classes.no_students",
                        icono: "person.2"
                    )
                } else {
                    ForEach(alumnos, id: \.id) { alumno in
                        filaAlumno(nombre: alumno.nombre)
                        if alumno.id != alumnos.last?.id {
                            separador
                        }
                    }
                }
            }
        }
    }
    private func filaAlumno(
        nombre: String
    ) -> some View {
        HStack(spacing: 12) {
            iconoCircular(
                "person.fill",
                color: colorAlumnos,
                tamaño: 40
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(nombre)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                Text("common.student")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(colorAlumnos)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
    private func seccionTareas(
        _ clase: Clase
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            encabezadoConContador(
                titulo: "classes.assigned_tasks",
                icono: "doc.text.fill",
                cantidad: tareas.count,
                color: colorTareas
            )
            NavigationLink {
                CrearTarea(claseInicialID: clase.id, alPublicar: {
                    Task { await cargarDatos() }
                })
            } label: {
                Label("tasks.create", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(tema.principal)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            separador
                .padding(.top, 2)
                .padding(.bottom, 4)
            if tareas.isEmpty {
                tarjetaBase {
                    avisoSinContenido(
                        titulo: "classes.no_tasks",
                        icono: "doc.text"
                    )
                }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(tareas) { tarea in
                        NavigationLink {
                            DetalleTareaProfesor(
                                tareaID: tarea.id, alActualizar: {
                                    Task { await cargarDatos() }
                                }
                            )
                        } label: {
                            tarjetaTarea(
                                tarea,
                                clase: clase
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func tarjetaTarea(
        _ tarea: Tarea,
        clase: Clase
    ) -> some View {
        let alumnosIDs = Set(clase.alumnosIDs)
        let alumnosConEntrega = Set(
            (ServicioUsuariosAPI.esVistaPrevia ? datosTareas.entregas : [])
                .filter {
                    $0.tareaID == tarea.id &&
                    alumnosIDs.contains($0.alumnoID)
                }
                .map(\.alumnoID)
        )
        let totalEntregas: Int? = ServicioUsuariosAPI.esVistaPrevia
            ? alumnosConEntrega.count
            : estadisticasServidor?.tareas.first { $0.tareaID == tarea.id }?.entregasMatriculados
        let totalAlumnos = clase.numeroAlumnos
        return tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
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
                            .fixedSize(
                                horizontal: false,
                                vertical: true
                            )
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                    }
                    if let nombreArchivo = tarea.nombreArchivo {
                        Image(systemName: "paperclip")
                            .font(.subheadline)
                            .foregroundStyle(colorTareas)
                            .accessibilityLabel(
                                Text(verbatim: nombreArchivo)
                            )
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(colorClases)
                        .accessibilityHidden(true)
                }
                Text(tarea.descripcion)
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .lineLimit(
                        dynamicTypeSize.isAccessibilitySize ? nil : 2
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .foregroundStyle(colorClases)
                        .accessibilityHidden(true)
                    Text(
                        tarea.fechaEntrega,
                        format: .dateTime
                            .day()
                            .month(.abbreviated)
                            .year()
                            .hour()
                            .minute()
                    )
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption)
                separador
                    .padding(.vertical, 2)
                if let totalEntregas, totalEntregas <= totalAlumnos {
                    progresoEntregas(entregas: totalEntregas, alumnos: totalAlumnos)
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private func progresoEntregas(
        entregas: Int,
        alumnos: Int
    ) -> some View {
        let colorProgreso = alumnos > 0 && entregas == alumnos
            ? colorAlumnos
            : colorClases
        return VStack(alignment: .leading, spacing: 10) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 10))
            distribucion {
                Label(
                    "tasks.received_submissions",
                    systemImage: "tray.full.fill"
                )
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Text(verbatim: "\(entregas.formatted()) / \(alumnos.formatted())")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(colorProgreso)
            }
            if alumnos > 0 {
                ProgressView(
                    value: Double(entregas),
                    total: Double(alumnos)
                )
                .progressViewStyle(.linear)
                .tint(colorProgreso)
                .accessibilityHidden(true)
            }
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
    private func avisoSinContenido(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        VStack(spacing: 10) {
            iconoCircular(
                icono,
                color: tema.textoSecundario,
                tamaño: 52
            )
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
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
    private func encabezadoConContador(
        titulo: LocalizedStringKey,
        icono: String,
        cantidad: Int,
        color: Color
    ) -> some View {
        HStack(spacing: 10) {
            encabezadoSeccion(
                titulo: titulo,
                icono: icono
            )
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
        if let clase = datosTareas.clasesDelProfesor(
            profesorID: DatosTareas.profesorEjemploID
        ).first {
            DetalleClaseProfesor(claseID: clase.id)
        }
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
        if let clase = datosTareas.clasesDelProfesor(
            profesorID: DatosTareas.profesorEjemploID
        ).first {
            DetalleClaseProfesor(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clasesDelProfesor(
            profesorID: DatosTareas.profesorEjemploID
        ).first {
            DetalleClaseProfesor(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            DetalleClaseProfesor(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Clase de otro profesor") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first(where: {
            $0.profesorID != DatosTareas.profesorEjemploID
        }) {
            DetalleClaseProfesor(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
