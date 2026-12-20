import SwiftUI
struct ContentView: View {
    private let tema = TemaApp()
    var body: some View {
        GeometryReader { geometria in
            ScrollView {
                VStack(spacing: 48) {
                    identidadAcademia
                    VStack(spacing: 24) {
                        botonAcceso
                        selectorIdioma
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .frame(maxWidth: 450)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometria.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .background {
            tema.degradadoFondo
                .ignoresSafeArea()
        }
        .navigationTitle("愛理教室")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .tint(tema.principal)
    }
    private var identidadAcademia: some View {
        VStack(spacing: 16) {
            Text("愛理教室")
                .font(.system(size: 38, weight: .bold, design: .serif))
                .foregroundStyle(tema.principal)
            Text("AIRI KYOSHITSU")
                .font(.system(size: 12, weight: .semibold))
                .tracking(4)
                .foregroundStyle(tema.textoSecundario)
            HStack(spacing: 12) {
                Capsule()
                    .fill(tema.borde)
                    .frame(width: 50, height: 1)
                Text(verbatim: "❀")
                    .font(.system(size: 26))
                    .foregroundStyle(tema.principal)
                Capsule()
                    .fill(tema.borde)
                    .frame(width: 50, height: 1)
            }
            .padding(.top, 4)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
    private var botonAcceso: some View {
        NavigationLink(value: Ruta.iniciarSesion) {
            Label(
                "account.log_in",
                systemImage: "person.crop.circle.fill"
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
        .frame(maxWidth: 340)
    }
    private var selectorIdioma: some View {
        SelectorIdioma()
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(tema.tarjeta)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(tema.borde, lineWidth: 1)
            }
            .frame(maxWidth: 340)
    }
}
#Preview("Modo claro") {
    NavigationStack {
        ContentView()
    }
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        ContentView()
    }
    .preferredColorScheme(.dark)
}
