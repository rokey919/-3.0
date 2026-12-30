#!/bin/bash
set -euo pipefail
mkdir -p evidence
echo '跨 App 實體鍵盤輸入：未測試，需真機。' >> "$GITHUB_STEP_SUMMARY"
id=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
d=json.load(sys.stdin)["devices"]
print(next(x["udid"] for k,v in d.items() if ".iOS-" in k for x in v if x["name"].startswith("iPhone")))') 
xcrun simctl boot "$id" || xcrun simctl list devices | grep "$id.*Booted"
xcrun simctl bootstatus "$id" -b
xcodebuild -project MiKey.xcodeproj -scheme MiKey -configuration Debug -destination "platform=iOS Simulator,id=$id" -derivedDataPath SimBuild build
app=SimBuild/Build/Products/Debug-iphonesimulator/MiKey.app
test -x "$app/PlugIns/MiKeyboard.appex/MiKeyboard"
test -s "$app/PlugIns/MiKeyboard.appex/liu.cin"
xcrun simctl install "$id" "$app"
bundle=tw.example.MiProbe3
xcrun simctl launch "$id" "$bundle" -MiSelfTest
data=$(xcrun simctl get_app_container "$id" "$bundle" data)
for i in {1..30}; do
  if test -s "$data/Documents/report.txt"; then break; fi
  sleep 1
done
sleep 2
xcrun simctl io "$id" screenshot evidence/simulator.png
cp "$data/Documents/report.txt" evidence/
cat evidence/report.txt | tee -a "$GITHUB_STEP_SUMMARY"
test "$(grep -c '^PASS' evidence/report.txt)" = 4
