import Foundation
enum Silabario: String, CaseIterable, Codable, Hashable {
    case hiragana
    case katakana
}
enum ModalidadKana: String, CaseIterable, Identifiable, Codable {
    case hiragana
    case katakana
    case mixto
    var id: String {
        rawValue
    }
    var silabarios: [Silabario] {
        switch self {
        case .hiragana:
            return [.hiragana]
        case .katakana:
            return [.katakana]
        case .mixto:
            return [.hiragana, .katakana]
        }
    }
}
struct Kana: Identifiable, Hashable, Codable {
    let caracter: String
    let romaji: String
    let silabario: Silabario
    var id: String {
        "\(silabario.rawValue)-\(caracter)"
    }
}
