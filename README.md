# 米字實驗室 3.0

本版用小型範例字表測試 iOS 原生鍵盤，不需要上傳私人 LIU.CIN。V2.1 網頁版可繼續獨立使用。

## 用 Windows 啟動模擬器測試

1. 在 GitHub Desktop 建立空白儲存庫 MiProbe3，選 Repository → Show in Explorer。
2. 解壓縮後將 MiProbe3 裡面的檔案與資料夾複製過去。確認 .github、App、Keyboard、Engine.swift、project.yml 和 simulator.sh 位於儲存庫根目錄。不要上傳 ZIP 或覆蓋網頁版。
3. 在 GitHub Desktop 填寫摘要，Commit to main，Publish repository，保留私人選項。請先確認 GitHub Actions 的 macOS 額度與預算。
4. 到 GitHub 網站此專案的 Actions → MiProbe 3 - Simulator → Run workflow → main → Run workflow。若看不到流程，檢查 .github/workflows/build.yml 是否已提交。
5. 點進執行紀錄。Summary 應列出 4 筆 PASS，Artifacts 可下載 Simulator-report 內的截圖與 report.txt。失敗時請提供第一筆 error。模擬器版本由 GitHub macOS 映像決定。無須提供 Apple 帳密。

## 報告如何判讀

模擬器會安裝包含擴充的 App 並執行共用引擎自測。pns 空白 gz 空白應輸出你好，PNS 空白應輸出你，aa2 應選到範，zzzz 空白應保留原碼。這些是程式餵入的測試字串，沒有模擬藍牙按鍵，也沒有自動切換到第三方鍵盤。即使全部通過，跨 App 仍待真機驗證。

## 真機驗證

MiProbe-unsigned 是未簽署的 IPA。無法直接安裝。必須為 App 和內嵌的鍵盤擴充分別簽署，保留 PlugIns/MiKeyboard.appex。Windows 可研究 AltStore Classic 的保留擴充選項，尚未驗證其與你的 iOS 版本相容。已具備 Mac 開發環境者可用 XcodeGen 產生工程，換成自己的成對識別碼並以同一 Team 簽署。更改識別碼後須同步更新 simulator.sh。

1. 請避開私人內容與密碼欄位。先斷開 K380s，在設定 → 一般 → 鍵盤 → 鍵盤 → 新增鍵盤，加入米字鍵盤。無需開啟完整取用。
2. 開啟空白備忘錄，長按地球鍵選米字。用螢幕字母按 pns 空白 gz 空白。若出現你好，表示擴充能自行送字。
3. 連接 K380s，記錄米字面板是否仍可見。若面板消失，先記為「無法觀察」，可再嘗試顯示螢幕鍵盤。記下初始計數。
4. 手離開螢幕，只用 K380s 輸入 pns，先不按空白。看「按鍵」是否增加、「文字通知」是否增加，以及「測試碼」是否顯示 pns。再按空白，觀察有無 pns␣。另起一行測 gz。現有替代文字可能改變結果。
5. 在 LINE、ChatGPT 空白草稿各試一次，不必送出。記錄 App、面板是否可見、兩個計數前後變化、測試碼。主程式 GCKeyboard 只檢查裝置可見性。擴充的 UIPress 只計數，文字通知只比對測試碼結尾，不記錄內容，不連網，不自動修改其他 App 的文字。
