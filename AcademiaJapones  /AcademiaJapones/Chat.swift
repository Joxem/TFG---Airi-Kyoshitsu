import SwiftUI
import UIKit
import Combine
import UniformTypeIdentifiers
import PhotosUI
import CoreTransferable
import ImageIO
import AVFoundation
import QuickLook

// Evento local emitido únicamente después de una confirmación de lectura de FastAPI.
// No contiene credenciales ni datos del mensaje.
struct AvisoLecturaMensajeria {
    static let nombre = Notification.Name("AiriKyoshitsu.mensajeria.lecturaConfirmada")
    let usuarioID: UUID
    let conversacionID: UUID
    let mensajesNoLeidos: Int
    let totalMensajesNoLeidos: Int?
}

// Adjunto pendiente: el mismo UUID y contenido se conservan hasta confirmar el envío.
private struct AdjuntoPendienteChat {
    let id = UUID()
    let nombre: String
    let contenido: Data
}

// El selector de Fotos entrega archivos temporales: leerlos dentro de la transferencia.
private struct ArchivoGaleriaChat: Transferable {
    let nombre: String
    let datos: Data
    static let maximo = 10 * 1024 * 1024
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { recibido in
            let ext = recibido.file.pathExtension.lowercased()
            guard ["mp4", "mov"].contains(ext) else { throw ErrorAPI.errorHTTP(codigo: 415, detalle: nil) }
            return Self(nombre: "Video-\(UUID().uuidString.prefix(8)).\(ext)", datos: try leerLimitado(recibido.file))
        }
        FileRepresentation(importedContentType: .image) { recibido in
            let datos = try leerLimitado(recibido.file)
            // Convertir también HEIC a JPEG y reducir resolución sin decodificar la imagen completa.
            let opciones: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
            ]
            guard let fuente = CGImageSourceCreateWithData(datos as CFData, nil),
                  let imagen = CGImageSourceCreateThumbnailAtIndex(fuente, 0, opciones as CFDictionary) else { throw ErrorAPI.errorHTTP(codigo: 415, detalle: nil) }
            let salida = NSMutableData()
            guard let destino = CGImageDestinationCreateWithData(salida as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw ErrorAPI.respuestaInvalida
            }
            CGImageDestinationAddImage(destino, imagen, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            guard CGImageDestinationFinalize(destino) else { throw ErrorAPI.respuestaInvalida }
            return Self(nombre: "Foto-\(UUID().uuidString.prefix(8)).jpg", datos: salida as Data)
        }
    }
    private static func leerLimitado(_ url: URL) throws -> Data {
        let archivo = try FileHandle(forReadingFrom: url)
        defer { try? archivo.close() }
        var datos = Data()
        while datos.count <= maximo {
            guard let bloque = try archivo.read(upToCount: min(64 * 1024, maximo + 1 - datos.count)), !bloque.isEmpty else { break }
            datos.append(bloque)
        }
        guard !datos.isEmpty else { throw ErrorAPI.errorHTTP(codigo: 400, detalle: nil) }
        guard datos.count <= maximo else { throw ErrorAPI.errorHTTP(codigo: 413, detalle: nil) }
        return datos
    }
}

// Cámara nativa. El permiso se solicita antes de presentar el controlador.
private struct CamaraAdjuntoChat: UIViewControllerRepresentable {
    let alTerminar: (UIImage?) -> Void
    func makeCoordinator() -> Coordinador { Coordinador(alTerminar: alTerminar) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controlador = UIImagePickerController()
        controlador.sourceType = .camera
        controlador.mediaTypes = [UTType.image.identifier]
        controlador.delegate = context.coordinator
        return controlador
    }
    func updateUIViewController(_ controlador: UIImagePickerController, context: Context) {}
    final class Coordinador: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let alTerminar: (UIImage?) -> Void
        init(alTerminar: @escaping (UIImage?) -> Void) { self.alTerminar = alTerminar }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { alTerminar(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            alTerminar(info[.originalImage] as? UIImage)
        }
    }
}

// Quick Look necesita una URL local. Usar un directorio aleatorio privado, nunca el nombre remoto como ruta.
private final class VistaPreviaAdjuntoChat: Identifiable {
    let id = UUID()
    let url: URL
    private let carpeta: URL
    init(datos: Data, extensionArchivo: String) throws {
        carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("chat-\(UUID().uuidString)", isDirectory: true)
        url = carpeta.appendingPathComponent("adjunto.\(extensionArchivo)")
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
            try datos.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            try? FileManager.default.removeItem(at: carpeta)
            throw error
        }
    }
    deinit { try? FileManager.default.removeItem(at: carpeta) }
}

private struct VisorAdjuntoChat: UIViewControllerRepresentable {
    let archivo: VistaPreviaAdjuntoChat
    func makeCoordinator() -> Coordinador { Coordinador(archivo: archivo) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controlador = QLPreviewController()
        controlador.dataSource = context.coordinator
        return controlador
    }
    func updateUIViewController(_ controlador: QLPreviewController, context: Context) {}
    final class Coordinador: NSObject, QLPreviewControllerDataSource {
        let archivo: VistaPreviaAdjuntoChat
        init(archivo: VistaPreviaAdjuntoChat) { self.archivo = archivo }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { archivo.url as NSURL }
    }
}

// Exportación mediante el selector de Archivos de iOS, sin rutas creadas a partir del nombre remoto.
private struct DocumentoAdjuntoChat: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .jpeg, .png, .plainText, .mpeg4Movie, .quickTimeMovie, .data] }
    let datos: Data
    init(datos: Data) { self.datos = datos }
    init(configuration: ReadConfiguration) throws {
        guard let datos = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.datos = datos
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: datos)
    }
}

