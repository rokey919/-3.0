import UIKit
import SwiftUI
import GameController
import Foundation

// Only the latest opt-in trial. Never capture the key, typed text or host app.
private struct TrialSnapshot: Codable {
    let id: UUID
    let controller: UUID
    let process: UUID
    let start: Date
    var stage = "已開始"
    var hidden = false
    var presses = 0
    var changes = 0
    var finished = false
}

private enum TrialCache {
    static let process = UUID()
    static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        .first?.appendingPathComponent("MiTrial33.json")

    static func read() throws -> TrialSnapshot? {
        guard let file = file else { throw CocoaError(.fileReadUnknown) }
        do {
            let snapshot = try JSONDecoder().decode(TrialSnapshot.self, from: Data(contentsOf: file))
            if Date().timeIntervalSince(snapshot.start) > 600 {
                try FileManager.default.removeItem(at: file)
                return nil
            }
            return snapshot
        } catch let e as CocoaError where e.code == .fileReadNoSuchFile {
            return nil
        }
    }

    static func save(_ value: TrialSnapshot) throws {
        guard let file = file else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
}

final class RouteTrial: ObservableObject {
    private let controller = UUID()
    var instance: String { String(controller.uuidString.prefix(5)) }
    @Published private(set) var active = false
    @Published private(set) var phase = "尚未測試"
    @Published private(set) var status = ""
    @Published private var sample: TrialSnapshot?
    @Published private(set) var visiblePresses = 0
    @Published private(set) var visibleChanges = 0
    @Published private(set) var sawKeyboard = false
    private var transitioning = false

    var detail: String {
        guard let s = sample else { return "請先關閉 K380s 再開始" }
        if s.controller != controller {
            let label = s.process == TrialCache.process ? "同程序" : "不同程序"
            return "前次 " + String(s.controller.uuidString.prefix(5)) + " · " + label + " · " + s.stage
        }
        return "顯示  按鍵 \(visiblePresses)  通知 \(visibleChanges)"
    }

    var result: String {
        if !status.isEmpty { return status }
        guard let s = sample else { return "只記次數，不記文字" }
        guard s.hidden else { return "未記到隱藏，無法判定" }
        let prefix = (s.controller != controller || !s.finished) ? "隱藏快照" : "隱藏"
        return "\(prefix)  按鍵 \(s.presses)  通知 \(s.changes)"
    }

    func start() {
        visiblePresses = 0
        visibleChanges = 0
        transitioning = false
        sawKeyboard = GCKeyboard.coalesced != nil
        let s = TrialSnapshot(id: UUID(), controller: controller, process: TrialCache.process, start: Date())
        sample = s
        phase = "測試中"
        status = ""
        active = true
        do {
            try TrialCache.save(s)
            if try TrialCache.read()?.id != s.id { status = "無法核對紀錄，請截圖" }
        } catch { status = "無法儲存，請拍下五碼" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            guard let self = self, self.sample?.id == s.id, self.active else { return }
            self.stop("已到時")
        }
    }

    private func persist() {
        guard let s = sample, s.controller == controller, status.isEmpty else { return }
        do {
            // Do not revive an erased trial or overwrite a newer one.
            guard try TrialCache.read()?.id == s.id else {
                active = false
                status = "原紀錄已變更，請重測"
                phase = "已停止"
                return
            }
            try TrialCache.save(s)
        } catch { status = "無法更新紀錄，請截圖" }
    }

    func stop(_ reason: String) {
        active = false
        phase = reason
        sample?.stage = reason
        sample?.finished = true
        persist()
    }

    func clear() {
        active = false
        sample = nil
        phase = "尚未測試"
        status = ""
        sawKeyboard = false
        if let file = TrialCache.file {
            do { try FileManager.default.removeItem(at: file) }
            catch let e as CocoaError where e.code == .fileNoSuchFile { return }
            catch { status = "無法清除本機紀錄" }
        }
    }

    private func live() -> Bool {
        guard active, let s = sample, s.controller == controller else { return false }
        let elapsed = Date().timeIntervalSince(s.start)
        guard elapsed >= 0 && elapsed < 60 else { stop("已到時"); return false }
        return true
    }

    func willHide() {
        guard live() else { return }
        transitioning = true
        if GCKeyboard.coalesced != nil { sawKeyboard = true }
        sample?.stage = "將隱藏"
        persist()
    }

    func disappeared() {
        guard live() else { return }
        sample?.hidden = true
        sample?.stage = "已隱藏"
        transitioning = false
        persist()
    }

    func returning() {
        transitioning = false
        if active {
            if live() && sample?.hidden == true { stop("已返回") }
            return
        }
        // Restore a read-only snapshot. Never resume counting in another controller.
        do {
            guard let saved = try TrialCache.read() else {
                if sample?.controller != controller { sample = nil; phase = "尚未測試" }
                return
            }
            guard saved.controller != controller else { return }
            sample = saved
            sawKeyboard = false
            status = ""
            phase = saved.finished ? "前次紀錄" : "實例不同"
        } catch { status = "無法讀取紀錄，請比對五碼" }
    }

    func changes() {
        guard live(), !transitioning else { return }
        if sample?.hidden == true {
            sample?.changes += 1
            persist()
        } else { visibleChanges += 1 }
    }

    func presses(_ count: Int) -> Bool {
        guard count > 0, live(), !transitioning else { return false }
        if sample?.hidden == true {
            sample?.presses += count
            persist()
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
                    Text("米字 3.3 · " + trial.instance + " · " + trial.phase)
                    Text(trial.detail)
                    Text(trial.result)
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
                    if !trial.active && trial.phase != "尚未測試" {
                        Button("清除紀錄") { trial.clear() }.font(.caption).buttonStyle(.borderless)
                    } else {
                        Text(trial.sawKeyboard ? "曾偵測到鍵盤" : "字表 \(state.table.count) 碼").font(.caption2)
                    }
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
