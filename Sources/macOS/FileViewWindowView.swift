import SwiftUI
import os.log

struct FileViewWindowView: View {
    private let logger = Logger(subsystem: "com.ssig33.MyOwnJournal", category: "FileViewWindowView")
    let filePath: String
    @State private var editableContent: String = ""
    @StateObject private var editViewModel = EditViewModel(
        settings: AppSettings.loadFromUserDefaults(),
        initialContent: ""
    )
    @State private var statusMessage: String = ""
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var isSaving: Bool = false

    private let githubService: GitHubService

    init(filePath: String) {
        self.filePath = filePath
        self.githubService = GitHubService(settings: AppSettings.loadFromUserDefaults())
    }

    var body: some View {
        NavigationStack {
            MyEditor(source: $editableContent, isEditable: editViewModel.isContentLoaded)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    FileTitleView(
                        fileName: fileName,
                        filePath: filePath,
                        statusMessage: statusMessage,
                        onCopy: showCopiedMessage
                    )
                }
                .sharedBackgroundVisibility(.hidden)

                ToolbarSpacer(.flexible)

                ToolbarItem(placement: .automatic) {
                    Button {
                        loadContent()
                    } label: {
                        Label("再読み込み", systemImage: "arrow.clockwise")
                    }
                }
            }
            .navigationTitle(fileName)
            .onAppear {
                loadContent()
            }
            .onChange(of: editableContent) { _, _ in
                scheduleAutoSave()
            }
        }
        .frame(minWidth: 600, minHeight: 400)
    }

    private var fileName: String {
        filePath.split(separator: "/").last.map(String.init) ?? "Unknown"
    }

    private func showCopiedMessage() {
        statusMessage = CopyPathMenu.copiedMessage
        DispatchQueue.main.asyncAfter(deadline: .now() + SaveStatus.displayDuration) {
            if statusMessage == CopyPathMenu.copiedMessage {
                statusMessage = ""
            }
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
        logger.info("loadContent() called for path: \(self.filePath)")
        statusMessage = "読み込み中"

        githubService.getFileContentAndSHA(path: filePath) { fetchedContent, sha, error in
            DispatchQueue.main.async {
                self.logger.info("getFileContentAndSHA callback received")

                if let error = error {
                    self.logger.error("Error loading content: \(error)")
                    self.statusMessage = "読み込み失敗: \(error)"
                } else if let fetchedContent = fetchedContent, sha != nil {
                    self.logger.info("Content loaded successfully, length: \(fetchedContent.count)")
                    self.editViewModel.resetContent(fetchedContent)
                    self.editableContent = fetchedContent
                    self.statusMessage = ""
                } else {
                    // ファイルが無い。編集すれば新しいファイルとして保存できる
                    self.logger.warning("File not found")
                    self.editViewModel.resetContent("")
                    self.statusMessage = "ファイルが見つかりません"
                }
            }
        }
    }

    private func saveContent() {
        guard !isSaving else { return }

        editViewModel.journalContent = editableContent
        guard editViewModel.canAutoSave else { return }

        isSaving = true
        statusMessage = "保存中"
        editViewModel.saveFile(path: filePath) { success in
            isSaving = false
            statusMessage = SaveStatus.message(success: success, error: editViewModel.error)
            DispatchQueue.main.asyncAfter(deadline: .now() + SaveStatus.displayDuration) {
                statusMessage = ""
            }
        }
    }
}

#Preview {
    FileViewWindowView(filePath: "example/test.md")
}
