import Combine
import XCTest
@testable import MyApp

final class JournalViewModelTests: XCTestCase {

    private let settings = AppSettings(
        githubPAT: "test_token",
        repositoryName: "owner/repo",
        journalRule: "log/YYYY/MM/DD.md",
        lastSpotlightIndexUpdate: nil,
        indexedFilesCount: 0
    )

    override func setUp() {
        super.setUp()
        GitHubAPIStub.requests = []
        GitHubAPIStub.responder = nil
        URLProtocol.registerClass(GitHubAPIStub.self)
    }

    override func tearDown() {
        URLProtocol.unregisterClass(GitHubAPIStub.self)
        GitHubAPIStub.responder = nil
        super.tearDown()
    }

    private func fileJSON(_ content: String, sha: String) -> [String: Any] {
        ["content": Data(content.utf8).base64EncodedString(), "sha": sha]
    }

    private func putJSON(sha: String) -> [String: Any] {
        ["content": ["sha": sha], "commit": ["sha": "commit-\(sha)"]]
    }

    // 追記が終わるまで待つ
    private func submit(_ viewModel: JournalViewModel, text: String) {
        let done = expectation(description: "submit")
        let subscription = viewModel.$isSubmitting.dropFirst().filter { !$0 }.sink { _ in done.fulfill() }
        viewModel.inputText = text
        viewModel.submitJournal()
        wait(for: [done], timeout: 5)
        subscription.cancel()
    }

    // 読み込みが終わるまで待つ
    private func load(_ viewModel: JournalViewModel) {
        let done = expectation(description: "load")
        viewModel.loadJournal()
        let subscription = viewModel.$journal.filter { !$0.isLoading }.first().sink { _ in done.fulfill() }
        wait(for: [done], timeout: 5)
        subscription.cancel()
    }

    private var puts: [GitHubAPIStub.Recorded] {
        GitHubAPIStub.requests.filter { $0.method == "PUT" }
    }

