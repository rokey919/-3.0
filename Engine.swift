import SwiftUI

final class Composition: ObservableObject {
    @Published var presses = 0
    @Published var changes = 0
    @Published var match = "—"
    @Published var code = ""
    var table = [String: [String]]()
    init() {
        guard let url = Bundle.main.url(forResource: "liu", withExtension: "cin"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return }
        var active = false
        for line in source.split(whereSeparator: { $0.isNewline }) {
            let parts = line.split(whereSeparator: { $0.isWhitespace || $0 == "\u{FEFF}" })
            guard parts.count >= 2 else { continue }
            let key = parts[0].lowercased()
            if key == "%chardef" {
                active = parts[1].lowercased() == "begin"
            } else if active && !key.hasPrefix("#") {
                table[key, default: []].append(String(parts[1]))
            }
        }
    }
}


extension Composition {
    func consume(_ character: Character) -> String {
        if character.isLetter {
            code += String(character).lowercased()
            return ""
        }
        let words = table[code] ?? []
        if character == " " {
            defer { code = "" }
            return words.first ?? (code.isEmpty ? " " : code)
        }
        if let n = character.wholeNumberValue, n > 0, n <= words.count {
            code = ""
            return words[n - 1]
        }
        defer { code = "" }
        return code + String(character)
    }
    func convert(_ source: String) -> String {
        code = ""
        var result = ""
        for ch in source { result += consume(ch) }
        result += code
        code = ""
        return result
    }
}
