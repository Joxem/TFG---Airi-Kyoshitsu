import SwiftUI

struct JuegoKana: View {
    @EnvironmentObject private var datosJuegos: DatosJuegos
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tema = TemaApp()
    @State private var partida: PartidaKana
    @State private var respuestaMostrada: RespuestaKana?
    @State private var mostrarConfirmacionSalir = false
    @State private var mostrarResultado = false
    @State private var mostrarErrorRegistro = false
    @State private var enviando = false
    @State private var detalleError = ""
    @State private var mostrarAvisoRecuperacion = false
    init(partida: PartidaKana) {
        _partida = State(initialValue: partida)
    }
    private var colorJuegos: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var colorAcierto: Color {
        colorScheme == .dark
            ? Color(red: 0.60, green: 0.80, blue: 0.55)
            : Color(red: 0.25, green: 0.47, blue: 0.25)
    }
    private var colorError: Color {
        colorScheme == .dark
            ? Color(red: 0.96, green: 0.55, blue: 0.58)
            : Color(red: 0.72, green: 0.20, blue: 0.25)
    }
    private var accesoPermitido: Bool {
        if partida.esRemota {
            return sesionUsuario.esAlumno && sesionUsuario.accesoCompleto
        }
        return ServicioUsuariosAPI.esVistaPrevia && (datosJuegos.partidaActiva(
            partidaID: partida.id,
            sesion: sesionUsuario
        ) || datosJuegos.partidaRegistrada(
            partidaID: partida.id,
            sesion: sesionUsuario
        ))
    }
    private var preguntaMostrada: PreguntaKana? {
        respuestaMostrada?.pregunta ?? partida.preguntaActual
    }
    private var numeroPregunta: Int {
        if respuestaMostrada != nil {
            return partida.preguntasRespondidas
        }
        return partida.numeroPreguntaActual
    }
    private var tituloNavegacion: LocalizedStringKey {
        mostrarResultado ? "games.results" : "Kana Quiz"
    }
    private var vistaBase: some View {
        Group {
            if !accesoPermitido {
                ContentUnavailableView(
                    "common.access_denied",
                    systemImage: "lock.shield",
                    description: Text("common.insufficient_permissions")
                )
            } else if mostrarResultado {
                ResultadoJuego(partida: partida) {
                    dismiss()
                }
            } else if let pregunta = preguntaMostrada {
                contenidoJuego(pregunta)
            } else if partida.finalizada {
                botonContinuar
                    .padding(20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationTitle(tituloNavegacion)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled(true)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .toolbar {
            if !mostrarResultado {
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.close") {
                        solicitarSalida()
                    }
                    .foregroundStyle(tema.texto)
                    .disabled(enviando)
                }
            }
        }
    }
    var body: some View {
        vistaBase
        .onChange(of: sesionUsuario.tokenAcceso) { _, _ in dismiss() }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            dismiss()
        }
        .onChange(of: accesoPermitido) { _, permitido in
            if !permitido {
                dismiss()
            }
        }
        .onDisappear {
            guard !partida.esRemota else { return }
            datosJuegos.abandonarPartida(
                partidaID: partida.id,
                sesion: sesionUsuario
            )
        }
        .alert(
            "games.quit_title",
            isPresented: $mostrarConfirmacionSalir
        ) {
            Button("games.quit", role: .destructive) {
                abandonarPartida()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("games.quit_message")
        }
        .alert(
            "games.registration_error_title",
            isPresented: $mostrarErrorRegistro
        ) {
            Button("common.close", role: .cancel) {}
        } message: {
            if detalleError.isEmpty { Text("games.registration_error_message") }
            else { Text(verbatim: detalleError) }
        }
        .alert("games.resume_title", isPresented: $mostrarAvisoRecuperacion) {
            Button("common.close", role: .cancel) {}
        } message: { Text("games.response_recovered") }
    }
    private func contenidoJuego(
        _ pregunta: PreguntaKana
    ) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                cabeceraPartida
                tarjetaPregunta(pregunta)
                opcionesRespuesta(pregunta)
                if enviando { ProgressView() }
                if let respuesta = respuestaMostrada {
                    informacionRespuesta(respuesta)
                    botonContinuar
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
    private var cabeceraPartida: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                Text(nombreModalidad)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(colorJuegos)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(colorJuegos.opacity(0.12))
                    .clipShape(Capsule())
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 10))
                distribucion {
                    Text("games.question_progress \(numeroPregunta) \(partida.totalPreguntas)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(tema.textoSecundario)
                        .monospacedDigit()
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: 0)
                    }
                    Label(
                        "games.points_value \(partida.puntos)",
                        systemImage: "star.fill"
                    )
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(colorJuegos)
                    .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ProgressView(value: partida.progreso)
                    .progressViewStyle(.linear)
                    .tint(tema.principal)
            }
        }
    }
    private var nombreModalidad: LocalizedStringKey {
        switch partida.modalidad {
        case .hiragana:
            return "games.hiragana"
        case .katakana:
            return "games.katakana"
        case .mixto:
            return "games.mixed"
        }
    }
    private func nombreSilabario(
        _ silabario: Silabario
    ) -> LocalizedStringKey {
        switch silabario {
        case .hiragana:
            return "games.hiragana"
        case .katakana:
            return "games.katakana"
        }
    }
    private func tarjetaPregunta(
        _ pregunta: PreguntaKana
    ) -> some View {
        tarjetaBase {
            VStack(spacing: 12) {
                Text("games.question")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(tema.textoSecundario)
                    .accessibilityAddTraits(.isHeader)
                separador
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(tema.destacado)
                        .frame(maxWidth: 180)
                        .frame(height: 154)
                        .accessibilityHidden(true)
                    Text(verbatim: pregunta.kana.caracter)
                        .font(.system(size: 100, weight: .medium))
                        .foregroundStyle(tema.texto)
                        .accessibilityLabel(
                            Text(verbatim: pregunta.kana.caracter)
                        )
                        .environment(\.locale, Locale(identifier: "ja"))
                }
                .padding(.vertical, 4)
                Text(nombreSilabario(pregunta.kana.silabario))
                    .font(.subheadline)
                    .foregroundStyle(tema.textoSecundario)
            }
            .frame(maxWidth: .infinity)
        }
    }
    private func opcionesRespuesta(
        _ pregunta: PreguntaKana
    ) -> some View {
        LazyVGrid(
            columns: dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible())]
                : [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
            spacing: 12
        ) {
            ForEach(pregunta.opciones, id: \.self) { opcion in
                botonRespuesta(
                    opcion: opcion,
                    pregunta: pregunta
                )
            }
        }
    }
    private func botonRespuesta(
        opcion: String,
        pregunta: PreguntaKana
    ) -> some View {
        let color = colorRespuesta(
            opcion,
            pregunta: pregunta
        )
        let esCorrecta = respuestaMostrada != nil &&
            opcion == pregunta.respuestaCorrecta
        let esIncorrecta = respuestaMostrada != nil &&
            opcion == respuestaMostrada?.respuestaSeleccionada &&
            opcion != pregunta.respuestaCorrecta
        return Button {
            registrarRespuesta(
                opcion: opcion,
                preguntaID: pregunta.id
            )
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: opcion)
                    .font(.title2)
                    .fontWeight(.semibold)
                if esCorrecta {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .accessibilityHidden(true)
                } else if esIncorrecta {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 70)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 18)
                    .fill(tema.tarjeta)
                if esCorrecta || esIncorrecta {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(color.opacity(0.12))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(
                        colorBorde(
                            opcion,
                            pregunta: pregunta
                        ),
                        lineWidth: esCorrecta || esIncorrecta ? 2 : 1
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
        .disabled(respuestaMostrada != nil || !accesoPermitido || enviando)
        .accessibilityLabel(Text(verbatim: opcion))
        .accessibilityValue(
            valorAccesibilidadRespuesta(
                opcion,
                pregunta: pregunta
            )
        )
    }
    private func colorRespuesta(
        _ opcion: String,
        pregunta: PreguntaKana
    ) -> Color {
        guard let respuestaMostrada else {
            return tema.texto
        }
        if opcion == pregunta.respuestaCorrecta {
            return colorAcierto
        }
        if opcion == respuestaMostrada.respuestaSeleccionada {
            return colorError
        }
        return tema.texto
    }
    private func colorBorde(
        _ opcion: String,
        pregunta: PreguntaKana
    ) -> Color {
        guard let respuestaMostrada else {
            return tema.borde
        }
        if opcion == pregunta.respuestaCorrecta {
            return colorAcierto
        }
        if opcion == respuestaMostrada.respuestaSeleccionada {
            return colorError
        }
        return tema.borde
    }
    private func valorAccesibilidadRespuesta(
        _ opcion: String,
        pregunta: PreguntaKana
    ) -> Text {
        guard let respuestaMostrada else {
            return Text(verbatim: "")
        }
        if opcion == pregunta.respuestaCorrecta {
            return Text("games.correct_answer")
        }
        if opcion == respuestaMostrada.respuestaSeleccionada {
            return Text("games.incorrect_answer")
        }
        return Text(verbatim: "")
    }
    @MainActor
    private func registrarRespuesta(opcion: String, preguntaID: UUID) {
        guard accesoPermitido, respuestaMostrada == nil, !enviando else { return }
        if !partida.esRemota {
            respuestaMostrada = partida.responder(preguntaID: preguntaID, respuesta: opcion)
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        let id = partida.id
        enviando = true
        detalleError = ""
        Task {
            defer { enviando = false }
            do {
                let resultado = try await ServicioJuegosAPI.responder(
                    partidaID: id, preguntaID: preguntaID, respuesta: opcion, token: token)
                guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                guard resultado.registro.map({ $0.alumnoID == sesionUsuario.usuarioID }) ?? true,
                      let respuesta = partida.aplicar(resultado, opcion: opcion) else {
                    throw ErrorAPI.respuestaInvalida
                }
                respuestaMostrada = respuesta
            } catch {
                guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                let mensaje = error.localizedDescription
                // Una respuesta puede haberse guardado aunque se pierda la conexión.
                do {
                    let activa = try await ServicioJuegosAPI.consultarPartidaActiva(token: token)
                    guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                    guard activa.id == id else { throw ErrorAPI.respuestaInvalida }
                    partida.sincronizar(activa)
                    if activa.pregunta.id != preguntaID {
                        mostrarAvisoRecuperacion = true
                    } else {
                        detalleError = mensaje
                        mostrarErrorRegistro = true
                    }
                } catch {
                    do {
                        let registro = try await ServicioJuegosAPI.consultarPartidaFinalizada(partidaID: id, token: token)
                        guard sesionUsuario.tokenAcceso == token, accesoPermitido,
                              registro.alumnoID == sesionUsuario.usuarioID else { return }
                        partida.recuperarFinal(registro)
                        mostrarResultado = true
                    } catch {
                        guard sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
                        detalleError = mensaje
                        mostrarErrorRegistro = true
                    }
                }
            }
        }
    }
    private func informacionRespuesta(
        _ respuesta: RespuestaKana
    ) -> some View {
        let color = respuesta.esCorrecta
            ? colorAcierto
            : colorError
        let titulo: LocalizedStringKey = respuesta.esCorrecta
            ? "games.correct_answer"
            : "games.incorrect_answer"
        return HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(
                    systemName: respuesta.esCorrecta
                        ? "checkmark.circle.fill"
                        : "xmark.circle.fill"
                )
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(titulo)
                    .font(.headline)
                    .foregroundStyle(color)
                if respuesta.esCorrecta {
                    Text("games.points_earned \(PartidaKana.puntosPorAcierto)")
                        .font(.subheadline)
                        .foregroundStyle(tema.texto)
                } else {
                    Text("games.correct_solution \(respuesta.pregunta.respuestaCorrecta)")
                        .font(.subheadline)
                        .foregroundStyle(tema.texto)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(tema.tarjeta)
            RoundedRectangle(cornerRadius: 18)
                .fill(color.opacity(0.08))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(color, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
    private var botonContinuar: some View {
        let titulo: LocalizedStringKey = partida.finalizada
            ? "games.view_results"
            : "games.next_question"
        return Button {
            if partida.finalizada {
                finalizarPartida()
            } else {
                respuestaMostrada = nil
            }
        } label: {
            HStack(spacing: 10) {
                Text(titulo)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Image(systemName: "arrow.right")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .padding(.horizontal, 12)
            .background(tema.principal)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(
                color: tema.sombra,
                radius: 6,
                x: 0,
                y: 3
            )
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(!accesoPermitido)
    }
    private func finalizarPartida() {
        guard partida.finalizada else {
            return
        }
        if partida.esRemota {
            mostrarResultado = true
            return
        }
        if datosJuegos.partidaRegistrada(
            partidaID: partida.id,
            sesion: sesionUsuario
        ) {
            mostrarResultado = true
            return
        }
        guard datosJuegos.registrarPartida(
            partida,
            sesion: sesionUsuario
        ) else {
            mostrarErrorRegistro = true
            return
        }
        mostrarResultado = true
    }
    private func solicitarSalida() {
        guard !enviando else { return }
        guard accesoPermitido else {
            dismiss()
            return
        }
        if partida.finalizada {
            finalizarPartida()
        } else {
            mostrarConfirmacionSalir = true
        }
    }
    @MainActor
    private func abandonarPartida() {
        guard !enviando else { return }
        if !partida.esRemota {
            datosJuegos.abandonarPartida(partidaID: partida.id, sesion: sesionUsuario)
            dismiss()
            return
        }
        guard let token = sesionUsuario.tokenAcceso else { return }
        enviando = true
        Task {
            defer { enviando = false }
            do {
                try await ServicioJuegosAPI.abandonarPartida(partidaID: partida.id, token: token)
                guard sesionUsuario.tokenAcceso == token else { return }
                dismiss()
            } catch ErrorAPI.errorHTTP(codigo: 404, detalle: _) {
                guard sesionUsuario.tokenAcceso == token else { return }
                dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token else { return }
                detalleError = error.localizedDescription
                mostrarErrorRegistro = true
            }
        }
    }
    private func tarjetaBase<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(16)
            .frame(maxWidth: .infinity)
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
    private var separador: some View {
        Rectangle()
            .fill(tema.borde)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
#Preview("Partida Kana") {
    let datosJuegos = DatosJuegos()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let partida = datosJuegos.iniciarPartida(
        modalidad: .hiragana,
        sesion: sesionUsuario
    ) ?? PartidaKana(modalidad: .hiragana)
    return NavigationStack {
        JuegoKana(partida: partida)
    }
    .environmentObject(datosJuegos)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Partida Kana - Modo oscuro") {
    let datosJuegos = DatosJuegos()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let partida = datosJuegos.iniciarPartida(
        modalidad: .katakana,
        sesion: sesionUsuario
    ) ?? PartidaKana(modalidad: .katakana)
    return NavigationStack {
        JuegoKana(partida: partida)
    }
    .environmentObject(datosJuegos)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Partida Kana - Accesibilidad") {
    let datosJuegos = DatosJuegos()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    let partida = datosJuegos.iniciarPartida(
        modalidad: .mixto,
        sesion: sesionUsuario
    ) ?? PartidaKana(modalidad: .mixto)
    return NavigationStack {
        JuegoKana(partida: partida)
    }
    .environmentObject(datosJuegos)
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
