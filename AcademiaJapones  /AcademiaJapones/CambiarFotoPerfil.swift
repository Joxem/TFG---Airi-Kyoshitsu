import SwiftUI
import PhotosUI
import UIKit
struct CambiarFotoPerfil: View {
    @EnvironmentObject private var sesionUsuario: SesionUsuario
    @Environment(\.dismiss) private var dismiss
    @Binding var usuario: Usuario
    @State private var fotoSeleccionada: PhotosPickerItem?
    @State private var fotoTemporal: Data?
    @State private var fotoOriginal: Data?
    @State private var cargandoFoto = false
    @State private var guardandoFoto = false
    @State private var errorGuardado: String?
    @State private var usuarioOriginalID: UUID?
    @State private var tokenOriginal: String?
    @State private var mostrarConfirmacionGuardar = false
    @State private var mostrarConfirmacionCancelar = false
    @State private var mostrarErrorFoto = false
    private let tema = TemaApp()
    private var accesoPermitido: Bool {
        sesionUsuario.esUsuarioActual(usuario.id) &&
        !sesionUsuario.debeCambiarContrasena &&
        (
            sesionUsuario.accesoCompleto ||
            ServicioUsuariosAPI.esVistaPrevia
        )
    }
    private var hayCambios: Bool {
        usuarioOriginalID != nil &&
        fotoTemporal != fotoOriginal
    }
    private var puedeGuardar: Bool {
        accesoPermitido &&
        usuarioOriginalID == usuario.id &&
        tokenOriginal == sesionUsuario.tokenAcceso &&
        usuario.fotoPerfil == fotoOriginal &&
        hayCambios &&
        !cargandoFoto &&
        !guardandoFoto &&
        !sesionUsuario.guardandoFotoPerfil &&
        sesionUsuario.estadoFotoPerfil == .listo
    }
    var body: some View {
        vistaConAlertas
    }
    private var contenidoPrincipal: some View {
        Group {
            if accesoPermitido {
                formulario
            } else {
                ContentUnavailableView(
                    "common.access_denied",
                    systemImage: "lock.shield",
                    description: Text("common.insufficient_permissions")
                )
            }
        }
    }
    private var formulario: some View {
        Form {
            seccionFotografia
            seccionGuardar
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .disabled(guardandoFoto)
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo.ignoresSafeArea()
            }
            .navigationTitle("profile.change_photo")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.fondo, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    botonCancelar
                }
            }
            .interactiveDismissDisabled(hayCambios || cargandoFoto || guardandoFoto)
    }
    private var vistaConEventos: some View {
        vistaConNavegacion
            .onAppear {
                cargarDatos()
            }
            .task(id: fotoSeleccionada) {
                await cargarFotografia(fotoSeleccionada)
            }
            .onChange(of: sesionUsuario.usuarioID) { _, _ in
                dismiss()
            }
            .onChange(of: sesionUsuario.tokenAcceso) { _, _ in
                dismiss()
            }
            .onChange(of: accesoPermitido) { _, permitido in
                if !permitido {
                    dismiss()
                }
            }
    }
    private var vistaConAlertas: some View {
        vistaConEventos
            .alert(
                "profile.confirm_save_title",
                isPresented: $mostrarConfirmacionGuardar
            ) {
                Button("profile.confirm_save") {
                    guardarCambios()
                }
                Button("profile.continue_editing", role: .cancel) {}
            } message: {
                Text("profile.confirm_save_message")
            }
            .alert(
                "profile.confirm_cancel_title",
                isPresented: $mostrarConfirmacionCancelar
            ) {
                Button("profile.discard_changes", role: .destructive) {
                    dismiss()
                }
                Button("profile.continue_editing", role: .cancel) {}
            } message: {
                Text("profile.confirm_cancel_message")
            }
            .alert(
                "profile.photo_error_title",
                isPresented: $mostrarErrorFoto
            ) {
                Button("profile.ok", role: .cancel) {}
            } message: {
                if let errorGuardado {
                    Text(verbatim: errorGuardado)
                } else {
                    Text("profile.photo_error_message")
                }
            }
    }
    private var seccionFotografia: some View {
        Section {
            VStack(spacing: 12) {
                PhotosPicker(
                    selection: $fotoSeleccionada,
                    matching: .images
                ) {
                    VStack(spacing: 12) {
                        ZStack(alignment: .bottomTrailing) {
                            FotoPerfil(
                                foto: fotoTemporal,
                                tamaño: 110
                            )
                            Image(systemName: "camera.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.white)
                                .padding(9)
                                .background(tema.principal)
                                .clipShape(Circle())
                                .overlay {
                                    Circle()
                                        .stroke(
                                            tema.tarjeta,
                                            lineWidth: 3
                                        )
                                }
                        }
                        Text("profile.change_photo")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(tema.principal)
                    }
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(cargandoFoto || guardandoFoto)
                if cargandoFoto {
                    ProgressView("Cargando fotografía...")
                }
                if guardandoFoto {
                    ProgressView("Guardando fotografía...")
                }
                if fotoTemporal != nil {
                    Button(role: .destructive) {
                        fotoSeleccionada = nil
                        fotoTemporal = nil
                    } label: {
                        Label("Eliminar foto de perfil", systemImage: "trash")
                    }
                    .buttonStyle(.borderless)
                    .disabled(cargandoFoto || guardandoFoto)
                }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(tema.tarjeta)
            .listRowSeparator(.hidden)
        } footer: {
            Text("Los cambios se guardarán en la academia al confirmar.")
                .foregroundStyle(tema.textoSecundario)
        }
    }
    private var seccionGuardar: some View {
        Section {
            Button {
                guard puedeGuardar else {
                    return
                }
                mostrarConfirmacionGuardar = true
            } label: {
                Label(
                    "profile.save",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .padding(.horizontal, 12)
                .background(tema.principal)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .opacity(puedeGuardar ? 1 : 0.45)
                .shadow(
                    color: puedeGuardar ? tema.sombra : .clear,
                    radius: 6,
                    x: 0,
                    y: 3
                )
            }
            .buttonStyle(.plain)
            .disabled(!puedeGuardar)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(
                EdgeInsets(
                    top: 8,
                    leading: 0,
                    bottom: 8,
                    trailing: 0
                )
            )
        }
    }
    private var botonCancelar: some View {
        Button("profile.cancel") {
            if hayCambios {
                mostrarConfirmacionCancelar = true
            } else {
                dismiss()
            }
        }
        .foregroundStyle(tema.texto)
        .disabled(guardandoFoto)
    }
    private func cargarDatos() {
        guard accesoPermitido,
              usuarioOriginalID == nil else {
            return
        }
        usuarioOriginalID = usuario.id
        tokenOriginal = sesionUsuario.tokenAcceso
        fotoOriginal = usuario.fotoPerfil
        fotoTemporal = usuario.fotoPerfil
    }
    @MainActor
    private func cargarFotografia(
        _ seleccion: PhotosPickerItem?
    ) async {
        guard let seleccion, accesoPermitido else {
            return
        }
        cargarDatos()
        guard usuarioOriginalID == usuario.id,
              tokenOriginal == sesionUsuario.tokenAcceso else {
            return
        }
        cargandoFoto = true
        errorGuardado = nil
        defer {
            if fotoSeleccionada == seleccion {
                cargandoFoto = false
            }
        }
        do {
            let datos = try await seleccion.loadTransferable(
                type: Data.self
            )
            try Task.checkCancellation()
            guard accesoPermitido,
                  usuarioOriginalID == usuario.id,
                  tokenOriginal == sesionUsuario.tokenAcceso,
                  fotoSeleccionada == seleccion else {
                return
            }
            guard let datos,
                  let imagen = UIImage(data: datos),
                  imagen.size.width > 0,
                  imagen.size.height > 0 else {
                mostrarErrorFoto = true
                return
            }
            let imagenReducida = reducirImagen(
                imagen,
                tamañoMaximo: 800
            )
            guard let fotografia = imagenReducida.jpegData(
                compressionQuality: 0.8
            ) else {
                mostrarErrorFoto = true
                return
            }
            fotoTemporal = fotografia
        } catch {
            if !Task.isCancelled,
               accesoPermitido,
               fotoSeleccionada == seleccion {
                mostrarErrorFoto = true
            }
        }
    }
    private func reducirImagen(
        _ imagen: UIImage,
        tamañoMaximo: CGFloat
    ) -> UIImage {
        let tamañoOriginal = imagen.size
        let proporcion = min(
            tamañoMaximo / max(
                tamañoOriginal.width,
                tamañoOriginal.height
            ),
            1
        )
        let nuevoTamaño = CGSize(
            width: max(1, tamañoOriginal.width * proporcion),
            height: max(1, tamañoOriginal.height * proporcion)
        )
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: nuevoTamaño,
            format: formato
        )
        return renderer.image { contexto in
            contexto.cgContext.setFillColor(UIColor.white.cgColor)
            contexto.cgContext.fill(CGRect(origin: .zero, size: nuevoTamaño))
            imagen.draw(
                in: CGRect(
                    origin: .zero,
                    size: nuevoTamaño
                )
            )
        }
    }
    @MainActor
    private func guardarCambios() {
        guard puedeGuardar else { return }
        if ServicioUsuariosAPI.esVistaPrevia {
            var actualizado = usuario
            actualizado.fotoPerfil = fotoTemporal
            usuario = actualizado
            fotoOriginal = fotoTemporal
            dismiss()
            return
        }
        guard let token = tokenOriginal,
              sesionUsuario.tokenAcceso == token else { return }
        let fotografia = fotoTemporal
        guardandoFoto = true
        errorGuardado = nil
        Task { @MainActor in
            defer { guardandoFoto = false }
            do {
                try await sesionUsuario.guardarFotoPerfil(fotografia)
                guard sesionUsuario.tokenAcceso == token,
                      sesionUsuario.usuarioID == usuarioOriginalID else { return }
                fotoOriginal = fotografia
                dismiss()
            } catch {
                guard sesionUsuario.tokenAcceso == token,
                      sesionUsuario.usuarioID == usuarioOriginalID,
                      !Task.isCancelled else { return }
                errorGuardado = error.localizedDescription
                mostrarErrorFoto = true
            }
        }
    }
}
private func previewCambiarFotoPerfil(
    usuario: Usuario
) -> some View {
    let sesion = SesionUsuario()
    sesion.iniciarSesion(usuario: usuario)
    return NavigationStack {
        CambiarFotoPerfil(usuario: .constant(usuario))
    }
    .environmentObject(sesion)
}
#Preview("Alumno") {
    previewCambiarFotoPerfil(usuario: .ejemplo)
        .preferredColorScheme(.light)
}
#Preview("Profesor") {
    previewCambiarFotoPerfil(usuario: .profesorEjemplo)
}
#Preview("Administrador") {
    previewCambiarFotoPerfil(usuario: .administradorEjemplo)
}
#Preview("Modo oscuro") {
    previewCambiarFotoPerfil(usuario: .ejemplo)
        .preferredColorScheme(.dark)
}
#Preview("Accesibilidad") {
    previewCambiarFotoPerfil(usuario: .ejemplo)
        .environment(\.dynamicTypeSize, .accessibility3)
}
