import SwiftUI

struct EditarClase: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let claseID: UUID
    var alActualizar: () -> Void = {}
    private let tema = TemaApp()
    @State private var nombre = ""
    @State private var descripcion = ""
    @State private var profesorSeleccionadoID: UUID?
    @State private var nombreOriginal = ""
    @State private var descripcionOriginal = ""
    @State private var profesorOriginalID: UUID?
    @State private var datosCargados = false
    @State private var claseServidor: Clase?
    @State private var profesoresServidor: [Usuario] = []
    @State private var cargando = false
    @State private var guardando = false
    @State private var errorCarga: String?
    @State private var detalleError: String?
    @State private var nombreDuplicadoServidor: String?
    @State private var profesorDuplicadoServidor: UUID?

    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarClases &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    @State private var mostrarConfirmacionGuardar = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarError = false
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
    private var clase: Clase? {
        guard accesoPermitido else { return nil }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.obtenerClase(claseID: claseID)
        }
        return claseServidor
    }
    private var profesoresDisponibles: [(id: UUID, nombre: String)] {
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.todosLosProfesores(sesion: sesionUsuario)
        }
        return profesoresServidor.map { (id: $0.id, nombre: $0.nombreCompleto) }
    }
    private var nombreLimpio: String {
        nombre.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var descripcionLimpia: String {
        descripcion.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var nombreDuplicado: Bool {
        guard !nombreLimpio.isEmpty,
              let profesorID = profesorSeleccionadoID else {
            return false
        }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.existeClase(
                nombre: nombreLimpio,
                profesorID: profesorID,
                excluirClaseID: claseID
            )
        }
        // El backend realiza la comprobación definitiva de duplicados.
        return nombreDuplicadoServidor == nombreLimpio &&
            profesorDuplicadoServidor == profesorID
    }
    private var profesorValido: Bool {
        guard let profesorID = profesorSeleccionadoID else {
            return false
        }
        return profesoresDisponibles.contains {
            $0.id == profesorID
        }
    }
    private var profesorModificado: Bool {
        datosCargados &&
        profesorSeleccionadoID != profesorOriginalID
    }
    private var existenCambios: Bool {
        datosCargados &&
        (
            nombreLimpio != nombreOriginal ||
            descripcionLimpia != descripcionOriginal ||
            profesorModificado
        )
    }
    private var formularioValido: Bool {
        accesoPermitido &&
        datosCargados &&
        !cargando &&
        !guardando &&
        clase != nil &&
        (1...100).contains(nombreLimpio.unicodeScalars.count) &&
        descripcionLimpia.unicodeScalars.count <= 2000 &&
        (!ServicioUsuariosAPI.esVistaPrevia || !nombreDuplicado) &&
        profesorValido &&
        existenCambios
    }
    var body: some View {
        Group {
            if !accesoPermitido {
                ContentUnavailableView(
                    "common.access_denied",
                    systemImage: "lock.shield",
                    description: Text("common.insufficient_permissions")
                )
            } else if let errorCarga {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(colorError)
                        .accessibilityHidden(true)
                    Text(verbatim: errorCarga)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tema.textoSecundario)
                    Button("Reintentar") {
                        Task { await cargarDatos() }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(24)
            } else if !datosCargados &&
                        (!ServicioUsuariosAPI.esVistaPrevia || cargando) {
                ProgressView()
            } else if let clase {
                Form {
                    seccionInformacion
                    seccionProfesor
                    seccionDatosAcademicos(clase)
                    seccionGuardar
                }
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                .disabled(guardando)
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
        .navigationTitle("classes.edit")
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
                    cancelarEdicion()
                }
                .foregroundStyle(tema.texto)
                .disabled(guardando)
            }
        }
        .task {
            await cargarDatos()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido { dismiss() }
        }
        .onChange(of: nombreLimpio) { _, _ in
            limpiarDuplicadoServidor()
        }
        .onChange(of: profesorSeleccionadoID) { _, _ in
            limpiarDuplicadoServidor()
        }
        .alert(
            "classes.confirm_edit_title",
            isPresented: $mostrarConfirmacionGuardar
        ) {
            Button("common.save") {
                guardarCambios()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            if profesorModificado {
                Text("classes.confirm_teacher_reassignment")
            } else {
                Text("classes.confirm_edit_message")
            }
        }
        .alert(
            "classes.confirm_cancel_edit_title",
            isPresented: $mostrarConfirmacionCancelar
        ) {
            Button("classes.discard_changes", role: .destructive) {
                dismiss()
            }
            Button("classes.continue_editing", role: .cancel) {}
        } message: {
            Text("classes.confirm_cancel_message")
        }
        .alert(
            "classes.edit_error_title",
            isPresented: $mostrarError
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let detalleError {
                Text(verbatim: detalleError)
            } else {
                Text("classes.edit_error_message")
            }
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
                if nombreDuplicado {
                    mensajeError("classes.duplicate_name")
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
                if profesoresDisponibles.isEmpty {
                    avisoSinProfesores
                } else {
                    selectorProfesor
                    if profesorModificado && profesorValido {
                        avisoReasignacion
                    }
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
            if profesoresDisponibles.isEmpty {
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
    private var avisoReasignacion: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(colorAviso)
                .accessibilityHidden(true)
            Text("classes.teacher_reassignment_warning")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colorAviso.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(colorAviso.opacity(0.35), lineWidth: 1)
        }
        .padding(.vertical, 4)
    }
    private func seccionDatosAcademicos(
        _ clase: Clase
    ) -> some View {
        Section {
            Group {
                filaInformativa(
                    titulo: "classes.enrolled_students",
                    icono: "person.2.fill"
                ) {
                    Text(clase.numeroAlumnos.formatted())
                        .monospacedDigit()
                }
                filaInformativa(
                    titulo: "classes.assigned_tasks",
                    icono: "doc.text.fill"
                ) {
                    Text(verbatim: ServicioUsuariosAPI.esVistaPrevia
                         ? datosTareas.tareasDeClase(claseID: claseID).count.formatted()
                         : "—")
                        .monospacedDigit()
                }
                filaInformativa(
                    titulo: "classes.creation_date",
                    icono: "calendar"
                ) {
                    Text(
                        clase.fechaCreacion,
                        format: .dateTime
                            .day()
                            .month(.abbreviated)
                            .year()
                    )
                }
            }
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "classes.summary",
                icono: "chart.bar.fill"
            )
        } footer: {
            Text("classes.edit_preserves_data")
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .textCase(nil)
        }
    }
    private func filaInformativa<Contenido: View>(
        titulo: LocalizedStringKey,
        icono: String,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        return distribucion {
            HStack(spacing: 12) {
                Image(systemName: icono)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorClases)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(titulo)
                    .font(.subheadline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            contenido()
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(
                    dynamicTypeSize.isAccessibilitySize
                        ? .leading
                        : .trailing
                )
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
    private var seccionGuardar: some View {
        Section {
            Button {
                guard formularioValido else {
                    return
                }
                mostrarConfirmacionGuardar = true
            } label: {
                HStack(spacing: 10) {
                    if guardando {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text("common.save")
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
    private func cargarDatos() async {
        guard accesoPermitido, !datosCargados,
              !cargando, !guardando else { return }
        errorCarga = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            if let clase { prepararFormulario(con: clase) }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        cargando = true
        defer { cargando = false }
        do {
            let respuestaClase = try await ServicioClasesAPI.consultar(
                id: claseID,
                token: token
            )
            let respuestaUsuarios = try await ServicioUsuariosAPI.listar(token: token)
            let profesores = try respuestaUsuarios.filter { $0.rol == "profesor" }.map {
                try ServicioUsuariosAPI.convertir($0)
            }
            guard !Task.isCancelled, accesoPermitido,
                  sesionUsuario.tokenAcceso == token else { return }
            claseServidor = respuestaClase
            profesoresServidor = profesores
            prepararFormulario(con: respuestaClase)
        } catch {
            guard !Task.isCancelled, accesoPermitido,
                  sesionUsuario.tokenAcceso == token else { return }
            errorCarga = error.localizedDescription
        }
    }
    private func prepararFormulario(con clase: Clase) {
        nombre = clase.nombre
        descripcion = clase.descripcion
        profesorSeleccionadoID = clase.profesorID
        nombreOriginal = clase.nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        descripcionOriginal = clase.descripcion.trimmingCharacters(in: .whitespacesAndNewlines)
        profesorOriginalID = clase.profesorID
        datosCargados = true
    }
    private func limpiarDuplicadoServidor() {
        nombreDuplicadoServidor = nil
        profesorDuplicadoServidor = nil
    }
    @MainActor
    private func guardarCambios() {
        guard formularioValido,
              let profesorID = profesorSeleccionadoID else { return }
        detalleError = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            let actualizada = datosTareas.actualizarClase(
                claseID: claseID,
                profesorID: profesorID,
                nombre: nombreLimpio,
                descripcion: descripcionLimpia,
                sesion: sesionUsuario
            )
            if actualizada {
                alActualizar()
                dismiss()
            } else {
                mostrarError = true
            }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let datos = PeticionActualizarClaseAPI(
            nombre: nombreLimpio,
            descripcion: descripcionLimpia,
            profesorID: profesorID
        )
        guardando = true
        Task {
            defer { guardando = false }
            do {
                _ = try await ServicioClasesAPI.actualizar(
                    id: claseID,
                    datos: datos,
                    token: token
                )
                guard accesoPermitido,
                      sesionUsuario.tokenAcceso == token else { return }
                alActualizar()
                dismiss()
            } catch {
                guard accesoPermitido,
                      sesionUsuario.tokenAcceso == token else { return }
                if case ErrorAPI.errorHTTP(let codigo, _) = error, codigo == 409 {
                    nombreDuplicadoServidor = datos.nombre
                    profesorDuplicadoServidor = datos.profesorID
                }
                detalleError = error.localizedDescription
                mostrarError = true
            }
        }
    }
    private func cancelarEdicion() {
        guard !guardando else { return }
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
        if let clase = datosTareas.clases.first {
            EditarClase(claseID: clase.id)
        }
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
        if let clase = datosTareas.clases.first {
            EditarClase(claseID: clase.id)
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
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            EditarClase(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Clase no disponible") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        EditarClase(claseID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            EditarClase(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
