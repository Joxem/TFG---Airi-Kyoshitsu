import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct DetalleTarea: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tareaID: UUID
    var alActualizar: () -> Void = {}
    private let tema = TemaApp()
    @State private var tareaServidor: Tarea?
    @State private var claseServidor: Clase?
    @State private var entregaServidor: EntregaTarea?
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var errorEntregaServidor: String?
    @State private var idCarga = UUID()
    @State private var tokenCargado: String?
    @State private var alumnoCargadoID: UUID?
    @State private var enviando = false
    @State private var cargando = false
    @State private var documentoParaVisualizar: URL?
    @State private var documentoParaCompartir: URL?
    @State private var materialParaCompartir: URL?
    @State private var mostrarErrorVisualizacion = false
    @State private var contenidoArchivo: Data?
    @State private var mostrarSelectorArchivos = false
    @State private var archivoSeleccionado: URL?
    @State private var mostrarConfirmacionEntrega = false
    @State private var mostrarErrorArchivo = false
    @State private var mostrarErrorPlazo = false
    @State private var mostrarErrorEntrega = false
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
    private var tarea: Tarea? {
        if ServicioUsuariosAPI.esVistaPrevia { return datosTareas.obtenerTarea(tareaID: tareaID) }
        guard sesionValida else { return nil }
        return tareaServidor
    }
    private var clase: Clase? {
        guard let tarea else {
            return nil
        }
        if !ServicioUsuariosAPI.esVistaPrevia { return claseServidor }
        return datosTareas.obtenerClase(claseID: tarea.claseID)
    }
    private var estado: EstadoTarea {
        guard accesoPermitido,
              let alumnoID,
              let tarea else {
            return .pendiente
        }
        if !ServicioUsuariosAPI.esVistaPrevia {
            if entregaServidor != nil { return .terminada }
            return tarea.plazoVencido ? .vencida : .pendiente
        }
        return Tareas.estadoTarea(
            alumnoID: alumnoID,
            tarea: tarea,
            entregas: datosTareas.entregas
        )
    }
    private var sesionValida: Bool {
        alumnoID != nil && sesionUsuario.accesoCompleto &&
        tokenCargado != nil && tokenCargado == sesionUsuario.tokenAcceso && alumnoCargadoID == alumnoID
    }
    private var accesoPermitido: Bool {
        if ServicioUsuariosAPI.esVistaPrevia {
            return sesionUsuario.esAlumno && datosTareas.puedeAccederATarea(tareaID: tareaID, sesion: sesionUsuario)
        }
        return sesionValida && tareaServidor != nil && claseServidor != nil
    }
    private var entregaAlumno: EntregaTarea? {
        guard accesoPermitido else { return nil }
        if !ServicioUsuariosAPI.esVistaPrevia { return entregaServidor }
        return datosTareas.entregaDelAlumno(tareaID: tareaID, sesion: sesionUsuario)
    }
    private var puedeEntregar: Bool {
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.puedeEntregarTarea(tareaID: tareaID, sesion: sesionUsuario)
        }
        return accesoPermitido && sesionUsuario.puedeEntregarTareas && !enviando && !cargando &&
            entregaServidor == nil && tarea?.plazoAbierto == true
    }
    @MainActor
    private func cargarDatos() async {
        guard !ServicioUsuariosAPI.esVistaPrevia, sesionUsuario.accesoCompleto,
              let alumnoID, let token = sesionUsuario.tokenAcceso, !enviando else { return }
        let identificador = UUID()
        idCarga = identificador
        cargando = true
        defer { if idCarga == identificador { cargando = false } }
        detalleError = nil
        do {
            let respuesta = try await ServicioTareasAPI.consultarAlumno(id: tareaID, alumnoID: alumnoID, token: token)
            let clase = try await ServicioClasesAPI.consultar(id: respuesta.tarea.claseID, token: token)
            guard clase.contieneAlumno(alumnoID) else { throw ErrorAPI.respuestaInvalida }
            var entrega: EntregaTarea?
            if let datos = respuesta.entrega {
                entrega = try await ServicioTareasAPI.descargarEntrega(datos, token: token)
            }
            guard !Task.isCancelled, idCarga == identificador, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID, sesionUsuario.accesoCompleto, sesionUsuario.esAlumno else { return }
            tokenCargado = token
            alumnoCargadoID = alumnoID
            tareaServidor = respuesta.tarea
            claseServidor = clase
            entregaServidor = entrega
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, idCarga == identificador, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == alumnoID else { return }
            tareaServidor = nil
            claseServidor = nil
            entregaServidor = nil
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
    private var archivoValido: Bool {
        archivoSeleccionado != nil &&
        contenidoArchivo?.isEmpty == false
    }
    var body: some View {
        vistaConAlertasEntrega
    }
    private var contenidoVista: some View {
        Group {
            if !sesionUsuario.esAlumno || (!ServicioUsuariosAPI.esVistaPrevia && !sesionUsuario.accesoCompleto) {
                accesoDenegado
            } else if !ServicioUsuariosAPI.esVistaPrevia && detalleError != nil {
                vistaError
            } else if !ServicioUsuariosAPI.esVistaPrevia && (!cargaCompletada || !sesionValida) {
                ProgressView()
            } else if let tarea, let clase {
                if accesoPermitido {
                    contenidoPrincipal(tarea: tarea, clase: clase)
                } else {
                    accesoDenegado
                }
            } else {
                tareaNoDisponible
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
    }
    private var vistaConNavegacion: some View {
        contenidoVista
        .navigationTitle("tasks.details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
    }
    private var vistaConSesion: some View {
        vistaConNavegacion
        .task(id: sesionUsuario.tokenAcceso) {
            idCarga = UUID()
            cargando = false
            tareaServidor = nil
            claseServidor = nil
            entregaServidor = nil
            tokenCargado = nil
            alumnoCargadoID = nil
            cargaCompletada = false
            detalleError = nil
            limpiarDatosTemporales()
            await cargarDatos()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                limpiarDatosTemporales()
            }
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            if !ServicioUsuariosAPI.esVistaPrevia { dismiss() }
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            limpiarDatosTemporales()
        }
    }
    private var vistaConDocumentos: some View {
        vistaConSesion
        .quickLookPreview($documentoParaVisualizar)
        .fileImporter(
            isPresented: $mostrarSelectorArchivos,
            allowedContentTypes: [.pdf, .image, .plainText],
            allowsMultipleSelection: false
        ) { resultado in
            guard accesoPermitido else {
                return
            }
            switch resultado {
            case .success(let archivos):
                guard let archivo = archivos.first else {
                    return
                }
                cargarArchivo(archivo)
            case .failure:
                mostrarErrorArchivo = true
            }
        }
    }
    private var vistaConAlertasDocumento: some View {
        vistaConDocumentos
        .alert(
            "tasks.confirm_submission_title",
            isPresented: $mostrarConfirmacionEntrega
        ) {
            Button("tasks.confirm_submission") {
                entregarTarea()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("tasks.confirm_submission_message")
        }
        .alert(
            "tasks.file_error_title",
            isPresented: $mostrarErrorArchivo
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text("tasks.file_error_message")
        }
        .alert(
            "tasks.preview_error_title",
            isPresented: $mostrarErrorVisualizacion
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text("tasks.preview_error_message")
        }
    }
    private var vistaConAlertasEntrega: some View {
        vistaConAlertasDocumento
        .alert(
            "tasks.deadline_expired",
            isPresented: $mostrarErrorPlazo
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text("tasks.deadline_expired_message")
        }
        .alert(
            "tasks.submission_error_title",
            isPresented: $mostrarErrorEntrega
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let errorEntregaServidor {
                Text(verbatim: errorEntregaServidor)
            } else {
                Text("tasks.submission_error_message")
            }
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
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    contenidoEstadoTarea()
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
                    icono: "text.alignleft"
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
    private func contenidoEstadoTarea() -> some View {
        VStack(alignment: .leading, spacing: 20) {
            estadoTarea()
            switch estado {
            case .pendiente:
                formularioEntrega()
            case .terminada:
                if let entrega = entregaAlumno {
                    informacionEntrega(entrega)
                    informacionCalificacion(entrega)
                }
            case .vencida:
                avisoPlazoVencido()
            }
        }
        .onChange(of: estado) { _, nuevoEstado in
            if nuevoEstado != .pendiente {
                limpiarArchivoSeleccionado()
                mostrarConfirmacionEntrega = false
            }
        }
    }
    private func estadoTarea() -> some View {
        tarjetaBase {
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))
            distribucion {
                encabezadoSeccion(
                    titulo: "tasks.status",
                    icono: "checklist"
                )
                Label(textoEstado, systemImage: iconoEstado)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(colorEstado)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(colorEstado.opacity(0.12))
                    .clipShape(Capsule())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }
    private var textoEstado: LocalizedStringKey {
        switch estado {
        case .pendiente:
            return "tasks.pending"
        case .terminada:
            return "tasks.completed"
        case .vencida:
            return "tasks.expired"
        }
    }
    private var iconoEstado: String {
        switch estado {
        case .pendiente:
            return "clock.fill"
        case .terminada:
            return "checkmark.circle.fill"
        case .vencida:
            return "exclamationmark.circle.fill"
        }
    }
    private var colorEstado: Color {
        switch estado {
        case .pendiente:
            return colorPendiente
        case .terminada:
            return colorCompletada
        case .vencida:
            return colorVencida
        }
    }
    private func avisoPlazoVencido() -> some View {
        tarjetaBase {
            HStack(alignment: .top, spacing: 12) {
                iconoCircular(
                    "exclamationmark.triangle.fill",
                    color: colorVencida,
                    tamaño: 44
                )
                VStack(alignment: .leading, spacing: 8) {
                    Text("tasks.deadline_expired")
                        .font(.headline)
                        .foregroundStyle(colorVencida)
                    Text("tasks.deadline_expired_message")
                        .font(.subheadline)
                        .foregroundStyle(tema.textoSecundario)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
    }
    private func formularioEntrega() -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.submission",
                    icono: "tray.and.arrow.up.fill"
                )
                separador
                Button {
                    guard validarEntrega() else {
                        return
                    }
                    mostrarSelectorArchivos = true
                } label: {
                    etiquetaBotonSecundario(
                        titulo: "tasks.select_file",
                        icono: "paperclip"
                    )
                }
                .buttonStyle(.plain)
                .disabled(!puedeEntregar)
                if let archivo = archivoSeleccionado,
                   let contenido = contenidoArchivo {
                    documentoSeleccionado(
                        archivo: archivo,
                        contenido: contenido
                    )
                }
                Button {
                    guard validarEntrega(),
                          archivoValido else {
                        return
                    }
                    mostrarConfirmacionEntrega = true
                } label: {
                    Label(
                        "tasks.submit",
                        systemImage: "square.and.arrow.up"
                    )
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 16)
                    .background(tema.principal)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .opacity(archivoValido && puedeEntregar ? 1 : 0.45)
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(!archivoValido || !puedeEntregar)
                if enviando { ProgressView().frame(maxWidth: .infinity) }
            }
        }
    }
    private func documentoSeleccionado(
        archivo: URL,
        contenido: Data
    ) -> some View {
        HStack(spacing: 10) {
            contenidoDocumento(
                nombreArchivo: archivo.lastPathComponent,
                contenido: contenido
            )
            Button {
                limpiarArchivoSeleccionado()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(colorVencida)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("tasks.remove_file"))
        }
        .padding(12)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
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
    private func materialAdjunto(
        tarea: Tarea,
        nombreArchivo: String,
        contenido: Data
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.attached_material",
                    icono: "paperclip"
                )
                separador
                tarjetaDocumento(
                    nombreArchivo: nombreArchivo,
                    contenido: contenido
                )
                VStack(spacing: 10) {
                    Button {
                        guard accesoPermitido,
                              let tareaActual = self.tarea,
                              let nombreActual = tareaActual.nombreArchivo,
                              let contenidoActual = tareaActual.contenidoArchivo else {
                            return
                        }
                        visualizarDocumento(
                            identificador: tareaActual.id,
                            nombreArchivo: nombreActual,
                            contenido: contenidoActual,
                            categoria: "MaterialProfesor"
                        )
                    } label: {
                        etiquetaBotonSecundario(
                            titulo: "common.view_document",
                            icono: "eye"
                        )
                    }
                    .buttonStyle(.plain)
                    if accesoPermitido,
                       let documento = materialParaCompartir {
                        botonCompartir(documento)
                    }
                }
            }
        }
        .task(id: tarea) {
            materialParaCompartir = nil
            guard accesoPermitido,
                  !Task.isCancelled else {
                return
            }
            do {
                materialParaCompartir = try prepararDocumentoTemporal(
                    identificador: tarea.id,
                    nombreArchivo: nombreArchivo,
                    contenido: contenido,
                    categoria: "MaterialProfesor"
                )
            } catch {
                materialParaCompartir = nil
                mostrarErrorVisualizacion = true
            }
        }
    }
    private func tarjetaDocumento(
        nombreArchivo: String,
        contenido: Data
    ) -> some View {
        contenidoDocumento(
            nombreArchivo: nombreArchivo,
            contenido: contenido
        )
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private func contenidoDocumento(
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
                Text(
                    ByteCountFormatter.string(
                        fromByteCount: Int64(contenido.count),
                        countStyle: .file
                    )
                )
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
    private func informacionEntrega(_ entrega: EntregaTarea) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.submission",
                    icono: "checkmark.circle.fill"
                )
                separador
                informacion(
                    icono: "calendar.badge.checkmark",
                    titulo: "tasks.submission_date",
                    valor: fechaFormateada(entrega.fechaEntrega)
                )
                tarjetaDocumento(
                    nombreArchivo: entrega.nombreArchivo,
                    contenido: entrega.contenidoArchivo
                )
                VStack(spacing: 10) {
                    Button {
                        guard accesoPermitido,
                              let entregaActual = entregaAlumno,
                              entregaActual.id == entrega.id else {
                            return
                        }
                        visualizarDocumento(
                            identificador: entregaActual.id,
                            nombreArchivo: entregaActual.nombreArchivo,
                            contenido: entregaActual.contenidoArchivo,
                            categoria: "EntregasAlumno"
                        )
                    } label: {
                        etiquetaBotonSecundario(
                            titulo: "common.view_document",
                            icono: "eye"
                        )
                    }
                    .buttonStyle(.plain)
                    if accesoPermitido,
                       let documento = documentoParaCompartir {
                        botonCompartir(documento)
                    }
                }
            }
        }
        .task(id: entrega) {
            documentoParaCompartir = nil
            guard accesoPermitido,
                  entregaAlumno?.id == entrega.id,
                  !Task.isCancelled else {
                return
            }
            do {
                documentoParaCompartir = try prepararDocumentoTemporal(
                    identificador: entrega.id,
                    nombreArchivo: entrega.nombreArchivo,
                    contenido: entrega.contenidoArchivo,
                    categoria: "EntregasAlumno"
                )
            } catch {
                documentoParaCompartir = nil
                mostrarErrorVisualizacion = true
            }
        }
    }
    private func informacionCalificacion(
        _ entrega: EntregaTarea
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "tasks.grade",
                    icono: "checkmark.seal.fill"
                )
                separador
                if let calificacion = entrega.calificacion {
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
                        separador
                        comentariosProfesor(comentario)
                    }
                } else {
                    HStack(spacing: 12) {
                        iconoCircular(
                            "clock.fill",
                            color: colorPendiente,
                            tamaño: 44
                        )
                        Text("tasks.not_graded")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(tema.texto)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(colorPendiente.opacity(0.09))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
    private func tarjetaCalificacion(_ calificacion: Double) -> some View {
        let color = colorCalificacion(calificacion)
        return VStack(spacing: 12) {
            iconoCircular(
                "checkmark.seal.fill",
                color: color,
                tamaño: 56
            )
            Label(
                "tasks.graded",
                systemImage: "checkmark.circle.fill"
            )
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(colorCompletada)
            let distribucion = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
            distribucion {
                Text(
                    calificacion,
                    format: .number.precision(.fractionLength(1))
                )
                .font(.system(
                    size: 56,
                    weight: .bold,
                    design: .rounded
                ))
                .monospacedDigit()
                .foregroundStyle(color)
                Text(verbatim: "/ 10")
                    .font(.title2)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.textoSecundario)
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
            HStack {
                Text(verbatim: "0")
                Spacer()
                Text(verbatim: "5")
                Spacer()
                Text(verbatim: "10")
            }
            .font(.caption)
            .foregroundStyle(tema.textoSecundario)
            .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private func comentariosProfesor(_ comentario: String) -> some View {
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
    private func colorCalificacion(_ nota: Double) -> Color {
        if nota < 5 {
            return colorVencida
        } else if nota < 7 {
            return colorPendiente
        } else {
            return colorCompletada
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
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colorTareas)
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
    private func validarEntrega() -> Bool {
        guard accesoPermitido,
              sesionUsuario.puedeEntregarTareas,
              let tarea else {
            limpiarArchivoSeleccionado()
            mostrarErrorEntrega = true
            return false
        }
        guard !tarea.plazoVencido else {
            limpiarArchivoSeleccionado()
            mostrarErrorPlazo = true
            return false
        }
        guard puedeEntregar else {
            limpiarArchivoSeleccionado()
            mostrarErrorEntrega = true
            return false
        }
        return true
    }
    private func cargarArchivo(_ archivo: URL) {
        guard validarEntrega() else {
            return
        }
        let accesoConcedido = archivo.startAccessingSecurityScopedResource()
        defer {
            if accesoConcedido {
                archivo.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let datos = try Data(contentsOf: archivo)
            guard validarEntrega() else {
                return
            }
            guard !datos.isEmpty else {
                limpiarArchivoSeleccionado()
                mostrarErrorArchivo = true
                return
            }
            archivoSeleccionado = archivo
            contenidoArchivo = datos
        } catch {
            limpiarArchivoSeleccionado()
            mostrarErrorArchivo = true
        }
    }
    @MainActor
    private func entregarTarea() {
        errorEntregaServidor = nil
        guard validarEntrega() else {
            return
        }
        guard let archivo = archivoSeleccionado,
              let contenido = contenidoArchivo,
              !contenido.isEmpty else {
            mostrarErrorArchivo = true
            return
        }
        if !ServicioUsuariosAPI.esVistaPrevia {
            enviarEntregaReal(nombre: archivo.lastPathComponent, contenido: contenido)
            return
        }
        guard datosTareas.entregarTarea(
            tareaID: tareaID,
            nombreArchivo: archivo.lastPathComponent,
            contenidoArchivo: contenido,
            sesion: sesionUsuario
        ) else {
            if tarea?.plazoVencido == true {
                limpiarArchivoSeleccionado()
                mostrarErrorPlazo = true
            } else {
                mostrarErrorEntrega = true
            }
            return
        }
        limpiarArchivoSeleccionado()
        alActualizar()
    }
    @MainActor
    private func enviarEntregaReal(nombre: String, contenido: Data) {
        guard puedeEntregar, let token = sesionUsuario.tokenAcceso, let alumnoID else { return }
        idCarga = UUID()
        enviando = true
        Task {
            defer { enviando = false }
            do {
                let entrega = try await ServicioTareasAPI.entregar(tareaID: tareaID, alumnoID: alumnoID,
                    nombre: nombre, contenido: contenido, token: token)
                guard sesionUsuario.tokenAcceso == token, sesionUsuario.usuarioID == alumnoID,
                      accesoPermitido else { return }
                entregaServidor = entrega
                limpiarArchivoSeleccionado()
                alActualizar()
            } catch {
                guard sesionUsuario.tokenAcceso == token, sesionUsuario.usuarioID == alumnoID,
                      accesoPermitido else { return }
                // Consultar antes de permitir otro envío: el servidor podría haber recibido el primero.
                enviando = false
                await cargarDatos()
                guard sesionUsuario.tokenAcceso == token, sesionUsuario.usuarioID == alumnoID else { return }
                if entregaServidor != nil {
                    limpiarArchivoSeleccionado()
                    alActualizar()
                } else {
                    errorEntregaServidor = error.localizedDescription
                    mostrarErrorEntrega = true
                }
            }
        }
    }
    private func limpiarArchivoSeleccionado() {
        archivoSeleccionado = nil
        contenidoArchivo = nil
    }
    private func limpiarDatosTemporales() {
        limpiarArchivoSeleccionado()
        documentoParaVisualizar = nil
        documentoParaCompartir = nil
        materialParaCompartir = nil
        mostrarSelectorArchivos = false
        mostrarConfirmacionEntrega = false
        mostrarErrorArchivo = false
        mostrarErrorPlazo = false
        mostrarErrorEntrega = false
        errorEntregaServidor = nil
        mostrarErrorVisualizacion = false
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
}
#Preview("Alumno") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let tarea = datosTareas.tareas.first {
        datosTareas.puedeAccederATarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        DetalleTarea(tareaID: tarea?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Tarea completada") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let tarea = datosTareas.tareas.first {
        datosTareas.entregaDelAlumno(
            tareaID: $0.id,
            sesion: sesionUsuario
        ) != nil &&
        datosTareas.puedeAccederATarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        DetalleTarea(tareaID: tarea?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Modo oscuro") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let tarea = datosTareas.tareas.first {
        datosTareas.puedeAccederATarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        DetalleTarea(tareaID: tarea?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let tarea = datosTareas.tareas.first {
        datosTareas.puedeAccederATarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        DetalleTarea(tareaID: tarea?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Tarea de otra clase") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let tarea = datosTareas.tareas.first {
        !datosTareas.puedeAccederATarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        DetalleTarea(tareaID: tarea?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        DetalleTarea(tareaID: datosTareas.tareas.first?.id ?? UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Tarea no disponible") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        DetalleTarea(tareaID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
