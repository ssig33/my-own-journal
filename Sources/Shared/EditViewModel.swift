import Foundation
import SwiftUI

// ジャーナル編集のビジネスロジックを担当するViewModel
class EditViewModel: ObservableObject {
    @Published var journalContent = ""
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var error: String?
    @Published var showPreview = false
    @Published var conflictDetected = false  // コンフリクト検出フラグ
    @Published var latestContent: String?    // コンフリクト時の最新コンテンツ
    // リポジトリの内容を読み込めたか（ファイルが無いと分かったときも true）。
    // false のまま保存すると、読み込めていない既存の内容を消してしまう
    @Published private(set) var isContentLoaded = false
    
    private let githubService: GitHubService
    private var originalContent: String  // letからvarに変更
    private var fileSHA: String?  // ファイルのSHA
    
    init(settings: AppSettings, initialContent: String) {
        self.githubService = GitHubService(settings: settings)
        self.journalContent = initialContent
        self.originalContent = initialContent
    }
    
    // ファイルの最新内容とSHAを取得
    // completion は状態を更新し終えてから、内容を読み込めたかどうかを渡して呼ばれる
    // ファイルが無いときは error を入れずに false を渡す
    func refreshFileContent(path: String, completion: ((Bool) -> Void)? = nil) {
        isLoading = true
        error = nil
        conflictDetected = false

        githubService.getFileContentAndSHA(path: path) { [weak self] content, sha, error in
            guard let self = self else { return }
            self.isLoading = false

            if let error = error {
                self.error = error
                completion?(false)
            } else if let content = content, let sha = sha {
                self.journalContent = content
                self.originalContent = content
                self.fileSHA = sha
                self.isContentLoaded = true
                completion?(true)
            } else {
                // ファイルが無い。編集すれば新しいファイルとして保存できる
                self.isContentLoaded = true
                completion?(false)
            }
        }
    }
    
    // 読み込んだ内容をエディタの内容と保存済みの内容にする（この内容のままなら hasChanges は false）
    func resetContent(_ content: String) {
        journalContent = content
        originalContent = content
        isContentLoaded = true
    }

    // 編集したファイルを保存する（パスを指定）
    func saveFile(path: String, completion: @escaping (Bool) -> Void) {
        guard !journalContent.isEmpty else {
            error = "空の内容は保存しません"
            completion(false)
            return
        }
        
        isSaving = true
        error = nil
        conflictDetected = false
        
        let savingContent = journalContent

        // GitHub APIを使用してファイルを更新（SHAを渡す）
        githubService.updateFileContent(path: path, content: savingContent, sha: fileSHA) { [weak self] success, error, statusCode, newSHA in
            guard let self = self else { return }

            self.isSaving = false

            if success {
                self.originalContent = savingContent
                // SHA を追跡しているとき (refreshFileContent で読み込んだとき) は、次の保存が
                // 古い SHA で 409 にならないよう保存後の SHA に進める
                if self.fileSHA != nil, let newSHA = newSHA {
                    self.fileSHA = newSHA
                }
                completion(true)
            } else if statusCode == 409 {  // コンフリクト検出
                self.handleConflict(path: path)
                completion(false)
            } else if let error = error {
                self.error = error
                completion(false)
            } else {
                completion(false)
            }
        }
    }
    
    // コンフリクト処理
    private func handleConflict(path: String) {
        conflictDetected = true
        
        // 最新のファイル内容を再取得
        githubService.getFileContentAndSHA(path: path) { [weak self] content, sha, error in
            guard let self = self else { return }
            
            if let content = content {
                self.latestContent = content
                self.fileSHA = sha  // 最新のSHAを更新
            }
            
            // コンフリクトメッセージ
            self.error = "ファイルが他の場所で編集されています。最新の内容を確認し、必要な変更を加えてから再度保存してください。"
        }
    }
    
    // 最新の内容を採用
    func acceptLatestContent() {
        if let latestContent = latestContent {
            journalContent = latestContent
            originalContent = latestContent
            conflictDetected = false
            error = nil
        }
    }
    
    // 自分の変更を維持（最新のSHAで保存）
    func keepMyChanges() {
        conflictDetected = false
        error = nil
    }
    
    // 変更があるかどうかを確認
    var hasChanges: Bool {
        return journalContent != originalContent
    }
    
    // 自動保存してよいか。読み込めていない間と、読み込んだだけ・保存済みの内容と同じときは保存しない
    var canAutoSave: Bool {
        return isContentLoaded && hasChanges
    }
    
    // プレビューの切り替え
    func togglePreview() {
        showPreview.toggle()
    }
}