import SwiftUI
import GameController
import UniformTypeIdentifiers

@main
struct MiKey: App {
    var body: some Scene { WindowGroup { Lab() } }
}

struct Lab: View {
    @StateObject private var personal = Composition(personal: true)
    @State private var picking = false
    @State private var notice = ""
    @State private var output = ""
    @State private var draft = ""
    @State private var gc = "未檢查"
    @State private var results = [String]()
    var body: some View {
        NavigationStack {
            Form {
                Section("主程式字表 · " + personal.label) {
                    Button("匯入 LIU.CIN") { picking = true }
                    Text("共 \(personal.table.count) 組碼。此處匯入只影響主程式。").font(.footnote)
                    if !notice.isEmpty { Text(notice) }
                }
                Section("K380s · 點下方試打區啟用") {
                    KeyPad(engine: personal, output: $output)
                        .frame(height: 54)
                    Text(output.isEmpty ? "輸出文字" : output).textSelection(.enabled)
                    Text("組字 " + personal.code.uppercased())
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Array((personal.table[personal.code] ?? []).enumerated()), id: \.offset) { i, w in
                                Button("\(i+1) " + w) { output += w; personal.code = "" }.buttonStyle(.borderless)
                            }
                        }
                    }
                    Button("清空試打") { personal.code = ""; output = "" }
                }
                Section("01　固定範例自測") {
                    ForEach(results, id: \.self) { Text($0) }
                    Button("重新測試") { run() }
                }
                Section("02　K380s 連線") {
                    Text("GCKeyboard · " + gc)
                    Button("檢查本 App 可見的鍵盤") {
                        gc = GCKeyboard.coalesced == nil ? "未偵測到" : "已偵測到"
                    }
                }
                Section("03　鍵盤擴充測試") {
                    Text("在設定 → 一般 → 鍵盤 → 鍵盤加入米字鍵盤。先切換到米字，再連接 K380s。")
                    TextField("本欄不會自行轉換字碼", text: $draft)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("清空") { draft = "" }
                }
                Section("跨 App 狀態") {
                    Text("待真機驗證。請在備忘錄觀察米字鍵盤的按鍵及文字通知計數。")
                }
            }.navigationTitle("米字實驗室 3.1")
        }.fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let words = try Composition.parse(data)
                let dest = Composition.local
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: dest, options: .atomic)
                personal.code = ""
                personal.table = words
                personal.label = "主程式自訂"
                notice = "已儲存到此 App"
            } catch { notice = "未更換字表，請確認 UTF-8 或 Big5 及 %chardef 區段。" }
        }.tint(.teal).onAppear { run() }
    }

    func run() {
        let engine = Composition()
        engine.table = ["pns":["你"], "gz":["好"], "aa":["示","範"]]
        let cases = [("pns gz ", "你好"), ("PNS ", "你"), ("aa2", "範"), ("zzzz ", "zzzz")]
        results = cases.map { pair in
            let actual = engine.convert(pair.0)
            return (actual == pair.1 ? "PASS  " : "FAIL  ") + pair.0.replacingOccurrences(of: " ", with: "␣") + " → " + actual
        }
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-MiSelfTest") {
            let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("report.txt")
            try? (results.joined(separator: "\n") + "\n跨 App 按鍵及文字通知：未測試\n").write(to: file, atomically: true, encoding: .utf8)
        }
        #endif
    }
}

struct KeyPad: UIViewRepresentable {
    let engine: Composition
    @Binding var output: String
    func makeUIView(context: Context) -> Receiver { Receiver(frame: .zero) }
    func updateUIView(_ view: Receiver, context: Context) {
        view.action = { value in
            if value == 42 {
                if !engine.code.isEmpty { engine.code.removeLast() }
                else if !output.isEmpty { output.removeLast() }
            } else if value == 41 { engine.code = "" }
            else if let ch = Array("abcdefghijklmnopqrstuvwxyz1234567890")[safeKey: value - 4] {
                output += engine.consume(ch)
            } else if let ch = [44: Character(" "), 54: ",", 55: ".", 51: ";", 40: "\n"][value] {
                output += engine.consume(ch)
            }
        }
    }
}
extension Array {
    subscript(safeKey i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

final class Receiver: UILabel {
    var action: ((Int) -> Void)?
    override var canBecomeFirstResponder: Bool { true }
    override init(frame: CGRect) {
        super.init(frame: frame)
        text = "點此接收實體鍵盤"
        textAlignment = .center
        backgroundColor = .secondarySystemFill
        isUserInteractionEnabled = true
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(start)))
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func start() {
        if becomeFirstResponder() { text = "已啟用 · 請按字母鍵" }
    }
    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { text = "點此接收實體鍵盤" }
        return ok
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest = Set<UIPress>()
        for press in presses {
            guard let key = press.key, key.modifierFlags.intersection([.command,.control,.alternate]).isEmpty else { rest.insert(press); continue }
            let n = Int(key.keyCode.rawValue)
            if (4...42).contains(n) || [44,51,54,55].contains(n) {
                text = "收到按鍵 · HID \(n)"
                action?(n)
            } else { rest.insert(press) }
        }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }
}
