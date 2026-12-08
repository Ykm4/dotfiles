#!/bin/bash
# 入力ソースを「ABC」と「ひらがな（Google）」にそろえ、Apple の日本語入力を外す。
# Google 日本語入力などサードパーティ IME の有効状態は com.apple.HIToolbox.plist に載らないため、defaults ではなく TIS API で切り替える。
set -eu

if ! xcode-select -p >/dev/null 2>&1; then
  echo "input-sources: Xcode Command Line Tools が無いためスキップする" >&2
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/input-sources.swift" <<'EOF'
import Carbon

let enable = ["com.apple.keylayout.ABC", "com.google.inputmethod.Japanese", "com.google.inputmethod.Japanese.base"]
let disablePrefix = "com.apple.inputmethod.Kotoeri"

func id(_ s: TISInputSource) -> String {
  guard let v = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return "" }
  return Unmanaged<CFString>.fromOpaque(v).takeUnretainedValue() as String
}

// includeAllInstalled: true で無効なものも含めて取得する
let all = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
let byID = Dictionary(all.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })

guard byID["com.google.inputmethod.Japanese"] != nil else {
  FileHandle.standardError.write("input-sources: Google 日本語入力が見つからないためスキップする\n".data(using: .utf8)!)
  exit(0)
}

var failed = false
for target in enable {
  guard let s = byID[target] else { continue }
  if TISEnableInputSource(s) != noErr { print("enable failed: \(target)"); failed = true }
}
for (sid, s) in byID where sid.hasPrefix(disablePrefix) {
  // Kotoeri の親（Keyboard Input Method）とモードの両方を外す。既に無効なら何もしない。
  _ = TISDisableInputSource(s)
}
if let base = byID["com.google.inputmethod.Japanese.base"] { TISSelectInputSource(base) }
exit(failed ? 1 : 0)
EOF
swift "$tmp/input-sources.swift"
