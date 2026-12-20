import SwiftUI

struct Juegos: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tema = TemaApp()
    private let numeroJuegosBloqueados = 4
    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [
                GridItem(.flexible())
            ]
        }
        return [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ]
    }
    private var colorJuegos: Color {
        colorScheme == .dark
            ? Color(red: 0.94, green: 0.65, blue: 0.40)
            : Color(red: 0.72, green: 0.42, blue: 0.21)
    }
    private var accesoPermitido: Bool {
        sesionUsuario.esAlumno &&
        sesionUsuario.usuarioID != nil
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
        .navigationTitle("games.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(tema.fondo, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(tema.principal)
    }
    private var contenidoPrincipal: some View {
        ScrollView {
            VStack(spacing: 20) {
                cabecera
                LazyVGrid(columns: columns, spacing: 16) {
                    enlaceKanaQuiz
                    ForEach(
                        0..<numeroJuegosBloqueados,
                        id: \.self
                    ) { _ in
                        tarjetaBloqueada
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
    }
    private var cabecera: some View {
        Text("games.description")
            .font(.subheadline)
            .foregroundStyle(tema.textoSecundario)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
    private var enlaceKanaQuiz: some View {
        NavigationLink {
            SeleccionKana()
        } label: {
            tarjetaKanaQuiz
        }
        .buttonStyle(.plain)
    }
    private var tarjetaKanaQuiz: some View {
        tarjetaJuego(
            titulo: Text(verbatim: "Kana Quiz"),
            colorTexto: tema.texto,
            fondoIcono: colorJuegos.opacity(0.13)
        ) {
            Text(verbatim: "あ ア")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(colorJuegos)
        }
    }
    private var tarjetaBloqueada: some View {
        tarjetaJuego(
            titulo: Text("games.coming_soon"),
            colorTexto: tema.textoSecundario,
            fondoIcono: tema.destacado
        ) {
            Image(systemName: "lock.fill")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(tema.textoSecundario)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("games.locked"))
        .accessibilityValue(Text("games.coming_soon"))
    }
    private func tarjetaJuego<Icono: View>(
        titulo: Text,
        colorTexto: Color,
        fondoIcono: Color,
        @ViewBuilder icono: () -> Icono
    ) -> some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(fondoIcono)
                    .frame(width: 92, height: 72)
                icono()
            }
            .accessibilityHidden(true)
            titulo
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(colorTexto)
                .multilineTextAlignment(.center)
                .frame(minHeight: 40)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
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
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
}
#Preview("Alumno") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Juegos()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.light)
}
#Preview("Alumno - Modo oscuro") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Juegos()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .preferredColorScheme(.dark)
}
#Preview("Alumno - Accesibilidad") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.ejemplo)
    return NavigationStack {
        Juegos()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#Preview("Acceso denegado") {
    let sesionUsuario = SesionUsuario()
    sesionUsuario.iniciarSesion(usuario: Usuario.profesorEjemplo)
    return NavigationStack {
        Juegos()
    }
    .environmentObject(DatosJuegos())
    .environmentObject(sesionUsuario)
}
