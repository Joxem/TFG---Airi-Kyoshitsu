import SwiftUI
import QuickLook

struct DetalleTareaProfesor: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tareaID: UUID
    var alActualizar: () -> Void = {}
    @State private var tareaServidor: Tarea?
    @State private var claseServidor: Clase?
    @State private var entregasServidor: [EntregaProfesorAPI] = []
    @State private var descargandoEntregas: Set<UUID> = []
    @State private var cargaCompletada = false
    @State private var errorCarga: String?
    @State private var errorEliminar: String?
    @State private var eliminando = false
    @State private var idCarga = UUID()
    private let tema = TemaApp()
    @State private var mostrarEditarTarea = false
    @State private var mostrarConfirmacionEliminar = false
    @State private var mostrarErrorEliminacion = false
    @State private var entregaParaCalificar: EntregaTarea?
    @State private var documentoParaVisualizar: URL?
    @State private var materialParaCompartir: URL?
    @State private var tareaMaterialPreparado: Tarea?
    @State private var documentosParaCompartir: [UUID: URL] = [:]
    @State private var mostrarErrorVisualizacion = false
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
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var colorCalificaciones: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var tarea: Tarea? {
        ServicioUsuariosAPI.esVistaPrevia ? datosTareas.obtenerTarea(tareaID: tareaID) : tareaServidor
    }
    private var clase: Clase? {
        guard let tarea else {
            return nil
        }
        if !ServicioUsuariosAPI.esVistaPrevia { return claseServidor }
        return datosTareas.obtenerClase(claseID: tarea.claseID)
    }
    private var sesionValida: Bool {
        sesionUsuario.puedeGestionarTareas &&
        (ServicioUsuariosAPI.esVistaPrevia || sesionUsuario.accesoCompleto)
    }
    private var accesoPermitido: Bool {
        guard sesionValida else { return false }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.puedeGestionarTarea(tareaID: tareaID, sesion: sesionUsuario)
        }
        return tareaServidor != nil && claseServidor != nil && claseServidor?.profesorID == sesionUsuario.usuarioID
    }
    private var puedeCalificar: Bool {
        guard accesoPermitido, sesionUsuario.puedeCalificarEntregas else { return false }
        return !ServicioUsuariosAPI.esVistaPrevia || datosTareas.puedeCalificarTarea(
            tareaID: tareaID, sesion: sesionUsuario)
    }
    private func puedeCalificarEntrega(_ id: UUID) -> Bool {
        guard puedeCalificar, entregasTarea.contains(where: { $0.id == id }) else { return false }
        return !ServicioUsuariosAPI.esVistaPrevia || datosTareas.puedeCalificarEntrega(
            entregaID: id, sesion: sesionUsuario)
    }
    private var entregasTarea: [EntregaTarea] {
        guard accesoPermitido, let clase else { return [] }
        if !ServicioUsuariosAPI.esVistaPrevia {
            return entregasServidor.map { $0.entrega.convertir(contenido: Data()) }
        }
        return datosTareas.entregasDeTarea(tareaID: tareaID)
            .filter { clase.contieneAlumno($0.alumnoID) }
            .sorted { $0.fechaEntrega < $1.fechaEntrega }
    }
    private var totalAlumnos: Int {
        guard accesoPermitido else {
            return 0
        }
        return clase?.numeroAlumnos ?? 0
    }
    private var totalEntregas: Int {
        Set(entregasTarea.filter { clase?.contieneAlumno($0.alumnoID) == true }.map(\.alumnoID)).count
    }
    private var totalPendientes: Int {
        max(0, totalAlumnos - totalEntregas)
    }
    private var totalCalificadas: Int {
        entregasTarea.filter {
            $0.estaCalificada
        }.count
    }
    private var totalSinCalificar: Int {
        entregasTarea.count - totalCalificadas
    }
    var body: some View { vistaAlertas }

    private var contenidoVista: some View {
        Group {
            if !sesionValida {
                accesoDenegado
            } else if let errorCarga {
                VStack(spacing: 12) {
                    Text(verbatim: errorCarga).multilineTextAlignment(.center)
                    Button("common.retry") { Task { await cargarServidor() } }
                        .buttonStyle(.bordered)
                }.padding(24)
            } else if !ServicioUsuariosAPI.esVistaPrevia && !cargaCompletada {
                ProgressView()
            } else if let tarea, let clase {
                if accesoPermitido {
                    contenidoPrincipal(
                        tarea: tarea,
                        clase: clase
                    )
                } else {
                    accesoDenegado
                }
            } else {
                tareaNoDisponible
            }
        }
        .disabled(eliminando)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
    }
    private var vistaNavegacion: some View {
        contenidoVista
        .navigationTitle("tasks.details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: sesionUsuario.tokenAcceso) { await cargarServidor() }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in dismiss() }
        .toolbar {
            if accesoPermitido && !eliminando {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        guard accesoPermitido else {
                            return
                        }
                        mostrarEditarTarea = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(tema.texto)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text("tasks.edit"))
                    Button(role: .destructive) {
                        guard accesoPermitido else {
                            return
                        }
                        mostrarConfirmacionEliminar = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(colorError)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text("tasks.delete"))
                }
            }
        }
    }
    private var vistaFormularios: some View {
        vistaNavegacion
        .sheet(isPresented: $mostrarEditarTarea) {
            NavigationStack {
                if accesoPermitido {
                    EditarTarea(tareaID: tareaID, alActualizar: {
                        alActualizar()
                        Task { await cargarServidor() }
                    })
                } else {
                    accesoDenegado
                }
            }
            .environmentObject(datosTareas)
            .environmentObject(sesionUsuario)
        }
        .sheet(item: $entregaParaCalificar) { entrega in
            NavigationStack {
                if puedeCalificarEntrega(entrega.id), let tarea, let clase {
                    CalificarEntrega(entregaID: entrega.id,
                        entregaServidor: ServicioUsuariosAPI.esVistaPrevia ? nil : entrega,
                        tareaServidor: tarea, claseServidor: clase,
                        nombreAlumnoServidor: nombreAlumno(entrega.alumnoID),
                        alActualizar: {
                            alActualizar()
                            Task { await cargarServidor() }
                        })
                } else {
                    accesoDenegado
                }
            }
            .environmentObject(datosTareas)
            .environmentObject(sesionUsuario)
        }
    }
    private var vistaSesion: some View {
        vistaFormularios
        .task(id: tarea) {
            if accesoPermitido,
               let tarea {
                prepararMaterialAdjunto(tarea)
            } else {
                limpiarDocumentos()
            }
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                cerrarAccionesPendientes()
                limpiarDocumentos()
            } else if let tarea {
                prepararMaterialAdjunto(tarea)
            }
        }
        .onChange(of: puedeCalificar) { _, permitido in
            if !permitido {
                entregaParaCalificar = nil
            }
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            cerrarAccionesPendientes()
            limpiarDocumentos()
            if accesoPermitido,
               let tarea {
                prepararMaterialAdjunto(tarea)
            }
        }
        .onChange(of: entregasTarea.map(\.id)) { _, nuevosIDs in
            documentosParaCompartir = documentosParaCompartir.filter {
                nuevosIDs.contains($0.key)
            }
            documentoParaVisualizar = nil
            if let entrega = entregaParaCalificar,
               !nuevosIDs.contains(entrega.id) {
                entregaParaCalificar = nil
            }
        }
        .quickLookPreview($documentoParaVisualizar)
    }
    private var vistaAlertas: some View {
        vistaSesion
        .alert(
            "tasks.preview_error_title",
            isPresented: $mostrarErrorVisualizacion
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text("tasks.preview_error_message")
        }
        .alert(
            "tasks.confirm_delete_title",
            isPresented: $mostrarConfirmacionEliminar
        ) {
            Button("common.delete", role: .destructive) {
                eliminarTarea()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("tasks.confirm_delete_message")
        }
        .alert(
            "tasks.deletion_error_title",
            isPresented: $mostrarErrorEliminacion
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let errorEliminar { Text(verbatim: errorEliminar) }
            else { Text("tasks.deletion_error_message") }
        }
    }
    private func contenidoPrincipal(
        tarea: Tarea,
        clase: Clase
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabeceraTarea(tarea: tarea, clase: clase)
                informacionTarea(tarea: tarea, clase: clase)
                descripcionTarea(tarea)
                if let nombreArchivo = tarea.nombreArchivo,
                   let contenido = tarea.contenidoArchivo {
                    materialAdjunto(
                        tarea: tarea,
                        nombreArchivo: nombreArchivo,
                        contenido: contenido
                    )
                }
                estadisticasEntregas()
                estadisticasCalificaciones()
                listadoEntregas()
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable { await cargarServidor() }
    }
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private var tareaNoDisponible: some View {
        ContentUnavailableView(
            "tasks.not_available",
            systemImage: "exclamationmark.circle",
            description: Text("tasks.not_available_description")
        )
    }
    private func cabeceraTarea(
        tarea: Tarea,
        clase: Clase
    ) -> some View {
        tarjetaBase {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            distribucion {
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(colorTareas.opacity(0.13))
                        .frame(width: 72, height: 72)
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(colorTareas)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(tarea.titulo)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Label(
                        clase.nombre,
                        systemImage: "books.vertical.fill"
                    )
                    .font(.subheadline)
                    .foregroundStyle(colorClases)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func informacionTarea(
        tarea: Tarea,
        clase: Clase
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 10) {
                informacion(
                    icono: "person.fill",
                    titulo: "common.teacher",
                    valor: clase.profesor
                )
                separador
                informacion(
                    icono: "calendar.badge.plus",
                    titulo: "tasks.publication_date",
                    valor: fechaFormateada(tarea.fechaPublicacion)
                )
                separador
                informacion(
                    icono: "calendar",
                    titulo: "tasks.deadline",
                    valor: fechaFormateada(tarea.fechaEntrega)
                )
            }
        }
    }
    private func descripcionTarea(_ tarea: Tarea) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.description",
                    icono: "text.alignleft",
                    color: colorTareas
                )
                separador
                Text(tarea.descripcion)
                    .font(.body)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }
    private func materialAdjunto(
        tarea: Tarea,
        nombreArchivo: String,
        contenido: Data
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.attached_material",
                    icono: "paperclip",
                    color: colorTareas
                )
                separador
                tarjetaDocumento(
                    nombreArchivo: nombreArchivo,
                    contenido: contenido
                )
                VStack(spacing: 10) {
                    Button {
                        visualizarMaterialProfesor()
                    } label: {
                        etiquetaBotonSecundario(
                            titulo: "common.view_document",
                            icono: "eye"
                        )
                    }
                    .buttonStyle(.plain)
                    if accesoPermitido,
                       let documento = materialParaCompartir,
                       tareaMaterialPreparado == tarea {
                        botonCompartir(documento)
                    }
                }
            }
        }
    }
    private func prepararMaterialAdjunto(_ tareaActual: Tarea) {
        materialParaCompartir = nil
        tareaMaterialPreparado = nil
        guard accesoPermitido,
              tarea == tareaActual,
              let nombreArchivo = tareaActual.nombreArchivo,
              let contenido = tareaActual.contenidoArchivo else {
            return
        }
        do {
            materialParaCompartir = try prepararDocumentoTemporal(
                identificador: tareaActual.id,
                nombreArchivo: nombreArchivo,
                contenido: contenido,
                categoria: "MaterialProfesor"
            )
            tareaMaterialPreparado = tareaActual
        } catch {
            mostrarErrorVisualizacion = true
        }
    }
    private func estadisticasEntregas() -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.submission_summary",
                    icono: "tray.full.fill",
                    color: colorTareas
                )
                separador
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "tasks.total_students",
                        valor: totalAlumnos,
                        icono: "person.2.fill",
                        color: colorClases
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.completed",
                        valor: totalEntregas,
                        icono: "checkmark.circle.fill",
                        color: colorCompletada
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.pending",
                        valor: totalPendientes,
                        icono: "clock.fill",
                        color: colorPendiente
                    )
                }
                progresoEstadistico(
                    valor: totalEntregas,
                    total: totalAlumnos,
                    descripcion: "tasks.submission_progress \(totalEntregas) \(totalAlumnos)",
                    color: totalAlumnos > 0 && totalEntregas == totalAlumnos
                        ? colorCompletada
                        : colorClases
                )
            }
        }
    }
    private func estadisticasCalificaciones() -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.grading_summary",
                    icono: "checkmark.seal.fill",
                    color: colorCalificaciones
                )
                separador
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "tasks.graded",
                        valor: totalCalificadas,
                        icono: "checkmark.seal.fill",
                        color: colorCompletada
                    )
                    tarjetaEstadistica(
                        titulo: "tasks.not_graded",
                        valor: totalSinCalificar,
                        icono: "clock.fill",
                        color: colorPendiente
                    )
                }
                if !entregasTarea.isEmpty {
                    progresoEstadistico(
                        valor: totalCalificadas,
                        total: entregasTarea.count,
                        descripcion: "tasks.grading_progress \(totalCalificadas) \(entregasTarea.count)",
                        color: totalSinCalificar == 0
                            ? colorCompletada
                            : colorCalificaciones
                    )
                }
            }
        }
    }
    private func tarjetaEstadistica(
        titulo: LocalizedStringKey,
        valor: Int,
        icono: String,
        color: Color
    ) -> some View {
        VStack(spacing: 8) {
            iconoCircular(
                icono,
                color: color,
                tamaño: 42
            )
            Text(valor.formatted())
                .font(.title2)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tema.texto)
            Text(titulo)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .frame(minHeight: 36)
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
    private func progresoEstadistico(
        valor: Int,
        total: Int,
        descripcion: LocalizedStringKey,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if total > 0 {
                HStack {
                    Spacer(minLength: 0)
                    Text(
                        Double(valor) / Double(total),
                        format: .percent.precision(.fractionLength(0))
                    )
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(color)
                }
                ProgressView(
                    value: Double(valor),
                    total: Double(total)
                )
                .progressViewStyle(.linear)
                .tint(color)
                .accessibilityHidden(true)
            }
            Text(descripcion)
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
    private func listadoEntregas() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                encabezadoSeccion(
                    titulo: "tasks.received_submissions",
                    icono: "tray.full.fill",
                    color: colorTareas
                )
                Text(entregasTarea.count.formatted())
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(colorTareas)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(colorTareas.opacity(0.13))
                    .clipShape(Capsule())
            }
            separador
                .padding(.bottom, 2)
            if entregasTarea.isEmpty {
                avisoSinEntregas
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(entregasTarea) { entrega in
                        tarjetaEntrega(entrega)
                    }
                }
            }
        }
    }
    private var avisoSinEntregas: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                iconoCircular(
                    "tray",
                    color: tema.textoSecundario,
                    tamaño: 56
                )
                Text("tasks.no_submissions")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }
    private func tarjetaEntrega(
        _ entrega: EntregaTarea
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                cabeceraEntrega(entrega)
                separador
                tarjetaDocumento(
                    nombreArchivo: entrega.nombreArchivo,
                    contenido: entrega.contenidoArchivo
                )
                VStack(spacing: 10) {
                    Button {
                        visualizarEntrega(entregaID: entrega.id)
                    } label: {
                        etiquetaBotonSecundario(
                            titulo: "common.view_document",
                            icono: "eye"
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(descargandoEntregas.contains(entrega.id))
                    if descargandoEntregas.contains(entrega.id) { ProgressView() }
                    if accesoPermitido,
                       let documento = documentosParaCompartir[entrega.id] {
                        botonCompartir(documento)
                    }
                }
                separador
                informacionCalificacion(entrega)
                if puedeCalificarEntrega(entrega.id) {
                    botonCalificar(entrega)
                }
            }
        }
        .task(id: sesionUsuario.tokenAcceso) {
            if ServicioUsuariosAPI.esVistaPrevia {
                prepararEntregaParaCompartir(entregaID: entrega.id)
            } else {
                await descargarDocumentoEntrega(entregaID: entrega.id, visualizar: false)
            }
        }
    }
    private func cabeceraEntrega(
        _ entrega: EntregaTarea
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return distribucion {
            iconoCircular(
                "person.fill",
                color: colorTareas,
                tamaño: 48
            )
            VStack(alignment: .leading, spacing: 6) {
                Text(nombreAlumno(entrega.alumnoID))
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                Text(fechaFormateada(entrega.fechaEntrega))
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
                etiquetaEstadoCalificacion(entrega)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private func etiquetaEstadoCalificacion(
        _ entrega: EntregaTarea
    ) -> some View {
        let titulo: LocalizedStringKey = entrega.estaCalificada
            ? "tasks.graded"
            : "tasks.not_graded"
        let color = entrega.estaCalificada
            ? colorCompletada
            : colorPendiente
        return Label(
            titulo,
            systemImage: entrega.estaCalificada
                ? "checkmark.seal.fill"
                : "clock.fill"
        )
        .font(.caption)
        .fontWeight(.semibold)
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.12))
        .clipShape(Capsule())
        .fixedSize(horizontal: false, vertical: true)
    }
    private func prepararEntregaParaCompartir(
        entregaID: UUID
    ) {
        guard accesoPermitido,
              let entrega = entregasTarea.first(
                  where: { $0.id == entregaID }
              ) else {
            documentosParaCompartir[entregaID] = nil
            return
        }
        do {
            documentosParaCompartir[entregaID] =
                try prepararDocumentoTemporal(
                    identificador: entrega.id,
                    nombreArchivo: entrega.nombreArchivo,
                    contenido: entrega.contenidoArchivo,
                    categoria: "EntregasAlumno"
                )
        } catch {
            documentosParaCompartir[entregaID] = nil
            mostrarErrorVisualizacion = true
        }
    }
    private func informacionCalificacion(
        _ entrega: EntregaTarea
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let calificacion = entrega.calificacion {
                encabezadoSeccion(
                    titulo: "tasks.grade",
                    icono: "checkmark.seal.fill",
                    color: colorCalificaciones
                )
                tarjetaCalificacion(calificacion)
                if let fecha = entrega.fechaCalificacion {
                    informacion(
                        icono: "calendar",
                        titulo: "tasks.grading_date",
                        valor: fechaFormateada(fecha)
                    )
                }
                if let comentario = entrega.comentarioProfesor,
                   !comentario.trimmingCharacters(
                    in: .whitespacesAndNewlines
                   ).isEmpty {
                    comentariosProfesor(comentario)
                }
            }
        }
    }
    private func tarjetaCalificacion(
        _ calificacion: Double
    ) -> some View {
        let color = colorCalificacion(calificacion)
        return VStack(alignment: .leading, spacing: 12) {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            distribucion {
                iconoCircular(
                    "checkmark.seal.fill",
                    color: color,
                    tamaño: 48
                )
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(
                        calificacion,
                        format: .number.precision(.fractionLength(1))
                    )
                    .font(.system(.largeTitle, design: .rounded))
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(color)
                    Text(verbatim: "/ 10")
                        .font(.title3)
                        .foregroundStyle(tema.textoSecundario)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("tasks.grade"))
            .accessibilityValue(
                Text(verbatim: "\(calificacion.formatted(.number.precision(.fractionLength(1)).locale(locale))) / 10")
            )
            ProgressView(
                value: min(max(calificacion, 0), 10),
                total: 10
            )
            .progressViewStyle(.linear)
            .tint(color)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private func comentariosProfesor(
        _ comentario: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "tasks.teacher_feedback",
                systemImage: "text.bubble.fill"
            )
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(colorTareas)
            Text(comentario)
                .font(.body)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private func botonCalificar(
        _ entrega: EntregaTarea
    ) -> some View {
        let titulo: LocalizedStringKey = entrega.estaCalificada
            ? "tasks.edit_grade"
            : "tasks.grade_submission"
        let icono = entrega.estaCalificada
            ? "pencil"
            : "checkmark.seal.fill"
        return Button {
            guard puedeCalificar,
                  puedeCalificarEntrega(entrega.id),
                  let entregaActual = entregasTarea.first(
                    where: { $0.id == entrega.id }
                  ) else {
                return
            }
            entregaParaCalificar = entregaActual
        } label: {
            if entrega.estaCalificada {
                etiquetaBotonSecundario(
                    titulo: titulo,
                    icono: icono
                )
            } else {
                Label(titulo, systemImage: icono)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 16)
                    .background(tema.principal)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .contentShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .buttonStyle(.plain)
    }
    private func colorCalificacion(_ nota: Double) -> Color {
        if nota < 5 {
            return colorError
        } else if nota < 7 {
            return colorPendiente
        } else {
            return colorCompletada
        }
    }
    private func nombreAlumno(_ alumnoID: UUID) -> String {
        if !ServicioUsuariosAPI.esVistaPrevia {
            return entregasServidor.first { $0.entrega.alumnoID == alumnoID }?.nombreAlumno ?? alumnoID.uuidString
        }
        return datosTareas.nombreAlumno(alumnoID: alumnoID) ?? alumnoID.uuidString
    }
    private func informacion(
        icono: String,
        titulo: LocalizedStringKey,
        valor: String
    ) -> some View {
        HStack(spacing: 12) {
            iconoCircular(
                icono,
                color: colorTareas,
                tamaño: 36
            )
            VStack(alignment: .leading, spacing: 5) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Text(verbatim: valor)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
    private func fechaFormateada(_ fecha: Date) -> String {
        fecha.formatted(
            .dateTime
                .day()
                .month(.abbreviated)
                .year()
                .hour()
                .minute()
                .locale(locale)
        )
    }
    private func tarjetaDocumento(
        nombreArchivo: String,
        contenido: Data
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(colorTareas.opacity(0.13))
                    .frame(width: 48, height: 52)
                Image(systemName: "doc.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(colorTareas)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: nombreArchivo)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                if !contenido.isEmpty {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(contenido.count), countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
    private func botonCompartir(_ documento: URL) -> some View {
        ShareLink(item: documento) {
            etiquetaBotonSecundario(
                titulo: "common.share_document",
                icono: "square.and.arrow.up"
            )
        }
        .buttonStyle(.plain)
        .disabled(!accesoPermitido)
    }
    private func etiquetaBotonSecundario(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        Label(titulo, systemImage: icono)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(colorTareas)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(colorTareas.opacity(0.09))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(colorTareas.opacity(0.35), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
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
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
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
    private func prepararDocumentoTemporal(
        identificador: UUID,
        nombreArchivo: String,
        contenido: Data,
        categoria: String
    ) throws -> URL {
        guard accesoPermitido else {
            throw CocoaError(.fileReadNoPermission)
        }
        let gestorArchivos = FileManager.default
        let directorioTemporal = gestorArchivos
            .temporaryDirectory
            .appendingPathComponent(categoria, isDirectory: true)
            .appendingPathComponent(identificador.uuidString, isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let nombreSeguro = URL(
            fileURLWithPath: nombreArchivo
        ).lastPathComponent
        guard !nombreSeguro.isEmpty,
              nombreSeguro != ".",
              nombreSeguro != "..",
              nombreSeguro != "/" else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let urlArchivo = directorioTemporal
            .appendingPathComponent(nombreSeguro)
        try gestorArchivos.createDirectory(
            at: directorioTemporal,
            withIntermediateDirectories: true,
            attributes: nil
        )
        try contenido.write(
            to: urlArchivo,
            options: .atomic
        )
        return urlArchivo
    }
    private func visualizarMaterialProfesor() {
        guard accesoPermitido,
              let tarea,
              let nombreArchivo = tarea.nombreArchivo,
              let contenido = tarea.contenidoArchivo else {
            return
        }
        visualizarDocumento(
            identificador: tarea.id,
            nombreArchivo: nombreArchivo,
            contenido: contenido,
            categoria: "MaterialProfesor"
        )
    }
    private func visualizarEntrega(entregaID: UUID) {
        if !ServicioUsuariosAPI.esVistaPrevia {
            Task { await descargarDocumentoEntrega(entregaID: entregaID, visualizar: true) }
            return
        }
        guard accesoPermitido,
              let entrega = entregasTarea.first(
                  where: { $0.id == entregaID }
              ) else {
            return
        }
        visualizarDocumento(
            identificador: entrega.id,
            nombreArchivo: entrega.nombreArchivo,
            contenido: entrega.contenidoArchivo,
            categoria: "EntregasAlumno"
        )
    }
    @MainActor
    private func descargarDocumentoEntrega(entregaID: UUID, visualizar: Bool) async {
        guard accesoPermitido, let token = sesionUsuario.tokenAcceso,
              let entrega = entregasServidor.first(where: { $0.entrega.id == entregaID })?.entrega else { return }
        if let url = documentosParaCompartir[entregaID], FileManager.default.fileExists(atPath: url.path) {
            if visualizar { documentoParaVisualizar = url }
            return
        }
        guard !descargandoEntregas.contains(entregaID) else { return }
        descargandoEntregas.insert(entregaID)
        defer { descargandoEntregas.remove(entregaID) }
        do {
            let documento = try await ServicioTareasAPI.descargarEntrega(entrega, token: token)
            guard !Task.isCancelled, accesoPermitido, sesionUsuario.tokenAcceso == token,
                  entregasServidor.contains(where: { $0.entrega.id == entregaID }) else { return }
            let url = try prepararDocumentoTemporal(identificador: entregaID,
                nombreArchivo: documento.nombreArchivo, contenido: documento.contenidoArchivo,
                categoria: "EntregasAlumno")
            documentosParaCompartir[entregaID] = url
            if visualizar { documentoParaVisualizar = url }
        } catch {
            guard !Task.isCancelled, sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            if visualizar { mostrarErrorVisualizacion = true }
        }
    }
    private func visualizarDocumento(
        identificador: UUID,
        nombreArchivo: String,
        contenido: Data,
        categoria: String
    ) {
        guard accesoPermitido else {
            return
        }
        do {
            documentoParaVisualizar = try prepararDocumentoTemporal(
                identificador: identificador,
                nombreArchivo: nombreArchivo,
                contenido: contenido,
                categoria: categoria
            )
        } catch {
            mostrarErrorVisualizacion = true
        }
    }
    private func limpiarDocumentos() {
        materialParaCompartir = nil
        tareaMaterialPreparado = nil
        documentosParaCompartir.removeAll()
        documentoParaVisualizar = nil
    }
    private func cerrarAccionesPendientes() {
        mostrarEditarTarea = false
        mostrarConfirmacionEliminar = false
        mostrarErrorEliminacion = false
        mostrarErrorVisualizacion = false
        entregaParaCalificar = nil
    }
    @MainActor
    private func cargarServidor() async {
        guard !ServicioUsuariosAPI.esVistaPrevia, sesionValida, !eliminando,
              let token = sesionUsuario.tokenAcceso, let profesorID = sesionUsuario.usuarioID else { return }
        let carga = UUID()
        idCarga = carga
        errorCarga = nil
        do {
            let tarea = try await ServicioTareasAPI.consultar(id: tareaID, token: token, incluirArchivo: true)
            let clase = try await ServicioClasesAPI.consultar(id: tarea.claseID, token: token)
            guard clase.profesorID == profesorID else { throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil) }
            let entregas = try await ServicioTareasAPI.listarEntregas(tareaID: tareaID, token: token)
            guard !Task.isCancelled, idCarga == carga, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, sesionValida else { return }
            tareaServidor = tarea
            claseServidor = clase
            entregasServidor = entregas
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == carga, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, sesionValida else { return }
            tareaServidor = nil
            claseServidor = nil
            entregasServidor = []
            cargaCompletada = false
            errorCarga = error.localizedDescription
        }
    }
    @MainActor
    private func eliminarTarea() {
        guard accesoPermitido, !eliminando else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            if datosTareas.eliminarTarea(tareaID: tareaID, sesion: sesionUsuario) {
                alActualizar(); limpiarDocumentos(); dismiss()
            } else { mostrarErrorEliminacion = true }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        eliminando = true
        idCarga = UUID()
        Task {
            defer { eliminando = false }
            do {
                try await ServicioTareasAPI.eliminar(id: tareaID, token: token)
                guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                alActualizar(); limpiarDocumentos(); dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                errorEliminar = error.localizedDescription
                mostrarErrorEliminacion = true
            }
        }
    }

}
#Preview("Profesor") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let tarea = datosTareas.tareas.first(where: {
            datosTareas.puedeGestionarTarea(
                tareaID: $0.id,
                sesion: sesionUsuario
            )
        }) {
            DetalleTareaProfesor(tareaID: tarea.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let tarea = datosTareas.tareas.first(where: {
            datosTareas.puedeGestionarTarea(
                tareaID: $0.id,
                sesion: sesionUsuario
            )
        }) {
            DetalleTareaProfesor(tareaID: tarea.id)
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
        if let tarea = datosTareas.tareas.first(where: {
            datosTareas.puedeGestionarTarea(
                tareaID: $0.id,
                sesion: sesionUsuario
            )
        }) {
            DetalleTareaProfesor(tareaID: tarea.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Tarea de otro profesor") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let tarea = datosTareas.tareas.first(where: {
            !datosTareas.puedeGestionarTarea(
                tareaID: $0.id,
                sesion: sesionUsuario
            )
        }) {
            DetalleTareaProfesor(tareaID: tarea.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        if let tarea = datosTareas.tareas.first {
            DetalleTareaProfesor(tareaID: tarea.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Tarea no disponible") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        DetalleTareaProfesor(tareaID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
