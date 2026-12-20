import SwiftUI
struct Perfil: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var datosJuegos: DatosJuegos
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Binding var ruta: [Ruta]
    @State private var mostrarConfirmacionCerrarSesion = false
    @State private var estadisticasServidor: EstadisticasAcademicasAPI?
    @State private var tokenEstadisticas: String?
    @State private var idCargaEstadisticas = UUID()
    @State private var errorEstadisticas = false
    private var estadisticasReales: EstadisticasAcademicasAPI? {
        guard sesionUsuario.accesoCompleto, sesionUsuario.esAlumno,
              tokenEstadisticas == sesionUsuario.tokenAcceso else { return nil }
        return estadisticasServidor
    }
    @MainActor
    private func cargarEstadisticas() async {
        let identificador = UUID()
        idCargaEstadisticas = identificador
        estadisticasServidor = nil
        tokenEstadisticas = nil
        errorEstadisticas = false
        guard !ServicioUsuariosAPI.esVistaPrevia, sesionUsuario.esAlumno,
              sesionUsuario.accesoCompleto, let token = sesionUsuario.tokenAcceso else { return }
        do {
            let datos = try await ServicioTareasAPI.estadisticasAlumno(token: token)
            guard !Task.isCancelled, idCargaEstadisticas == identificador,
                  sesionUsuario.tokenAcceso == token, sesionUsuario.esAlumno,
                  sesionUsuario.accesoCompleto else { return }
            estadisticasServidor = datos
            tokenEstadisticas = token
        } catch {
            guard !Task.isCancelled, idCargaEstadisticas == identificador,
                  sesionUsuario.tokenAcceso == token, sesionUsuario.esAlumno,
                  sesionUsuario.accesoCompleto else { return }
            errorEstadisticas = true
        }
    }
    @State private var estadisticasJuegoServidor: RespuestaEstadisticasJuegosAPI?
    @State private var rachaServidor: Int?
    @State private var tokenJuegos: String?
    @State private var idCargaJuegos = UUID()
    @State private var errorJuegos = false

    private var datosJuegoVigentes: Bool {
        sesionUsuario.esAlumno && sesionUsuario.accesoCompleto &&
        tokenJuegos != nil && tokenJuegos == sesionUsuario.tokenAcceso
    }

    private var estadisticasJuegoReales: RespuestaEstadisticasJuegosAPI? {
        datosJuegoVigentes ? estadisticasJuegoServidor : nil
    }

    private var rachaReal: Int? {
        datosJuegoVigentes ? rachaServidor : nil
    }

    @MainActor
    private func cargarEstadisticasJuego() async {
        let identificador = UUID()
        idCargaJuegos = identificador
        estadisticasJuegoServidor = nil
        rachaServidor = nil
        tokenJuegos = nil
        errorJuegos = false
        guard !ServicioUsuariosAPI.esVistaPrevia, sesionUsuario.esAlumno,
              sesionUsuario.accesoCompleto, let token = sesionUsuario.tokenAcceso,
              let alumnoID = sesionUsuario.usuarioID else { return }

        func cargaVigente() -> Bool {
            !Task.isCancelled && idCargaJuegos == identificador &&
            sesionUsuario.tokenAcceso == token && sesionUsuario.usuarioID == alumnoID &&
            sesionUsuario.esAlumno && sesionUsuario.accesoCompleto
        }

        do {
            let datos = try await ServicioJuegosAPI.consultarEstadisticas(token: token)
            guard cargaVigente() else { return }
            estadisticasJuegoServidor = datos
            tokenJuegos = token
        } catch {
            guard cargaVigente() else { return }
            errorJuegos = true
        }

        // Un fallo al consultar la racha no invalida los puntos ya recibidos.
        do {
            let dias = try await ServicioJuegosAPI.consultarRacha(alumnoID: alumnoID, token: token)
            guard cargaVigente() else { return }
            rachaServidor = dias
            tokenJuegos = token
        } catch {
            guard cargaVigente() else { return }
            errorJuegos = true
        }
    }

    // Solo se conservan los datos del alumno autenticado.
    private struct EntradaClasificacionPerfil: Decodable {
        let alumnoID: UUID
        let posicion: Int?
        let puntuacionCombinada: Double?
        let provisional: Bool
    }

    private struct RespuestaClasificacionPerfil: Decodable {
        let claseID: UUID?
        let entradas: [EntradaClasificacionPerfil]
    }

    private struct ClasificacionClasePerfil: Identifiable {
        let clase: Clase
        let entrada: EntradaClasificacionPerfil?
        var id: UUID { clase.id }
    }

    @State private var clasificacionesServidor: [ClasificacionClasePerfil] = []
    @State private var tokenClasificaciones: String?
    @State private var idCargaClasificaciones = UUID()
    @State private var errorClasificaciones = false
    @State private var clasificacionesCargadas = false

    private var clasificacionesVigentes: Bool {
        sesionUsuario.esAlumno && sesionUsuario.accesoCompleto &&
        tokenClasificaciones != nil && tokenClasificaciones == sesionUsuario.tokenAcceso
    }

    @MainActor
    private func cargarClasificaciones() async {
        let identificador = UUID()
        idCargaClasificaciones = identificador
        clasificacionesServidor = []
        tokenClasificaciones = nil
        errorClasificaciones = false
        clasificacionesCargadas = false
        guard !ServicioUsuariosAPI.esVistaPrevia, sesionUsuario.esAlumno,
              sesionUsuario.accesoCompleto, let token = sesionUsuario.tokenAcceso,
              let alumnoID = sesionUsuario.usuarioID else { return }

        func cargaVigente() -> Bool {
            !Task.isCancelled && idCargaClasificaciones == identificador &&
            sesionUsuario.tokenAcceso == token && sesionUsuario.usuarioID == alumnoID &&
            sesionUsuario.esAlumno && sesionUsuario.accesoCompleto
        }

        do {
            let clases = try await ServicioClasesAPI.listar(token: token)
            guard cargaVigente() else { return }
            var resultados: [ClasificacionClasePerfil] = []
            var huboError = false
            // Una clase sin resultados evaluables tiene una entrada sin posición.
            // Una consulta fallida se distingue de ese estado y puede reintentarse.
            for clase in clases {
                guard cargaVigente() else { return }
                do {
                    let respuesta: RespuestaClasificacionPerfil = try await ClienteAPI.compartido.obtener(
                        "/ranking/combinado",
                        parametros: [URLQueryItem(name: "clase_id", value: clase.id.uuidString.lowercased())],
                        token: token
                    )
                    guard cargaVigente() else { return }
                    guard respuesta.claseID == clase.id,
                          let entrada = respuesta.entradas.first(where: { $0.alumnoID == alumnoID }) else {
                        throw ErrorAPI.respuestaInvalida
                    }
                    resultados.append(ClasificacionClasePerfil(clase: clase, entrada: entrada))
                } catch {
                    guard cargaVigente() else { return }
                    huboError = true
                    resultados.append(ClasificacionClasePerfil(clase: clase, entrada: nil))
                }
            }
            guard cargaVigente() else { return }
            clasificacionesServidor = resultados
            tokenClasificaciones = token
            errorClasificaciones = huboError
            clasificacionesCargadas = true
        } catch {
            guard cargaVigente() else { return }
            errorClasificaciones = true
            tokenClasificaciones = token
        }
    }

    @MainActor
    private func actualizarEstadisticasPerfil() async {
        await cargarEstadisticas()
        await cargarEstadisticasJuego()
        await cargarClasificaciones()
    }

    private let tema = TemaApp()
    var body: some View {
        Group {
            if let usuario = sesionUsuario.usuarioActual,
               !sesionUsuario.debeCambiarContrasena {
                ScrollView {
                    VStack(spacing: 20) {
                        informacionPersonal(usuario)
                        datosPersonales(usuario)
                        if usuario.esAlumno {
                            informacionAcademica(usuario)
                            clasificacionPorClases(usuario)
                            estadisticasAlumno(usuario)
                        }
                        seguridad
                        configuracion
                        botonCerrarSesion
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await actualizarEstadisticasPerfil()
                }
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
            tema.degradadoFondo.ignoresSafeArea()
        }
        .navigationTitle("profile.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: sesionUsuario.tokenAcceso) { await cargarEstadisticas() }
        .task(id: sesionUsuario.tokenAcceso) { await cargarEstadisticasJuego() }
        .task(id: sesionUsuario.tokenAcceso) { await cargarClasificaciones() }
        .onChange(of: scenePhase) { _, fase in
            if fase == .active {
                Task { await actualizarEstadisticasPerfil() }
            }
        }
        .alert(
            "account.confirm_logout_title",
            isPresented: $mostrarConfirmacionCerrarSesion
        ) {
            Button("account.logout", role: .destructive) {
                cerrarSesion()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("account.confirm_logout_message")
        }
    }
    private func informacionPersonal(
        _ usuario: Usuario
    ) -> some View {
        tarjetaPerfil {
            VStack(spacing: 12) {
                FotoPerfil(
                    foto: usuario.fotoPerfil,
                    tamaño: 110
                )
                .padding(5)
                .background(tema.principal.opacity(0.10))
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(tema.borde, lineWidth: 1)
                }
                Text(usuario.nombreCompleto)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(tema.texto)
                    .multilineTextAlignment(.center)
                Text(verbatim: "@\(usuario.nombreUsuario)")
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
                Label(
                    tituloRol(usuario.rol),
                    systemImage: iconoRol(usuario.rol)
                )
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(tema.principal.opacity(0.10))
                .clipShape(Capsule())
                estadoFotografia
                NavigationLink {
                    CambiarFotoPerfil(
                        usuario: vinculoUsuario(usuario)
                    )
                } label: {
                    Label(
                        "profile.change_photo",
                        systemImage: "camera.fill"
                    )
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .padding(.horizontal, 12)
                    .background(tema.principal)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(
                    sesionUsuario.estadoFotoPerfil != .listo ||
                    sesionUsuario.guardandoFotoPerfil ||
                    !(sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
                )
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder
    private var estadoFotografia: some View {
        switch sesionUsuario.estadoFotoPerfil {
        case .pendiente, .cargando:
            if sesionUsuario.accesoCompleto {
                ProgressView("Cargando fotografía...")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
            }
        case .listo:
            EmptyView()
        case .error(let detalle):
            VStack(spacing: 8) {
                Text("No se pudo cargar la fotografía de perfil.")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Text(verbatim: detalle)
                    .font(.caption2)
                    .foregroundStyle(tema.textoSecundario)
                    .multilineTextAlignment(.center)
                Button("Reintentar") {
                    Task { await sesionUsuario.cargarFotoPerfil() }
                }
                .buttonStyle(.bordered)
            }
        }
    }
    private func datosPersonales(
        _ usuario: Usuario
    ) -> some View {
        tarjetaPerfil {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "profile.personal_info",
                    icono: "person.crop.circle"
                )
                separador
                    .padding(.vertical, 5)
                filaDatoPersonal(
                    icono: "envelope.fill",
                    titulo: "profile.email",
                    valor: usuario.correo
                )
                separador
                filaDatoPersonal(
                    icono: usuario.esAlumno ? "number" : "at",
                    titulo: usuario.esAlumno
                        ? "account.student_number"
                        : "profile.username",
                    valor: usuario.nombreUsuario
                )
            }
        }
    }
    private func filaDatoPersonal(
        icono: String,
        titulo: LocalizedStringKey,
        valor: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            iconoCircular(icono, tamaño: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Text(verbatim: valor)
                    .font(.subheadline)
                    .foregroundStyle(tema.texto)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    private func informacionAcademica(
        _ usuario: Usuario
    ) -> some View {
        tarjetaPerfil {
            VStack(alignment: .leading, spacing: 6) {
                encabezadoSeccion(
                    titulo: "profile.academic_info",
                    icono: "graduationcap.fill"
                )
                separador
                    .padding(.vertical, 5)
                fila(
                    icono: "character.book.closed",
                    titulo: "profile.japanese_level",
                    valor: usuario.nivelJapones.isEmpty
                        ? "—"
                        : usuario.nivelJapones
                )
                separador
                fila(
                    icono: "books.vertical.fill",
                    titulo: "profile.courses",
                    valor: ServicioUsuariosAPI.esVistaPrevia
                        ? datosTareas.clasesDelAlumno(
                            alumnoID: usuario.id
                        ).count.formatted()
                        : estadisticasReales?.cursosMatriculados.formatted() ?? "—"
                )
                separador
                fila(
                    icono: "checkmark.circle.fill",
                    titulo: "profile.completed_tasks",
                    valor: ServicioUsuariosAPI.esVistaPrevia
                        ? tareasCompletadas(alumnoID: usuario.id).formatted()
                        : estadisticasReales?.tareasCompletadas.formatted() ?? "—"
                )
                if !ServicioUsuariosAPI.esVistaPrevia {
                    filasEstadisticasAcademicas
                }
                separador
                fila(
                    icono: "star.fill",
                    titulo: "profile.points",
                    valor: ServicioUsuariosAPI.esVistaPrevia
                        ? datosJuegos.puntosDelAlumno(
                            alumnoID: usuario.id
                        ).formatted()
                        : estadisticasJuegoReales?.puntosAcumulados.formatted() ?? "—"
                )
            }
        }
    }
    private var filasEstadisticasAcademicas: some View {
        let datos = estadisticasReales
        return Group {
            separador
            fila(icono: "doc.text.fill", titulo: "classes.assigned_tasks",
                 valor: datos?.tareasTotales.formatted() ?? "—")
            separador
            fila(icono: "clock.fill", titulo: "tasks.pending",
                 valor: datos?.tareasPendientes.formatted() ?? "—")
            separador
            fila(icono: "exclamationmark.circle.fill", titulo: "tasks.expired",
                 valor: datos?.tareasVencidas.formatted() ?? "—")
            separador
            fila(icono: "checkmark.seal.fill", titulo: "tasks.graded",
                 valor: datos?.tareasCalificadas.formatted() ?? "—")
            separador
            fila(icono: "chart.bar.fill", titulo: "stats.average_grade",
                 valor: datos?.notaMedia.map { $0.formatted(.number.precision(.fractionLength(0...2))) + " / 10" } ?? "—")
            if let datos, datos.tareasTotales > 0 {
                separador
                progresoTareasPerfil(datos)
            }
            if errorEstadisticas {
                Text("stats.unavailable")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Button("common.retry") { Task { await cargarEstadisticas() } }
                    .buttonStyle(.bordered)
            }
        }
    }
    private func progresoTareasPerfil(_ datos: EstadisticasAcademicasAPI) -> some View {
        let progreso = min(1.0, max(0.0, Double(datos.tareasCompletadas) / Double(max(1, datos.tareasTotales))))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("classes.task_progress")
                    .font(.subheadline)
                    .foregroundStyle(tema.texto)
                Spacer(minLength: 8)
                Text(verbatim: progreso.formatted(.percent.precision(.fractionLength(0...1))))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tema.texto)
            }
            ProgressView(value: progreso)
                .tint(tema.principal)
                .accessibilityLabel(Text("classes.task_progress"))
            Text("classes.completed_tasks_progress \(datos.tareasCompletadas) \(datos.tareasTotales)")
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
        }
    }
    private func clasificacionPorClases(
        _ usuario: Usuario
    ) -> some View {
        let clases = ServicioUsuariosAPI.esVistaPrevia
            ? datosTareas.clasesParaRanking(sesion: sesionUsuario)
            : []
        return tarjetaPerfil {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "profile.class_rankings",
                    icono: "trophy.fill"
                )
                separador
                    .padding(.vertical, 5)
                if !ServicioUsuariosAPI.esVistaPrevia {
                    clasificacionesReales
                } else if clases.isEmpty {
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(tema.destacado)
                                .frame(width: 64, height: 64)
                            Image(systemName: "trophy")
                                .font(.system(size: 28))
                                .foregroundStyle(tema.textoSecundario)
                        }
                        .accessibilityHidden(true)
                        Text("ranking.no_classes")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(tema.texto)
                        Text("ranking.no_classes_description")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                } else {
                    ForEach(clases) { clase in
                        filaClasificacion(
                            clase: clase,
                            alumnoID: usuario.id
                        )
                        if clase.id != clases.last?.id {
                            separador
                        }
                    }
                }
            }
        }
    }
    private var clasificacionesReales: some View {
        Group {
            if clasificacionesVigentes && clasificacionesCargadas {
                if clasificacionesServidor.isEmpty {
                    VStack(spacing: 8) {
                        Text("ranking.no_classes")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(tema.texto)
                        Text("ranking.no_classes_description")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else {
                    ForEach(clasificacionesServidor) { resultado in
                        filaClasificacionReal(resultado)
                        if resultado.id != clasificacionesServidor.last?.id {
                            separador
                        }
                    }
                }
            } else if sesionUsuario.accesoCompleto && (!clasificacionesVigentes || !errorClasificaciones) {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            if clasificacionesVigentes && errorClasificaciones {
                Text("stats.unavailable")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                Button("common.retry") {
                    Task { await cargarClasificaciones() }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func filaClasificacionReal(_ resultado: ClasificacionClasePerfil) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return distribucion {
            HStack(spacing: 12) {
                iconoCircular("trophy.fill")
                VStack(alignment: .leading, spacing: 5) {
                    Text(resultado.clase.nombre)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tema.texto)
                    Text(resultado.clase.profesor)
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                    if let entrada = resultado.entrada {
                        if entrada.posicion == nil {
                            Text("ranking.no_position")
                                .font(.caption)
                                .foregroundStyle(tema.textoSecundario)
                        } else {
                            Text(entrada.provisional ? LocalizedStringKey("ranking.provisional") : LocalizedStringKey("ranking.complete"))
                                .font(.caption)
                                .foregroundStyle(tema.textoSecundario)
                        }
                    } else {
                        Text("profile.ranking_unavailable")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                Text(verbatim: resultado.entrada?.posicion.map { "#\($0)" } ?? "—")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                if let puntos = resultado.entrada?.puntuacionCombinada {
                    Text(verbatim: puntos.formatted(.number.precision(.fractionLength(0...2))) + " / 100")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(tema.texto)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(tema.destacado)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func filaClasificacion(
        clase: Clase,
        alumnoID: UUID
    ) -> some View {
        HStack(spacing: 12) {
            iconoCircular("trophy.fill")
            VStack(alignment: .leading, spacing: 5) {
                Text(clase.nombre)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                Text(clase.profesor)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
            }
            Spacer(minLength: 8)
            Text(
                posicionRanking(
                    alumnoID: alumnoID,
                    claseID: clase.id
                )
            )
            .font(.title3)
            .fontWeight(.bold)
            .monospacedDigit()
            .foregroundStyle(tema.texto)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(tema.destacado)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
    private func estadisticasAlumno(
        _ usuario: Usuario
    ) -> some View {
        tarjetaPerfil {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "profile.statistics",
                    icono: "chart.bar.fill"
                )
                separador
                    .padding(.vertical, 5)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                distribucion {
                    estadistica(
                        icono: "flame.fill",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? diasConsecutivos(alumnoID: usuario.id).formatted()
                            : rachaReal?.formatted() ?? "—",
                        titulo: "profile.streak",
                        color: .orange
                    )
                    estadistica(
                        icono: "gamecontroller.fill",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? datosJuegos.numeroPartidas(
                                alumnoID: usuario.id
                            ).formatted()
                            : estadisticasJuegoReales?.numeroPartidas.formatted() ?? "—",
                        titulo: "games.played_games",
                        color: tema.principal
                    )
                }
                filasEstadisticasJuego(usuario)
                if !ServicioUsuariosAPI.esVistaPrevia && errorJuegos {
                    Text("games.stats_error")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                    Button("games.retry") {
                        Task { await cargarEstadisticasJuego() }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
    private func resumenJuegoPerfil(_ usuario: Usuario) -> (mejor: Int?, media: Double?, precision: Double?) {
        if ServicioUsuariosAPI.esVistaPrevia {
            let partidas = datosJuegos.partidasDelAlumno(alumnoID: usuario.id)
            guard !partidas.isEmpty else { return (nil, nil, nil) }
            let aciertos = partidas.reduce(0) { $0 + $1.aciertos }
            let errores = partidas.reduce(0) { $0 + $1.errores }
            return (
                partidas.map(\.puntos).max(),
                Double(partidas.reduce(0) { $0 + $1.puntos }) / Double(partidas.count),
                aciertos + errores > 0 ? Double(aciertos) / Double(aciertos + errores) : nil
            )
        }
        guard let datos = estadisticasJuegoReales, datos.numeroPartidas > 0 else {
            return (nil, nil, nil)
        }
        return (datos.mejorPuntuacion, datos.puntuacionMedia,
                datos.aciertosTotales + datos.erroresTotales > 0 ? datos.porcentajeAciertos / 100 : nil)
    }

    private func filasEstadisticasJuego(_ usuario: Usuario) -> some View {
        let datos = resumenJuegoPerfil(usuario)
        return VStack(alignment: .leading, spacing: 8) {
            separador
            fila(icono: "trophy.fill", titulo: "games.best_score",
                 valor: datos.mejor.map { $0.formatted() + " / 100" } ?? "—")
            separador
            fila(icono: "chart.bar.fill", titulo: "games.average_score",
                 valor: datos.media.map { $0.formatted(.number.precision(.fractionLength(0...2))) + " / 100" } ?? "—")
            separador
            fila(icono: "target", titulo: "games.accuracy",
                 valor: datos.precision.map { $0.formatted(.percent.precision(.fractionLength(0...2))) } ?? "—")
        }
    }

    private var seguridad: some View {
        tarjetaPerfil {
            VStack(alignment: .leading, spacing: 10) {
                encabezadoSeccion(
                    titulo: "account.security",
                    icono: "lock.shield"
                )
                separador
                    .padding(.vertical, 5)
                NavigationLink {
                    CambiarContrasena(ruta: $ruta)
                } label: {
                    HStack(spacing: 12) {
                        iconoCircular("lock.rotation")
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Cambiar contraseña")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(tema.texto)
                            Text("Actualiza tu contraseña de acceso.")
                                .font(.caption)
                                .foregroundStyle(tema.textoSecundario)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tema.textoSecundario)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!sesionUsuario.accesoCompleto)
            }
        }
    }
    private var configuracion: some View {
        tarjetaPerfil {
            VStack(alignment: .leading, spacing: 6) {
                encabezadoSeccion(
                    titulo: "settings.title",
                    icono: "gearshape.fill"
                )
                separador
                    .padding(.vertical, 5)
                SelectorIdioma()
            }
        }
    }
    private var botonCerrarSesion: some View {
        Button(role: .destructive) {
            mostrarConfirmacionCerrarSesion = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 19, weight: .medium))
                    .accessibilityHidden(true)
                Text("account.logout")
                    .font(.headline)
            }
            .foregroundStyle(tema.texto)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(tema.principal, lineWidth: 1)
            }
            .shadow(
                color: tema.sombra,
                radius: 6,
                x: 0,
                y: 3
            )
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
    private func cerrarSesion() {
        sesionUsuario.cerrarSesion()
        ruta.removeAll()
    }
    private func tituloRol(
        _ rol: RolUsuario
    ) -> LocalizedStringKey {
        switch rol {
        case .alumno:
            return "common.student"
        case .profesor:
            return "common.teacher"
        case .administrador:
            return "common.administrator"
        }
    }
    private func iconoRol(
        _ rol: RolUsuario
    ) -> String {
        switch rol {
        case .alumno:
            return "graduationcap.fill"
        case .profesor:
            return "person.crop.rectangle"
        case .administrador:
            return "person.badge.key.fill"
        }
    }
    private func tareasCompletadas(
        alumnoID: UUID
    ) -> Int {
        let clases = datosTareas.clasesDelAlumno(
            alumnoID: alumnoID
        )
        let clasesIDs = Set(clases.map(\.id))
        let tareasIDs = Set(
            datosTareas.tareas
                .filter { clasesIDs.contains($0.claseID) }
                .map(\.id)
        )
        return Set(
            datosTareas.entregas
                .filter {
                    $0.alumnoID == alumnoID &&
                    tareasIDs.contains($0.tareaID)
                }
                .map(\.tareaID)
        ).count
    }
    private func posicionRanking(
        alumnoID: UUID,
        claseID: UUID
    ) -> String {
        let clasificacion = datosJuegos.obtenerRanking(
            alumnos: datosTareas.alumnosParaRanking(
                claseID: claseID,
                sesion: sesionUsuario
            )
        )
        guard let entrada = clasificacion.first(where: {
            $0.alumnoID == alumnoID
        }) else {
            return "—"
        }
        return "#\(entrada.posicion)"
    }
    private func diasConsecutivos(
        alumnoID: UUID
    ) -> Int {
        let calendario = Calendar.current
        let partidas = datosJuegos.partidasDelAlumno(
            alumnoID: alumnoID
        )
        let diasJugados = Set(
            partidas.map {
                calendario.startOfDay(for: $0.fecha)
            }
        )
        var fecha = calendario.startOfDay(for: Date())
        if !diasJugados.contains(fecha) {
            guard let ayer = calendario.date(
                byAdding: .day,
                value: -1,
                to: fecha
            ) else {
                return 0
            }
            fecha = ayer
        }
        var dias = 0
        while diasJugados.contains(fecha) {
            dias += 1
            guard let diaAnterior = calendario.date(
                byAdding: .day,
                value: -1,
                to: fecha
            ) else {
                break
            }
            fecha = diaAnterior
        }
        return dias
    }
    private func vinculoUsuario(
        _ usuario: Usuario
    ) -> Binding<Usuario> {
        Binding(
            get: {
                if let actual = sesionUsuario.usuarioActual,
                   actual.id == usuario.id {
                    return actual
                }
                return usuario
            },
            set: { actualizado in
                guard var actual = sesionUsuario.usuarioActual,
                      actual.id == usuario.id,
                      actualizado.id == actual.id,
                      actualizado.rol == actual.rol,
                      !sesionUsuario.debeCambiarContrasena else {
                    return
                }
                actual.fotoPerfil = actualizado.fotoPerfil
                sesionUsuario.actualizarUsuario(actual)
            }
        )
    }
    private func tarjetaPerfil<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(tema.borde, lineWidth: 1)
            }
            .shadow(
                color: tema.sombra,
                radius: 8,
                x: 0,
                y: 4
            )
    }
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tema.principal)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }
    private func iconoCircular(
        _ icono: String,
        tamaño: CGFloat = 40
    ) -> some View {
        ZStack {
            Circle()
                .fill(tema.principal.opacity(0.10))
                .frame(width: tamaño, height: tamaño)
            Image(systemName: icono)
                .font(.system(
                    size: tamaño == 32 ? 15 : 17,
                    weight: .medium
                ))
                .foregroundStyle(tema.principal)
        }
        .accessibilityHidden(true)
    }
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
    private func fila(
        icono: String,
        titulo: LocalizedStringKey,
        valor: String
    ) -> some View {
        HStack(spacing: 10) {
            iconoCircular(icono, tamaño: 32)
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(verbatim: valor)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(tema.texto)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
    private func estadistica(
        icono: String,
        valor: String,
        titulo: LocalizedStringKey,
        color: Color
    ) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.12))
                    .frame(width: 54, height: 54)
                Image(systemName: icono)
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(verbatim: valor)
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
        .padding(.horizontal, 10)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
private func previewPerfil(
    usuario: Usuario?
) -> some View {
    let sesion = SesionUsuario()
    if let usuario {
        sesion.iniciarSesion(usuario: usuario)
    }
    return NavigationStack {
        Perfil(ruta: .constant([]))
    }
    .environmentObject(sesion)
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
}
#Preview("Alumno") {
    previewPerfil(usuario: .ejemplo)
        .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    previewPerfil(usuario: .ejemplo)
        .preferredColorScheme(.dark)
}
#Preview("Alumno con partidas") {
    let sesion = SesionUsuario()
    let datosTareas = DatosTareas()
    let datosJuegos = DatosJuegos()
    sesion.iniciarSesion(usuario: .ejemplo)
    if var partida = datosJuegos.iniciarPartida(
        modalidad: .mixto,
        sesion: sesion
    ) {
        for _ in 0..<partida.totalPreguntas {
            if let pregunta = partida.preguntaActual {
                partida.responder(
                    preguntaID: pregunta.id,
                    respuesta: pregunta.respuestaCorrecta
                )
            }
        }
        datosJuegos.registrarPartida(
            partida,
            sesion: sesion
        )
    }
    return NavigationStack {
        Perfil(ruta: .constant([]))
    }
    .environmentObject(sesion)
    .environmentObject(datosTareas)
    .environmentObject(datosJuegos)
}
#Preview("Profesor") {
    previewPerfil(usuario: .profesorEjemplo)
}
#Preview("Administrador") {
    previewPerfil(usuario: .administradorEjemplo)
}
#Preview("Accesibilidad") {
    previewPerfil(usuario: .ejemplo)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Sin sesión") {
    previewPerfil(usuario: nil)
}
