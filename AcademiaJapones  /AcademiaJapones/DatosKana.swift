import Foundation
struct DatosKana {
    private static let caracteres: [(hiragana: String, katakana: String, romaji: String)] = [
        // Vocales
        ("あ", "ア", "a"),
        ("い", "イ", "i"),
        ("う", "ウ", "u"),
        ("え", "エ", "e"),
        ("お", "オ", "o"),
        // Grupo K
        ("か", "カ", "ka"),
        ("き", "キ", "ki"),
        ("く", "ク", "ku"),
        ("け", "ケ", "ke"),
        ("こ", "コ", "ko"),
        // Grupo S
        ("さ", "サ", "sa"),
        ("し", "シ", "shi"),
        ("す", "ス", "su"),
        ("せ", "セ", "se"),
        ("そ", "ソ", "so"),
        // Grupo T
        ("た", "タ", "ta"),
        ("ち", "チ", "chi"),
        ("つ", "ツ", "tsu"),
        ("て", "テ", "te"),
        ("と", "ト", "to"),
        // Grupo N
        ("な", "ナ", "na"),
        ("に", "ニ", "ni"),
        ("ぬ", "ヌ", "nu"),
        ("ね", "ネ", "ne"),
        ("の", "ノ", "no"),
        // Grupo H
        ("は", "ハ", "ha"),
        ("ひ", "ヒ", "hi"),
        ("ふ", "フ", "fu"),
        ("へ", "ヘ", "he"),
        ("ほ", "ホ", "ho"),
        // Grupo M
        ("ま", "マ", "ma"),
        ("み", "ミ", "mi"),
        ("む", "ム", "mu"),
        ("め", "メ", "me"),
        ("も", "モ", "mo"),
        // Grupo Y
        ("や", "ヤ", "ya"),
        ("ゆ", "ユ", "yu"),
        ("よ", "ヨ", "yo"),
        // Grupo R
        ("ら", "ラ", "ra"),
        ("り", "リ", "ri"),
        ("る", "ル", "ru"),
        ("れ", "レ", "re"),
        ("ろ", "ロ", "ro"),
        // Grupo W
        ("わ", "ワ", "wa"),
        ("を", "ヲ", "wo"),
        // Consonante final
        ("ん", "ン", "n")
    ]
    static let hiragana: [Kana] = caracteres.map {
        Kana(
            caracter: $0.hiragana,
            romaji: $0.romaji,
            silabario: .hiragana
        )
    }
    static let katakana: [Kana] = caracteres.map {
        Kana(
            caracter: $0.katakana,
            romaji: $0.romaji,
            silabario: .katakana
        )
    }
    static let todos: [Kana] = hiragana + katakana
    static func obtenerCaracteres(
        modalidad: ModalidadKana
    ) -> [Kana] {
        todos.filter {
            modalidad.silabarios.contains($0.silabario)
        }
    }
    static func obtenerLecturas(
        modalidad: ModalidadKana
    ) -> [String] {
        Array(
            Set(
                obtenerCaracteres(modalidad: modalidad)
                    .map(\.romaji)
            )
        ).sorted()
    }
}
