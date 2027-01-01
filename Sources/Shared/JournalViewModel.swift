import Foundation
import SwiftUI

// ジャーナル関連のビジネスロジックを担当するViewModel
class JournalViewModel: ObservableObject {
    @Published var journal = JournalEntry.empty
    @Published var inputText = ""
    @Published var isSubmitting = false
    @Published var showCommitInfo = false
    // 当日のジャーナルを読み込めたか（まだ無いと分かったときも true）。
    // false のまま編集して保存すると、読み込めていない既存の内容を消してしまう
    @Published private(set) var isJournalLoaded = false
    
    private let githubService: GitHubService
    
    init(settings: AppSettings) {
        self.githubService = GitHubService(settings: settings)
    }
    
    // ジャーナルを読み込む
    func loadJournal() {
        journal.isLoading = true
        journal.error = nil
        
        githubService.loadJournal { [weak self] result in
            guard let self = self else { return }
            if let error = result.error {
                // 読み込めなかったときは、表示中の内容を残す
                self.journal = JournalEntry(content: self.journal.content, isLoading: false, error: error)
            } else {
                self.journal = result
                self.isJournalLoaded = true
            }
        }
    }
    
    // ジャーナルを送信する
    func submitJournal() {
        guard !inputText.isEmpty else { return }
        
        isSubmitting = true
        showCommitInfo = false
        
        // ファイルをリモートから取得
        let path = githubService.getJournalPath()
        githubService.getFileContentAndSHA(path: path) { [weak self] content, sha, error in
            guard let self = self else { return }
            
            if let error = error {
                self.isSubmitting = false
                self.journal.error = error
                return
            }
            
            // 取得したコンテンツに新しい内容を追加
            let currentContent = content ?? self.githubService.createDefaultJournalContent()
            let newEntry = self.inputText
            let newContent = self.githubService.formatJournalEntry(currentContent: currentContent, newEntry: newEntry)
            
            // 取得したSHAの上にコミット
            self.githubService.updateFileContent(path: path, content: newContent, sha: sha) { [weak self] success, error, statusCode, _ in
                guard let self = self else { return }
                
                if success {
                    // 成功した場合、入力フィールドをクリア
                    self.inputText = ""
                    
                    // 即座に完了してコミット完了通知を表示
                    self.isSubmitting = false
                    self.showCommitInfo = true
                    
                    // ジャーナル内容を更新（リロードではなく直接更新）
                    self.journal.content = newContent
                    self.isJournalLoaded = true
                    
                    // 3秒後に通知を自動的に非表示にする
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        withAnimation {
                            self.showCommitInfo = false
                        }
                    }
                } else if let error = error {
                    self.isSubmitting = false
                    self.journal.error = error
                    
                    // 409エラー（コンフリクト）の場合は特別なメッセージを表示
                    if statusCode == 409 {
                        self.journal.error = "ファイルが他の場所で編集されています。最新の内容を確認してから再度お試しください。"
                    }
                }
            }
        }
    }
    
    // 現在のジャーナルのパスを取得
    func getJournalPath() -> String {
        return githubService.getJournalPath()
    }
}