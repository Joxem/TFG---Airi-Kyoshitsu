import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct EditarTarea: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tareaID: UUID
    var alActualizar: () -> Void = {}
    @State private var tareaServidor: Tarea?
    @State private var claseServidor: Clase?
    @State private var errorCarga: String?
    @State private var errorGuardado: String?
    @State private var guardando = false
    @State private var guardadoPosiblementeParcial = false
    private let tema = TemaApp()
    @State private var titulo = ""
    @State private var descripcion = ""
    @State private var fechaEntrega = Date()
    @State private var nombreArchivo: String?
    @State private var contenidoArchivo: Data?
    @State private var tareaOriginal: Tarea?
    @State private var datosCargados = false
    @State private var mostrarSelectorArchivo = false
    @State private var documentoParaVisualizar: URL?
    @State private var mostrarErrorArchivo = false
    @State private var mostrarErrorVisualizacion = false
    @State private var mostrarConfirmacionGuardar = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarErrorGuardado = false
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
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var colorAviso: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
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
    private var tituloLimpio: String {
        titulo.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var descripcionLimpia: String {
        descripcion.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var existenCambios: Bool {
        guard datosCargados,
              let tareaOriginal else {
            return false
        }
        return tituloLimpio != tareaOriginal.titulo ||
        descripcionLimpia != tareaOriginal.descripcion ||
        fechaEntrega != tareaOriginal.fechaEntrega ||
        nombreArchivo != tareaOriginal.nombreArchivo ||
        contenidoArchivo != tareaOriginal.contenidoArchivo
    }
    private var existenCambiosExternos: Bool {
        guard datosCargados,
              let tareaOriginal,
              let tarea else {
            return false
        }
        return tarea != tareaOriginal
    }
    private var fechaEntregaValida: Bool {
        guard let tareaOriginal else {
            return false
        }
        return fechaEntrega == tareaOriginal.fechaEntrega ||
        fechaEntrega > Date()
    }
    private var archivoValido: Bool {
        if nombreArchivo == nil && contenidoArchivo == nil {
            return true
        }
        guard let nombreArchivo,
              let contenidoArchivo else {
            return false
        }
        return !nombreArchivo.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty && !contenidoArchivo.isEmpty
    }
    private var formularioValido: Bool {
        accesoPermitido && !guardando &&
        datosCargados &&
        tarea != nil &&
        clase != nil &&
        !tituloLimpio.isEmpty && tituloLimpio.unicodeScalars.count <= 150 &&
        !descripcionLimpia.isEmpty && descripcionLimpia.unicodeScalars.count <= 5000 &&
        fechaEntregaValida &&
        archivoValido &&
        existenCambios &&
        !existenCambiosExternos
    }
    var body: some View { vistaConAlertasDocumento }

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
            } else if !ServicioUsuariosAPI.esVistaPrevia && !datosCargados {
                ProgressView()
            } else if tarea != nil,
                      let clase {
                if accesoPermitido {
                    formulario(clase: clase).disabled(guardando)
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
    private var vistaNavegacion: some View {
        contenidoVista
        .navigationTitle("tasks.edit")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled(
            guardando || (accesoPermitido && existenCambios)
        )
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") {
                    cancelarEdicion()
                }
                .foregroundStyle(tema.texto)
                .disabled(guardando)
            }
        }
    }
    private var vistaSesion: some View {
        vistaNavegacion
        .task(id: sesionUsuario.tokenAcceso) {
            if ServicioUsuariosAPI.esVistaPrevia { cargarDatos() }
            else { await cargarServidor() }
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            limpiarFormulario(); dismiss()
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            limpiarFormulario(); dismiss()
        }
        .onChange(of: sesionValida) { _, valido in
            if !valido { limpiarFormulario(); dismiss() }
        }
    }
    private var vistaDocumentos: some View {
        vistaSesion
        .fileImporter(
            isPresented: $mostrarSelectorArchivo,
            allowedContentTypes: [.pdf, .image, .plainText],
            allowsMultipleSelection: false
        ) { resultado in
            seleccionarArchivo(resultado)
        }
        .quickLookPreview($documentoParaVisualizar)
    }
    private var vistaAlertasGuardado: some View {
        vistaDocumentos
        .alert(
            "tasks.confirm_edit_title",
            isPresented: $mostrarConfirmacionGuardar
        ) {
            Button("common.save") {
                guardarCambios()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("tasks.confirm_edit_message")
        }
        .alert(
            "tasks.confirm_cancel_edit_title",
            isPresented: $mostrarConfirmacionCancelar
        ) {
            Button("tasks.discard_changes", role: .destructive) {
                dismiss()
            }
            Button("tasks.continue_editing", role: .cancel) {}
        } message: {
            if guardadoPosiblementeParcial { Text("tasks.partial_edit_warning") }
            else { Text("tasks.confirm_cancel_edit_message") }
        }
        .alert(
            "tasks.edit_error_title",
            isPresented: $mostrarErrorGuardado
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let errorGuardado {
                if guardadoPosiblementeParcial {
                    Text(errorGuardado) + Text("\n\n") + Text("tasks.partial_edit_warning")
                } else { Text(verbatim: errorGuardado) }
            } else { Text("tasks.edit_error_message") }
        }
    }
    private var vistaConAlertasDocumento: some View {
        vistaAlertasGuardado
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
    private func formulario(clase: Clase) -> some View {
        Form {
            if existenCambiosExternos {
                seccionCambiosExternos
            }
            if guardadoPosiblementeParcial {
                Section {
                    Label("tasks.partial_edit_warning", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(colorAviso)
                }
            }
            seccionInformacion
            seccionClase(clase)
            seccionFechaEntrega
            seccionMaterialAdjunto
            seccionGuardar
            if guardando { ProgressView().frame(maxWidth: .infinity) }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
    }
    private var seccionInformacion: some View {
        Section {
            Group {
                campo(
                    icono: "doc.text.fill",
                    color: colorTareas
                ) {
                    TextField("tasks.title", text: $titulo)
                        .textInputAutocapitalization(.sentences)
                }
                campo(
                    icono: "text.alignleft",
                    color: colorTareas,
                    alineacion: .top
                ) {
                    TextField(
                        "tasks.description",
                        text: $descripcion,
                        axis: .vertical
                    )
                    .textInputAutocapitalization(.sentences)
                    .lineLimit(4...10)
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.information",
                icono: "info.circle.fill"
            )
        }
    }
    private func seccionClase(_ clase: Clase) -> some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorClases)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(clase.nombre)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("tasks.class"))
            .accessibilityValue(Text(verbatim: clase.nombre))
        } header: {
            encabezadoSeccion(
                titulo: "tasks.class",
                icono: "books.vertical.fill"
            )
        }
    }
    private var seccionFechaEntrega: some View {
        Section {
            Group {
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 12))
                distribucion {
                    Image(systemName: "calendar")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(colorTareas)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: 0)
                    }
                    DatePicker(
                        "tasks.deadline",
                        selection: $fechaEntrega,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    .tint(tema.principal)
                    .accessibilityLabel(Text("tasks.deadline"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if datosCargados && !fechaEntregaValida {
                        mensajeError("tasks.invalid_deadline")
                    }
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.deadline",
                icono: "clock.fill"
            )
        }
    }
    private var seccionMaterialAdjunto: some View {
        Section {
            Group {
                materialAdjunto()
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.attached_material",
                icono: "paperclip"
            )
        } footer: {
            Text("tasks.attached_material_description")
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .textCase(nil)
        }
    }
    @ViewBuilder
    private func materialAdjunto() -> some View {
        if let nombreArchivo, let contenidoArchivo {
            tarjetaDocumento(
                nombreArchivo: nombreArchivo,
                contenido: contenidoArchivo
            )
            Button {
                visualizarDocumento()
            } label: {
                etiquetaBotonSecundario(
                    titulo: "common.view_document",
                    icono: "eye",
                    color: colorTareas
                )
            }
            .buttonStyle(.plain)
            Button {
                guard accesoPermitido else {
                    return
                }
                mostrarSelectorArchivo = true
            } label: {
                etiquetaBotonSecundario(
                    titulo: "tasks.replace_file",
                    icono: "arrow.triangle.2.circlepath",
                    color: colorClases
                )
            }
            .buttonStyle(.plain)
            Button(role: .destructive) {
                eliminarArchivo()
            } label: {
                etiquetaBotonSecundario(
                    titulo: "tasks.remove_file",
                    icono: "trash",
                    color: colorError
                )
            }
            .buttonStyle(.plain)
        } else {
            Button {
                guard accesoPermitido else {
                    return
                }
                mostrarSelectorArchivo = true
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(colorTareas.opacity(0.13))
                            .frame(width: 44, height: 44)
                        Image(systemName: "paperclip")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(colorTareas)
                    }
                    .accessibilityHidden(true)
                    Text("tasks.attach_document")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(colorTareas)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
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
                    .lineLimit(
                        dynamicTypeSize.isAccessibilitySize ? nil : 2
                    )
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
    private var seccionCambiosExternos: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(colorAviso)
                    .accessibilityHidden(true)
                Text("tasks.external_changes_warning")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colorAviso.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        colorAviso.opacity(0.35),
                        lineWidth: 1
                    )
            }
            .padding(.vertical, 4)
            .listRowBackground(tema.tarjeta)
            .listRowSeparator(.hidden)
        }
    }
    private var seccionGuardar: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Button {
                    guard formularioValido else {
                        mostrarErrorGuardado = true
                        return
                    }
                    mostrarConfirmacionGuardar = true
                } label: {
                    Label(
                        "common.save",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 12)
                    .background(tema.principal)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .opacity(formularioValido ? 1 : 0.45)
                    .shadow(
                        color: formularioValido
                            ? tema.sombra
                            : .clear,
                        radius: 6,
                        x: 0,
                        y: 3
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(!formularioValido)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(
                EdgeInsets(
                    top: 8,
                    leading: 0,
                    bottom: 8,
                    trailing: 0
                )
            )
        }
    }
    private func etiquetaBotonSecundario(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color
    ) -> some View {
        Label(titulo, systemImage: icono)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(color.opacity(0.09))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        color.opacity(0.35),
                        lineWidth: 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        Label(titulo, systemImage: icono)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(tema.textoSecundario)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
    private func campo<Contenido: View>(
        icono: String,
        color: Color,
        alineacion: VerticalAlignment = .center,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(alignment: alineacion, spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 24)
                .accessibilityHidden(true)
            contenido()
                .foregroundStyle(tema.texto)
        }
        .padding(.vertical, 7)
    }
    private func mensajeError(
        _ mensaje: LocalizedStringKey
    ) -> some View {
        Label(
            mensaje,
            systemImage: "exclamationmark.triangle.fill"
        )
        .font(.caption)
        .foregroundStyle(colorError)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 3)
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
    private func cargarDatos() {
        guard accesoPermitido,
              !datosCargados,
              let tarea else {
            return
        }
        tareaOriginal = tarea
        titulo = tarea.titulo
        descripcion = tarea.descripcion
        fechaEntrega = tarea.fechaEntrega
        nombreArchivo = tarea.nombreArchivo
        contenidoArchivo = tarea.contenidoArchivo
        datosCargados = true
    }
    private func limpiarFormulario() {
        titulo = ""
        descripcion = ""
        fechaEntrega = Date()
        nombreArchivo = nil
        contenidoArchivo = nil
        tareaOriginal = nil
        datosCargados = false
        documentoParaVisualizar = nil
        mostrarSelectorArchivo = false
        mostrarConfirmacionGuardar = false
        mostrarConfirmacionCancelar = false
        mostrarErrorGuardado = false
        mostrarErrorArchivo = false
        mostrarErrorVisualizacion = false
    }
    private func seleccionarArchivo(
        _ resultado: Result<[URL], Error>
    ) {
        guard accesoPermitido else {
            return
        }
        do {
            guard let archivoURL = try resultado.get().first else {
                return
            }
            let accesoConcedido =
                archivoURL.startAccessingSecurityScopedResource()
            defer {
                if accesoConcedido {
                    archivoURL.stopAccessingSecurityScopedResource()
                }
            }
            let datos = try Data(contentsOf: archivoURL)
            guard accesoPermitido else {
                return
            }
            guard !datos.isEmpty else {
                mostrarErrorArchivo = true
                return
            }
            nombreArchivo = archivoURL.lastPathComponent
            contenidoArchivo = datos
            documentoParaVisualizar = nil
        } catch {
            mostrarErrorArchivo = true
        }
    }
    private func eliminarArchivo() {
        guard accesoPermitido else {
            return
        }
        nombreArchivo = nil
        contenidoArchivo = nil
        documentoParaVisualizar = nil
    }
    private func visualizarDocumento() {
        guard accesoPermitido,
              let nombreArchivo,
              let contenidoArchivo,
              !contenidoArchivo.isEmpty else {
            return
        }
        let gestorArchivos = FileManager.default
        let directorioTemporal = gestorArchivos
            .temporaryDirectory
            .appendingPathComponent(
                UUID().uuidString,
                isDirectory: true
            )
        let nombreSeguro = URL(
            fileURLWithPath: nombreArchivo
        ).lastPathComponent
        guard !nombreSeguro.isEmpty,
              nombreSeguro != ".",
              nombreSeguro != "..",
              nombreSeguro != "/" else {
            mostrarErrorVisualizacion = true
            return
        }
        let archivoURL = directorioTemporal
            .appendingPathComponent(nombreSeguro)
        do {
            try gestorArchivos.createDirectory(
                at: directorioTemporal,
                withIntermediateDirectories: true,
                attributes: nil
            )
            try contenidoArchivo.write(
                to: archivoURL,
                options: .atomic
            )
            documentoParaVisualizar = archivoURL
        } catch {
            mostrarErrorVisualizacion = true
        }
    }
    @MainActor
    private func cargarServidor() async {
        guard sesionValida, let token = sesionUsuario.tokenAcceso,
              let profesorID = sesionUsuario.usuarioID, !guardando else { return }
        errorCarga = nil
        do {
            let tarea = try await ServicioTareasAPI.consultar(id: tareaID, token: token, incluirArchivo: true)
            let clase = try await ServicioClasesAPI.consultar(id: tarea.claseID, token: token)
            guard clase.profesorID == profesorID else { throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil) }
            guard !Task.isCancelled, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, sesionValida else { return }
            tareaServidor = tarea
            claseServidor = clase
            cargarDatos()
        } catch {
            guard !Task.isCancelled, sesionUsuario.tokenAcceso == token, sesionValida else { return }
            errorCarga = error.localizedDescription
        }
    }
    @MainActor
    private func guardarCambios() {
        guard formularioValido, let original = tareaOriginal else { return }
        errorGuardado = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            guard datosTareas.actualizarTarea(tareaID: tareaID, titulo: tituloLimpio,
                descripcion: descripcionLimpia, fechaEntrega: fechaEntrega, nombreArchivo: nombreArchivo,
                contenidoArchivo: contenidoArchivo, sesion: sesionUsuario, tareaOriginal: original) else {
                mostrarErrorGuardado = true; return
            }
            alActualizar(); dismiss(); return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let nuevoTitulo = tituloLimpio, nuevaDescripcion = descripcionLimpia
        let nuevaFecha = fechaEntrega, nuevoNombre = nombreArchivo, nuevoContenido = contenidoArchivo
        guardando = true
        Task {
            defer { guardando = false }
            do {
                var actual = try await ServicioTareasAPI.consultar(id: tareaID, token: token, incluirArchivo: true)
                guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                // No sobrescribir cambios externos. La comparación contempla reintentos tras un guardado parcial.
                let metadatosOriginales = actual.titulo == original.titulo && actual.descripcion == original.descripcion && actual.fechaEntrega == original.fechaEntrega
                let metadatosDeseados = actual.titulo == nuevoTitulo && actual.descripcion == nuevaDescripcion && abs(actual.fechaEntrega.timeIntervalSince(nuevaFecha)) < 1
                let archivoOriginal = actual.nombreArchivo == original.nombreArchivo && actual.contenidoArchivo == original.contenidoArchivo
                let archivoDeseado = actual.nombreArchivo == nuevoNombre && actual.contenidoArchivo == nuevoContenido
                guard (metadatosOriginales || metadatosDeseados) && (archivoOriginal || archivoDeseado) else {
                    tareaServidor = actual
                    mostrarErrorGuardado = true
                    return
                }
                if !metadatosDeseados {
                    let contenidoPrevio = actual.contenidoArchivo
                    guardadoPosiblementeParcial = true
                    actual = try await ServicioTareasAPI.actualizar(id: tareaID, titulo: nuevoTitulo,
                        descripcion: nuevaDescripcion, fechaEntrega: nuevaFecha, token: token)
                    guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                    actual.contenidoArchivo = contenidoPrevio
                    tareaServidor = actual
                    tareaOriginal = actual
                    alActualizar()
                }
                if !archivoDeseado {
                    guardadoPosiblementeParcial = true
                    if let nuevoNombre, let nuevoContenido {
                        _ = try await ServicioTareasAPI.subirArchivo(tareaID: tareaID, nombre: nuevoNombre, contenido: nuevoContenido, token: token)
                    } else {
                        try await ServicioTareasAPI.quitarArchivoSiExiste(tareaID: tareaID, token: token)
                    }
                    guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                }
                alActualizar(); dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token, sesionValida else { return }
                // Una petición puede haber llegado al servidor aunque no se recibiera la respuesta.
                alActualizar()
                errorGuardado = error.localizedDescription
                mostrarErrorGuardado = true
            }
        }
    }
    private func cancelarEdicion() {
        guard !guardando else { return }
        if accesoPermitido && existenCambios {
            mostrarConfirmacionCancelar = true
        } else {
            dismiss()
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
            EditarTarea(tareaID: tarea.id)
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
            EditarTarea(tareaID: tarea.id)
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
            EditarTarea(tareaID: tarea.id)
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
            EditarTarea(tareaID: tarea.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    return NavigationStack {
        if let tarea = datosTareas.tareas.first {
            EditarTarea(tareaID: tarea.id)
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
        EditarTarea(tareaID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
