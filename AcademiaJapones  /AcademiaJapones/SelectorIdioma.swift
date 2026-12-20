import SwiftUI
struct SelectorIdioma: View {
    @AppStorage("idioma") private var idioma = "es"
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tema = TemaApp()
    var body: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        distribucion {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(tema.principal.opacity(0.10))
                        .frame(width: 32, height: 32)
                    Image(systemName: "globe")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(tema.principal)
                }
                Text("settings.language")
                    .font(.subheadline)
                    .foregroundStyle(tema.texto)
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            Picker(
                "settings.language",
                selection: $idioma
            ) {
                Text(verbatim: "Español")
                    .tag("es")
                Text(verbatim: "English")
                    .tag("en")
                Text(verbatim: "日本語")
                    .tag("ja")
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(tema.texto)
            .frame(minHeight: 44)
            .accessibilityLabel(Text("settings.language"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#Preview("Modo claro") {
    SelectorIdioma()
        .padding()
        .background(TemaApp().tarjeta)
        .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    SelectorIdioma()
        .padding()
        .background(TemaApp().tarjeta)
        .preferredColorScheme(.dark)
}