struct Mensaje: Identifiable {
    let id: UUID
    let texto: String
    let fecha: Date
    let enviadoPorMi: Bool
    var estaLeido: Bool
    var adjuntoNombre: String? = nil
    var adjuntoTamano: Int? = nil
    init(id: UUID = UUID(), texto: String, fecha: Date, enviadoPorMi: Bool, estaLeido: Bool = false) {
        self.id = id
        self.texto = texto
        self.fecha = fecha
        self.enviadoPorMi = enviadoPorMi
        self.estaLeido = estaLeido
    }
    init(api: RespuestaMensajeChatAPI, usuarioID: UUID) {
        self.init(id: api.id, texto: api.texto, fecha: api.fechaEnvio,
                  enviadoPorMi: api.enviadoPor(usuarioID: usuarioID), estaLeido: api.estaLeido)
        adjuntoNombre = api.adjuntoNombre
        adjuntoTamano = api.adjuntoTamano
    }
}
struct ChatView: View {
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var sesion: SesionUsuario
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reducirMovimiento
    let contacto: Contacto
    private let tema = TemaApp()
    @State private var textoMensaje = ""
    @State private var mensajes: [Mensaje]
    @State private var propietarioToken: String?
    // nil = pendiente de confirmar; false = denegado explícitamente por FastAPI.
    @State private var permisoEnvio: Bool? = nil
    @State private var cargando = false
    @State private var enviando = false
    @State private var hayMas = false
    @State private var sincronizando = false
    @State private var visible = false
    @State private var errorLectura = false
    // Cursor del historial continuo, separado de los envíos confirmados por POST.
    @State private var ultimoCursor: UUID?
    @State private var primerCursor: UUID?
    @State private var historialInicial = false
    @State private var envioPendienteID: UUID?
    @State private var envioPendienteTexto: String?
    @State private var envioPendienteAdjuntoID: UUID?
    private var claveSincronizacion: String? {
        guard visible, scenePhase == .active, sesion.accesoCompleto, !vistaPrevia else { return nil }
        return sesion.tokenAcceso
    }
    @State private var errorCarga = false
    @State private var errorEnvio = false
    @State private var selectorAdjunto = false
    @State private var mostrarGaleria = false
    @State private var elementoGaleria: PhotosPickerItem?
    @State private var cargandoGaleria = false
    @State private var mostrarCamara = false
    @State private var previsualizacion: VistaPreviaAdjuntoChat?
    @State private var tokenSeleccionAdjunto: String?
    @State private var adjuntoPendiente: AdjuntoPendienteChat?
    @State private var errorAdjunto = false
    @State private var detalleErrorAdjunto = ""
    @State private var descargando = false
    @State private var documentoDescarga: DocumentoAdjuntoChat?
    @State private var nombreDescarga = ""
    @State private var tipoDescarga: UTType = .data
    @State private var exportarAdjunto = false
    @State private var errorDescarga = false
    @State private var errorPrevisualizacion = false
    private var vistaPrevia: Bool { ServicioUsuariosAPI.esVistaPrevia }
    private var sesionValida: Bool {
        propietarioToken != nil && propietarioToken == sesion.tokenAcceso && sesion.accesoCompleto
    }
    @State private var escribiendo = false
    @State private var componiendoTexto = false
    init(contacto: Contacto) {
        self.contacto = contacto
        _mensajes = State(
            initialValue: ServicioUsuariosAPI.esVistaPrevia && contacto.fechaUltimoMensaje != nil
                ? Self.mensajesEjemplo()
                : []
        )
    }
    private var colorChats: Color {
        colorScheme == .dark
            ? Color(red: 0.79, green: 0.64, blue: 0.79)
            : Color(red: 0.56, green: 0.38, blue: 0.56)
    }
    private var mensajesOrdenados: [Mensaje] {
        guard vistaPrevia || sesionValida else { return [] }
        return mensajes.sorted {
            if $0.fecha == $1.fecha { return $0.id.uuidString < $1.id.uuidString }
            return $0.fecha < $1.fecha
        }
    }
    private var textoLimpio: String {
        textoMensaje.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
    private var puedeEnviar: Bool {
        (!textoLimpio.isEmpty || adjuntoPendiente != nil) &&
            textoLimpio.unicodeScalars.count <= ServicioMensajeriaAPI.longitudMaximaMensaje &&
            !textoLimpio.unicodeScalars.contains(where: { $0.value == 0 }) &&
            !componiendoTexto && !enviando && !cargando && !cargandoGaleria && (vistaPrevia || (sesionValida && permisoEnvio == true))
    }
    var body: some View {
        vistaConNavegacion
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: claveSincronizacion) { await sincronizarMientrasVisible() }
            .fileImporter(isPresented: $selectorAdjunto,
                          allowedContentTypes: [.pdf, .jpeg, .png, .plainText, .mpeg4Movie, .quickTimeMovie],
                          allowsMultipleSelection: false) { resultado in
                seleccionarAdjunto(resultado)
            }
            .photosPicker(isPresented: $mostrarGaleria, selection: $elementoGaleria,
                          matching: .any(of: [.images, .videos]), preferredItemEncoding: .compatible)
            .task(id: elementoGaleria) {
                if let elemento = elementoGaleria { await importarGaleria(elemento) }
            }
            .sheet(isPresented: $mostrarCamara, onDismiss: { tokenSeleccionAdjunto = nil }) {
                CamaraAdjuntoChat { imagen in
                    mostrarCamara = false
                    recibirFotoCamara(imagen)
                }.ignoresSafeArea()
            }
            .sheet(item: $previsualizacion) { archivo in
                NavigationStack {
                    VisorAdjuntoChat(archivo: archivo)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("chat.close") { previsualizacion = nil } } }
                }
            }
            .onChange(of: sesion.tokenAcceso) { _, _ in previsualizacion = nil; mostrarCamara = false; mostrarGaleria = false; elementoGaleria = nil }
            .fileExporter(isPresented: $exportarAdjunto, document: documentoDescarga,
                          contentType: tipoDescarga, defaultFilename: nombreDescarga) { resultado in
                documentoDescarga = nil
                if case .failure = resultado, sesionValida { errorDescarga = true }
            }
            .alert("chat.attachment_preview_error", isPresented: $errorPrevisualizacion) {
                Button("chat.close", role: .cancel) { }
            }
            .alert("chat.attachment_download_error", isPresented: $errorDescarga) {
                Button("chat.close", role: .cancel) { }
            }
            .alert("chat.attachment_error_title", isPresented: $errorAdjunto) {
                Button("chat.close", role: .cancel) { }
            } message: {
                Text(verbatim: detalleErrorAdjunto)
            }
            .alert("chat.send_error", isPresented: $errorEnvio) {
                Button("chat.close", role: .cancel) { }
            }
    }
    private var vistaConNavegacion: some View {
        contenidoPrincipal
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                tema.degradadoFondo
                    .ignoresSafeArea()
            }
            .navigationTitle(Text(verbatim: contacto.nombre))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(tema.tarjeta, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(tema.principal)
            .toolbar {
                if !dynamicTypeSize.isAccessibilitySize {
                    ToolbarItem(placement: .principal) {
                        cabeceraContacto
                    }
                }
            }
    }
    private var contenidoPrincipal: some View {
        VStack(spacing: 0) {
            if cargando && mensajesOrdenados.isEmpty {
                ProgressView().padding()
            }
            if errorCarga {
                VStack(spacing: 8) {
                    Text("chat.load_error")
                    Button("chat.retry") { Task { await cargarHistorial() } }
                }
                .padding()
            }
            historialMensajes
            if (descargando || cargandoGaleria) && sesionValida { ProgressView().padding(6) }
            if errorLectura && sesionValida {
                Text("chat.read_sync_error")
                    .font(.footnote)
                    .foregroundStyle(tema.textoSecundario)
                    .padding(6)
            }
            if !vistaPrevia && sesionValida && permisoEnvio == false && !cargando && !errorCarga {
                Label("chat.read_only", systemImage: "lock")
                    .font(.footnote).foregroundStyle(tema.textoSecundario).padding(10)
            }
            if !vistaPrevia && sesionValida && permisoEnvio == nil && !cargando && !errorCarga {
                ProgressView().padding(6)
            }
            if let adjunto = adjuntoPendiente, sesionValida {
                HStack {
                    Image(systemName: "paperclip")
                    Text(verbatim: adjunto.nombre).lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        adjuntoPendiente = nil
                    } label: { Image(systemName: "xmark.circle") }
                    .accessibilityLabel(Text("chat.attachment_remove"))
                }
                .font(.subheadline)
                .padding(12)
                .disabled(enviando || cargando || permisoEnvio != true)
            }
            // Una consulta de red no debe interrumpir la composición del teclado IME.
            barraEscritura
        }
    }
    private var cabeceraContacto: some View {
        HStack(spacing: 10) {
            AvatarContacto(
                contacto: contacto,
                tamaño: 36
            )
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: contacto.nombre)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tema.texto)
                    .lineLimit(1)
                Text(contacto.tipo.titulo)
                    .font(.caption)
                    .foregroundStyle(tema.textoSecundario)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
    private var historialMensajes: some View {
        let ordenados = mensajesOrdenados
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 8) {
                    if hayMas && sesionValida {
                        Button("chat.load_older") { Task { await cargarHistorial(anteriores: true) } }
                            .disabled(sincronizando || enviando)
                            .padding(8)
                    }
                    listadoMensajes(ordenados)
                }
            }
            .refreshable { await cargarHistorial() }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: ordenados.last?.id) { _, nuevoID in
                if let nuevoID {
                    desplazarAlMensaje(
                        nuevoID,
                        proxy: proxy
                    )
                }
            }
            .onChange(of: escribiendo) { _, activo in
                if activo, let ultimo = ordenados.last {
                    desplazarAlMensaje(
                        ultimo.id,
                        proxy: proxy
                    )
                }
            }
        }
    }
    private func listadoMensajes(
        _ mensajes: [Mensaje]
    ) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(
                Array(mensajes.enumerated()),
                id: \.element.id
            ) { indice, mensaje in
                if necesitaSeparador(
                    indice: indice,
                    mensajes: mensajes
                ) {
                    separadorFecha(mensaje.fecha)
                        .padding(.top, indice == 0 ? 0 : 10)
                        .padding(.bottom, 4)
                }
                BurbujaMensaje(
                    mensaje: mensaje,
                    tema: tema,
                    alDescargar: accionAdjunto(mensaje),
                    alPrevisualizar: accionAdjunto(mensaje, previsualizar: true)
                )
                .id(mensaje.id)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: 650)
        .frame(maxWidth: .infinity)
    }
    // Las acciones de la burbuja devuelven Void, no una Task.
    @MainActor private func accionAdjunto(
        _ mensaje: Mensaje,
        previsualizar: Bool = false
    ) -> (() -> Void)? {
        guard mensaje.adjuntoNombre != nil, sesionValida,
              !descargando, !exportarAdjunto else { return nil }
        return {
            _ = Task<Void, Never> { @MainActor in
                await descargarAdjunto(mensaje, previsualizar: previsualizar)
            }
        }
    }

    private func necesitaSeparador(
        indice: Int,
        mensajes: [Mensaje]
    ) -> Bool {
        guard indice > 0 else {
            return true
        }
        return !Calendar.current.isDate(
            mensajes[indice].fecha,
            inSameDayAs: mensajes[indice - 1].fecha
        )
    }
    private func separadorFecha(
        _ fecha: Date
    ) -> some View {
        Text(
            verbatim: FechaChat.texto(
                para: fecha,
                idioma: locale.identifier
            )
        )
        .font(.caption)
        .fontWeight(.medium)
        .foregroundStyle(tema.textoSecundario)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(tema.tarjeta)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(
                    tema.borde,
                    lineWidth: 1
                )
        }
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(.isHeader)
    }
    private func desplazarAlMensaje(
        _ mensajeID: UUID,
        proxy: ScrollViewProxy
    ) {
        if reducirMovimiento {
            proxy.scrollTo(
                mensajeID,
                anchor: .bottom
            )
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(
                    mensajeID,
                    anchor: .bottom
                )
            }
        }
    }
    private var barraEscritura: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(tema.borde)
                .frame(height: 1)
                .accessibilityHidden(true)
            contenidoBarraEscritura
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
        }
        .background(tema.tarjeta)
    }
    private var contenidoBarraEscritura: some View {
        let distribucion = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
        return distribucion {
            if dynamicTypeSize.isAccessibilitySize {
                campoMensaje
                HStack(spacing: 12) {
                    botonAdjuntar
                    Spacer(minLength: 0)
                    botonEnviar
                }
            } else {
                botonAdjuntar
                campoMensaje
                botonEnviar
            }
        }
    }
    private var botonAdjuntar: some View {
        // El menú nativo se ancla al botón +, no a la vista completa del chat.
        Menu {
            Button {
                tokenSeleccionAdjunto = sesion.tokenAcceso
                mostrarGaleria = true
            } label: {
                Label("chat.attachment_gallery", systemImage: "photo.on.rectangle")
            }
            Button {
                Task<Void, Never> { @MainActor in await abrirCamara() }
            } label: {
                Label("chat.attachment_camera", systemImage: "camera")
            }
            Button {
                tokenSeleccionAdjunto = sesion.tokenAcceso
                selectorAdjunto = true
            } label: {
                Label("chat.attachment_files", systemImage: "folder")
            }
        } label: {
            ZStack {
                Circle()
                    .fill(colorChats.opacity(0.10))
                    .frame(width: 40, height: 40)
                Image(systemName: "plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(colorChats)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(vistaPrevia || !sesionValida || permisoEnvio != true || enviando || cargando || componiendoTexto || cargandoGaleria || adjuntoPendiente != nil)
        .opacity(vistaPrevia ? 0.45 : 1)
        .accessibilityLabel(Text("chat.attach"))
    }
    private var campoMensaje: some View {
        ZStack(alignment: .topLeading) {
            if textoMensaje.isEmpty && !componiendoTexto {
                Text("message.type_a_message")
                    .font(.body)
                    .foregroundStyle(tema.textoSecundario)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            CampoComposicionChat(
                texto: $textoMensaje,
                escribiendo: $escribiendo,
                componiendo: $componiendoTexto,
                color: tema.texto,
                etiqueta: String(localized: "message.type_a_message", locale: locale),
                editable: vistaPrevia || (sesionValida && permisoEnvio != false && !enviando)
            )
            // Reiniciar el editor únicamente al cambiar de sesión, no al recibir mensajes.
            .id(propietarioToken)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tema.fondo)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(
                    escribiendo
                        ? colorChats.opacity(0.65)
                        : tema.borde,
                    lineWidth: 1
                )
        }
    }
    private var botonEnviar: some View {
        Button {
            enviarMensaje()
        } label: {
            ZStack {
                Circle()
                    .fill(
                        puedeEnviar
                            ? tema.principal
                            : tema.destacado
                    )
                    .frame(width: 44, height: 44)
                Image(systemName: "arrow.up")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(
                        puedeEnviar
                            ? Color.white
                            : tema.textoSecundario
                    )
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!puedeEnviar)
        .accessibilityLabel(Text("chat.send"))
    }
    private func enviarMensaje() {
        guard puedeEnviar else { return }
        let texto = textoLimpio
        if vistaPrevia {
            mensajes.append(Mensaje(texto: texto, fecha: Date(), enviadoPorMi: true))
            textoMensaje = ""
            return
        }
        let adjunto = adjuntoPendiente
        Task { await enviarMensajeReal(texto, adjunto: adjunto) }
    }
    @MainActor private func sincronizarMientrasVisible() async {
        guard let token = claveSincronizacion else { return }
        while !Task.isCancelled, claveSincronizacion == token {
            await cargarHistorial()
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }
    @MainActor private func reiniciarHistorial(token: String?) {
        mensajes = []; textoMensaje = ""; componiendoTexto = false; escribiendo = false; permisoEnvio = nil; hayMas = false
        propietarioToken = token; cargando = false; enviando = false; sincronizando = false
        ultimoCursor = nil; primerCursor = nil; historialInicial = false
        envioPendienteID = nil; envioPendienteTexto = nil; envioPendienteAdjuntoID = nil
        adjuntoPendiente = nil; tokenSeleccionAdjunto = nil; selectorAdjunto = false; errorAdjunto = false; detalleErrorAdjunto = ""
        documentoDescarga = nil; exportarAdjunto = false; descargando = false; errorDescarga = false
        nombreDescarga = ""; tipoDescarga = .data
        previsualizacion = nil; errorPrevisualizacion = false; mostrarGaleria = false; mostrarCamara = false; elementoGaleria = nil; cargandoGaleria = false
        errorCarga = false; errorEnvio = false; errorLectura = false
    }
    // Sustituye mensajes conocidos y añade los nuevos sin perder páginas anteriores.
    @MainActor private func integrar(_ pagina: [RespuestaMensajeChatAPI], usuarioID: UUID) {
        guard !pagina.isEmpty else { return }
        var porID = Dictionary(uniqueKeysWithValues: mensajes.map { ($0.id, $0) })
        for api in pagina {
            var mensaje = Mensaje(api: api, usuarioID: usuarioID)
            // Una respuesta anterior no debe deshacer una lectura ya confirmada.
            if porID[api.id]?.estaLeido == true { mensaje.estaLeido = true }
            porID[api.id] = mensaje
            if api.id == envioPendienteID && api.remitenteID == usuarioID {
                // No borrar otro borrador si el usuario lo modificó tras un fallo de red.
                if adjuntoPendiente?.id == envioPendienteAdjuntoID {
                    if !componiendoTexto && textoLimpio == envioPendienteTexto {
                        textoMensaje = ""
                    }
                    // Un archivo confirmado no debe volver a enviarse con el nuevo borrador.
                    adjuntoPendiente = nil
                }
                envioPendienteID = nil; envioPendienteTexto = nil; envioPendienteAdjuntoID = nil
                errorEnvio = false; errorAdjunto = false
            }
        }
        mensajes = Array(porID.values)
    }
    @MainActor private func cargarHistorial(anteriores: Bool = false) async {
        guard visible, !vistaPrevia, scenePhase == .active else { return }
        guard let token = sesion.tokenAcceso, let usuarioID = sesion.usuarioID,
              let cid = contacto.conversacionID, sesion.accesoCompleto else {
            reiniciarHistorial(token: nil); return
        }
        if propietarioToken != token { reiniciarHistorial(token: token) }
        guard !sincronizando, !enviando else { return }
        sincronizando = true
        cargando = !historialInicial || anteriores
        defer {
            if propietarioToken == token { cargando = false; sincronizando = false }
        }
        do {
            // Las dos rutas comprueban por separado la autorización en FastAPI.
            // Iniciar ambas peticiones en paralelo, pero validar el contacto antes de
            // incorporar mensajes a la interfaz.
            if anteriores && primerCursor == nil { return }
            let cursorConsulta: CursorMensajesAPI? = anteriores
                ? primerCursor.map { .antesDe($0) }
                : ultimoCursor.map { .despuesDe($0) }
            async let detallePendiente = ServicioMensajeriaAPI.consultarConversacion(id: cid, token: token)
            async let paginaPendiente = ServicioMensajeriaAPI.listarMensajes(conversacionID: cid,
                limite: 50, cursor: cursorConsulta, token: token)
            let detalle = try await detallePendiente
            guard lecturaActiva(token) else { return }
            guard detalle.contacto.id == contacto.id else { throw ErrorAPI.respuestaInvalida }
            permisoEnvio = detalle.puedeEnviar
            let pagina = try await paginaPendiente
            guard lecturaActiva(token) else { return }
            integrar(pagina.mensajes, usuarioID: usuarioID)
            if anteriores {
                if let primero = pagina.mensajes.first?.id { primerCursor = primero }
                hayMas = pagina.hayMas
            } else if ultimoCursor != nil {
                // No avanzar desde el identificador de un POST: podría haber mensajes intermedios.
                if let ultimo = pagina.mensajes.last?.id { ultimoCursor = ultimo }
                var quedanNuevos = pagina.hayMas && !pagina.mensajes.isEmpty
                // La primera página ya se obtuvo en paralelo con el detalle (máximo 5 por ciclo).
                for _ in 0..<4 {
                    guard quedanNuevos, let actual = ultimoCursor else { break }
                    let siguiente = try await ServicioMensajeriaAPI.listarMensajes(conversacionID: cid, limite: 50,
                        cursor: .despuesDe(actual), token: token)
                    guard lecturaActiva(token) else { return }
                    integrar(siguiente.mensajes, usuarioID: usuarioID)
                    guard let ultimo = siguiente.mensajes.last?.id else { break }
                    ultimoCursor = ultimo
                    quedanNuevos = siguiente.hayMas
                }
            } else {
                ultimoCursor = pagina.mensajes.last?.id
                primerCursor = pagina.mensajes.first?.id
                hayMas = pagina.hayMas
                historialInicial = true
            }
            cargando = false
            errorCarga = false
            await actualizarLecturas(cid: cid, token: token)
        } catch {
            guard lecturaActiva(token) else { return }
            // Un fallo de red o de historial no constituye una denegación de permiso.
            // Se bloquea temporalmente el envío hasta que FastAPI confirme el estado.
            permisoEnvio = nil; errorCarga = true
        }
    }
    // Se confirman únicamente mensajes recibidos que ya forman parte del historial cargado.
    // Los mensajes antiguos no cargados conservan su condición de no leídos.
    @MainActor private func actualizarLecturas(cid: UUID, token: String) async {
        guard lecturaActiva(token) else { return }
        do {
            let recibidos = mensajes.filter { !$0.enviadoPorMi && !$0.estaLeido }.map(\.id)
            for inicio in stride(from: 0, to: recibidos.count, by: ServicioMensajeriaAPI.maximoMensajesPorLectura) {
                guard lecturaActiva(token) else { return }
                let lote = Array(recibidos[inicio..<min(inicio + ServicioMensajeriaAPI.maximoMensajesPorLectura, recibidos.count)])
                let lectura = try await ServicioMensajeriaAPI.marcarMensajesLeidos(conversacionID: cid, mensajeIDs: lote, token: token)
                // La lectura ya se confirmó: avisar incluso si se acaba de cerrar el chat,
                // pero nunca actualizar los contadores de una sesión diferente.
                guard sesionValida, sesion.tokenAcceso == token,
                      let usuarioID = sesion.usuarioID else { return }
                if let indice = sesion.cacheConversacionesMensajeria?.firstIndex(where: { $0.id == cid }) {
                    sesion.cacheConversacionesMensajeria?[indice].mensajesNoLeidos = max(0, lectura.mensajesNoLeidos)
                }
                if let total = lectura.totalMensajesNoLeidos {
                    sesion.cacheTotalMensajeria = max(0, total)
                }
                NotificationCenter.default.post(name: AvisoLecturaMensajeria.nombre,
                    object: AvisoLecturaMensajeria(usuarioID: usuarioID, conversacionID: cid,
                        mensajesNoLeidos: max(0, lectura.mensajesNoLeidos),
                        totalMensajesNoLeidos: lectura.totalMensajesNoLeidos))
                guard lecturaActiva(token) else { return }
                aplicarLeidos(Set(lote))
            }
            let enviados = mensajes.filter { $0.enviadoPorMi && !$0.estaLeido }.map(\.id)
            for inicio in stride(from: 0, to: enviados.count, by: ServicioMensajeriaAPI.maximoMensajesPorLectura) {
                guard lecturaActiva(token) else { return }
                let lote = Array(enviados[inicio..<min(inicio + ServicioMensajeriaAPI.maximoMensajesPorLectura, enviados.count)])
                let estado = try await ServicioMensajeriaAPI.consultarEstadoMensajes(conversacionID: cid, mensajeIDs: lote, token: token)
                guard lecturaActiva(token) else { return }
                aplicarLeidos(Set(estado.mensajes.filter { $0.fechaLectura != nil }.map(\.id)))
            }
            errorLectura = false
        } catch {
            // Un fallo de confirmación no bloquea la escritura; se reintenta en la siguiente consulta.
            if lecturaActiva(token) { errorLectura = true }
        }
    }
    @MainActor private func lecturaActiva(_ token: String) -> Bool {
        !Task.isCancelled && visible && scenePhase == .active && sesionValida && sesion.tokenAcceso == token
    }
    @MainActor private func aplicarLeidos(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        mensajes = mensajes.map { original in
            var mensaje = original
            if ids.contains(mensaje.id) { mensaje.estaLeido = true }
            return mensaje
        }
    }
    @MainActor private func enviarMensajeReal(_ texto: String, adjunto: AdjuntoPendienteChat?) async {
        guard puedeEnviar, texto == textoLimpio, adjunto?.id == adjuntoPendiente?.id,
              let token = sesion.tokenAcceso, let usuarioID = sesion.usuarioID,
              let cid = contacto.conversacionID else { return }
        let mismoBorrador = envioPendienteTexto == texto && envioPendienteAdjuntoID == adjunto?.id
        let identificador = (mismoBorrador ? envioPendienteID : nil) ?? UUID()
        envioPendienteID = identificador; envioPendienteTexto = texto; envioPendienteAdjuntoID = adjunto?.id
        enviando = true
        defer { if propietarioToken == token { enviando = false } }
        do {
            let respuesta: RespuestaMensajeChatAPI
            if let adjunto {
                respuesta = try await ServicioMensajeriaAPI.enviarAdjunto(conversacionID: cid,
                    idMensaje: identificador, nombre: adjunto.nombre, contenido: adjunto.contenido,
                    texto: texto, token: token)
            } else {
                respuesta = try await ServicioMensajeriaAPI.enviarMensaje(conversacionID: cid, texto: texto,
                    idMensaje: identificador, token: token)
            }
            guard !Task.isCancelled, sesionValida, sesion.tokenAcceso == token else { return }
            integrar([respuesta], usuarioID: usuarioID)
        } catch {
            guard !Task.isCancelled, sesionValida, sesion.tokenAcceso == token,
                  envioPendienteID == identificador else { return }
            if adjunto != nil { mostrarErrorAdjunto(error) } else { errorEnvio = true }
        }
    }
    // La interfaz muestra el motivo verificable, no presupone que el formato sea incorrecto.
    @MainActor private func mostrarErrorAdjunto(_ error: Error, mostrarCodigo: Bool = true) {
        let clave: String
        var codigo: Int? = nil
        if let api = error as? ErrorAPI {
            switch api {
            case .errorHTTP(let estado, _):
                codigo = estado
                switch estado {
                case 400: clave = "chat.attachment_invalid"
                case 401, 403: clave = "chat.attachment_permission"
                case 404, 405: clave = "chat.attachment_endpoint"
                case 409: clave = "chat.attachment_conflict"
                case 413: clave = "chat.attachment_size"
                case 415: clave = "chat.attachment_format"
                case 422: clave = "chat.attachment_request"
                default: clave = "chat.attachment_server"
                }
            case .decodificacion, .respuestaInvalida: clave = "chat.attachment_response"
            case .urlInvalida: clave = "chat.attachment_endpoint"
            case .conexion: clave = "chat.attachment_connection"
            }
        } else if error is URLError {
            clave = "chat.attachment_connection"
        } else {
            clave = "chat.attachment_selection"
        }
        detalleErrorAdjunto = String(localized: String.LocalizationValue(clave), locale: locale)
        if mostrarCodigo, let codigo { detalleErrorAdjunto += " (HTTP \(codigo))" }
        errorAdjunto = true
    }
    @MainActor private func seleccionarAdjunto(_ resultado: Result<[URL], Error>) {
        defer { tokenSeleccionAdjunto = nil }
        guard sesionValida, tokenSeleccionAdjunto == sesion.tokenAcceso, permisoEnvio == true else { return }
        do {
            guard let url = try resultado.get().first else { return }
            let acceso = url.startAccessingSecurityScopedResource()
            defer { if acceso { url.stopAccessingSecurityScopedResource() } }
            let archivo = try FileHandle(forReadingFrom: url)
            defer { try? archivo.close() }
            let maximo = ServicioMensajeriaAPI.tamanoMaximoAdjunto
            // Leer hasta EOF o hasta superar el límite; una lectura puede devolver menos bytes.
            var datos = Data()
            while datos.count <= maximo {
                let restantes = maximo + 1 - datos.count
                guard let bloque = try archivo.read(upToCount: min(64 * 1024, restantes)),
                      !bloque.isEmpty else { break }
                datos.append(bloque)
            }
            guard !datos.isEmpty else {
                mostrarErrorAdjunto(ErrorAPI.errorHTTP(codigo: 400, detalle: nil), mostrarCodigo: false); return
            }
            guard datos.count <= maximo else {
                mostrarErrorAdjunto(ErrorAPI.errorHTTP(codigo: 413, detalle: nil), mostrarCodigo: false); return
            }
            let nombre = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
            guard ["pdf", "png", "jpg", "jpeg", "txt", "mp4", "mov"].contains(url.pathExtension.lowercased()) else {
                mostrarErrorAdjunto(ErrorAPI.errorHTTP(codigo: 415, detalle: nil), mostrarCodigo: false); return
            }
            guard !nombre.isEmpty, nombre.unicodeScalars.count <= 180 else {
                mostrarErrorAdjunto(ErrorAPI.errorHTTP(codigo: 400, detalle: nil), mostrarCodigo: false); return
            }
            adjuntoPendiente = AdjuntoPendienteChat(nombre: nombre, contenido: datos)
        } catch {
            let nsError = error as NSError
            if !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) {
                mostrarErrorAdjunto(error, mostrarCodigo: false)
            }
        }
    }

    @MainActor private func importarGaleria(_ elemento: PhotosPickerItem) async {
        guard sesionValida, let token = tokenSeleccionAdjunto, token == sesion.tokenAcceso, permisoEnvio == true else { return }
        cargandoGaleria = true
        defer {
            if propietarioToken == token { cargandoGaleria = false; elementoGaleria = nil; tokenSeleccionAdjunto = nil }
        }
        do {
            guard let archivo = try await elemento.loadTransferable(type: ArchivoGaleriaChat.self) else { throw ErrorAPI.errorHTTP(codigo: 415, detalle: nil) }
            guard !Task.isCancelled, sesionValida, token == sesion.tokenAcceso, permisoEnvio == true else { return }
            guard (1...ServicioMensajeriaAPI.tamanoMaximoAdjunto).contains(archivo.datos.count) else { throw ErrorAPI.errorHTTP(codigo: 413, detalle: nil) }
            adjuntoPendiente = AdjuntoPendienteChat(nombre: archivo.nombre, contenido: archivo.datos)
        } catch {
            guard !Task.isCancelled, sesionValida, token == sesion.tokenAcceso else { return }
            mostrarErrorAdjunto(error, mostrarCodigo: false)
        }
    }

    @MainActor private func abrirCamara() async {
        guard sesionValida, let token = sesion.tokenAcceso, permisoEnvio == true else { return }
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            detalleErrorAdjunto = String(localized: "chat.camera_unavailable", locale: locale); errorAdjunto = true; return
        }
        guard let descripcion = Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String, !descripcion.isEmpty else {
            detalleErrorAdjunto = String(localized: "chat.camera_configuration", locale: locale); errorAdjunto = true; return
        }
        let autorizado: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: autorizado = true
        case .notDetermined: autorizado = await AVCaptureDevice.requestAccess(for: .video)
        default: autorizado = false
        }
        guard sesionValida, token == sesion.tokenAcceso, permisoEnvio == true, visible else { return }
        guard autorizado else {
            detalleErrorAdjunto = String(localized: "chat.camera_denied", locale: locale); errorAdjunto = true; return
        }
        tokenSeleccionAdjunto = token; mostrarCamara = true
    }

    @MainActor private func recibirFotoCamara(_ imagen: UIImage?) {
        defer { tokenSeleccionAdjunto = nil }
        guard let imagen, sesionValida, tokenSeleccionAdjunto == sesion.tokenAcceso, permisoEnvio == true else { return }
        let proporcion = min(1, 2048 / max(1, max(imagen.size.width, imagen.size.height)))
        let tamano = CGSize(width: imagen.size.width * proporcion, height: imagen.size.height * proporcion)
        let formato = UIGraphicsImageRendererFormat(); formato.scale = 1; formato.opaque = true
        let datos = UIGraphicsImageRenderer(size: tamano, format: formato).jpegData(withCompressionQuality: 0.85) { _ in
            imagen.draw(in: CGRect(origin: .zero, size: tamano))
        }
        guard (1...ServicioMensajeriaAPI.tamanoMaximoAdjunto).contains(datos.count) else {
            mostrarErrorAdjunto(ErrorAPI.errorHTTP(codigo: 413, detalle: nil), mostrarCodigo: false); return
        }
        adjuntoPendiente = AdjuntoPendienteChat(nombre: "Foto-\(UUID().uuidString.prefix(8)).jpg", contenido: datos)
    }

    @MainActor private func descargarAdjunto(_ mensaje: Mensaje, previsualizar: Bool = false) async {
        guard sesionValida, !descargando, !exportarAdjunto,
              let token = sesion.tokenAcceso, let cid = contacto.conversacionID,
              let nombre = mensaje.adjuntoNombre, let tamano = mensaje.adjuntoTamano,
              (1...ServicioMensajeriaAPI.tamanoMaximoAdjunto).contains(tamano) else { return }
        // No escribir en disco una ruta construida con un nombre procedente del servidor.
        guard !nombre.isEmpty, !nombre.contains("/"), !nombre.contains("\\"),
              nombre.rangeOfCharacter(from: .controlCharacters) == nil else {
            if previsualizar { errorPrevisualizacion = true } else { errorDescarga = true }; return
        }
        let ext = (nombre as NSString).pathExtension.lowercased()
        guard ["pdf", "png", "jpg", "jpeg", "txt", "mp4", "mov"].contains(ext),
              let tipo = UTType(filenameExtension: ext) else { if previsualizar { errorPrevisualizacion = true } else { errorDescarga = true }; return }
        descargando = true
        defer { if propietarioToken == token { descargando = false } }
        do {
            let datos = try await ServicioMensajeriaAPI.descargarAdjunto(conversacionID: cid, mensajeID: mensaje.id, token: token)
            guard !Task.isCancelled, sesionValida, sesion.tokenAcceso == token, visible else { return }
            guard datos.count == tamano else { throw ErrorAPI.respuestaInvalida }
            if previsualizar {
                let archivo = try VistaPreviaAdjuntoChat(datos: datos, extensionArchivo: ext)
                guard QLPreviewController.canPreview(archivo.url as NSURL) else { throw ErrorAPI.respuestaInvalida }
                previsualizacion = archivo
                return
            }
            documentoDescarga = DocumentoAdjuntoChat(datos: datos)
            tipoDescarga = tipo
            nombreDescarga = nombre
            exportarAdjunto = true
        } catch {
            guard !Task.isCancelled, sesionValida, sesion.tokenAcceso == token, visible else { return }
            if previsualizar { errorPrevisualizacion = true } else { errorDescarga = true }
        }
    }
    private static func mensajesEjemplo() -> [Mensaje] {
        let ahora = Date()
        let calendario = Calendar.current
        return [
            Mensaje(
                texto: "Mensaje de hace un mes",
                fecha: calendario.date(
                    byAdding: .month,
                    value: -1,
                    to: ahora
                ) ?? ahora,
                enviadoPorMi: false
            ),
            Mensaje(
                texto: "Mensaje de anteayer",
                fecha: calendario.date(
                    byAdding: .day,
                    value: -2,
                    to: ahora
                ) ?? ahora,
                enviadoPorMi: true
            ),
            Mensaje(
                texto: "Mensaje de ayer",
                fecha: calendario.date(
                    byAdding: .day,
                    value: -1,
                    to: ahora
                ) ?? ahora,
                enviadoPorMi: false
            ),
            Mensaje(
                texto: "Mensaje de hoy",
                fecha: ahora,
                enviadoPorMi: true
            ),
            Mensaje(
                texto: "こんにちは！",
                fecha: ahora.addingTimeInterval(-3600),
                enviadoPorMi: false
            ),
            Mensaje(
                texto: "こんにちは！明日の授業について質問があります。",
                fecha: ahora.addingTimeInterval(-3500),
                enviadoPorMi: true
            ),
            Mensaje(
                texto: "もちろんです！何でも聞いてください 😊",
                fecha: ahora.addingTimeInterval(-3400),
                enviadoPorMi: false
            )
        ]
    }
}
// UITextView conserva el texto marcado por el teclado hasta que se confirma.
// La tecla de retorno inserta un salto de línea; solo la flecha envía el mensaje.
private struct CampoComposicionChat: UIViewRepresentable {
    @Binding var texto: String
    @Binding var escribiendo: Bool
    @Binding var componiendo: Bool
    let color: Color
    let etiqueta: String
    let editable: Bool
    @Environment(\.dynamicTypeSize) private var tamanoDinamico

    init(texto: Binding<String>, escribiendo: Binding<Bool>, componiendo: Binding<Bool>,
         color: Color, etiqueta: String, editable: Bool) {
        _texto = texto
        _escribiendo = escribiendo
        _componiendo = componiendo
        self.color = color
        self.etiqueta = etiqueta
        self.editable = editable
    }

    func makeCoordinator() -> Coordinador { Coordinador(self) }

    func makeUIView(context: Context) -> UITextView {
        let vista = UITextView()
        vista.backgroundColor = .clear
        vista.textContainerInset = .zero
        vista.textContainer.lineFragmentPadding = 0
        vista.isScrollEnabled = true
        vista.showsVerticalScrollIndicator = false
        vista.adjustsFontForContentSizeCategory = true
        vista.font = .preferredFont(forTextStyle: .body)
        vista.autocapitalizationType = .sentences
        vista.returnKeyType = .default
        vista.isEditable = editable
        vista.textColor = UIColor(color)
        vista.accessibilityLabel = etiqueta
        vista.text = texto
        context.coordinator.tamanoAnterior = tamanoDinamico
        vista.delegate = context.coordinator
        return vista
    }

    func updateUIView(_ vista: UITextView, context: Context) {
        let coordinador = context.coordinator
        coordinador.campo = self
        coordinador.actualizando = true
        defer { coordinador.actualizando = false }
        // No reasignar texto, selección o foco mientras el IME mantiene caracteres marcados.
        if vista.markedTextRange == nil && vista.text != texto {
            vista.text = texto
        }
        if vista.textColor != UIColor(color) { vista.textColor = UIColor(color) }
        if vista.accessibilityLabel != etiqueta { vista.accessibilityLabel = etiqueta }
        if vista.isEditable != editable { vista.isEditable = editable }
        // El cambio de tamaño dinámico también invalida la altura propuesta por SwiftUI.
        if coordinador.tamanoAnterior != tamanoDinamico {
            coordinador.tamanoAnterior = tamanoDinamico
            vista.font = .preferredFont(forTextStyle: .body)
            vista.invalidateIntrinsicContentSize()
        }
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinador) {
        // No permitir callbacks del editor de una sesión que ya se ha cerrado.
        uiView.delegate = nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let ancho = proposal.width, ancho > 0 else { return nil }
        let linea = ceil(uiView.font?.lineHeight ?? UIFont.preferredFont(forTextStyle: .body).lineHeight)
        let natural = uiView.sizeThatFits(CGSize(width: ancho, height: .greatestFiniteMagnitude)).height
        return CGSize(width: ancho, height: min(max(natural, linea), 4 * linea))
    }

    final class Coordinador: NSObject, UITextViewDelegate {
        var campo: CampoComposicionChat
        var actualizando = false
        var tamanoAnterior: DynamicTypeSize?
        init(_ campo: CampoComposicionChat) { self.campo = campo }

        private func sincronizar(_ vista: UITextView) {
            guard !actualizando else { return }
            let marcado = vista.markedTextRange != nil
            if campo.componiendo != marcado { campo.componiendo = marcado }
            // El borrador de SwiftUI solo recibe texto ya confirmado por el teclado.
            if !marcado, campo.texto != vista.text { campo.texto = vista.text ?? "" }
            vista.invalidateIntrinsicContentSize()
        }
        func textViewDidChange(_ textView: UITextView) { sincronizar(textView) }
        func textViewDidChangeSelection(_ textView: UITextView) { sincronizar(textView) }
        func textViewDidBeginEditing(_ textView: UITextView) {
            guard !actualizando else { return }
            if !campo.escribiendo { campo.escribiendo = true }
        }
        func textViewDidEndEditing(_ textView: UITextView) {
            guard !actualizando else { return }
            sincronizar(textView)
            if campo.escribiendo { campo.escribiendo = false }
        }
    }
}

struct BurbujaMensaje: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contraste
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    let mensaje: Mensaje
    let tema: TemaApp
    var alDescargar: (() -> Void)? = nil
    var alPrevisualizar: (() -> Void)? = nil
    private var contrasteAumentado: Bool {
        contraste == .increased
    }
    private var colorBurbuja: Color {
        if contrasteAumentado {
            return colorScheme == .dark
                ? .black
                : .white
        }
        return mensaje.enviadoPorMi
            ? tema.principal
            : tema.tarjeta
    }
    private var colorTexto: Color {
        if contrasteAumentado {
            return colorScheme == .dark
                ? .white
                : .black
        }
        return mensaje.enviadoPorMi
            ? .white
            : tema.texto
    }
    private var colorHora: Color {
        if contrasteAumentado {
            return colorTexto
        }
        return mensaje.enviadoPorMi
            ? .white
            : tema.textoSecundario
    }
    private var colorBorde: Color {
        if contrasteAumentado {
            return colorTexto
        }
        return mensaje.enviadoPorMi
            ? .clear
            : tema.borde
    }
    private var margenLateral: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 20 : 48
    }
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if mensaje.enviadoPorMi {
                Spacer(minLength: margenLateral)
            }
            contenidoBurbuja
            if !mensaje.enviadoPorMi {
                Spacer(minLength: margenLateral)
            }
        }
        .frame(maxWidth: .infinity)
    }
    private var contenidoBurbuja: some View {
        contenidoTexto
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(colorBurbuja)
            .clipShape(formaBurbuja)
            .overlay {
                formaBurbuja
                    .strokeBorder(
                        colorBorde,
                        lineWidth: contrasteAumentado ? 2 : 1
                    )
            }
            .accessibilityElement(children: .combine)
    }
    private var contenidoTexto: some View {
        VStack(alignment: .trailing, spacing: 5) {
            if let nombre = mensaje.adjuntoNombre {
                Label { Text(verbatim: nombre) } icon: { Image(systemName: "paperclip") }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colorTexto)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if mensaje.adjuntoNombre != mensaje.texto {
                Text(verbatim: mensaje.texto)
                    .font(.body)
                    .foregroundStyle(colorTexto)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if mensaje.adjuntoNombre != nil {
                Button { alPrevisualizar?() } label: {
                    Label("chat.attachment_preview", systemImage: "eye")
                        .font(.subheadline)
                        .foregroundStyle(colorTexto)
                }
                .buttonStyle(.plain)
                .disabled(alPrevisualizar == nil)
                Button {
                    alDescargar?()
                } label: {
                    Label("chat.attachment_download", systemImage: "arrow.down.circle")
                        .font(.subheadline)
                        .foregroundStyle(colorTexto)
                }
                .buttonStyle(.plain)
                .disabled(alDescargar == nil)
            }
            HStack(spacing: 5) {
                Text(
                    mensaje.fecha,
                    format: .dateTime.hour().minute().locale(locale)
                )
                .monospacedDigit()
                if mensaje.enviadoPorMi {
                    // No se presenta como entregado hasta recibir confirmación del servidor.
                    HStack(spacing: -3) {
                        Image(systemName: "checkmark")
                        if mensaje.estaLeido { Image(systemName: "checkmark") }
                    }
                    .accessibilityLabel(Text(mensaje.estaLeido ? LocalizedStringKey("chat.message_read") : LocalizedStringKey("chat.message_sent")))
                }
            }
            .font(.caption2)
            .foregroundStyle(colorHora)
        }
    }
    private var formaBurbuja: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: mensaje.enviadoPorMi ? 18 : 5,
            bottomTrailingRadius: mensaje.enviadoPorMi ? 5 : 18,
            topTrailingRadius: 18
        )
    }
}
#Preview("Conversación con profesor") {
    NavigationStack {
        ChatView(
            contacto: DatosChat.contactos.first ??
                Contacto(
                    nombre: "田中先生",
                    tipo: .profesor,
                    fechaUltimoMensaje: Date()
                )
        )
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.light)
}
#Preview("Modo oscuro") {
    NavigationStack {
        ChatView(
            contacto: Contacto(
                nombre: "田中先生",
                tipo: .profesor,
                fechaUltimoMensaje: Date(),
                colorAvatar: .blue
            )
        )
    }
    .environmentObject(SesionUsuario())
    .preferredColorScheme(.dark)
}
#Preview("Nueva conversación") {
    NavigationStack {
        ChatView(
            contacto: Contacto(
                nombre: "María García",
                tipo: .alumno,
                colorAvatar: .purple
            )
        )
    }
    .environmentObject(SesionUsuario())
}
#Preview("Accesibilidad") {
    NavigationStack {
        ChatView(
            contacto: Contacto(
                nombre: "田中先生",
                tipo: .profesor,
                fechaUltimoMensaje: Date()
            )
        )
    }
    .environmentObject(SesionUsuario())
    .environment(\.dynamicTypeSize, .accessibility3)
}
