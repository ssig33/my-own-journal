import SwiftUI
import AppKit

// ツールバーに置くファイルのタイトル。右クリックでパスをコピーするメニューを出す
struct FileTitleView: View {
    let fileName: String
    let filePath: String
    let statusMessage: String
    let onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(fileName)
                .font(.headline)

            if !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .frame(maxWidth: 400, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .overlay(PathMenuArea(path: filePath, onCopy: onCopy))
    }
}

// ツールバーの中では右クリックをツールバー自身が先に受け取り、contextMenu が開かない。
// そのため、この領域の上の右クリックをイベントモニタで受けてメニューを出す
private struct PathMenuArea: NSViewRepresentable {
    let path: String
    let onCopy: () -> Void

    func makeNSView(context: Context) -> PathMenuNSView {
        PathMenuNSView()
    }

    func updateNSView(_ view: PathMenuNSView, context: Context) {
        view.path = path
        view.onCopy = onCopy
    }
}

private final class PathMenuNSView: NSView {
    var path = ""
    var onCopy: () -> Void = {}
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        guard window != nil else { return }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            guard let self = self,
                  event.window === self.window,
                  self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else {
                return event
            }
            self.showMenu(with: event)
            return nil
        }
    }

    private func showMenu(with event: NSEvent) {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: path))
        let item = NSMenuItem(title: CopyPathMenu.copyTitle, action: #selector(copyPath), keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
        menu.addItem(item)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func copyPath() {
        CopyPathMenu.copy(path)
        onCopy()
    }
}
