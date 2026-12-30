import UIKit
import SwiftUI

final class KeyboardController: UIInputViewController {
    private let state = Composition()
    override func viewDidLoad() {
        super.viewDidLoad()
        let panel = Panel(state: state, insert: { [weak self] in
            self?.textDocumentProxy.insertText($0)
        }, delete: { [weak self] in
            self?.textDocumentProxy.deleteBackward()
        }, next: { [weak self] in self?.advanceToNextInputMode() })
        let host = UIHostingController(rootView: panel)
        addChild(host)
        let surface = host.view!
        surface.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(surface)
        let height = view.heightAnchor.constraint(equalToConstant: 265)
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([height,
            surface.topAnchor.constraint(equalTo: view.topAnchor),
            surface.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        host.didMove(toParent: self)
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        state.presses += presses.filter { $0.key != nil }.count
        super.pressesBegan(presses, with: event)
    }
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        state.changes += 1
        let prefix = (textDocumentProxy.documentContextBeforeInput ?? "").lowercased()
        state.match = ["pns ", "gz ", "pns", "gz"].first(where: { prefix.hasSuffix($0) })?.replacingOccurrences(of: " ", with: "␣") ?? "—"
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        state.match = "—"
        state.code = ""
    }
}

struct Panel: View {
    @ObservedObject var state: Composition
    let insert: (String) -> Void
    let delete: () -> Void
    let next: () -> Void
    @State private var numbers = false
    var choices: [String] { state.table[state.code] ?? [] }
    func send(_ value: String) {
        state.code = ""
        insert(value)
    }
    func key(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 19)).lineLimit(1).minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.18), radius: 0, y: 1)
        }.buttonStyle(.borderless).tint(.primary)
    }
    func row(_ letters: String) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(letters), id: \.self) { letter in
                key(String(letter)) {
                    if numbers { send(String(letter)) }
                    else { _ = state.consume(letter) }
                }
            }
        }
    }
    var body: some View {
        VStack(spacing: 6) {
            Text("\(state.table.count)碼 按鍵 \(state.presses)   文字通知  \(state.changes)     測試碼  \(state.match)")
                .font(.caption.monospacedDigit())
            HStack {
                Text(state.code.isEmpty ? "米" : state.code.uppercased())
                    .bold().foregroundStyle(Color.teal).lineLimit(1).frame(maxWidth: 92)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        if state.table.isEmpty { Text("請檢查 liu.cin 字碼表") }
                        else if state.code.isEmpty { Text(numbers ? "數字與符號" : "輸入字碼").foregroundColor(.secondary) }
                        else if choices.isEmpty { Text("無候選字").foregroundColor(.secondary) }
                        ForEach(Array(choices.enumerated()), id: \.offset) { i, word in
                            Button(word) { send(word) }
                                .font(.title2).frame(minWidth: 46, minHeight: 42)
                                .tint(i == 0 ? Color.teal : Color.primary)
                        }
                    }
                }.id(state.code)
            }.frame(height: 42)
            row(numbers ? "1234567890" : "QWERTYUIOP")
            row(numbers ? "！？：；（）「」、" : "ASDFGHJKL").padding(.horizontal, 14)
            HStack(spacing: 4) {
                row(numbers ? "+-*/@#$" : "ZXCVBNM")
                key("⌫") {
                    if state.code.isEmpty { delete() } else { state.code.removeLast() }
                }.frame(width: 48).accessibilityLabel("退格")
            }
            HStack(spacing: 4) {
                key("🌐", next).frame(width: 42).accessibilityLabel("下一個鍵盤")
                key(numbers ? "ABC" : "123") { state.code = ""; numbers.toggle() }.frame(width: 49)
                key(numbers ? "，" : ",") { if numbers { send("，") } else { state.code += "," } }.frame(width: 34)
                key("空白") { send(state.consume(" ")) }
                key(numbers ? "。" : ".") { if numbers { send("。") } else { state.code += "." } }.frame(width: 34)
                key("換行") { send(state.code.isEmpty ? "\n" : state.code) }.frame(width: 56)
            }
        }.padding(5).background(Color(uiColor: .systemGray4))
    }
}
