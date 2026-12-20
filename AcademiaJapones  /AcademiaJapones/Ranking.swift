import SwiftUI

struct Ranking: View {
    @EnvironmentObject private var datosJuegos: DatosJuegos
    @EnvironmentObject private var datosTareas: DatosTareas
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tema = TemaApp()
    @State private var claseSeleccionadaID: UUID?
    @State private var clasesServidor: [Clase] = []
    @State private var entradasServidor: [FilaRanking] = []
    @State private var clasesCargadas = false
    @State private var rankingCargadoClave: String?
    @State private var tipoRanking: TipoRanking = .combinado
    @State private var errorClases: String?
    @State private var errorRanking: String?
    @State private var errorRankingClave: String?
    @State private var idCargaClases = UUID()
    @State private var idCargaRanking = UUID()

    private enum TipoRanking: String, Hashable {
        case combinado, juegos
    }
    private var claveRanking: String? {
        claseSeleccionada.map { "\($0.id.uuidString)/\(tipoRanking.rawValue)" }
    }
    private struct FilaRanking: Decodable, Identifiable {
        let alumnoID: UUID
        let nombre: String
        let posicion: Int?
        let puntuacionCombinada: Double?
        let puntuacionAcademica: Double?
        let puntuacionJuegos: Double?
        let aportacionAcademica: Double?
        let aportacionJuegos: Double?
        let tareasEvaluables: Int?
        let numeroPartidas: Int
        let provisional: Bool
        var id: UUID { alumnoID }
        func puntosTexto(tipo: TipoRanking) -> String {
            let puntos = tipo == .juegos ? puntuacionJuegos : puntuacionCombinada
            return puntos?.formatted(.number.precision(.fractionLength(0...2))) ?? "—"
        }
    }
    private struct RespuestaRanking: Decodable {
        let claseID: UUID?
        let entradas: [FilaRanking]
    }
    private var colorRanking: Color {
        colorScheme == .dark
            ? Color(red: 0.90, green: 0.74, blue: 0.39)
            : Color(red: 0.64, green: 0.48, blue: 0.16)
    }
    private var colorDestacado: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.55, blue: 0.59)
            : tema.principal
    }
    private var accesoPermitido: Bool {
        sesionUsuario.esAlumno && sesionUsuario.usuarioID != nil &&
        (sesionUsuario.accesoCompleto || ServicioUsuariosAPI.esVistaPrevia)
    }
    private var clasesDisponibles: [Clase] {
        guard accesoPermitido else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            return datosTareas.clasesParaRanking(sesion: sesionUsuario)
        }
        return clasesServidor
    }
    private var claseSeleccionada: Clase? {
        clasesDisponibles.first { $0.id == claseSeleccionadaID } ?? clasesDisponibles.first
    }
    private var clasificacion: [FilaRanking] {
        guard accesoPermitido, let claseSeleccionada else { return [] }
        if ServicioUsuariosAPI.esVistaPrevia {
            // Las previews conservan datos de ejemplo; la clasificación real
            // se calcula exclusivamente en el servidor.
            let alumnos = datosTareas.alumnosParaRanking(
                claseID: claseSeleccionada.id, sesion: sesionUsuario
            )
            let registros = Dictionary(grouping: datosJuegos.partidas, by: \.alumnoID)
            let medias = alumnos.compactMap { alumno -> (id: UUID, nombre: String, media: Double, partidas: Int)? in
                guard let partidas = registros[alumno.key], !partidas.isEmpty else { return nil }
                let media = Double(partidas.reduce(0) { $0 + $1.puntos }) / Double(partidas.count)
                return (alumno.key, alumno.value, media, partidas.count)
            }.sorted {
                if $0.media != $1.media { return $0.media > $1.media }
                return $0.id.uuidString < $1.id.uuidString
            }
            var posicion = 0
            var anterior: Double?
            return medias.enumerated().map { indice, alumno in
                if anterior != alumno.media { posicion = indice + 1 }
                anterior = alumno.media
                let propio = alumno.id == sesionUsuario.usuarioID
                return FilaRanking(alumnoID: alumno.id, nombre: alumno.nombre,
                    posicion: posicion, puntuacionCombinada: propio ? alumno.media * 0.3 : nil,
                    puntuacionAcademica: nil, puntuacionJuegos: alumno.media,
                    aportacionAcademica: nil, aportacionJuegos: alumno.media * 0.3,
                    tareasEvaluables: propio ? 0 : nil, numeroPartidas: alumno.partidas,
                    provisional: tipoRanking == .combinado)
            }
        }
        guard rankingCargadoClave == claveRanking else { return [] }
        return entradasServidor.filter { $0.posicion != nil }
    }
    private var posicionPersonal: FilaRanking? {
        clasificacion.first { $0.alumnoID == sesionUsuario.usuarioID }
    }
    @MainActor
    private func cargarClases() async {
        guard accesoPermitido, !ServicioUsuariosAPI.esVistaPrevia,
              let token = sesionUsuario.tokenAcceso else { return }
        let identificador = UUID()
        idCargaClases = identificador
        errorClases = nil
        do {
            let respuesta = try await ServicioClasesAPI.listar(token: token)
            guard !Task.isCancelled, idCargaClases == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            clasesServidor = respuesta
            clasesCargadas = true
            actualizarClaseSeleccionada()
        } catch {
            guard !Task.isCancelled, idCargaClases == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido else { return }
            clasesServidor = []
            entradasServidor = []
            rankingCargadoClave = nil
            clasesCargadas = false
            errorClases = error.localizedDescription
        }
    }
    @MainActor
    private func cargarRanking() async {
        guard accesoPermitido, !ServicioUsuariosAPI.esVistaPrevia,
              let token = sesionUsuario.tokenAcceso,
              let claseID = claseSeleccionada?.id,
              let clave = claveRanking else { return }
        let tipo = tipoRanking
        let identificador = UUID()
        idCargaRanking = identificador
        rankingCargadoClave = nil
        entradasServidor = []
        errorRanking = nil
        errorRankingClave = nil
        do {
            let respuesta: RespuestaRanking = try await ClienteAPI.compartido.obtener(
                "/ranking/\(tipo.rawValue)",
                parametros: [URLQueryItem(name: "clase_id", value: claseID.uuidString.lowercased())],
                token: token
            )
            guard respuesta.claseID == claseID else { throw ErrorAPI.respuestaInvalida }
            guard !Task.isCancelled, idCargaRanking == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido,
                  claveRanking == clave else { return }
            entradasServidor = respuesta.entradas
            rankingCargadoClave = clave
        } catch {
            guard !Task.isCancelled, idCargaRanking == identificador,
                  sesionUsuario.tokenAcceso == token, accesoPermitido,
                  claveRanking == clave else { return }
            errorRankingClave = clave
            errorRanking = error.localizedDescription
        }
    }
    private func vistaError(_ mensaje: String, reintentar: @escaping () -> Void) -> some View {
        tarjetaBase {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle").font(.largeTitle)
                    .foregroundStyle(colorDestacado)
                Text(verbatim: mensaje).multilineTextAlignment(.center)
                    .foregroundStyle(tema.textoSecundario)
                Button("common.retry", action: reintentar).buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
        }
    }
    var body: some View {
        Group {
            if accesoPermitido {
                contenidoPrincipal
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
        .navigationTitle("ranking.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
        .task(id: sesionUsuario.tokenAcceso) {
            idCargaClases = UUID()
            idCargaRanking = UUID()
            clasesServidor = []
            entradasServidor = []
            clasesCargadas = false
            rankingCargadoClave = nil
            errorClases = nil
            errorRanking = nil
            claseSeleccionadaID = nil
            if ServicioUsuariosAPI.esVistaPrevia {
                actualizarClaseSeleccionada()
            } else {
                await cargarClases()
            }
        }
        .task(id: claveRanking) {
            await cargarRanking()
        }
        .onChange(of: clasesDisponibles.map(\.id)) { _, _ in
            actualizarClaseSeleccionada()
        }
        .onChange(of: sesionUsuario.usuarioID) { _, _ in
            claseSeleccionadaID = nil
            actualizarClaseSeleccionada()
        }
    }
    private var contenidoPrincipal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                cabecera
                if let errorClases {
                    vistaError(errorClases) { Task { await cargarClases() } }
                } else if !ServicioUsuariosAPI.esVistaPrevia && !clasesCargadas {
                    ProgressView().frame(maxWidth: .infinity)
                } else if clasesDisponibles.isEmpty {
                    tarjetaBase {
                        ContentUnavailableView(
                            "ranking.no_classes",
                            systemImage: "books.vertical",
                            description: Text("ranking.no_classes_description")
                        )
                    }
                } else {
                    selectorClase
                    selectorTipoRanking
                    if let errorRanking, errorRankingClave == claveRanking {
                        vistaError(errorRanking) { Task { await cargarRanking() } }
                    } else if !ServicioUsuariosAPI.esVistaPrevia && rankingCargadoClave != claveRanking {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                    if let posicionPersonal {
                        tarjetaPersonal(posicionPersonal)
                    } else {
                        tarjetaBase {
                            Label("ranking.no_position", systemImage: "trophy")
                                .foregroundStyle(tema.textoSecundario)
                        }
                    }
                    if clasificacion.isEmpty {
                        tarjetaBase {
                            ContentUnavailableView(
                                "ranking.empty",
                                systemImage: "trophy",
                                description: Text("ranking.empty_description")
                            )
                        }
                    } else {
                        listaClasificacion
                    }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await cargarClases()
            await cargarRanking()
        }
    }
    private var cabecera: some View {
        Text("ranking.description")
            .font(.subheadline)
            .foregroundStyle(tema.textoSecundario)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
    private var selectorTipoRanking: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("ranking.type", selection: $tipoRanking) {
                Text("ranking.combined").tag(TipoRanking.combinado)
                Text("ranking.games").tag(TipoRanking.juegos)
            }
            .pickerStyle(.segmented)
            Text(tipoRanking == .combinado
                ? LocalizedStringKey("ranking.combined_explanation")
                : LocalizedStringKey("ranking.games_explanation"))
                .font(.caption)
                .foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    private var selectorClase: some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 10) {
                encabezadoSeccion(
                    titulo: "ranking.select_class",
                    icono: "books.vertical.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                if clasesDisponibles.count > 1 {
                    Menu {
                        ForEach(clasesDisponibles) { clase in
                            Button {
                                claseSeleccionadaID = clase.id
                            } label: {
                                if claseSeleccionada?.id == clase.id {
                                    Label {
                                        Text(verbatim: "\(clase.nombre) — \(clase.profesor)")
                                    } icon: {
                                        Image(systemName: "checkmark")
                                    }
                                } else {
                                    Text(verbatim: "\(clase.nombre) — \(clase.profesor)")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            informacionClaseSeleccionada
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.subheadline)
                                .foregroundStyle(colorDestacado)
                                .accessibilityHidden(true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(tema.fondo)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(tema.borde, lineWidth: 1)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("ranking.select_class"))
                    .accessibilityValue(
                        Text(verbatim: claseSeleccionada.map {
                            "\($0.nombre), \($0.profesor)"
                        } ?? "")
                    )
                } else {
                    informacionClaseSeleccionada
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(tema.fondo)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(tema.borde, lineWidth: 1)
                        }
                }
                if let claseSeleccionada {
                    Label(
                        "tasks.student_count \(claseSeleccionada.numeroAlumnos)",
                        systemImage: "person.2.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .padding(.top, 4)
                }
            }
        }
    }
    private var informacionClaseSeleccionada: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(colorRanking.opacity(0.13))
                    .frame(width: 42, height: 42)
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(colorRanking)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                if let claseSeleccionada {
                    Text(claseSeleccionada.nombre)
                        .font(.headline)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(
                        claseSeleccionada.profesor,
                        systemImage: "person.crop.rectangle"
                    )
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    private func actualizarClaseSeleccionada() {
        guard accesoPermitido else {
            claseSeleccionadaID = nil
            return
        }
        if let claseSeleccionadaID,
           clasesDisponibles.contains(where: {
               $0.id == claseSeleccionadaID
           }) {
            return
        }
        claseSeleccionadaID = clasesDisponibles.first?.id
    }
    private func tarjetaPersonal(
        _ entrada: FilaRanking
    ) -> some View {
        tarjetaBase {
            VStack(alignment: .leading, spacing: 12) {
                encabezadoSeccion(
                    titulo: "ranking.my_position",
                    icono: "person.crop.circle.fill"
                )
                separador
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                let distribucion = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                distribucion {
                    tarjetaEstadistica(
                        titulo: "ranking.position",
                        valor: entrada.posicion.map { "#\($0)" } ?? "—",
                        icono: "trophy.fill",
                        color: colorRanking
                    )
                    tarjetaEstadistica(
                        titulo: "ranking.score",
                        valor: entrada.puntosTexto(tipo: tipoRanking),
                        icono: "star.fill",
                        color: colorDestacado
                    )
                }
                if tipoRanking == .combinado {
                    desglosePersonal(entrada)
                } else {
                    filaDesglose("ranking.played_games", valor: entrada.numeroPartidas.formatted())
                }
            }
        }
    }

    private func desglosePersonal(_ entrada: FilaRanking) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            separador
            Text("ranking.breakdown")
                .font(.headline)
                .foregroundStyle(tema.texto)
                .accessibilityAddTraits(.isHeader)
            Label(entrada.provisional
                ? LocalizedStringKey("ranking.provisional")
                : LocalizedStringKey("ranking.complete"),
                systemImage: entrada.provisional ? "clock" : "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(tema.textoSecundario)
            filaDesglose("ranking.academic_weight", valor: componente(entrada.aportacionAcademica, maximo: 70))
            filaDesglose("ranking.games_weight", valor: componente(entrada.puntuacionJuegos == nil ? nil : entrada.aportacionJuegos, maximo: 30))
            if entrada.provisional {
                Text("ranking.provisional_explanation")
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func componente(_ valor: Double?, maximo: Int) -> String {
        guard let valor else { return "—" }
        return "\(valor.formatted(.number.precision(.fractionLength(0...2)))) / \(maximo)"
    }

    private func filaDesglose(_ titulo: LocalizedStringKey, valor: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(titulo).font(.subheadline).foregroundStyle(tema.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text(verbatim: valor).font(.subheadline.weight(.semibold))
                .monospacedDigit().foregroundStyle(tema.texto)
        }
        .accessibilityElement(children: .combine)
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
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)
            Text(valor)
                .font(.largeTitle)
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
    private var listaClasificacion: some View {
        VStack(alignment: .leading, spacing: 10) {
            encabezadoSeccion(
                titulo: "ranking.class_leaderboard",
                icono: "trophy.fill"
            )
            separador
                .padding(.top, 4)
                .padding(.bottom, 6)
            LazyVStack(spacing: 10) {
                ForEach(clasificacion) { entrada in
                    filaAlumno(entrada)
                }
            }
        }
    }
    private func filaAlumno(
        _ entrada: FilaRanking
    ) -> some View {
        let esUsuarioActual = entrada.alumnoID == sesionUsuario.usuarioID
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return distribucion {
            HStack(spacing: 10) {
                indicadorPosicion(
                    entrada.posicion ?? 0
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text(entrada.nombre)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(tema.texto)
                        .fixedSize(horizontal: false, vertical: true)
                    if tipoRanking == .combinado && entrada.provisional {
                        Text("ranking.provisional")
                            .font(.caption)
                            .foregroundStyle(tema.textoSecundario)
                    }
                    if esUsuarioActual {
                        Text("ranking.you")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(colorDestacado)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(tema.principal.opacity(0.10))
                            .clipShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(
                alignment: dynamicTypeSize.isAccessibilitySize
                    ? .leading
                    : .trailing,
                spacing: 4
            ) {
                if tipoRanking == .combinado && !esUsuarioActual {
                    Label("ranking.private_score", systemImage: "lock")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                } else {
                    Text(entrada.puntosTexto(tipo: tipoRanking))
                        .font(.headline)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .foregroundStyle(colorRanking)
                    Text("ranking.score")
                        .font(.caption)
                        .foregroundStyle(tema.textoSecundario)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.tarjeta)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(
                    esUsuarioActual
                        ? colorDestacado
                        : tema.borde,
                    lineWidth: esUsuarioActual ? 2 : 1
                )
        }
        .shadow(
            color: tema.sombra,
            radius: 5,
            x: 0,
            y: 2
        )
        .accessibilityElement(children: .combine)
    }
    private func indicadorPosicion(
        _ posicion: Int
    ) -> some View {
        let tieneMedalla = (1...3).contains(posicion)
        let color = tieneMedalla
            ? colorMedalla(posicion)
            : tema.textoSecundario
        return VStack(spacing: 4) {
            if tieneMedalla {
                Image(systemName: "medal.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            Text(verbatim: "#\(posicion)")
                .font(.caption)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tema.texto)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(minWidth: 52, minHeight: 52)
        .background(color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    private func colorMedalla(
        _ posicion: Int
    ) -> Color {
        switch posicion {
        case 1:
            return colorRanking
        case 2:
            return colorScheme == .dark
                ? Color(red: 0.75, green: 0.78, blue: 0.82)
                : Color(red: 0.43, green: 0.47, blue: 0.53)
        case 3:
            return colorScheme == .dark
                ? Color(red: 0.85, green: 0.59, blue: 0.42)
                : Color(red: 0.65, green: 0.36, blue: 0.19)
        default:
            return tema.textoSecundario
        }
    }
    private func tarjetaBase<Contenido: View>(
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        contenido()
            .padding(18)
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
                .foregroundStyle(colorRanking)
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
#Preview("Varias clases") {
    let datosTareas = DatosTareas()
    let datosJuegos = DatosJuegos()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    if var partida = datosJuegos.iniciarPartida(
        modalidad: .mixto,
        sesion: sesionUsuario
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
            sesion: sesionUsuario
        )
    }
    return NavigationStack {
        Ranking()
    }
    .environmentObject(datosTareas)
    .environmentObject(datosJuegos)
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Ranking()
    }
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Una clase") {
    let datosTareas = DatosTareas()
    let datosJuegos = DatosJuegos()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.administradorEjemplo)
    let clasesAlumno = datosTareas.clasesDelAlumno(
        alumnoID: Usuario.ejemplo.id
    )
    for clase in clasesAlumno.dropFirst() {
        datosTareas.darDeBajaAlumno(
            alumnoID: Usuario.ejemplo.id,
            claseID: clase.id,
            sesion: sesionUsuario
        )
    }
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Ranking()
    }
    .environmentObject(datosTareas)
    .environmentObject(datosJuegos)
    .environmentObject(sesionUsuario)
}
#Preview("Sin clases") {
    let datosTareas = DatosTareas()
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.administradorEjemplo)
    let clasesAlumno = datosTareas.clasesDelAlumno(
        alumnoID: Usuario.ejemplo.id
    )
    for clase in clasesAlumno {
        datosTareas.darDeBajaAlumno(
            alumnoID: Usuario.ejemplo.id,
            claseID: clase.id,
            sesion: sesionUsuario
        )
    }
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Ranking()
    }
    .environmentObject(datosTareas)
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
}
#Preview("Accesibilidad") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Ranking()
    }
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        Ranking()
    }
    .environmentObject(DatosTareas())
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
}
