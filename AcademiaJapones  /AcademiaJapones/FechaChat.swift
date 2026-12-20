//
//  FechaChat.swift
//  AcademiaJapones
//
//  Created by Joxem on 12/10/2026.
//

import SwiftUI

struct FechaChat {

    static func texto(
        para fecha: Date,
        idioma: String
    ) -> String {

        let locale = Locale(identifier: idioma)
        let calendario = Calendar.current

        // Hoy
        if calendario.isDateInToday(fecha) {
            return traducir(
                es: "Hoy",
                en: "Today",
                ja: "今日",
                idioma: idioma
            )
        }

        // Ayer
        if calendario.isDateInYesterday(fecha) {
            return traducir(
                es: "Ayer",
                en: "Yesterday",
                ja: "昨日",
                idioma: idioma
            )
        }

        // Anteayer
        if let anteayer = calendario.date(
            byAdding: .day,
            value: -2,
            to: Date()
        ),
        calendario.isDate(fecha, inSameDayAs: anteayer) {

            return traducir(
                es: "Anteayer",
                en: "The day before yesterday",
                ja: "一昨日",
                idioma: idioma
            )
        }

        // Fechas anteriores
        let formato = DateFormatter()

        formato.locale = locale
        formato.calendar = calendario
        formato.dateStyle = .long
        formato.timeStyle = .none

        // Si es el año actual, ocultamos el año
        if calendario.component(.year, from: fecha)
            == calendario.component(.year, from: Date()) {

            formato.setLocalizedDateFormatFromTemplate("MMMMd")
        }

        return formato.string(from: fecha)
    }

    private static func traducir(
        es: String,
        en: String,
        ja: String,
        idioma: String
    ) -> String {

        switch idioma {
        case "ja":
            return ja

        case "en":
            return en

        default:
            return es
        }
    }
}
