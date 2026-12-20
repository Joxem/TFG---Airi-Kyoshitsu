#if DEBUG
import SwiftUI
struct PruebaConexion: View {
    @State private var respuesta: RespuestaEstadoAPI?
    @State private var cargando = false
    @State private var mensajeError: String?
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "server.rack")
                .font(.system(size: 60))
                .foregroundStyle(.green)
            Text("Airi Kyoshitsu API")
                .font(.title)
                .fontWeight(.bold)
            Text("愛理教室")
                .font(.title2)
            Text(ConfiguracionAPI.urlBase.absoluteString)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if cargando {
                ProgressView("Conectando con el servidor...")
            }
            if let respuesta {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    Text("Conexión correcta")
                        .font(.headline)
                    LabeledContent("Estado", value: respuesta.estado)
                    LabeledContent("Servidor", value: respuesta.servidor)
                    LabeledContent("Base de datos", value: respuesta.baseDatos)
                    LabeledContent("Motor", value: respuesta.motorBaseDatos)
                    LabeledContent("Número de tablas", value: String(respuesta.numeroTablas))
                }
                .padding()
                .background(.green.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            if let mensajeError {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 36))
                    Text("Error de conexión")
                        .font(.headline)
                    Text(mensajeError)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.red)
            }
            Button {
                Task {
                    await comprobarConexion()
                }
            } label: {
                Label("Comprobar conexión", systemImage: "network")
                    .frame(maxWidth: .infinity)
                    .padding(8)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(cargando)
            Spacer()
        }
        .padding(24)
    }
    @MainActor
    private func comprobarConexion() async {
        cargando = true
        respuesta = nil
        mensajeError = nil
        defer {
            cargando = false
        }
        do {
            respuesta = try await ClienteAPI.compartido.obtener("/health")
        } catch {
            mensajeError = error.localizedDescription
        }
    }
}
#Preview {
    PruebaConexion()
}

#endif
