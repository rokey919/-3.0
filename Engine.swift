import SwiftUI
import CoreFoundation

final class Composition: ObservableObject {
    @Published var presses = 0
    @Published var changes = 0
    @Published var match = "—"
    @Published var code = ""
    @Published var table = [String: [String]]()
    @Published var label = "隨附字表"
    static let local = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("personal.cin")
    init(personal: Bool = false) {
        if personal, let data = try? Data(contentsOf: Self.local), let words = try? Self.parse(data) {
            table = words
            label = "主程式自訂"
        } else if let url = Bundle.main.url(forResource: "liu", withExtension: "cin"),
                  let data = try? Data(contentsOf: url), let words = try? Self.parse(data) {
            table = words
        }
    }
    static func parse(_ data: Data) throws -> [String:[String]] {
        let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))) // kCFStringEncodingBig5
        guard let source = String(data: data, encoding: .utf8) ?? String(data: data, encoding: big5) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        var table = [String:[String]]()
        var ended = false
        var active = false
        for line in source.split(whereSeparator: { $0.isNewline }) {
            let parts = line.split(whereSeparator: { $0.isWhitespace || $0 == "\u{FEFF}" })
            guard parts.count >= 2 else { continue }
            let key = parts[0].lowercased()
            if key == "%chardef" {
                if active && parts[1].lowercased() == "end" { ended = true; break }
                active = parts[1].lowercased() == "begin"
            } else if active && !key.hasPrefix("#") {
                table[key, default: []].append(String(parts[1]))
            }
        }
        guard ended && !table.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return table
    }
}

extension Composition {
    func consume(_ character: Character) -> String {
        if character.isLetter || ",.;".contains(character) {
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
