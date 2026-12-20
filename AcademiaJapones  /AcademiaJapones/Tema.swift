
import SwiftUI
import UIKit

struct TemaApp {
    var fondo: Color {
        colorAdaptativo(
            claro: 0xF5EBDD,
            oscuro: 0x211C19
        )
    }
    var tarjeta: Color {
        colorAdaptativo(
            claro: 0xFFF9F0,
            oscuro: 0x302824
        )
    }
    var texto: Color {
        colorAdaptativo(
            claro: 0x382E29,
            oscuro: 0xF5EBDD
        )
    }
    var textoSecundario: Color {
        colorAdaptativo(
            claro: 0x78665B,
            oscuro: 0xBDA99A
        )
    }
    var principal: Color {
        colorAdaptativo(
            claro: 0xB72D3B,
            oscuro: 0xC43D4C
        )
    }
    var secundario: Color {
        colorAdaptativo(
            claro: 0xE8B4B8,
            oscuro: 0x75434A
        )
    }
    var borde: Color {
        colorAdaptativo(
            claro: 0xDFCFBA,
            oscuro: 0x4C3D35
        )
    }
    var destacado: Color {
        colorAdaptativo(
            claro: 0xF0DDCE,
            oscuro: 0x3D2D29
        )
    }
    var sombra: Color {
        colorAdaptativo(
            claro: 0x382E29,
            oscuro: 0x000000
        )
        .opacity(0.10)
    }
    var degradadoFondo: LinearGradient {
        LinearGradient(
            colors: [
                fondo,
                destacado
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    private func colorAdaptativo(
        claro: UInt32,
        oscuro: UInt32
    ) -> Color {
        Color(
            uiColor: UIColor { entorno in
                let hexadecimal = entorno.userInterfaceStyle == .dark
                    ? oscuro
                    : claro
                return UIColor(
                    red: CGFloat((hexadecimal >> 16) & 0xFF) / 255,
                    green: CGFloat((hexadecimal >> 8) & 0xFF) / 255,
                    blue: CGFloat(hexadecimal & 0xFF) / 255,
                    alpha: 1
                )
            }
        )
    }
}
