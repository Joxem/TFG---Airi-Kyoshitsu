import SwiftUI

struct ResultadoJuego: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let partida: PartidaKana
    let alFinalizar: () -> Void
    private let tema = TemaApp()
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
    private var colorPrecision: Color {
        colorScheme == .dark
            ? Color(red: 0.65, green: 0.72, blue: 0.87)
            : Color(red: 0.40, green: 0.45, blue: 0.58)
    }
    private var respuestasIncorrectas: [RespuestaKana] {
        partida.respuestas.filter { !$0.esCorrecta }
    }
    private var partidaPerfecta: Bool {
        partida.finalizada && partida.errores == 0
    }
    private var descripcionResultado: LocalizedStringKey {
        partidaPerfecta
            ? "games.perfect_game"
            : "games.completed_description"
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                cabecera
                tarjetaPuntuacion
                resumenPartida
                repasoRespuestas
                botonFinalizar
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .tint(tema.principal)
    }
    private var cabecera: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(colorJuegos.opacity(0.13))
                    .frame(width: 100, height: 100)
                Image(
                    systemName: partidaPerfecta
                        ? "trophy.fill"
                        : "checkmark.seal.fill"
                )
                .font(.system(size: 48, weight: .medium))
                .foregroundStyle(colorJuegos)
            }
            .accessibilityHidden(true)
            Text("games.completed")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundStyle(tema.texto)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(descripcionResultado)
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
    private var tarjetaPuntuacion: some View {
        tarjetaBase {
            VStack(spacing: 12) {
                Label(
                    "games.final_score",
                    systemImage: "star.fill"
                )
                .font(.headline)
                .foregroundStyle(colorJuegos)
                separador
                    .padding(.bottom, 4)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(partida.puntos.formatted())
                        .font(.system(size: 60, weight: .bold, design: .rounded))
                        .foregroundStyle(tema.texto)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: "/ \(partida.puntosMaximos.formatted())")
                        .font(.title2)
                        .fontWeight(.medium)
                        .foregroundStyle(tema.textoSecundario)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                ProgressView(
                    value: Double(partida.puntos),
                    total: Double(max(1, partida.puntosMaximos))
                )
                .progressViewStyle(.linear)
                .tint(tema.principal)
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(colorAcierto)
                        .accessibilityHidden(true)
                    Text("games.points_added")
                        .foregroundStyle(tema.textoSecundario)
                }
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
            }
        }
    }
    private var resumenPartida: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return distribucion {
            tarjetaEstadistica(
                titulo: "games.correct_answers",
                valor: partida.aciertos.formatted(),
                icono: "checkmark.circle.fill",
                color: colorAcierto
            )
            tarjetaEstadistica(
                titulo: "games.incorrect_answers",
                valor: partida.errores.formatted(),
                icono: "xmark.circle.fill",
                color: colorError
            )
            tarjetaEstadistica(
                titulo: "games.accuracy",
                valor: (partida.porcentajeAciertos / 100)
                    .formatted(
                        .percent.precision(.fractionLength(0))
                    ),
                icono: "chart.bar.fill",
                color: colorPrecision
            )
        }
    }
    private func tarjetaEstadistica(
        titulo: LocalizedStringKey,
        valor: String,
        icono: String,
        color: Color
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.13))
                    .frame(width: 44, height: 44)
                Image(systemName: icono)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(valor)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(tema.texto)
                .monospacedDigit()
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
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(tema.borde, lineWidth: 1)
        }
        .shadow(
            color: tema.sombra,
            radius: 5,
            x: 0,
            y: 2
        )
        .accessibilityElement(children: .combine)
    }
    private var repasoRespuestas: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "games.review",
                    icono: "book.closed.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                if !partida.repasoCompleto {
                    Text("games.partial_review")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
                if respuestasIncorrectas.isEmpty && partida.errores == 0 {
                    mensajeSinErrores
                } else {
                    ForEach(respuestasIncorrectas) { respuesta in
                        tarjetaRespuesta(respuesta)
                        if respuesta.id != respuestasIncorrectas.last?.id {
                            separador
                        }
                    }
                }
            }
        }
    }
    private var mensajeSinErrores: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(colorAcierto.opacity(0.13))
                    .frame(width: 46, height: 46)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(colorAcierto)
            }
            .accessibilityHidden(true)
            Text("games.no_errors")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(tema.texto)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colorAcierto.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
    private func tarjetaRespuesta(
        _ respuesta: RespuestaKana
    ) -> some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        return distribucion {
            Text(verbatim: respuesta.pregunta.kana.caracter)
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(tema.texto)
                .frame(width: 72, height: 72)
                .background(tema.destacado)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(tema.borde, lineWidth: 1)
                }
                .environment(\.locale, Locale(identifier: "ja"))
            VStack(alignment: .leading, spacing: 8) {
                Label(
                    "games.your_answer \(respuesta.respuestaSeleccionada)",
                    systemImage: "xmark.circle.fill"
                )
                .font(.subheadline)
                .foregroundStyle(colorError)
                .fixedSize(horizontal: false, vertical: true)
                Label(
                    "games.correct_solution \(respuesta.pregunta.respuestaCorrecta)",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(colorAcierto)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
    private var botonFinalizar: some View {
        Button {
            alFinalizar()
        } label: {
            Label(
                "games.finish",
                systemImage: "checkmark.circle.fill"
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
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
    private func tarjetaBase<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(18)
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
    private func encabezadoSeccion(
        titulo: LocalizedStringKey,
        icono: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colorJuegos)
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
}
private func partidaEjemploResultado(
    aciertos: Int
) -> PartidaKana {
    var partida = PartidaKana(modalidad: .mixto)
    for indice in 0..<partida.totalPreguntas {
        if let pregunta = partida.preguntaActual {
            let respuesta = indice < aciertos
                ? pregunta.respuestaCorrecta
                : pregunta.opciones.first {
                    $0 != pregunta.respuestaCorrecta
                } ?? pregunta.respuestaCorrecta
            partida.responder(
                preguntaID: pregunta.id,
                respuesta: respuesta
            )
        }
    }
    return partida
}
#Preview("Resultado") {
    NavigationStack {
        ResultadoJuego(
            partida: partidaEjemploResultado(aciertos: 7)
        ) {}
    }
    .preferredColorScheme(.light)
}
#Preview("Partida perfecta") {
    NavigationStack {
        ResultadoJuego(
            partida: partidaEjemploResultado(aciertos: 10)
        ) {}
    }
    .preferredColorScheme(.light)
}
#Preview("Resultado - Modo oscuro") {
    NavigationStack {
        ResultadoJuego(
            partida: partidaEjemploResultado(aciertos: 7)
        ) {}
    }
    .preferredColorScheme(.dark)
}
#Preview("Resultado - Accesibilidad") {
    NavigationStack {
        ResultadoJuego(
            partida: partidaEjemploResultado(aciertos: 7)
        ) {}
    }
    .environment(\.dynamicTypeSize, .accessibility3)
}
