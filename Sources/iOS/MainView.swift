import SwiftUI

// メイン画面
struct MainView: View {
    @ObservedObject var viewModel: JournalViewModel
    @State private var editableContent: String = ""
    @State private var editViewModel: EditViewModel?
    @State private var statusMessage: String = ""
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var isSaving: Bool = false
    @FocusState private var isEditorFocused: Bool

    init() {
        self.viewModel = JournalViewModel(settings: AppSettings.loadFromUserDefaults())
    }

    var body: some View {
        ZStack {
            // コンテンツエリア
            VStack(spacing: 0) {
                // ツールバー
                HStack {
                    Text("ジャーナル")
                        .font(.headline)

                    Spacer()

                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Button {
                        loadJournal()
                    } label: {
                        Label("再読み込み", systemImage: "arrow.clockwise")
                    }
                }
                .padding()
                .background(Color(UIColor.systemBackground))
                .onTapGesture {
                    isEditorFocused = false
                }

                Divider()

                // Editor
                MyEditor(source: $editableContent, isEditable: viewModel.isJournalLoaded)
                    .focused($isEditorFocused)
                    .onChange(of: editableContent) { _, _ in
                        scheduleAutoSave()
                    }
                    .onChange(of: viewModel.journal.content) { oldValue, newValue in
                        print("[MainView] onChange(journal.content): oldLength=\(oldValue.count) newLength=\(newValue.count)")
                        editableContent = newValue
                        editViewModel?.resetContent(newValue)
                    }
                    .onChange(of: viewModel.journal.isLoading) { oldValue, newValue in
                        print("[MainView] onChange(journal.isLoading): old=\(oldValue) new=\(newValue)")
                        if !newValue {
                            // 読み込み完了時
                            if let error = viewModel.journal.error {
                                statusMessage = "読み込み失敗: \(error)"
                            } else {
                                statusMessage = ""
                            }
                        }
                    }
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .onAppear {
            loadJournal()
            editViewModel = EditViewModel(
                settings: AppSettings.loadFromUserDefaults(),
                initialContent: viewModel.journal.content
            )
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

    private func loadJournal() {
        print("[MainView] loadJournal: 呼び出された")
        statusMessage = "読み込み中"
        viewModel.loadJournal()
    }

    private func saveContent() {
        // 読み込めていない間に保存すると、既存の内容を消してしまう
        guard viewModel.isJournalLoaded else { return }
        guard let editViewModel = editViewModel else { return }
        guard !isSaving else { return }

        editViewModel.journalContent = editableContent
        // 読み込んだだけ、または保存済みの内容と同じなら保存しない
        guard editViewModel.hasChanges else { return }

        isSaving = true
        statusMessage = "保存中"
        editViewModel.saveFile(path: viewModel.getJournalPath()) { success in
            isSaving = false
            statusMessage = SaveStatus.message(success: success, error: editViewModel.error)
            DispatchQueue.main.asyncAfter(deadline: .now() + SaveStatus.displayDuration) {
                statusMessage = ""
            }
        }
    }
}

#Preview {
    MainView()
}
