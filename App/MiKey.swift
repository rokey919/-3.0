import SwiftUI
import GameController

@main
struct MiKey: App {
    var body: some Scene { WindowGroup { Lab() } }
}

struct Lab: View {
    @State private var draft = ""
    @State private var gc = "未檢查"
    @State private var results = [String]()
    var body: some View {
        NavigationStack {
            Form {
                Section("01　App 內字碼測試") {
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
            }.navigationTitle("米字實驗室 3.0")
        }.tint(.teal).onAppear { run() }
    }

    func run() {
        let engine = Composition()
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
