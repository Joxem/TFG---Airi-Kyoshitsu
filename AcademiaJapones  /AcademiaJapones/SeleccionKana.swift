import SwiftUI

struct SeleccionKana: View {
    @EnvironmentObject private var datosJuegos: DatosJuegos
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    private let tema = TemaApp()
    @State private var modalidadSeleccionada: ModalidadKana = .hiragana
    @State private var partidaSeleccionada: PartidaKana?
    @State private var mostrarErrorPartida = false
    @State private var iniciando = false
    @State private var estadisticasServidor: RespuestaEstadisticasJuegosAPI?
    @State private var errorEstadisticas = false
    @State private var tokenEstadisticas: String?
    @State private var idCargaEstadisticas = UUID()
    private var estadisticasReales: RespuestaEstadisticasJuegosAPI? {
        guard accesoPermitido, tokenEstadisticas != nil,
              tokenEstadisticas == sesionUsuario.tokenAcceso else { return nil }
        return estadisticasServidor
    }
    @State private var detalleError = ""
    @State private var partidaPendiente: PartidaKana?
    @State private var mostrarReanudar = false
    private var colorJuegos: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var colorSeleccion: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.55, blue: 0.59)
            : tema.principal
    }
    private var alumnoID: UUID? {
        guard sesionUsuario.esAlumno else {
            return nil
        }
        return sesionUsuario.usuarioID
    }
    private var accesoPermitido: Bool {
        alumnoID != nil && (ServicioUsuariosAPI.esVistaPrevia || sesionUsuario.accesoCompleto)
    }
    private var vistaBase: some View {
        Group {
            if let alumnoID, accesoPermitido {
                contenidoPrincipal(alumnoID: alumnoID)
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
        .navigationTitle("Kana Quiz")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
    }
    var body: some View {
        vistaBase
        .fullScreenCover(item: $partidaSeleccionada, onDismiss: {
            Task { await cargarEstadisticas() }
        }) { partida in
            NavigationStack {
                JuegoKana(partida: partida)
            }
            .environmentObject(datosJuegos)
            .environmentObject(sesionUsuario)
        }
        .task(id: sesionUsuario.tokenAcceso) {
            await cargarEstadisticas()
        }
        .onChange(of: scenePhase) { _, fase in
            if fase == .active && partidaSeleccionada == nil {
                Task { await cargarEstadisticas() }
            }
        }
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
            partidaSeleccionada = nil
            partidaPendiente = nil
            mostrarReanudar = false
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            partidaSeleccionada = nil
            mostrarErrorPartida = false
            modalidadSeleccionada = .hiragana
        }
        .alert(
            "games.start_error_title",
            isPresented: $mostrarErrorPartida
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if detalleError.isEmpty { Text("games.start_error_message") }
            else { Text(verbatim: detalleError) }
        }
        .alert("games.resume_title", isPresented: $mostrarReanudar) {
            Button("games.resume") {
                partidaSeleccionada = partidaPendiente
                partidaPendiente = nil
            }
            Button("games.quit", role: .destructive) {
                if let partida = partidaPendiente { descartarActiva(partida) }
                partidaPendiente = nil
            }
            Button("common.cancel", role: .cancel) { partidaPendiente = nil }
        } message: { Text("games.resume_message") }
    }
    private func contenidoPrincipal(
        alumnoID: UUID
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                informacionJuego
                estadisticas(alumnoID: alumnoID)
                selectorModalidad
                botonComenzar
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable { await cargarEstadisticas() }
    }
    private var informacionJuego: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                distribucion {
                    Text(verbatim: "あ ア")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(colorJuegos)
                        .frame(width: 92, height: 72)
                        .background(colorJuegos.opacity(0.13))
                        .clipShape(
                            RoundedRectangle(cornerRadius: 18)
                        )
                        .accessibilityHidden(true)
                    Text("games.kana_description")
                        .font(.subheadline)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                }
                separador
                    .padding(.vertical, 4)
                filaInformativa(
                    titulo: "games.ten_questions",
                    icono: "questionmark.circle"
                )
                filaInformativa(
                    titulo: "games.four_options",
                    icono: "list.bullet"
                )
                filaInformativa(
                    titulo: "games.ten_points_per_answer",
                    icono: "star.circle"
                )
            }
        }
    }
    private func estadisticas(
        alumnoID: UUID
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "games.my_statistics",
                    icono: "chart.bar.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "games.total_points",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? datosJuegos.puntosDelAlumno(alumnoID: alumnoID)
                            : estadisticasReales?.puntosAcumulados,
                        icono: "star.fill",
                        color: colorJuegos
                    )
                    tarjetaEstadistica(
                        titulo: "games.played_games",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? datosJuegos.numeroPartidas(alumnoID: alumnoID)
                            : estadisticasReales?.numeroPartidas,
                        icono: "gamecontroller.fill",
                        color: colorSeleccion
                    )
                    tarjetaEstadistica(
                        titulo: "games.best_score",
                        valor: ServicioUsuariosAPI.esVistaPrevia
                            ? datosJuegos.mejorPuntuacion(alumnoID: alumnoID)
                            : estadisticasReales?.mejorPuntuacion,
                        icono: "trophy.fill",
                        color: colorJuegos
                    )
                }
                if errorEstadisticas {
                    Text("games.stats_error")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                    Button("games.retry") { Task { await cargarEstadisticas() } }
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
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 42, height: 42)
                Image(systemName: icono)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(verbatim: valor?.formatted() ?? "—")
                .font(.title2)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tema.texto)
                .minimumScaleFactor(0.75)
            Text(titulo)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .frame(minHeight: 34)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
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
    private var selectorModalidad: some View {
        VStack(alignment: .leading, spacing: 10) {
            encabezadoSeccion(
                titulo: "games.select_mode",
                icono: "square.grid.2x2"
            )
            separador
                .padding(.top, 2)
                .padding(.bottom, 4)
            ForEach(ModalidadKana.allCases) { modalidad in
                tarjetaModalidad(modalidad)
            }
        }
    }
    private func tarjetaModalidad(
        _ modalidad: ModalidadKana
    ) -> some View {
        let seleccionada = modalidadSeleccionada == modalidad
        return Button {
            modalidadSeleccionada = modalidad
        } label: {
            HStack(spacing: 12) {
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                distribucion {
                    Text(verbatim: simboloModalidad(modalidad))
                        .font(.system(size: 27, weight: .semibold))
                        .foregroundStyle(
                            seleccionada
                                ? colorSeleccion
                                : tema.textoSecundario
                        )
                        .frame(width: 60, height: 60)
                        .background(
                            seleccionada
                                ? tema.principal.opacity(0.12)
                                : tema.destacado
                        )
                        .clipShape(
                            RoundedRectangle(cornerRadius: 14)
                        )
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(nombreModalidad(modalidad))
                            .font(.headline)
                            .foregroundStyle(tema.texto)
                        Text(descripcionModalidad(modalidad))
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                            .fixedSize(
                                horizontal: false,
                                vertical: true
                            )
                    }
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                }
                Image(
                    systemName: seleccionada
                        ? "checkmark.circle.fill"
                        : "circle"
                )
                .font(.title2)
                .foregroundStyle(
                    seleccionada
                        ? colorSeleccion
                        : tema.textoSecundario
                )
                .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(
                        seleccionada
                            ? colorSeleccion
                            : tema.borde,
                        lineWidth: seleccionada ? 2 : 1
                    )
            }
            .shadow(
                color: tema.sombra,
                radius: 5,
                x: 0,
                y: 2
            )
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(
            seleccionada ? .isSelected : []
        )
    }
    private func nombreModalidad(
        _ modalidad: ModalidadKana
    ) -> LocalizedStringKey {
        switch modalidad {
        case .hiragana:
            return "games.hiragana"
        case .katakana:
            return "games.katakana"
        case .mixto:
            return "games.mixed"
        }
    }
    private func descripcionModalidad(
        _ modalidad: ModalidadKana
    ) -> LocalizedStringKey {
        switch modalidad {
        case .hiragana:
            return "games.hiragana_description"
        case .katakana:
            return "games.katakana_description"
        case .mixto:
            return "games.mixed_description"
        }
    }
    private func simboloModalidad(
        _ modalidad: ModalidadKana
    ) -> String {
        switch modalidad {
        case .hiragana:
            return "あ"
        case .katakana:
            return "ア"
        case .mixto:
            return "あア"
        }
    }
    private var botonComenzar: some View {
        Button {
            iniciarPartida()
        } label: {
            Label(
                "games.start",
                systemImage: "play.fill"
            )
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
            .background(tema.principal)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(
                color: tema.sombra,
                radius: 6,
                x: 0,
                y: 3
            )
        }
        .buttonStyle(.plain)
        .disabled(!accesoPermitido || partidaSeleccionada != nil || iniciando)
        .overlay(alignment: .trailing) {
            if iniciando { ProgressView().tint(.white).padding(.trailing, 16) }
        }
    }
    @MainActor
    private func cargarEstadisticas() async {
        let identificador = UUID()
        idCargaEstadisticas = identificador
        if tokenEstadisticas != sesionUsuario.tokenAcceso {
            estadisticasServidor = nil
            tokenEstadisticas = nil
        }
        errorEstadisticas = false
        guard !ServicioUsuariosAPI.esVistaPrevia, accesoPermitido,
              let token = sesionUsuario.tokenAcceso,
              let alumno = alumnoID else { return }
        do {
            let datos = try await ServicioJuegosAPI.consultarEstadisticas(token: token)
            guard !Task.isCancelled, idCargaEstadisticas == identificador,
                  sesionUsuario.tokenAcceso == token, alumnoID == alumno,
                  accesoPermitido else { return }
            estadisticasServidor = datos
            tokenEstadisticas = token
        } catch {
            guard !Task.isCancelled, idCargaEstadisticas == identificador,
                  sesionUsuario.tokenAcceso == token, alumnoID == alumno,
                  accesoPermitido else { return }
            estadisticasServidor = nil
            tokenEstadisticas = nil
            errorEstadisticas = true
        }
    }

    @MainActor
    private func iniciarPartida() {
        guard accesoPermitido, !iniciando, partidaSeleccionada == nil else { return }
        detalleError = ""
        if ServicioUsuariosAPI.esVistaPrevia {
            partidaSeleccionada = datosJuegos.iniciarPartida(modalidad: modalidadSeleccionada,
                                                             sesion: sesionUsuario)
            mostrarErrorPartida = partidaSeleccionada == nil
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let modalidad = modalidadSeleccionada
        iniciando = true
        Task {
            defer { iniciando = false }
            do {
                let activa = try await ServicioJuegosAPI.iniciarPartida(modalidad: modalidad, token: token)
                guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                partidaSeleccionada = PartidaKana(servidor: activa)
            } catch ErrorAPI.errorHTTP(codigo: 409, detalle: _) {
                do {
                    let activa = try await ServicioJuegosAPI.consultarPartidaActiva(token: token)
                    guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                    partidaPendiente = PartidaKana(servidor: activa)
                    mostrarReanudar = true
                } catch {
                    guard sesionUsuario.tokenAcceso == token else { return }
                    detalleError = error.localizedDescription
                    mostrarErrorPartida = true
                }
            } catch {
                guard sesionUsuario.tokenAcceso == token else { return }
                detalleError = error.localizedDescription
                mostrarErrorPartida = true
            }
        }
    }

    @MainActor
    private func descartarActiva(_ partida: PartidaKana) {
        guard !iniciando, let token = sesionUsuario.tokenAcceso else { return }
        iniciando = true
        Task {
            defer { iniciando = false }
            do { try await ServicioJuegosAPI.abandonarPartida(partidaID: partida.id, token: token) }
            catch ErrorAPI.errorHTTP(codigo: 404, detalle: _) { }
            catch {
                guard sesionUsuario.tokenAcceso == token else { return }
                detalleError = error.localizedDescription
                mostrarErrorPartida = true
            }
        }
    }
    private func tarjetaBase<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(16)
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
                .foregroundStyle(colorSeleccion)
                .accessibilityHidden(true)
            Text(titulo)
                .font(.headline)
                .foregroundStyle(tema.texto)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }
    private func filaInformativa(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(colorJuegos.opacity(0.13))
                    .frame(width: 30, height: 30)
                Image(systemName: icono)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(colorJuegos)
            }
            .accessibilityHidden(true)
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
#Preview("Alumno") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        SeleccionKana()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        SeleccionKana()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Alumno - Accesibilidad") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        SeleccionKana()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        SeleccionKana()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
}
