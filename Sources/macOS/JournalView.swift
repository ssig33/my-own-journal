import SwiftUI

struct JournalView: View {
    @EnvironmentObject var viewModel: JournalViewModel
    @State private var editableContent: String = ""
    @State private var editViewModel: EditViewModel?
    @State private var statusMessage: String = ""
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var isSaving: Bool = false

    var body: some View {
        NavigationStack {
            MyEditor(source: $editableContent, isEditable: viewModel.isJournalLoaded)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        loadJournal()
                    } label: {
                        Label("再読み込み", systemImage: "arrow.clockwise")
                    }
                }
            }
            .navigationTitle("ジャーナル - \(viewModel.getJournalPath())")
            .navigationSubtitle(statusMessage)
            .onAppear {
                // editableContentを現在のjournal.contentで初期化
                editableContent = viewModel.journal.content

                loadJournal()
                editViewModel = EditViewModel(
                    settings: AppSettings.loadFromUserDefaults(),
                    initialContent: viewModel.journal.content
                )
            }
            .onChange(of: viewModel.journal.content) { _, newValue in
                editableContent = newValue
                editViewModel?.resetContent(newValue)
            }
            .onChange(of: viewModel.journal.isLoading) { _, newValue in
                if !newValue {
                    // 読み込み完了時
                    if let error = viewModel.journal.error {
                        statusMessage = "読み込み失敗: \(error)"
                    } else {
                        statusMessage = ""
                    }
                }
            }
            .onChange(of: editableContent) { _, _ in
                scheduleAutoSave()
            }
        }
    }

    private func scheduleAutoSave() {
        autoSaveTask?.cancel()

        autoSaveTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)

            guard !Task.isCancelled else { return }

            await MainActor.run {
                saveContent(isAutoSave: true)
            }
        }
    }

    private func loadJournal() {
        statusMessage = "読み込み中"
        viewModel.loadJournal()
    }

    private func saveContent(isAutoSave: Bool = false) {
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
    JournalView()
        .environmentObject(JournalViewModel(settings: AppSettings.loadFromUserDefaults()))
}
