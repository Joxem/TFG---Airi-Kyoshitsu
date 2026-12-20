import SwiftUI

struct GestionMatriculas: View {
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let claseID: UUID
    var alActualizar: () -> Void = {}
    @State private var claseServidor: Clase?
    @State private var matriculadosServidor: [RespuestaAlumnoMatriculadoAPI] = []
    @State private var alumnosServidor: [Usuario] = []
    @State private var cargando = false
    @State private var operando = false
    @State private var cargaCompletada = false
    @State private var errorCarga: String?
    @State private var detalleError: String?

    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarMatriculas &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }

    private var puedeOperar: Bool {
        accesoPermitido && clase != nil &&
        !cargando && !operando && errorCarga == nil
    }
    private let tema = TemaApp()
    @State private var busqueda = ""
    @State private var alumnoSeleccionadoID: UUID?
    @State private var nombreAlumnoSeleccionado = ""
    @State private var mostrarConfirmacionMatricula = false
    @State private var mostrarConfirmacionBaja = false
    @State private var mostrarError = false
    private var colorClases: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var colorMatriculados: Color {
        colorScheme == .dark
            ? Color(red: 0.60, green: 0.80, blue: 0.55)
            : Color(red: 0.25, green: 0.47, blue: 0.25)
    }
    private var colorBaja: Color {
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
    private var alumnosMatriculados: [(id: UUID, nombre: String)] {
        guard clase != nil else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.alumnosMatriculados(claseID: claseID)
        }
        return matriculadosServidor.map { (id: $0.id, nombre: $0.nombreCompleto) }
    }
    private var alumnosDisponibles: [(id: UUID, nombre: String)] {
        guard clase != nil else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.alumnosDisponibles(claseID: claseID)
        }
        let matriculadosIDs = Set(matriculadosServidor.map(\.id))
        return alumnosServidor
            .filter { !matriculadosIDs.contains($0.id) }
            .map { (id: $0.id, nombre: $0.nombreCompleto) }
            .sorted { $0.nombre.localizedStandardCompare($1.nombre) == .orderedAscending }
    }
    @MainActor
    private func cargarDatos() async {
        guard accesoPermitido, !cargando, !operando else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            cargaCompletada = true
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        cargando = true
        defer { cargando = false }
        await recargarDatos(token: token)
    }

    @MainActor
    private func sesionValida(token: String) -> Bool {
        accesoPermitido && sesionUsuario.tokenAcceso == token
    }

    @MainActor
    private func recargarDatos(token: String) async {
        guard sesionValida(token: token) else { return }
        errorCarga = nil
        do {
            let respuestaClase = try await ServicioClasesAPI.consultar(id: claseID, token: token)
            let respuestaMatriculados = try await ServicioClasesAPI.listarAlumnos(claseID: claseID, token: token)
            let respuestaUsuarios = try await ServicioUsuariosAPI.listar(token: token)
            let alumnos = try respuestaUsuarios.filter { $0.rol == "alumno" }.map {
                try ServicioUsuariosAPI.convertir($0)
            }
            guard !Task.isCancelled, sesionValida(token: token) else { return }
            claseServidor = respuestaClase
            matriculadosServidor = respuestaMatriculados
            alumnosServidor = alumnos
            cargaCompletada = true
        } catch {
            guard !Task.isCancelled, sesionValida(token: token) else { return }
            claseServidor = nil
            matriculadosServidor = []
            alumnosServidor = []
            cargaCompletada = false
            errorCarga = error.localizedDescription
        }
    }
    private var busquedaLimpia: String {
        busqueda.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var matriculadosFiltrados: [(id: UUID, nombre: String)] {
        filtrarAlumnos(alumnosMatriculados)
    }
    private var disponiblesFiltrados: [(id: UUID, nombre: String)] {
        filtrarAlumnos(alumnosDisponibles)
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
                        .foregroundStyle(colorBaja)
                        .accessibilityHidden(true)
                    Text(verbatim: errorCarga)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tema.textoSecundario)
                    Button("Reintentar") {
                        Task { await cargarDatos() }
                    }
                    .buttonStyle(.bordered)
                    .disabled(cargando || operando)
                }
                .padding(24)
            } else if !cargaCompletada && !ServicioUsuariosAPI.esVistaPrevia {
                ProgressView()
            } else if let clase {
                contenidoPrincipal(clase)
                    .disabled(cargando || operando)
                    .searchable(
                        text: $busqueda,
                        placement: .navigationBarDrawer(
                            displayMode: .always
                        ),
                        prompt: Text("classes.search_students")
                    )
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
        .navigationTitle("classes.manage_enrollments")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .interactiveDismissDisabled(operando)
        .overlay(alignment: .bottom) {
            if operando {
                ProgressView()
                    .padding(16)
                    .background(tema.tarjeta, in: RoundedRectangle(cornerRadius: 16))
                    .padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("common.close") {
                    dismiss()
                }
                .foregroundStyle(tema.texto)
                .disabled(operando)
            }
        }
        .task { await cargarDatos() }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            dismiss()
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido { dismiss() }
        }
        .alert(
            "classes.confirm_enrollment_title",
            isPresented: $mostrarConfirmacionMatricula
        ) {
            Button("classes.enroll_student") {
                matricularAlumno()
            }
            Button("common.cancel", role: .cancel) {
                limpiarSeleccion()
            }
        } message: {
            Text("classes.confirm_enrollment_message \(nombreAlumnoSeleccionado)")
        }
        .alert(
            "classes.confirm_unenrollment_title",
            isPresented: $mostrarConfirmacionBaja
        ) {
            Button("classes.unenroll_student", role: .destructive) {
                darDeBajaAlumno()
            }
            Button("common.cancel", role: .cancel) {
                limpiarSeleccion()
            }
        } message: {
            Text("classes.confirm_unenrollment_message \(nombreAlumnoSeleccionado)")
        }
        .alert(
            "classes.enrollment_error_title",
            isPresented: $mostrarError
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if let detalleError {
                Text(verbatim: detalleError)
            } else {
                Text("classes.enrollment_error_message")
            }
        }
    }
    private func contenidoPrincipal(
        _ clase: Clase
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabeceraClase(clase)
                resumenMatriculas
                seccionMatriculados
                seccionDisponibles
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
                        clase.profesor,
                        systemImage: "person.fill"
                    )
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private var resumenMatriculas: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "classes.summary",
                    icono: "chart.bar.fill",
                    color: colorClases
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "classes.enrolled_students",
                        valor: alumnosMatriculados.count,
                        icono: "person.2.fill",
                        color: colorMatriculados
                    )
                    tarjetaEstadistica(
                        titulo: "classes.available_students",
                        valor: alumnosDisponibles.count,
                        icono: "person.badge.plus",
                        color: colorClases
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
                tamaño: 44
            )
            Text(valor.formatted())
                .font(.largeTitle)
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
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
    private var seccionMatriculados: some View {
        seccionAlumnos(
            titulo: "classes.enrolled_students",
            icono: "person.2.fill",
            color: colorMatriculados,
            alumnos: alumnosMatriculados,
            filtrados: matriculadosFiltrados,
            mensajeVacio: "classes.no_students",
            matriculados: true
        )
    }
    private var seccionDisponibles: some View {
        seccionAlumnos(
            titulo: "classes.available_students",
            icono: "person.badge.plus",
            color: colorClases,
            alumnos: alumnosDisponibles,
            filtrados: disponiblesFiltrados,
            mensajeVacio: "classes.no_available_students",
            matriculados: false
        )
    }
    private func seccionAlumnos(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color,
        alumnos: [(id: UUID, nombre: String)],
        filtrados: [(id: UUID, nombre: String)],
        mensajeVacio: LocalizedStringKey,
        matriculados: Bool
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    encabezadoSeccion(
                        titulo: titulo,
                        icono: icono,
                        color: color
                    )
                    Text(filtrados.count.formatted())
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(color.opacity(0.13))
                        .clipShape(Capsule())
                }
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                if alumnos.isEmpty {
                    avisoSinContenido(
                        titulo: mensajeVacio,
                        icono: icono
                    )
                } else if filtrados.isEmpty {
                    avisoSinContenido(
                        titulo: "classes.no_search_results",
                        icono: "magnifyingglass"
                    )
                } else {
                    ForEach(filtrados, id: \.id) { alumno in
                        filaAlumno(
                            alumnoID: alumno.id,
                            nombre: alumno.nombre,
                            matriculado: matriculados
                        )
                        if alumno.id != filtrados.last?.id {
                            separador
                        }
                    }
                }
            }
        }
    }
    private func filaAlumno(
        alumnoID: UUID,
        nombre: String,
        matriculado: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                informacionAlumno(
                    nombre: nombre,
                    matriculado: matriculado
                )
                botonAccionAlumno(
                    alumnoID: alumnoID,
                    nombre: nombre,
                    matriculado: matriculado
                )
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        informacionAlumno(
                            nombre: nombre,
                            matriculado: matriculado
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        botonAccionAlumno(
                            alumnoID: alumnoID,
                            nombre: nombre,
                            matriculado: matriculado
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        informacionAlumno(
                            nombre: nombre,
                            matriculado: matriculado
                        )
                        botonAccionAlumno(
                            alumnoID: alumnoID,
                            nombre: nombre,
                            matriculado: matriculado
                        )
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func informacionAlumno(
        nombre: String,
        matriculado: Bool
    ) -> some View {
        HStack(spacing: 10) {
            iconoCircular(
                "person.fill",
                color: matriculado
                    ? colorMatriculados
                    : colorClases,
                tamaño: 42
            )
            VStack(alignment: .leading, spacing: 5) {
                Text(nombre)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                if matriculado {
                    Label(
                        "classes.enrolled",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(colorMatriculados)
                } else {
                    Text("classes.not_enrolled")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
    private func botonAccionAlumno(
        alumnoID: UUID,
        nombre: String,
        matriculado: Bool
    ) -> some View {
        let color = matriculado
            ? colorBaja
            : colorMatriculados
        let titulo: LocalizedStringKey = matriculado
            ? "classes.unenroll_student"
            : "classes.enroll_student"
        let icono = matriculado
            ? "person.badge.minus"
            : "person.badge.plus"
        return Button(
            role: matriculado ? .destructive : nil
        ) {
            guard puedeOperar else {
                return
            }
            seleccionarAlumno(
                alumnoID: alumnoID,
                nombre: nombre
            )
            if matriculado {
                mostrarConfirmacionBaja = true
            } else {
                mostrarConfirmacionMatricula = true
            }
        } label: {
            Label(
                titulo,
                systemImage: icono
            )
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        color.opacity(0.30),
                        lineWidth: 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(!puedeOperar)
        .accessibilityLabel(Text(titulo))
        .accessibilityValue(Text(verbatim: nombre))
    }
    private func avisoSinContenido(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        VStack(spacing: 12) {
            iconoCircular(
                icono,
                color: tema.textoSecundario,
                tamaño: 56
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
    private func filtrarAlumnos(
        _ alumnos: [(id: UUID, nombre: String)]
    ) -> [(id: UUID, nombre: String)] {
        guard !busquedaLimpia.isEmpty else {
            return alumnos
        }
        return alumnos.filter {
            $0.nombre.range(
                of: busquedaLimpia,
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            ) != nil
        }
    }
    private func seleccionarAlumno(
        alumnoID: UUID,
        nombre: String
    ) {
        alumnoSeleccionadoID = alumnoID
        nombreAlumnoSeleccionado = nombre
    }
    private func limpiarSeleccion() {
        alumnoSeleccionadoID = nil
        nombreAlumnoSeleccionado = ""
    }
    @MainActor
    private func matricularAlumno() {
        modificarMatricula(alta: true)
    }
    @MainActor
    private func darDeBajaAlumno() {
        modificarMatricula(alta: false)
    }
    @MainActor
    private func modificarMatricula(alta: Bool) {
        guard puedeOperar, let alumnoID = alumnoSeleccionadoID else {
            detalleError = nil
            mostrarError = true
            limpiarSeleccion()
            return
        }
        let candidatos = alta ? alumnosDisponibles : alumnosMatriculados
        guard candidatos.contains(where: { $0.id == alumnoID }) else {
            detalleError = nil
            mostrarError = true
            limpiarSeleccion()
            return
        }
        limpiarSeleccion()
        detalleError = nil
        if ServicioUsuariosAPI.esVistaPrevia {
            let resultado = alta
                ? datosTareas.matricularAlumno(alumnoID: alumnoID, claseID: claseID, sesion: sesionUsuario)
                : datosTareas.darDeBajaAlumno(alumnoID: alumnoID, claseID: claseID, sesion: sesionUsuario)
            if resultado {
                alActualizar()
            } else {
                mostrarError = true
            }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        operando = true
        Task { @MainActor in
            defer { operando = false }
            do {
                if alta {
                    _ = try await ServicioClasesAPI.matricularAlumno(
                        claseID: claseID, alumnoID: alumnoID, token: token
                    )
                } else {
                    try await ServicioClasesAPI.darDeBajaAlumno(
                        claseID: claseID, alumnoID: alumnoID, token: token
                    )
                }
                guard sesionValida(token: token) else { return }
                // Notificar incluso si la consulta posterior falla:
                // la matrícula ya se ha modificado en el servidor.
                alActualizar()
                await recargarDatos(token: token)
            } catch {
                guard sesionValida(token: token) else { return }
                detalleError = error.localizedDescription
                // Una respuesta perdida o un conflicto pueden significar que
                // los datos locales ya no coinciden con los del servidor.
                await recargarDatos(token: token)
                guard sesionValida(token: token) else { return }
                alActualizar()
                mostrarError = true
            }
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
            GestionMatriculas(claseID: clase.id)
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
            GestionMatriculas(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Sin matrículas") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(
        usuario: Usuario.administradorEjemplo
    )
    return NavigationStack {
        if let clase = datosTareas.clases.first(where: {
            $0.numeroAlumnos == 0
        }) {
            GestionMatriculas(claseID: clase.id)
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
            GestionMatriculas(claseID: clase.id)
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
        GestionMatriculas(claseID: UUID())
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
            GestionMatriculas(claseID: clase.id)
        }
    }
    .environmentObject(datosTareas)
    .environmentObject(sesionUsuario)
}
