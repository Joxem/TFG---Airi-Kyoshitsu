import SwiftUI
import Foundation
struct DetalleUsuario: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @EnvironmentObject private var datosTareas: DatosTareas
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    let usuarioID: UUID
    var alEditar: () -> Void = {}
    @State private var mostrarEditar = false
    @State private var cambiosGuardados = false
    private let tema = TemaApp()
    @State private var usuario: Usuario?
    @State private var cambioPendiente: Bool?
    @State private var cargando = false
    @State private var detalleError = false
    @State private var resumen: ResumenUsuario?
    @State private var resumenError = false

    private enum ResumenUsuario {
        case alumno(EstadisticasAcademicasAPI)
        case profesor(clases: Int, alumnos: Int, tareas: Int)
    }
    @State private var idCarga = UUID()
    private var colorUsuarios: Color {
        colorScheme == .dark
            ? Color(red: 0.55, green: 0.76, blue: 0.79)
            : Color(red: 0.30, green: 0.52, blue: 0.55)
    }
    private var colorAlumnos: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.78, blue: 0.60)
            : Color(red: 0.34, green: 0.48, blue: 0.33)
    }
    private var colorProfesores: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var accesoPermitido: Bool {
        sesionUsuario.puedeGestionarUsuarios &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    @MainActor
    private func cargarUsuario() async {
        guard accesoPermitido else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            usuario = datosTareas.obtenerUsuario(usuarioID: usuarioID, sesion: sesionUsuario)
            cambioPendiente = nil
            resumenError = false
            detalleError = false
            if usuario?.esAlumno == true {
                resumen = .alumno(EstadisticasAcademicasAPI(
                    cursosMatriculados: 1, tareasTotales: 3, tareasCompletadas: 1,
                    tareasPendientes: 1, tareasVencidas: 1, tareasCalificadas: 1,
                    notaMedia: 8))
            } else if usuario?.rol == .profesor {
                resumen = .profesor(clases: 1, alumnos: 3, tareas: 3)
            } else {
                resumen = nil
            }
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCarga = identificador
        usuario = nil
        cambioPendiente = nil
        detalleError = false
        resumen = nil
        resumenError = false
        cargando = true
        defer {
            if idCarga == identificador { cargando = false }
        }
        do {
            let respuesta = try await ServicioUsuariosAPI.consultar(id: usuarioID, token: token)
            let resultado = try ServicioUsuariosAPI.convertir(respuesta)
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            usuario = resultado
            cambioPendiente = respuesta.debeCambiarContrasena
            cargando = false
            if !resultado.esAdministrador {
                do {
                    let datos = try await cargarResumen(resultado, token: token)
                    guard !Task.isCancelled, idCarga == identificador,
                          sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                    resumen = datos
                } catch {
                    guard !Task.isCancelled, idCarga == identificador,
                          sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                    resumenError = true
                }
            }
        } catch ErrorAPI.errorHTTP(let codigo, _) where codigo == 404 {
            // El usuario ya no está disponible.
        } catch {
            guard !Task.isCancelled, idCarga == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            detalleError = true
        }
    }
    @MainActor
    private func cargarResumen(_ usuario: Usuario, token: String) async throws -> ResumenUsuario {
        if usuario.esAlumno {
            let datos = try await ServicioTareasAPI.estadisticasAlumno(alumnoID: usuario.id, token: token)
            return .alumno(datos)
        }
        let clases = try await ServicioClasesAPI.listar(token: token)
        let tareas = try await ServicioTareasAPI.listar(token: token)
        let asignadas = clases.filter { $0.profesorID == usuario.id }
        let ids = Set(asignadas.map(\.id))
        let alumnos = Set(asignadas.flatMap(\.alumnosIDs))
        return .profesor(clases: asignadas.count, alumnos: alumnos.count,
                         tareas: tareas.filter { ids.contains($0.claseID) }.count)
    }
    var body: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo.ignoresSafeArea()
            }
            .navigationTitle("users.details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .toolbar {
                if accesoPermitido, let usuario, !usuario.esAdministrador {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { mostrarEditar = true } label: {
                            Label("users.edit_user", systemImage: "pencil")
                                .labelStyle(.iconOnly)
                        }
                    }
                }
            }
            .sheet(isPresented: $mostrarEditar, onDismiss: {
                if cambiosGuardados {
                    cambiosGuardados = false
                    alEditar()
                    Task { await cargarUsuario() }
                }
            }) {
                NavigationStack {
                    EditarUsuario(usuarioID: usuarioID, alGuardar: { cambiosGuardados = true })
                }
            }
            .task(id: sesionUsuario.tokenAcceso) {
                idCarga = UUID()
                usuario = nil
                cambioPendiente = nil
                detalleError = false
                resumen = nil
                resumenError = false
                cargando = false
                await cargarUsuario()
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    mostrarEditar = false
                    cambiosGuardados = false
                    idCarga = UUID()
                    usuario = nil
                    cambioPendiente = nil
                    detalleError = false
                    resumen = nil
                    resumenError = false
                    cargando = false
                }
            }
    }
    private var contenidoPrincipal: some View {
        Group {
            if !accesoPermitido {
                avisoAccesoDenegado
            } else if cargando {
                ProgressView("Cargando usuario...")
            } else if detalleError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(colorUsuarios)
                    Text("users.detail_load_error")
                        .multilineTextAlignment(.center)
                    Button("Reintentar") {
                        Task { await cargarUsuario() }
                    }
                }
                .padding(20)
            } else if let usuario {
                contenidoUsuario(usuario)
            } else {
                avisoUsuarioNoDisponible
            }
        }
    }
    private func contenidoUsuario(
        _ usuario: Usuario
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabeceraUsuario(usuario)
                informacionPersonal(usuario)
                informacionSegunRol(usuario)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await cargarUsuario() }
        .scrollIndicators(.hidden)
    }
    private func cabeceraUsuario(
        _ usuario: Usuario
    ) -> some View {
        tarjeta {
            VStack(spacing: 12) {
                FotoPerfil(
                    foto: usuario.fotoPerfil,
                    tamaño: 100
                )
                .accessibilityHidden(true)
                Text(verbatim: usuario.nombreCompleto)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: "@\(usuario.nombreUsuario)")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                etiquetaRol(usuario.rol)
                if sesionUsuario.esUsuarioActual(usuario.id) {
                    Label(
                        "users.current_user",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(colorUsuarios)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
    }
    private func etiquetaRol(
        _ rol: RolUsuario
    ) -> some View {
        let color = colorRol(rol)
        return Label(
            tituloRol(rol),
            systemImage: iconoRol(rol)
        )
        .font(.subheadline)
        .fontWeight(.semibold)
        .foregroundStyle(color)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(color.opacity(0.13))
        .clipShape(Capsule())
    }
    private func informacionPersonal(
        _ usuario: Usuario
    ) -> some View {
        tarjeta {
            VStack(alignment: .leading, spacing: 14) {
                encabezado(
                    titulo: "profile.personal_info",
                    icono: "person.crop.circle",
                    color: colorUsuarios
                )
                separador
                filaInformacion(
                    titulo: "profile.first_name",
                    valor: usuario.nombre,
                    icono: "person.fill"
                )
                separador
                filaInformacion(
                    titulo: "profile.last_name",
                    valor: usuario.apellidos,
                    icono: "person.fill"
                )
                separador
                filaInformacion(
                    titulo: usuario.esAlumno ? "account.student_number" : "profile.username",
                    valor: usuario.nombreUsuario,
                    icono: "at"
                )
                separador
                filaInformacion(
                    titulo: "profile.email",
                    valor: usuario.correo,
                    icono: "envelope.fill"
                )
                if let cambioPendiente {
                    separador
                    filaInformacion(
                        titulo: "Estado de la contraseña",
                        valor: Text(cambioPendiente ? LocalizedStringKey("users.password_change_pending") : LocalizedStringKey("users.password_change_not_pending")),
                        icono: "lock.shield"
                    )
                }
                if !usuario.nivelJapones.isEmpty {
                    separador
                    filaInformacion(
                        titulo: "profile.japanese_level",
                        valor: usuario.nivelJapones,
                        icono: "text.book.closed"
                    )
                }
            }
        }
    }
    private func filaInformacion(
        titulo: LocalizedStringKey,
        valor: String,
        icono: String
    ) -> some View {
        filaInformacion(titulo: titulo, valor: Text(verbatim: valor.isEmpty ? "—" : valor), icono: icono)
    }
    private func filaInformacion(
        titulo: LocalizedStringKey,
        valor: Text,
        icono: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(colorUsuarios.opacity(0.12))
                    .frame(width: 42, height: 42)
                Image(systemName: icono)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colorUsuarios)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                valor
                    .font(.body)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    @ViewBuilder
    private func informacionSegunRol(_ usuario: Usuario) -> some View {
        if usuario.esAdministrador {
            informacionAdministrador
        } else {
            tarjeta {
                VStack(alignment: .leading, spacing: 10) {
                    encabezado(
                        titulo: usuario.esAlumno ? "users.academic_summary" : "users.teaching_summary",
                        icono: usuario.esAlumno ? "graduationcap.fill" : "person.crop.rectangle.fill",
                        color: colorRol(usuario.rol)
                    )
                    if resumenError {
                        Text("users.summary_load_error")
                            .font(.subheadline)
                            .foregroundStyle(tema.textoSecundario)
                        Button("Reintentar") {
                            Task { await cargarUsuario() }
                        }
                    } else if let resumen {
                        separador
                        switch resumen {
                        case .alumno(let datos):
                            filaResumen("users.enrolled_classes", valor: datos.cursosMatriculados)
                            filaResumen("users.summary_total_tasks", valor: datos.tareasTotales)
                            filaResumen("users.summary_completed_tasks", valor: datos.tareasCompletadas)
                            filaResumen("users.summary_pending_tasks", valor: datos.tareasPendientes)
                            filaResumen("users.summary_overdue_tasks", valor: datos.tareasVencidas)
                            filaResumen("users.summary_graded_tasks", valor: datos.tareasCalificadas)
                            HStack(alignment: .firstTextBaseline) {
                                Text("stats.average_grade")
                                    .foregroundStyle(tema.textoSecundario)
                                Spacer()
                                if let nota = datos.notaMedia {
                                    Text(verbatim: nota.formatted(.number.precision(.fractionLength(0...2)).locale(locale)) + " / 10")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(tema.texto)
                                } else {
                                    Text("—")
                                        .foregroundStyle(tema.textoSecundario)
                                }
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        case .profesor(let clases, let alumnos, let tareas):
                            filaResumen("users.assigned_classes", valor: clases)
                            filaResumen("users.summary_unique_students", valor: alumnos)
                            filaResumen("users.summary_class_tasks", valor: tareas)
                        }
                    } else {
                        ProgressView("users.summary_loading")
                            .font(.subheadline)
                    }
                }
            }
        }
    }
    private func filaResumen(_ titulo: LocalizedStringKey, valor: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(titulo)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text(verbatim: valor.formatted(.number.locale(locale)))
                .fontWeight(.semibold)
                .foregroundStyle(tema.texto)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
    private var informacionAdministrador: some View {
        tarjeta {
            VStack(alignment: .leading, spacing: 14) {
                encabezado(
                    titulo: "users.permissions",
                    icono: "lock.shield.fill",
                    color: colorUsuarios
                )
                separador
                permiso(
                    titulo: "main.manage_users",
                    icono: "person.2.fill"
                )
                permiso(
                    titulo: "main.manage_classes",
                    icono: "books.vertical.fill"
                )
                permiso(
                    titulo: "classes.manage_enrollments",
                    icono: "person.badge.plus"
                )
            }
        }
    }
    private func permiso(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(colorUsuarios)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.texto)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(colorAlumnos)
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
    }
    private func encabezado(
        titulo: LocalizedStringKey,
        icono: String,
        color: Color
    ) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icono)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityAddTraits(.isHeader)
    }
    private func tarjeta<Contenido: View>(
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
                radius: 5,
                x: 0,
                y: 2
            )
    }
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
    private func tituloRol(
        _ rol: RolUsuario
    ) -> LocalizedStringKey {
        switch rol {
        case .alumno:
            return "users.student"
        case .profesor:
            return "users.teacher"
        case .administrador:
            return "users.administrator"
        }
    }
    private func iconoRol(
        _ rol: RolUsuario
    ) -> String {
        switch rol {
        case .alumno:
            return "graduationcap.fill"
        case .profesor:
            return "person.crop.rectangle.fill"
        case .administrador:
            return "person.badge.key.fill"
        }
    }
    private func colorRol(
        _ rol: RolUsuario
    ) -> Color {
        switch rol {
        case .alumno:
            return colorAlumnos
        case .profesor:
            return colorProfesores
        case .administrador:
            return colorUsuarios
        }
    }
    private var avisoAccesoDenegado: some View {
        ContentUnavailableView(
            "users.access_denied",
            systemImage: "lock.shield",
            description: Text("users.access_denied_description")
        )
        .foregroundStyle(tema.textoSecundario)
    }
    private var avisoUsuarioNoDisponible: some View {
        ContentUnavailableView(
            "users.not_available",
            systemImage: "person.crop.circle.badge.questionmark",
            description: Text("users.not_available_description")
        )
        .foregroundStyle(tema.textoSecundario)
    }
}
private func previewDetalleUsuario(
    usuarioID: UUID,
    administrador: Bool = true
) -> some View {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(
        usuario: administrador
            ? .administradorEjemplo
            : .ejemplo
    )
    return NavigationStack {
        DetalleUsuario(usuarioID: usuarioID)
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
}
#Preview("Alumno") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .preferredColorScheme(.light)
}
#Preview("Profesor") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.profesorEjemploID
    )
}
#Preview("Administrador") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.administradorEjemploID
    )
}
#Preview("Modo oscuro") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.alumnoEjemploID
    )
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Usuario no disponible") {
    previewDetalleUsuario(
        usuarioID: UUID()
    )
}
#Preview("Acceso denegado") {
    previewDetalleUsuario(
        usuarioID: DatosTareas.alumnoEjemploID,
        administrador: false
    )
}
