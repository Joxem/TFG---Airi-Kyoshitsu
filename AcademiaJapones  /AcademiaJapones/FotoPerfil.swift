import SwiftUI

struct FotoPerfil: View {

    let foto: Data?
    let tamaño: CGFloat

    private let tema = TemaApp()

    var body: some View {

        Group {

            if let foto,
               let imagen = UIImage(data: foto) {

                Image(uiImage: imagen)
                    .resizable()
                    .scaledToFill()
                    .frame(width: tamaño, height: tamaño)
                    .clipShape(Circle())

            } else {

                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: tamaño, height: tamaño)
                    .foregroundStyle(tema.principal)
            }
        }
        .frame(width: tamaño, height: tamaño)
        .accessibilityLabel(Text("profile.avatar"))
    }
}
