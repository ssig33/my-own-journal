import XCTest
@testable import MyApp

// 記号を含むパスと検索語が、そのままの文字として GitHub に届くことを確かめる
final class GitHubServiceURLTests: XCTestCase {

    private let paths = ["notes/C# メモ.md", "notes/なに?.md", "notes/50%20.md", "notes/a+b & c.md", "log/2026/12/07.md"]

    private func service(journalRule: String = "log/YYYY/MM/DD.md") -> GitHubService {
        GitHubService(settings: AppSettings(
            githubPAT: "test_token",
            repositoryName: "owner/repo",
            journalRule: journalRule,
            lastSpotlightIndexUpdate: nil,
            indexedFilesCount: 0
        ))
    }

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

    // 1 回の呼び出しで送ったリクエストを返す
    private func requests(_ call: (@escaping () -> Void) -> Void) -> [GitHubAPIStub.Recorded] {
        GitHubAPIStub.requests = []
        let done = expectation(description: "request")
        call { done.fulfill() }
        wait(for: [done], timeout: 5)
        return GitHubAPIStub.requests
    }

    private func assertRequests(_ recorded: [GitHubAPIStub.Recorded], pointTo path: String, line: UInt = #line) {
        XCTAssertFalse(recorded.isEmpty, line: line)
        for request in recorded {
            XCTAssertEqual(request.path, "/repos/owner/repo/contents/\(path)", line: line)
            XCTAssertNil(request.url?.query, line: line)
            XCTAssertNil(request.url?.fragment, line: line)
        }
    }

    func testContentsAPI_PathWithSymbols_PointsToThatPath() {
        for path in paths {
            assertRequests(requests { done in service().searchFiles(query: path) { _, _ in done() } }, pointTo: path)
            assertRequests(requests { done in service().getFileContent(path: path) { _, _ in done() } }, pointTo: path)
            assertRequests(requests { done in service().getFileContentAndSHA(path: path) { _, _, _ in done() } }, pointTo: path)
            assertRequests(requests { done in service().createFile(path: path, content: "# a") { _, _, _, _ in done() } }, pointTo: path)
            assertRequests(requests { done in service().updateFileContent(path: path, content: "# a") { _, _, _, _ in done() } }, pointTo: path)
            assertRequests(requests { done in service(journalRule: path).loadJournal { _ in done() } }, pointTo: path)
        }
    }

    func testSearchContent_QueryWithSymbols_IsSentAsIs() throws {
        for query in ["R&D メモ", "C++", "C# 50% a=b"] {
            let recorded = requests { done in service().searchContent(query: query) { _, _ in done() } }
            let url = try XCTUnwrap(recorded.first?.url)
            let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

            XCTAssertEqual(components.queryItems, [
                URLQueryItem(name: "q", value: "\(query) repo:owner/repo language:markdown")
            ])
            // GitHub は encode していない + を空白として読む
            XCTAssertFalse(components.percentEncodedQuery?.contains("+") ?? true)
        }
    }
}
