// duti が error -50 で替えられない拡張子（アプリが種類を宣言していない .toml や .go など）を、NSWorkspace の API で既定のアプリに向ける。
// 使い方: swift set-default-app.swift <bundle id> <拡張子または UTI>...（. を含むものは UTI として扱う）
import AppKit
import UniformTypeIdentifiers

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: args[0]) else {
  FileHandle.standardError.write("usage: set-default-app.swift <bundle id> <extension>...（アプリが見つからない場合も失敗する）\n".data(using: .utf8)!)
  exit(1)
}
var failed = false
let group = DispatchGroup()
for ext in args.dropFirst() {
  guard let type = ext.contains(".") ? UTType(ext) : UTType(filenameExtension: ext) else { print("\(ext): 種類を得られない"); failed = true; continue }
  // すでに目的のアプリで開く拡張子は飛ばす。設定し直すたびに、macOS が確認のポップアップを出すことがあるため。
  if let current = NSWorkspace.shared.urlForApplication(toOpen: type), Bundle(url: current)?.bundleIdentifier == args[0] { continue }
  group.enter()
  NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type) { error in
    if let error { print("\(ext): \(error.localizedDescription)"); failed = true }
    group.leave()
  }
}
group.wait()
exit(failed ? 1 : 0)
