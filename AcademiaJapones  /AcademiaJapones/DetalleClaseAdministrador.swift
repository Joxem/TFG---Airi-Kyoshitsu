import SwiftUI

struct DetalleClaseAdministrador: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let claseID: UUID
    var alActualizar: () -> Void = {}
    private let tema = TemaApp()
    @State private var claseServidor: Clase?
    @State private var estadisticasServidor: EstadisticasClaseAPI?
    @State private var alumnosServidor: [RespuestaAlumnoMatriculadoAPI] = []
    @State private var cargando = false
    @State private var eliminando = false
    @State private var cargaCompletada = false
    @State private var detalleError: String?
    @State private var detalleErrorEliminar = ""
    @State private var idCarga = UUID()
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarClases &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    @State private var mostrarEditarClase = false
    @State private var mostrarGestionMatriculas = false
    @State private var mostrarConfirmacionEliminar = false
    @State private var mostrarErrorEliminar = false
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
    private var colorEliminar: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var clase: Clase? {
        guard accesoPermitido else { return nil }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.obtenerClase(claseID: claseID)
        }
        return claseServidor
    }
    private var alumnos: [(id: UUID, nombre: String)] {
        guard clase != nil else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.alumnosMatriculados(claseID: claseID)
        }
        return alumnosServidor.map { (id: $0.id, nombre: $0.nombreCompleto) }
    }
    private var tareas: [Tarea] {
        guard ServicioUsuariosAPI.esVistaPrevia, clase != nil else { return [] }
        return datosTareas.tareasDeClase(claseID: claseID)
    }
    private var entregasDeClase: [EntregaTarea] {
        let tareasIDs = Set(tareas.map(\.id))
        return datosTareas.entregas.filter { tareasIDs.contains($0.tareaID) }
    }
    private var numeroEntregas: Int {
        entregasDeClase.count
    }
    private var numeroEntregasCalificadas: Int {
        entregasDeClase.filter { $0.estaCalificada }.count
    }
    private var puedeEliminar: Bool {
        guard accesoPermitido, let clase,
              !cargando, !eliminando else { return false }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.puedeEliminarClase(
                claseID: claseID,
                sesion: sesionUsuario
            )
        }
        // El backend comprueba también si existen tareas asociadas.
        return !clase.tieneAlumnos && alumnosServidor.isEmpty
            && (estadisticasServidor?.tareas.isEmpty ?? true)
    }
    @MainActor
    private func cargarClase() async {
        guard accesoPermitido, !eliminando else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            cargaCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        cargando = true
        detalleError = nil
        defer {
            if idCarga == identificador { cargando = false }
        }
        do {
            let respuestaClase = try await ServicioClasesAPI.consultar(id: claseID, token: token)
            let respuestaAlumnos = try await ServicioClasesAPI.listarAlumnos(claseID: claseID, token: token)
            let respuestaEstadisticas = try? await ServicioTareasAPI.estadisticasClase(claseID: claseID, token: token)
            guard !Task.isCancelled,
                  idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  accesoPermitido else { return }
            claseServidor = respuestaClase
            alumnosServidor = respuestaAlumnos
            estadisticasServidor = respuestaEstadisticas
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled,
                  idCarga == identificador,
                  sesionUsuario.tokenAcceso == token,
                  accesoPermitido else { return }
            claseServidor = nil
            estadisticasServidor = nil
            alumnosServidor = []
            cargaCompletada = false
            detalleError = error.localizedDescription
        }
    }
    var body: some View {
        Group {
            if !accesoPermitido {
                ContentUnavailableView(
                    "common.access_denied",
                    systemImage: "lock.shield",
                    description: Text("common.insufficient_permissions")
                )
            } else if let detalleError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(colorClases)
                    Text(verbatim: detalleError)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tema.textoSecundario)
                    Button("Reintentar") {
                        Task { await cargarClase() }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(24)
            } else if !cargaCompletada {
                ProgressView("Cargando clase...")
            } else if let clase {
                contenidoPrincipal(clase)
                    .disabled(eliminando)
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
            cargaCompletada = false
            cargando = false
            detalleError = nil
            await cargarClase()
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido { dismiss() }
        }
        .sheet(isPresented: $mostrarEditarClase) {
            NavigationStack {
                EditarClase(
                    claseID: claseID,
                    alActualizar: {
                        alActualizar()

                        Task {
                            await cargarClase()
                        }
                    }
                )
            }
            .environmentObject(datosTareas)
            .environmentObject(sesionUsuario)
        }
        .sheet(isPresented: $mostrarGestionMatriculas) {
            NavigationStack {
                GestionMatriculas(
                    claseID: claseID,
                    alActualizar: {
                        alActualizar()
                        Task { await cargarClase() }
                    }
                )
            }
            .environmentObject(datosTareas)
            .environmentObject(sesionUsuario)
        }
        .alert(
            "classes.confirm_delete_title",
            isPresented: $mostrarConfirmacionEliminar
        ) {
            Button("classes.delete", role: .destructive) {
                eliminarClase()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("classes.confirm_delete_message")
        }
        .alert(
            "classes.deletion_error_title",
            isPresented: $mostrarErrorEliminar
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text(verbatim: detalleErrorEliminar)
        }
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
                seccionGestion
                seccionAlumnos
                seccionEliminar
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable { await cargarClase() }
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
                        "common.administrator",
                        systemImage: "person.badge.key.fill"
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
                filaInformativa(
                    titulo: "classes.responsible_teacher",
                    icono: "person.fill",
                    color: colorClases
                ) {
                    Text(clase.profesor)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(tema.texto)
                }
                separador
                filaInformativa(
                    titulo: "classes.creation_date",
                    icono: "calendar.badge.plus",
                    color: colorClases
                ) {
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
    private func filaInformativa<Contenido: View>(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        HStack(spacing: 10) {
            iconoCircular(
                icono,
                color: color,
                tamaño: 32
            )
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                contenido()
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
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
                        valor: ServicioUsuariosAPI.esVistaPrevia ? tareas.count : estadisticasServidor?.tareas.count,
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
    private var seccionGestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            encabezadoSeccion(
                titulo: "classes.administrative_management",
                icono: "gearshape.fill"
            )

            separador
                .padding(.top, 2)
                .padding(.bottom, 4)

            Button {
                guard accesoPermitido,
                      clase != nil,
                      !cargando,
                      !eliminando else {
                    return
                }

                mostrarEditarClase = true

            } label: {
                tarjetaGestion(
                    titulo: "classes.edit",
                    descripcion: "classes.edit_description",
                    icono: "pencil",
                    color: colorClases
                )
            }
            .buttonStyle(.plain)
            .disabled(
                !accesoPermitido ||
                clase == nil ||
                cargando ||
                eliminando
            )

            Button {
                guard accesoPermitido,
                      sesionUsuario.puedeGestionarMatriculas,
                      clase != nil,
                      !cargando,
                      !eliminando else {
                    return
                }

                mostrarGestionMatriculas = true

            } label: {
                tarjetaGestion(
                    titulo: "classes.manage_enrollments",
                    descripcion: "classes.manage_enrollments_description",
                    icono: "person.2.badge.plus",
                    color: colorAlumnos
                )
            }
            .buttonStyle(.plain)
            .disabled(
                !accesoPermitido ||
                !sesionUsuario.puedeGestionarMatriculas ||
                clase == nil || cargando || eliminando
            )
        }
    }
    private func tarjetaGestion(
        titulo: LocalizedStringKey,
        descripcion: LocalizedStringKey,
        icono: String,
        color: Color
    ) -> some View {
        tarjetaBase {
            HStack(spacing: 12) {
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                distribucion {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(color.opacity(0.13))
                            .frame(width: 48, height: 48)
                        Image(systemName: icono)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(color)
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(titulo)
                            .font(.headline)
                            .foregroundStyle(tema.texto)
                        Text(descripcion)
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
    private var seccionAlumnos: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    encabezadoSeccion(
                        titulo: "classes.enrolled_students",
                        icono: "person.2.fill"
                    )
                    Text(alumnos.count.formatted())
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(colorAlumnos)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(colorAlumnos.opacity(0.13))
                        .clipShape(Capsule())
                }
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
    private var seccionEliminar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(role: .destructive) {
                guard puedeEliminar else {
                    return
                }
                mostrarConfirmacionEliminar = true
            } label: {
                Label(
                    "classes.delete",
                    systemImage: "trash.fill"
                )
                .font(.headline)
                .foregroundStyle(
                    puedeEliminar
                        ? colorEliminar
                        : tema.textoSecundario
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal, 12)
                .background(tema.tarjeta)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(
                            puedeEliminar
                                ? colorEliminar
                                : tema.borde,
                            lineWidth: 1
                        )
                }
                .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .disabled(!puedeEliminar)
            if eliminando {
                ProgressView("Eliminando clase...")
                    .frame(maxWidth: .infinity)
            } else if cargando {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if !puedeEliminar {
                Label(
                    "classes.deletion_restricted",
                    systemImage: "lock.shield"
                )
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            }
        }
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
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
    @MainActor
    private func eliminarClase() {
        guard puedeEliminar else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            if datosTareas.eliminarClase(claseID: claseID, sesion: sesionUsuario) {
                alActualizar()
                dismiss()
            } else {
                detalleErrorEliminar = "No se pudo eliminar la clase."
                mostrarErrorEliminar = true
            }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        eliminando = true
        Task {
            defer { eliminando = false }
            do {
                try await ServicioClasesAPI.eliminar(id: claseID, token: token)
                guard sesionUsuario.tokenAcceso == token,
                      accesoPermitido else { return }
                alActualizar()
                dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token,
                      accesoPermitido else { return }
                detalleErrorEliminar = error.localizedDescription
                mostrarErrorEliminar = true
            }
        }
    }
}
#Preview("Clase con actividad académica") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            DetalleClaseAdministrador(claseID: clase.id)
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
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first {
            DetalleClaseAdministrador(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Clase eliminable") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    datosTareas.crearClase(
        nombre: "Japonés N2",
        descripcion: "Clase de nueva creación.",
        profesorID: DatosTareas.profesorEjemploID,
        sesion: sesionUsuario
    )
    return NavigationStack {
        if let clase = datosTareas.clases.last {
            DetalleClaseAdministrador(claseID: clase.id)
        }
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
        if let clase = datosTareas.clases.first {
            DetalleClaseAdministrador(claseID: clase.id)
        }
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
        if let clase = datosTareas.clases.first {
            DetalleClaseAdministrador(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
