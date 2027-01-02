import SwiftUI

struct EditView: View {
    // 親の再描画で作り直されると、読み込んだ内容と SHA を失う
    @StateObject private var viewModel: EditViewModel
    @Environment(\.presentationMode) var presentationMode
    @State private var editableContent: String = ""
    @State private var statusMessage: String = ""
    @State private var showingCopiedMessage: Bool = false
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var isSaving: Bool = false

    var filePath: String
    var onSave: () -> Void

    init(viewModel: @autoclosure @escaping () -> EditViewModel, filePath: String, onSave: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.filePath = filePath
        self.onSave = onSave
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                MyEditor(source: $editableContent, isEditable: viewModel.isContentLoaded)
                    .onChange(of: editableContent) { _, _ in
                        scheduleAutoSave()
                    }
            }
            .navigationBarTitle(Text(fileName), displayMode: .inline)
            .navigationBarItems(
                leading: Button("閉じる") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: HStack {
                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button {
                        loadContent()
                    } label: {
                        Label("再読み込み", systemImage: "arrow.clockwise")
                    }
                }
            )
            .toolbar {
                ToolbarItem(placement: .principal) {
                    titleView
                }
            }
            .onAppear {
                loadContent()
            }
        }
    }

    private var fileName: String {
        filePath.split(separator: "/").last.map(String.init) ?? filePath
    }

    // 長押しでパスをコピーするメニューを出すタイトル
    private var titleView: some View {
        VStack(spacing: 1) {
            Text(fileName)
                .font(.headline)

            if showingCopiedMessage {
                Text(CopyPathMenu.copiedMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .contextMenu {
            CopyPathMenu(path: filePath, onCopy: showCopiedMessage)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("fileTitle")
    }

    private func showCopiedMessage() {
        showingCopiedMessage = true
        DispatchQueue.main.asyncAfter(deadline: .now() + SaveStatus.displayDuration) {
            showingCopiedMessage = false
        }
    }

    private func scheduleAutoSave() {
        autoSaveTask?.cancel()

        autoSaveTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)

            guard !Task.isCancelled else { return }

            await MainActor.run {
                saveContent()
            }
        }
    }

    private func loadContent() {
        statusMessage = "読み込み中"
        viewModel.refreshFileContent(path: filePath) { success in
            if success {
                editableContent = viewModel.journalContent
                statusMessage = ""
            } else {
                statusMessage = viewModel.error.map { "読み込み失敗: \($0)" } ?? "ファイルが見つかりません"
            }
        }
    }

    private func saveContent() {
        guard !isSaving else { return }

        viewModel.journalContent = editableContent
        guard viewModel.canAutoSave else { return }

        isSaving = true
        statusMessage = "保存中"
        viewModel.saveFile(path: filePath) { success in
            isSaving = false
            statusMessage = SaveStatus.message(success: success, error: viewModel.error)
            DispatchQueue.main.asyncAfter(deadline: .now() + SaveStatus.displayDuration) {
                statusMessage = ""
            }
        }
    }
}

#Preview {
    EditView(
        viewModel: EditViewModel(
            settings: AppSettings.loadFromUserDefaults(),
            initialContent: "# サンプルジャーナル\n\nこれはプレビューです。"
        ),
        filePath: "sample.md",
        onSave: {}
    )
}