    private func putContent(_ recorded: GitHubAPIStub.Recorded) -> String? {
        guard let base64 = recorded.body?["content"] as? String,
              let data = Data(base64Encoded: base64) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func testLoadJournal_FirstLoadFails_IsNotLoaded() {
        GitHubAPIStub.responder = { _, _ in (500, [String: Any]()) }

        let viewModel = JournalViewModel(settings: settings)
        load(viewModel)

        XCTAssertFalse(viewModel.isJournalLoaded)
        XCTAssertEqual(viewModel.journal.error, "APIエラー: ステータスコード 500")
    }

    func testLoadJournal_ReloadFails_KeepsLoadedContent() {
        GitHubAPIStub.responder = { _, _ in (200, self.fileJSON("# 2026-12-07\n- 朝", sha: "sha-0")) }
        let viewModel = JournalViewModel(settings: settings)
        load(viewModel)
        XCTAssertTrue(viewModel.isJournalLoaded)

        GitHubAPIStub.responder = { _, _ in (500, [String: Any]()) }
        load(viewModel)

        XCTAssertEqual(viewModel.journal.content, "# 2026-12-07\n- 朝")
        XCTAssertEqual(viewModel.journal.error, "APIエラー: ステータスコード 500")
        XCTAssertTrue(viewModel.isJournalLoaded)
    }

    func testLoadJournal_MissingFile_IsLoadedWithHeading() {
        GitHubAPIStub.responder = { _, _ in (404, ["message": "Not Found"]) }

        let viewModel = JournalViewModel(settings: settings)
        load(viewModel)

        XCTAssertTrue(viewModel.isJournalLoaded)
        XCTAssertTrue(viewModel.journal.content.hasPrefix("# "), viewModel.journal.content)
        XCTAssertNil(viewModel.journal.error)
    }

    func testSubmitJournal_AfterFailedLoad_IsLoaded() {
        GitHubAPIStub.responder = { _, _ in (500, [String: Any]()) }
        let viewModel = JournalViewModel(settings: settings)
        load(viewModel)

        GitHubAPIStub.responder = { method, _ in
            method == "GET" ? (200, self.fileJSON("# 2026-12-07", sha: "sha-0")) : (200, self.putJSON(sha: "sha-1"))
        }
        submit(viewModel, text: "昼")

        XCTAssertEqual(viewModel.journal.content, "# 2026-12-07\n- 昼")
        XCTAssertTrue(viewModel.isJournalLoaded)
    }

    func testSubmitJournal_AppendsToRemoteContentAndUpdatesJournal() {
        GitHubAPIStub.responder = { method, _ in
            method == "GET" ? (200, self.fileJSON("# 2026-12-07\n- 朝", sha: "sha-0")) : (200, self.putJSON(sha: "sha-1"))
        }

        let viewModel = JournalViewModel(settings: settings)
        viewModel.journal.content = "# 画面に出ていた古い内容"
        submit(viewModel, text: "昼")

        XCTAssertEqual(puts.count, 1)
        XCTAssertEqual(puts.first?.body?["sha"] as? String, "sha-0")
        XCTAssertEqual(puts.first.flatMap(putContent), "# 2026-12-07\n- 朝\n- 昼")
        XCTAssertEqual(viewModel.journal.content, "# 2026-12-07\n- 朝\n- 昼")
        XCTAssertEqual(viewModel.inputText, "")
        XCTAssertTrue(viewModel.showCommitInfo)
        XCTAssertNil(viewModel.journal.error)
    }

    func testSubmitJournal_MissingFile_CreatesFileWithoutSHA() {
        GitHubAPIStub.responder = { method, _ in
            method == "GET" ? (404, ["message": "Not Found"]) : (201, self.putJSON(sha: "new"))
        }

        let viewModel = JournalViewModel(settings: settings)
        submit(viewModel, text: "最初の追記")

        XCTAssertEqual(puts.count, 1)
        XCTAssertNil(puts.first?.body?["sha"])
        let content = puts.first.flatMap(putContent) ?? ""
        XCTAssertTrue(content.hasPrefix("# "), content)
        XCTAssertTrue(content.hasSuffix("\n- 最初の追記"), content)
        XCTAssertEqual(viewModel.journal.content, content)
    }

    func testSubmitJournal_Conflict_ShowsConflictMessageAndKeepsInput() {
        GitHubAPIStub.responder = { method, _ in
            method == "GET" ? (200, self.fileJSON("# 2026-12-07", sha: "sha-0")) : (409, ["message": "conflict"])
        }

        let viewModel = JournalViewModel(settings: settings)
        viewModel.journal.content = "# 2026-12-07"
        submit(viewModel, text: "昼")

        XCTAssertEqual(viewModel.journal.error, "ファイルが他の場所で編集されています。最新の内容を確認してから再度お試しください。")
        XCTAssertEqual(viewModel.inputText, "昼")
        XCTAssertEqual(viewModel.journal.content, "# 2026-12-07")
        XCTAssertFalse(viewModel.showCommitInfo)
    }

    func testSubmitJournal_FetchError_DoesNotPut() {
        GitHubAPIStub.responder = { _, _ in (401, [String: Any]()) }

        let viewModel = JournalViewModel(settings: settings)
        submit(viewModel, text: "昼")

        XCTAssertEqual(viewModel.journal.error, "認証エラー: GitHub PATが無効です")
        XCTAssertTrue(puts.isEmpty)
        XCTAssertEqual(viewModel.inputText, "昼")
    }

    func testSubmitJournal_EmptyInput_SendsNoRequest() {
        let viewModel = JournalViewModel(settings: settings)
        viewModel.inputText = ""
        viewModel.submitJournal()

        XCTAssertFalse(viewModel.isSubmitting)
        XCTAssertTrue(GitHubAPIStub.requests.isEmpty)
    }
}
