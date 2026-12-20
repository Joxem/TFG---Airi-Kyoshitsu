import SwiftUI
struct CrearClase: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var nombre = ""
    @State private var descripcion = ""
    @State private var profesorSeleccionadoID: UUID?
    @State private var mostrarConfirmacion = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarError = false
    @State private var profesoresServidor: [Usuario] = []
    @State private var cargandoProfesores = false
    @State private var cargaProfesoresCompletada = false
    @State private var guardando = false
    @State private var errorCarga: String?
    @State private var detalleError = ""
    private let tema = TemaApp()
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarClases &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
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
    private var profesoresDisponibles: [(id: UUID, nombre: String)] {
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.todosLosProfesores(sesion: sesionUsuario)
        }
        return profesoresServidor.map { (id: $0.id, nombre: $0.nombreCompleto) }
    }
    @MainActor
    private func cargarProfesores() async {
        guard accesoPermitido, !cargandoProfesores, !guardando else { return }
        errorCarga = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            cargaProfesoresCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        cargandoProfesores = true
        cargaProfesoresCompletada = false
        defer { cargandoProfesores = false }
        do {
            let respuesta = try await ServicioUsuariosAPI.listar(token: token)
            let profesores = try respuesta.filter { $0.rol == "profesor" }.map {
                try ServicioUsuariosAPI.convertir($0)
            }
            guard !Task.isCancelled, accesoPermitido,
                  sesionUsuario.tokenAcceso == token else { return }
            profesoresServidor = profesores
            cargaProfesoresCompletada = true
            if !profesorValido {
                profesorSeleccionadoID = nil
            }
        } catch {
            guard !Task.isCancelled, accesoPermitido,
                  sesionUsuario.tokenAcceso == token else { return }
            profesoresServidor = []
            errorCarga = error.localizedDescription
        }
    }
    private var nombreLimpio: String {
        nombre.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var descripcionLimpia: String {
        descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var profesorValido: Bool {
        guard let profesorID = profesorSeleccionadoID else {
            return false
        }
        return profesoresDisponibles.contains {
            $0.id == profesorID
        }
    }
    private var formularioValido: Bool {
        accesoPermitido &&
        cargaProfesoresCompletada &&
        !cargandoProfesores &&
        !guardando &&
        (1...100).contains(nombreLimpio.unicodeScalars.count) &&
        descripcionLimpia.unicodeScalars.count <= 2000 &&
        profesorValido
    }
    private var existenCambios: Bool {
        !nombre.isEmpty ||
        !descripcion.isEmpty ||
        profesorSeleccionadoID != nil
    }
    var body: some View {
        Group {
            if accesoPermitido {
                Form {
                    seccionInformacion
                    seccionProfesor
                    seccionCrear
                }
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                .disabled(guardando)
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
        .navigationTitle("classes.create")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled(existenCambios || guardando)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") {
                    cancelarCreacion()
                }
                .foregroundStyle(tema.texto)
                .disabled(guardando)
            }
        }
        .task {
            await cargarProfesores()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido { dismiss() }
        }
        .alert(
            "classes.confirm_create_title",
            isPresented: $mostrarConfirmacion
        ) {
            Button("classes.create") {
                crearClase()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("classes.confirm_create_message")
        }
        .alert(
            "classes.confirm_cancel_title",
            isPresented: $mostrarConfirmacionCancelar
        ) {
            Button("classes.discard_changes", role: .destructive) {
                dismiss()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("classes.confirm_cancel_message")
        }
        .alert(
            "classes.creation_error_title",
            isPresented: $mostrarError
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text(verbatim: detalleError)
        }
    }
    private var seccionInformacion: some View {
        Section {
            Group {
                campo(icono: "books.vertical.fill") {
                    TextField(
                        "classes.name",
                        text: $nombre
                    )
                    .textInputAutocapitalization(.sentences)
                }
                if nombreLimpio.unicodeScalars.count > 100 {
                    mensajeError("El nombre no puede superar los 100 caracteres.")
                }
                campo(
                    icono: "text.alignleft",
                    alineacion: .top
                ) {
                    TextField(
                        "classes.description",
                        text: $descripcion,
                        axis: .vertical
                    )
                    .textInputAutocapitalization(.sentences)
                    .lineLimit(4...8)
                }
                if descripcionLimpia.unicodeScalars.count > 2000 {
                    mensajeError("La descripción no puede superar los 2000 caracteres.")
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "classes.information",
                icono: "info.circle.fill"
            )
        } footer: {
            Text("classes.description_optional")
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .textCase(nil)
        }
    }
    private var seccionProfesor: some View {
        Section {
            Group {
                if let errorCarga {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: errorCarga)
                            .foregroundStyle(colorError)
                            .font(.caption)
                        Button("Reintentar") {
                            Task { await cargarProfesores() }
                        }
                    }
                } else if !cargaProfesoresCompletada {
                    ProgressView("Cargando profesores...")
                } else if profesoresDisponibles.isEmpty {
                    avisoSinProfesores
                } else {
                    selectorProfesor
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "classes.responsible_teacher",
                icono: "person.crop.rectangle"
            )
        } footer: {
            if cargaProfesoresCompletada && profesoresDisponibles.isEmpty {
                Text("classes.teacher_required")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .textCase(nil)
            }
        }
    }
    private var selectorProfesor: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return distribucion {
            HStack(spacing: 12) {
                Image(systemName: "person.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorClases)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text("common.teacher")
                    .foregroundStyle(tema.texto)
            }
            .accessibilityHidden(true)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            Picker(
                "common.teacher",
                selection: $profesorSeleccionadoID
            ) {
                Text("classes.select_teacher")
                    .tag(nil as UUID?)
                ForEach(
                    profesoresDisponibles,
                    id: \.id
                ) { profesor in
                    Text(profesor.nombre)
                        .tag(Optional(profesor.id))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(tema.texto)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("classes.responsible_teacher"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var avisoSinProfesores: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(colorAviso.opacity(0.13))
                    .frame(width: 40, height: 40)
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(colorAviso)
            }
            .accessibilityHidden(true)
            Text("classes.no_available_teachers")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
    private var seccionCrear: some View {
        Section {
            Button {
                guard formularioValido else {
                    return
                }
                mostrarConfirmacion = true
            } label: {
                HStack(spacing: 10) {
                    if guardando {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "plus.circle.fill")
                    }
                    Text("classes.create")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .padding(.horizontal, 12)
                .background(tema.principal)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .opacity(formularioValido || guardando ? 1 : 0.45)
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
        Label(
            titulo,
            systemImage: icono
        )
        .font(.subheadline)
        .fontWeight(.semibold)
        .foregroundStyle(tema.textoSecundario)
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
    }
    private func campo<Contenido: View>(
        icono: String,
        alineacion: VerticalAlignment = .center,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(alignment: alineacion, spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(colorClases)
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
            systemImage: "exclamationmark.circle.fill"
        )
        .font(.caption)
        .foregroundStyle(colorError)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 3)
    }
    @MainActor
    private func crearClase() {
        guard formularioValido,
              let profesorID = profesorSeleccionadoID else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            if datosTareas.crearClase(
                nombre: nombreLimpio,
                descripcion: descripcionLimpia,
                profesorID: profesorID,
                sesion: sesionUsuario
            ) {
                dismiss()
            } else {
                detalleError = "No se pudo crear la clase."
                mostrarError = true
            }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let datos = PeticionCrearClaseAPI(
            nombre: nombreLimpio,
            descripcion: descripcionLimpia,
            profesorID: profesorID
        )
        guardando = true
        Task {
            defer { guardando = false }
            do {
                _ = try await ServicioClasesAPI.crear(datos: datos, token: token)
                guard accesoPermitido, sesionUsuario.tokenAcceso == token else { return }
                dismiss()
            } catch {
                guard accesoPermitido, sesionUsuario.tokenAcceso == token else { return }
                detalleError = error.localizedDescription
                mostrarError = true
            }
        }
    }
    private func cancelarCreacion() {
        if existenCambios {
            mostrarConfirmacionCancelar = true
        } else {
            dismiss()
        }
    }
}
#Preview("Administrador") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        CrearClase()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Administrador - Modo oscuro") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        CrearClase()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Sin profesores disponibles") {
    let datosTareas = DatosTareas(cargarEjemplos: false)
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        CrearClase()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        CrearClase()
    }
    .environmentObject(datosTareas)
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
        CrearClase()
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
