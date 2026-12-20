import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct CrearTarea: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var titulo = ""
    @State private var descripcion = ""
    @State private var claseSeleccionadaID: UUID?
    @State private var fechaEntrega = Date().addingTimeInterval(86400)
    @State private var mostrarConfirmacionPublicar = false
    @State private var mostrarErrorPublicacion = false
    var claseInicialID: UUID? = nil
    var alPublicar: () -> Void = {}
    @State private var clasesServidor: [Clase] = []
    @State private var cargaCompletada = false
    @State private var errorCarga: String?
    @State private var tokenCargado: String?
    @State private var publicando = false
    @State private var errorPublicacion: String?
    @State private var tareaPublicada: Tarea?
    @State private var nombreArchivo: String?
    @State private var contenidoArchivo: Data?
    @State private var mostrarSelectorArchivo = false
    @State private var mostrarErrorArchivo = false
    @State private var mostrarErrorVisualizacion = false
    @State private var documentoParaVisualizar: URL?
    private let tema = TemaApp()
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
    private var profesorID: UUID? {
        guard sesionUsuario.esProfesor else {
            return nil
        }
        return sesionUsuario.usuarioID
    }
    private var clasesProfesor: [Clase] {
        guard let profesorID else {
            return []
        }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.clasesDelProfesor(profesorID: profesorID)
        }
        guard accesoPermitido, tokenCargado == sesionUsuario.tokenAcceso else { return [] }
        return clasesServidor
    }
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarTareas &&
        profesorID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var claseValida: Bool {
        guard let claseID = claseSeleccionadaID else {
            return false
        }
        if let claseInicialID, claseID != claseInicialID { return false }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.puedeGestionarTareasDeClase(claseID: claseID, sesion: sesionUsuario)
        }
        return clasesProfesor.contains { $0.id == claseID }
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
        guard accesoPermitido, !publicando, archivoValido else { return false }
        if tareaPublicada != nil { return true }
        return !tituloLimpio.isEmpty && tituloLimpio.unicodeScalars.count <= 150 &&
        !descripcionLimpia.isEmpty && descripcionLimpia.unicodeScalars.count <= 5000 &&
        claseValida && fechaEntrega > Date()
    }
    var body: some View {
        vistaConAlertasDocumento
    }

    private var contenidoPrincipal: some View {
        Group {
            if !accesoPermitido {
                accesoDenegado
            } else if !ServicioUsuariosAPI.esVistaPrevia && errorCarga != nil {
                VStack(spacing: 12) {
                    Text(verbatim: errorCarga ?? "")
                        .multilineTextAlignment(.center)
                    Button("common.retry") { Task { await cargarClases() } }
                        .buttonStyle(.bordered)
                }
                .padding(24)
            } else if !ServicioUsuariosAPI.esVistaPrevia && !cargaCompletada {
                ProgressView()
            } else if clasesProfesor.isEmpty && tareaPublicada == nil {
                avisoSinClases
            } else {
                formulario.disabled(publicando)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
    }

    private var vistaConNavegacion: some View {
        contenidoPrincipal
        .navigationTitle("tasks.create")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                botonCerrar
            }
        }
    }

    private var tituloBotonCerrar: LocalizedStringKey {
        if tareaPublicada == nil {
            return "common.cancel"
        }
        return "common.close"
    }

    private var botonCerrar: some View {
        Button {
            cerrarFormulario()
        } label: {
            Text(tituloBotonCerrar)
        }
        .foregroundStyle(tema.texto)
        .disabled(publicando)
    }

    private func cerrarFormulario() {
        if tareaPublicada != nil {
            alPublicar()
        }
        dismiss()
    }

    private var vistaConSesion: some View {
        vistaConNavegacion
        .interactiveDismissDisabled(publicando)
        .task(id: sesionUsuario.tokenAcceso) {
            if ServicioUsuariosAPI.esVistaPrevia {
                claseSeleccionadaID = claseInicialID
            }
            await cargarClases()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            limpiarFormulario()
            dismiss()
        }
        .onChange(of: clasesProfesor.map(\.id)) { _, nuevasClases in
            if let claseID = claseSeleccionadaID,
               !nuevasClases.contains(claseID) {
                claseSeleccionadaID = nil
                mostrarConfirmacionPublicar = false
            }
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                limpiarFormulario()
            }
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            limpiarFormulario()
        }
    }

    private var vistaConDocumentos: some View {
        vistaConSesion
        .fileImporter(
            isPresented: $mostrarSelectorArchivo,
            allowedContentTypes: [.pdf, .png, .jpeg, .plainText],
            allowsMultipleSelection: false
        ) { resultado in
            seleccionarArchivo(resultado)
        }
        .quickLookPreview($documentoParaVisualizar)
    }

    private var vistaConAlertasPublicacion: some View {
        vistaConDocumentos
        .alert(
            "tasks.confirm_publish_title",
            isPresented: $mostrarConfirmacionPublicar
        ) {
            Button("tasks.publish") {
                publicarTarea()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("tasks.confirm_publish_message")
        }
        .alert(
            "tasks.publication_error_title",
            isPresented: $mostrarErrorPublicacion
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let errorPublicacion {
                Text(verbatim: errorPublicacion)
            } else {
                Text("tasks.publication_error_message")
            }
        }
    }

    private var vistaConAlertasDocumento: some View {
        vistaConAlertasPublicacion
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
    private var formulario: some View {
        Form {
            if tareaPublicada != nil {
                Section {
                    Text("tasks.attachment_pending_after_publish")
                        .foregroundStyle(tema.textoSecundario)
                }
            }
            seccionInformacion.disabled(tareaPublicada != nil)
            seccionClase.disabled(tareaPublicada != nil)
            seccionFechaEntrega.disabled(tareaPublicada != nil)
            seccionMaterialAdjunto
            seccionPublicar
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
    private var seccionClase: some View {
        Section {
            selectorClase
                .listRowBackground(tema.tarjeta)
                .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.class",
                icono: "books.vertical.fill"
            )
        }
    }
    private var selectorClase: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return distribucion {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorClases)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text("tasks.class")
                    .foregroundStyle(tema.texto)
            }
            .accessibilityHidden(true)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            Picker(
                "tasks.class",
                selection: $claseSeleccionadaID
            ) {
                Text("tasks.select_class")
                    .tag(nil as UUID?)
                ForEach(clasesProfesor) { clase in
                    Text(clase.nombre)
                        .tag(Optional(clase.id))
                }
            }
            .pickerStyle(.menu)
            .disabled(claseInicialID != nil)
            .labelsHidden()
            .tint(tema.texto)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("tasks.class"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        in: min(Date(), fechaEntrega)...,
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
                    if fechaEntrega <= Date() {
                        Label(
                            "tasks.deadline_expired",
                            systemImage: "exclamationmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(colorError)
                        .fixedSize(horizontal: false, vertical: true)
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
                    .strokeBorder(color.opacity(0.35), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
    private var tituloBotonPublicar: LocalizedStringKey {
        if tareaPublicada == nil {
            return "tasks.publish"
        }
        return "tasks.finish_publication"
    }
    private var seccionPublicar: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Button {
                    guard formularioValido else {
                        mostrarErrorPublicacion = true
                        return
                    }
                    mostrarConfirmacionPublicar = true
                } label: {
                    Group {
                        if publicando {
                            ProgressView().tint(.white)
                        } else {
                            Label(tituloBotonPublicar, systemImage: "paperplane.fill")
                        }
                    }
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
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private var avisoSinClases: some View {
        ContentUnavailableView(
            "classes.no_assigned_classes",
            systemImage: "books.vertical",
            description: Text(
                "classes.no_assigned_classes_description"
            )
        )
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
            let accesoConcedido = archivoURL.startAccessingSecurityScopedResource()
            defer {
                if accesoConcedido {
                    archivoURL.stopAccessingSecurityScopedResource()
                }
            }
            let datos = try Data(contentsOf: archivoURL)
            guard accesoPermitido else {
                return
            }
            guard !datos.isEmpty, datos.count <= 10 * 1024 * 1024,
                  ["pdf", "png", "jpg", "jpeg", "txt"].contains(archivoURL.pathExtension.lowercased()) else {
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
        let directorioTemporal = FileManager.default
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
            try FileManager.default.createDirectory(
                at: directorioTemporal,
                withIntermediateDirectories: true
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
    private func limpiarFormulario() {
        titulo = ""
        descripcion = ""
        claseSeleccionadaID = nil
        fechaEntrega = Date().addingTimeInterval(86400)
        mostrarConfirmacionPublicar = false
        mostrarErrorPublicacion = false
        mostrarSelectorArchivo = false
        mostrarErrorArchivo = false
        mostrarErrorVisualizacion = false
        eliminarArchivo()
    }
    @MainActor
    private func cargarClases() async {
        guard accesoPermitido, !ServicioUsuariosAPI.esVistaPrevia,
              let token = sesionUsuario.tokenAcceso,
              let profesorID else { return }
        cargaCompletada = false
        errorCarga = nil
        do {
            let clases = try await ServicioClasesAPI.listar(token: token)
            guard !Task.isCancelled, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
            guard clases.allSatisfy({ $0.profesorID == profesorID }) else {
                throw ErrorAPI.respuestaInvalida
            }
            clasesServidor = clases
            tokenCargado = token
            if let claseInicialID {
                guard clases.contains(where: { $0.id == claseInicialID }) else {
                    throw ErrorAPI.errorHTTP(codigo: 403, detalle: nil)
                }
                claseSeleccionadaID = claseInicialID
            }
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, sesionUsuario.tokenAcceso == token,
                  sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
            errorCarga = error.localizedDescription
        }
    }
    @MainActor
    private func publicarTarea() {
        guard formularioValido, let claseID = tareaPublicada?.claseID ?? claseSeleccionadaID else {
            mostrarErrorPublicacion = true
            return
        }
        errorPublicacion = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            guard datosTareas.crearTarea(
                claseID: claseID, titulo: tituloLimpio, descripcion: descripcionLimpia,
                fechaEntrega: fechaEntrega, nombreArchivo: nombreArchivo,
                contenidoArchivo: contenidoArchivo, sesion: sesionUsuario
            ) else {
                mostrarErrorPublicacion = true
                return
            }
            alPublicar()
            dismiss()
            return
        }
        guard let token = sesionUsuario.tokenAcceso, let profesorID else { return }
        let tituloPeticion = tituloLimpio
        let descripcionPeticion = descripcionLimpia
        let fechaPeticion = fechaEntrega
        let nombre = nombreArchivo
        let contenido = contenidoArchivo
        publicando = true
        Task {
            defer { publicando = false }
            do {
                let tarea: Tarea
                let reanudando = tareaPublicada != nil
                if let existente = tareaPublicada {
                    tarea = existente
                } else {
                    tarea = try await ServicioTareasAPI.crear(
                        claseID: claseID, titulo: tituloPeticion,
                        descripcion: descripcionPeticion, fechaEntrega: fechaPeticion, token: token
                    )
                    guard sesionUsuario.tokenAcceso == token,
                          sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
                    tareaPublicada = tarea
                    alPublicar()
                }
                guard sesionUsuario.tokenAcceso == token,
                      sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
                if let nombre, let contenido {
                    _ = try await ServicioTareasAPI.subirArchivo(
                        tareaID: tarea.id, nombre: nombre, contenido: contenido, token: token
                    )
                } else if reanudando {
                    try await ServicioTareasAPI.quitarArchivoSiExiste(tareaID: tarea.id, token: token)
                }
                guard sesionUsuario.tokenAcceso == token,
                      sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
                alPublicar()
                dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token,
                      sesionUsuario.usuarioID == profesorID, accesoPermitido else { return }
                errorPublicacion = error.localizedDescription
                mostrarErrorPublicacion = true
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
        CrearTarea()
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
        CrearTarea()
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
    _ = datosTareas.registrarProfesor(
        profesorID: profesor.id,
        nombre: profesor.nombreCompleto,
        sesion: sesionUsuario
    )
    sesionUsuario.iniciarSesion(usuario: profesor)
    return NavigationStack {
        CrearTarea()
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
        CrearTarea()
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
        CrearTarea()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
