import SwiftUI

struct CalificarEntrega: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let entregaID: UUID
    var entregaServidor: EntregaTarea? = nil
    var tareaServidor: Tarea? = nil
    var claseServidor: Clase? = nil
    var nombreAlumnoServidor: String? = nil
    var alActualizar: () -> Void = {}
    @State private var entregaRecargada: EntregaTarea?
    @State private var guardando = false
    @State private var errorServidor: String?
    private let tema = TemaApp()
    @State private var calificacion = 0.0
    @State private var comentario = ""
    @State private var entregaOriginal: EntregaTarea?
    @State private var datosCargados = false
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
    private var colorCalificaciones: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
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
    private var colorCompletada: Color {
        colorScheme == .dark
            ? Color(red: 0.60, green: 0.80, blue: 0.55)
            : Color(red: 0.25, green: 0.47, blue: 0.25)
    }
    private var entrega: EntregaTarea? {
        if !ServicioUsuariosAPI.esVistaPrevia { return entregaRecargada ?? entregaServidor }
        return datosTareas.obtenerEntrega(entregaID: entregaID)
    }
    private var tarea: Tarea? {
        if !ServicioUsuariosAPI.esVistaPrevia { return tareaServidor }
        guard let entrega else {
            return nil
        }
        return datosTareas.obtenerTarea(
            tareaID: entrega.tareaID
        )
    }
    private var clase: Clase? {
        if !ServicioUsuariosAPI.esVistaPrevia { return claseServidor }
        guard let tarea else {
            return nil
        }
        return datosTareas.obtenerClase(
            claseID: tarea.claseID
        )
    }
    private var accesoPermitido: Bool {
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.puedeCalificarEntrega(entregaID: entregaID, sesion: sesionUsuario)
        }
        guard sesionUsuario.puedeCalificarEntregas, sesionUsuario.accesoCompleto,
              sesionUsuario.tokenAcceso != nil, let profesorID = sesionUsuario.usuarioID,
              let entrega, let tarea, let clase else { return false }
        return entrega.id == entregaID && entrega.tareaID == tarea.id &&
            tarea.claseID == clase.id && clase.profesorID == profesorID
    }
    private var notaRedondeada: Double {
        (calificacion * 10).rounded() / 10
    }
    private var comentarioLimpio: String {
        comentario.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var notaFormateada: String {
        notaRedondeada.formatted(
            .number
                .precision(.fractionLength(1))
                .locale(locale)
        )
    }
    private var existenCambios: Bool {
        guard datosCargados,
              let entregaOriginal else {
            return false
        }
        return notaRedondeada != (entregaOriginal.calificacion ?? 0) ||
        comentarioLimpio != (entregaOriginal.comentarioProfesor ?? "")
    }
    private var existenCambiosExternos: Bool {
        guard datosCargados,
              let entregaOriginal,
              let entrega else {
            return false
        }
        return entrega != entregaOriginal
    }
    private var formularioValido: Bool {
        guard accesoPermitido, !guardando,
              datosCargados,
              let entregaOriginal,
              comentarioLimpio.count <= 2000,
              calificacion.isFinite,
              (0...10).contains(calificacion),
              !existenCambiosExternos else {
            return false
        }
        return !entregaOriginal.estaCalificada ||
        existenCambios
    }
    private var tituloNavegacion: LocalizedStringKey {
        guard accesoPermitido else {
            return "tasks.grade_submission"
        }
        return entrega?.estaCalificada == true
            ? "tasks.edit_grade"
            : "tasks.grade_submission"
    }
    var body: some View {
        vistaConAlertas
    }
    private var contenidoPantalla: some View {
        Group {
            if !sesionUsuario.puedeCalificarEntregas {
                accesoDenegado
            } else if let entrega,
                      tarea != nil,
                      clase != nil {
                if accesoPermitido {
                    formulario(entrega: entrega)
                } else {
                    accesoDenegado
                }
            } else {
                entregaNoDisponible
            }
        }
    }
    private var vistaConNavegacion: some View {
        contenidoPantalla
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle(tituloNavegacion)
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
                        cancelarCalificacion()
                    }
                    .foregroundStyle(tema.texto)
                    .disabled(guardando)
                }
            }
    }
    private var vistaConEventos: some View {
        vistaConNavegacion
            .onAppear {
                cargarDatos()
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    limpiarFormulario()
                } else {
                    cargarDatos()
                }
            }
            .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
                if !ServicioUsuariosAPI.esVistaPrevia { dismiss() }
            }
            .onChange(of: sesionUsuario.usuarioID) { _, _ in
                limpiarFormulario()
                if accesoPermitido {
                    cargarDatos()
                }
            }
    }
    private var vistaConConfirmaciones: some View {
        vistaConEventos
            .alert(
                "tasks.confirm_grade_title",
                isPresented: $mostrarConfirmacionGuardar
            ) {
                Button("common.save") {
                    guardarCalificacion()
                }
                Button("common.cancel", role: .cancel) {}
            } message: {
                Text("tasks.confirm_grade_message")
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
                Text("tasks.confirm_cancel_edit_message")
            }
    }
    private var vistaConAlertas: some View {
        vistaConConfirmaciones
            .alert(
                "tasks.grading_error_title",
                isPresented: $mostrarErrorGuardado
            ) {
                Button("common.close", role: .cancel) {}
            } message: {
                if let errorServidor { Text(verbatim: errorServidor) }
                else { Text("tasks.grading_error_message") }
            }
    }
    private func formulario(
        entrega: EntregaTarea
    ) -> some View {
        Form {
            if existenCambiosExternos {
                seccionCambiosExternos
            }
            seccionEntrega(entrega)
            seccionCalificacion
            seccionComentarios
            seccionGuardar
        }
        .disabled(guardando)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
    }
    private func seccionEntrega(
        _ entrega: EntregaTarea
    ) -> some View {
        Section {
            informacionEntrega(entrega)
                .listRowBackground(tema.tarjeta)
                .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.submission",
                icono: "tray.and.arrow.down.fill"
            )
        }
    }
    private func informacionEntrega(
        _ entrega: EntregaTarea
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            cabeceraAlumno(entrega)
            separador
            if let tarea, let clase {
                informacionTarea(
                    tarea: tarea,
                    clase: clase
                )
                separador
            }
            tarjetaDocumento(entrega)
        }
        .padding(.vertical, 6)
    }
    private func cabeceraAlumno(
        _ entrega: EntregaTarea
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return distribucion {
            iconoCircular(
                "person.fill",
                color: colorTareas,
                tamaño: 52
            )
            VStack(alignment: .leading, spacing: 6) {
                Text(nombreAlumno(entrega.alumnoID))
                    .font(.headline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                Text(
                    fechaFormateada(entrega.fechaEntrega)
                )
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
                etiquetaEstado(entrega)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private func etiquetaEstado(
        _ entrega: EntregaTarea
    ) -> some View {
        let titulo: LocalizedStringKey = entrega.estaCalificada
            ? "tasks.graded"
            : "tasks.not_graded"
        let color = entrega.estaCalificada
            ? colorCompletada
            : colorAviso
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
    private func informacionTarea(
        tarea: Tarea,
        clase: Clase
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            filaInformativa(
                icono: "doc.text.fill",
                valor: tarea.titulo,
                color: colorTareas
            )
            filaInformativa(
                icono: "books.vertical.fill",
                valor: clase.nombre,
                color: colorClases
            )
        }
    }
    private func filaInformativa(
        icono: String,
        valor: String,
        color: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(verbatim: valor)
                .font(.subheadline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private func tarjetaDocumento(
        _ entrega: EntregaTarea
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
                Text(verbatim: entrega.nombreArchivo)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .lineLimit(
                        dynamicTypeSize.isAccessibilitySize ? nil : 2
                    )
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                if !entrega.contenidoArchivo.isEmpty {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(entrega.contenidoArchivo.count), countStyle: .file))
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
    private var seccionCalificacion: some View {
        Section {
            selectorCalificacion
                .listRowBackground(tema.tarjeta)
                .listRowSeparatorTint(tema.borde)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.grade",
                icono: "checkmark.seal.fill"
            )
        }
    }
    private var selectorCalificacion: some View {
        VStack(spacing: 14) {
            tarjetaCalificacion
            selectorDeslizante
            separador
            selectorPrecision
        }
        .padding(.vertical, 6)
    }
    private var tarjetaCalificacion: some View {
        VStack(spacing: 10) {
            iconoCircular(
                "checkmark.seal.fill",
                color: colorCalificacion,
                tamaño: 56
            )
            valorCalificacion
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
    }
    private var valorCalificacion: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return distribucion {
            Text(verbatim: notaFormateada)
                .font(.system(.largeTitle, design: .rounded))
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(colorCalificacion)
            Text(verbatim: "/ 10")
                .font(.title2)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("tasks.grade"))
        .accessibilityValue(
            Text(verbatim: "\(notaFormateada) / 10")
        )
    }
    private var selectorDeslizante: some View {
        VStack(spacing: 6) {
            Slider(
                value: $calificacion,
                in: 0...10,
                step: 0.1
            )
            .tint(colorCalificacion)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("tasks.grade"))
            .accessibilityValue(
                Text(verbatim: "\(notaFormateada) / 10")
            )
            escalaCalificacion
        }
    }
    private var escalaCalificacion: some View {
        HStack {
            Text(verbatim: "0")
            Spacer()
            Text(verbatim: "5")
            Spacer()
            Text(verbatim: "10")
        }
        .font(.caption)
        .fontWeight(.medium)
        .monospacedDigit()
        .foregroundStyle(tema.textoSecundario)
        .accessibilityHidden(true)
    }
    private var selectorPrecision: some View {
        Stepper(
            value: $calificacion,
            in: 0...10,
            step: 0.1
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text("tasks.grade")
                    .font(.subheadline)
                    .foregroundStyle(tema.texto)
                Text(verbatim: notaFormateada)
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(colorCalificacion)
            }
        }
        .tint(colorCalificaciones)
        .frame(minHeight: 44)
        .accessibilityLabel(Text("tasks.grade"))
        .accessibilityValue(
            Text(verbatim: "\(notaFormateada) / 10")
        )
    }
    private var colorCalificacion: Color {
        if notaRedondeada < 5 {
            return colorError
        } else if notaRedondeada < 7 {
            return colorAviso
        } else {
            return colorCompletada
        }
    }
    private var seccionComentarios: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorTareas)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                TextField(
                    "tasks.feedback_placeholder",
                    text: $comentario,
                    axis: .vertical
                )
                .textInputAutocapitalization(.sentences)
                .lineLimit(4...10)
                .foregroundStyle(tema.texto)
            }
            .padding(.vertical, 7)
            .listRowBackground(tema.tarjeta)
            .listRowSeparatorTint(tema.borde)
            Text(verbatim: "\(comentarioLimpio.count) / 2000")
                .font(.caption)
                .foregroundStyle(comentarioLimpio.count > 2000 ? colorError : tema.textoSecundario)
                .listRowBackground(tema.tarjeta)
        } header: {
            encabezadoSeccion(
                titulo: "tasks.teacher_feedback",
                icono: "text.bubble"
            )
        }
    }
    private var seccionCambiosExternos: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(colorAviso)
                    .accessibilityHidden(true)
                Text("tasks.submission_external_changes_warning")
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
            if guardando {
                ProgressView().frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            botonGuardar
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
    private var botonGuardar: some View {
        Button {
            guard formularioValido else {
                mostrarErrorGuardado = true
                return
            }
            mostrarConfirmacionGuardar = true
        } label: {
            etiquetaGuardar
        }
        .buttonStyle(.plain)
        .disabled(!formularioValido)
    }
    private var etiquetaGuardar: some View {
        Label(
            "common.save",
            systemImage: "checkmark.circle.fill"
        )
        .font(.headline)
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 18)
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
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
    private var accesoDenegado: some View {
        ContentUnavailableView(
            "common.access_denied",
            systemImage: "lock.shield",
            description: Text("common.insufficient_permissions")
        )
    }
    private var entregaNoDisponible: some View {
        ContentUnavailableView(
            "tasks.submission_not_available",
            systemImage: "exclamationmark.circle",
            description: Text(
                "tasks.submission_not_available_description"
            )
        )
    }
    private func nombreAlumno(
        _ alumnoID: UUID
    ) -> String {
        if !ServicioUsuariosAPI.esVistaPrevia { return nombreAlumnoServidor ?? alumnoID.uuidString }
        return datosTareas.nombreAlumno(alumnoID: alumnoID) ?? alumnoID.uuidString
    }
    private func fechaFormateada(
        _ fecha: Date
    ) -> String {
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
    private func cargarDatos() {
        guard accesoPermitido,
              !datosCargados,
              let entrega else {
            return
        }
        entregaOriginal = entrega
        calificacion = entrega.calificacion ?? 0
        comentario = entrega.comentarioProfesor ?? ""
        datosCargados = true
    }
    private func limpiarFormulario() {
        calificacion = 0
        comentario = ""
        entregaOriginal = nil
        datosCargados = false
        mostrarConfirmacionGuardar = false
        mostrarConfirmacionCancelar = false
        mostrarErrorGuardado = false
    }
    @MainActor
    private func guardarCalificacion() {
        guard formularioValido, let entregaOriginal else {
            mostrarErrorGuardado = true
            return
        }
        errorServidor = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            guard datosTareas.calificarEntrega(entregaID: entregaID, nota: notaRedondeada,
                comentario: comentarioLimpio, sesion: sesionUsuario, entregaOriginal: entregaOriginal) else {
                mostrarErrorGuardado = true
                return
            }
            alActualizar()
            dismiss()
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let nota = notaRedondeada
        let texto = comentarioLimpio
        guardando = true
        Task {
            defer { guardando = false }
            do {
                // Comprobar cambios externos antes de actualizar (el backend no ofrece control de versión atómico).
                let actuales = try await ServicioTareasAPI.listarEntregas(tareaID: entregaOriginal.tareaID, token: token)
                guard !Task.isCancelled, sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                guard let actual = actuales.first(where: { $0.entrega.id == entregaID })?.entrega else {
                    throw ErrorAPI.respuestaInvalida
                }
                let actualizada = actual.convertir(contenido: Data())
                guard actualizada == entregaOriginal else {
                    entregaRecargada = actualizada
                    alActualizar()
                    mostrarErrorGuardado = true
                    return
                }
                _ = try await ServicioTareasAPI.calificar(entrega: entregaOriginal, nota: nota, comentario: texto, token: token)
                guard !Task.isCancelled, sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                alActualizar()
                dismiss()
            } catch {
                guard !Task.isCancelled, sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                errorServidor = error.localizedDescription
                mostrarErrorGuardado = true
            }
        }
    }
    private func cancelarCalificacion() {
        guard !guardando else { return }
        if accesoPermitido && existenCambios {
            mostrarConfirmacionCancelar = true
        } else {
            dismiss()
        }
    }
}
private func datosPreviewCalificacion(
    calificada: Bool
) -> (
    datosTareas: DatosTareas,
    sesionUsuario: SesionUsuario,
    entregaID: UUID
) {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.ejemplo
    )
    let tarea = datosTareas.tareas.first {
        datosTareas.puedeEntregarTarea(
            tareaID: $0.id,
            sesion: sesionUsuario
        ) &&
        datosTareas.obtenerClase(
            claseID: $0.claseID
        )?.profesorID == DatosTareas.profesorEjemploID
    }
    if let tarea {
        _ = datosTareas.entregarTarea(
            tareaID: tarea.id,
            nombreArchivo: "Ejercicios.txt",
            contenidoArchivo: Data("Ejercicios de japonés".utf8),
            sesion: sesionUsuario
        )
    }
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    let entrega = datosTareas.entregas.first {
        !$0.estaCalificada &&
        datosTareas.puedeCalificarEntrega(
            entregaID: $0.id,
            sesion: sesionUsuario
        )
    }
    if calificada, let entrega {
        _ = datosTareas.calificarEntrega(
            entregaID: entrega.id,
            nota: 8.5,
            comentario: "Buen trabajo. Revisa las partículas.",
            sesion: sesionUsuario
        )
    }
    let entregaID = entrega?.id ??
        datosTareas.entregas.first {
            $0.estaCalificada == calificada &&
            datosTareas.puedeCalificarEntrega(
                entregaID: $0.id,
                sesion: sesionUsuario
            )
        }?.id ?? UUID()
    return (datosTareas, sesionUsuario, entregaID)
}
#Preview("Entrega sin calificar") {
    let ejemplo = datosPreviewCalificacion(
        calificada: false
    )
    return NavigationStack {
        CalificarEntrega(entregaID: ejemplo.entregaID)
    }
    .environmentObject(ejemplo.datosTareas)
    .environmentObject(ejemplo.sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Entrega calificada") {
    let ejemplo = datosPreviewCalificacion(
        calificada: true
    )
    return NavigationStack {
        CalificarEntrega(entregaID: ejemplo.entregaID)
    }
    .environmentObject(ejemplo.datosTareas)
    .environmentObject(ejemplo.sesionUsuario)
}
#Preview("Modo oscuro") {
    let ejemplo = datosPreviewCalificacion(
        calificada: true
    )
    return NavigationStack {
        CalificarEntrega(entregaID: ejemplo.entregaID)
    }
    .environmentObject(ejemplo.datosTareas)
    .environmentObject(ejemplo.sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    let ejemplo = datosPreviewCalificacion(
        calificada: false
    )
    return NavigationStack {
        CalificarEntrega(entregaID: ejemplo.entregaID)
    }
    .environmentObject(ejemplo.datosTareas)
    .environmentObject(ejemplo.sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        CalificarEntrega(entregaID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
#Preview("Entrega no disponible") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.profesorEjemplo
    )
    return NavigationStack {
        CalificarEntrega(entregaID: UUID())
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
