import SwiftUI

// ファイルの右クリック・長押しメニューの中身。リポジトリトップからのパスを見せて、コピーする
struct CopyPathMenu: View {
    static let copyTitle = "パスをコピー"
    static let copiedMessage = "パスをコピーしました"

    let path: String
    var onCopy: () -> Void = {}

    var body: some View {
        Section(path) {
            Button(Self.copyTitle, systemImage: "doc.on.doc") {
                Self.copy(path)
                onCopy()
            }
        }
    }

    static func copy(_ path: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = path
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        #endif
    }
}
