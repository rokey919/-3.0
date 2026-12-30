import UIKit
import SwiftUI
import GameController

// One explicit trial, scoped to one keyboard controller. No timers are used
// to keep the extension alive. No text, key codes or host identifiers are logged.
final class RouteTrial: ObservableObject {
    let instance = String(UUID().uuidString.prefix(5))
    @Published var active = false
    @Published var phase = "尚未測試"
    @Published var visiblePresses = 0
    @Published var hiddenPresses = 0
    @Published var visibleChanges = 0
    @Published var hiddenChanges = 0
    @Published var sawKeyboard = false
    @Published var didHide = false
    private var deadline = Date.distantPast
    private var generation = 0
    private var transitioning = false

    func start() {
        visiblePresses = 0
        visibleChanges = 0
        hiddenPresses = 0
        hiddenChanges = 0
        transitioning = false
        didHide = false
        sawKeyboard = GCKeyboard.coalesced != nil
        generation += 1
        let step = generation
        deadline = Date().addingTimeInterval(60)
        phase = "測試中"
        active = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            guard let self = self, self.generation == step, self.active else { return }
            self.stop("已到時")
        }
    }

    func stop(_ reason: String) {
        active = false
        phase = reason
    }

    private func live() -> Bool {
        guard active else { return false }
        guard Date() < deadline else { stop("已到時"); return false }
        return true
    }

    func willHide() {
        if live() {
            transitioning = true
            if GCKeyboard.coalesced != nil { sawKeyboard = true }
        }
    }

    func disappeared() {
        if live() {
            didHide = true
            transitioning = false
        }
    }

    func returning() {
        if live() && didHide { stop("已返回") }
        transitioning = false
    }

    func changes() {
        guard live(), !transitioning else { return }
        if didHide { hiddenChanges += 1 } else { visibleChanges += 1 }
    }

    // When hidden, count only and leave the event unmodified.
    func presses(_ count: Int) -> Bool {
        guard count > 0, live(), !transitioning else { return false }
        if didHide {
            hiddenPresses += count
            return false
        }
        visiblePresses += count
        if GCKeyboard.coalesced != nil { sawKeyboard = true }
        return true
    }
}

final class KeyboardController: UIInputViewController {
    private let state = Composition()
    private let trial = RouteTrial()
    private var visible = false
    override func viewDidLoad() {
        super.viewDidLoad()
        let panel = Panel(state: state, trial: trial, insert: { [weak self] in
            self?.textDocumentProxy.insertText($0)
        }, delete: { [weak self] in
            self?.textDocumentProxy.deleteBackward()
        }, next: { [weak self] in self?.advanceToNextInputMode() })
        let host = UIHostingController(rootView: panel)
        addChild(host)
        let surface = host.view!
        surface.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(surface)
        let height = view.heightAnchor.constraint(equalToConstant: 312)
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([height,
            surface.topAnchor.constraint(equalTo: view.topAnchor),
            surface.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        host.didMove(toParent: self)
    }
    override func viewWillAppear(_ animated: Bool) {
        trial.returning()
        super.viewWillAppear(animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        visible = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        visible = false
        trial.willHide()
        state.code = ""
        super.viewWillDisappear(animated)
    }

    override func viewDidDisappear(_ animated: Bool) {
        trial.disappeared()
        super.viewDidDisappear(animated)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        trial.changes()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let count = presses.filter { $0.key != nil }.count
        guard trial.presses(count), visible, viewIfLoaded?.window != nil else {
            super.pressesBegan(presses, with: event)
            return
        }
        var remaining = presses
        for press in presses {
            guard let physical = press.key,
                  physical.modifierFlags.intersection([.command, .control, .alternate]).isEmpty
            else { continue }
            let n = Int(physical.keyCode.rawValue)
            switch n {
            case 4...29:
                let letter = Array("abcdefghijklmnopqrstuvwxyz")[n - 4]
                _ = state.consume(letter)
            case 42 where !state.code.isEmpty:
                state.code.removeLast()
            case 41 where !state.code.isEmpty:
                state.code = ""
            case 44 where !state.code.isEmpty:
                textDocumentProxy.insertText(state.consume(" "))
            case 30...38 where !state.code.isEmpty:
                let index = n - 30
                if let choices = state.table[state.code], choices.indices.contains(index) {
                    state.code = ""
                    textDocumentProxy.insertText(choices[index])
                }
            default:
                continue
            }
            remaining.remove(press)
        }
        if !remaining.isEmpty { super.pressesBegan(remaining, with: event) }
    }
}

struct Panel: View {
    @ObservedObject var state: Composition
    @ObservedObject var trial: RouteTrial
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
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("米字 3.2 · " + trial.instance + " · " + trial.phase)
                    Text("顯示  按鍵 \(trial.visiblePresses)  通知 \(trial.visibleChanges)")
                    if trial.didHide {
                        Text("隱藏  按鍵 \(trial.hiddenPresses)  通知 \(trial.hiddenChanges)")
                    } else {
                        Text("未觀察到面板隱藏")
                    }
                }
                .font(.caption.monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                VStack(spacing: 3) {
                    Button(trial.active ? "結束測試" : "測試 60 秒") {
                        state.code = ""
                        numbers = false
                        if trial.active { trial.stop("手動結束") } else { trial.start() }
                    }
                    .buttonStyle(.borderedProminent).tint(.teal)
                    Text(trial.sawKeyboard ? "曾偵測到鍵盤" : "字表 \(state.table.count) 碼").font(.caption2)
                }
            }.padding(.horizontal, 6)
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
