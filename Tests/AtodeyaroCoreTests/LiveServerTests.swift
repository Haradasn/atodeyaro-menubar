import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import AtodeyaroCore

/// Talks to a real atodeyaro-memo server over HTTP. It writes memos, so point it at a throwaway one:
///
///     ATODEYARO_TEST_URL=http://localhost:3000 ATODEYARO_TEST_TOKEN=... swift test --filter LiveServerTests
final class LiveServerTests: XCTestCase {
    private func connection() throws -> Connection {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["ATODEYARO_TEST_URL"], let token = environment["ATODEYARO_TEST_TOKEN"] else {
            throw XCTSkip("no test server")
        }
        return Connection(address: try ServerAddress(parsing: url), token: token)
    }

    func testCreateIsIdempotentAndListed() async throws {
        let api = HTTPMemoAPI(connection: try connection())
        let key = UUID().uuidString.lowercased()
        let text = "メニューバーから \(key.prefix(4)) \"引用\" 👍"
        let first = try await api.create(text: text, idempotencyKey: key)
        let second = try await api.create(text: text, idempotencyKey: key)
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(first.rawText, text)
        let matches = try await api.openMemos().filter { $0.rawText == text }
        XCTAssertEqual(matches.map(\.id), [first.id])
    }

    func testLimitMatchesTheServer() async throws {
        let api = HTTPMemoAPI(connection: try connection())
        let longest = String(repeating: "👍", count: MemoText.maxLength)
        XCTAssertEqual(MemoText.excess(longest), 0)
        _ = try await api.create(text: longest, idempotencyKey: UUID().uuidString)
        XCTAssertEqual(MemoText.excess(longest + "a"), 1)
        await assertFailure(.rejected) { _ = try await api.create(text: longest + "a", idempotencyKey: UUID().uuidString) }
    }

    func testWrongTokenAndRedirect() async throws {
        let good = try connection()
        await assertFailure(.unauthorized) {
            _ = try await HTTPMemoAPI(connection: Connection(address: good.address, token: "wrong")).openMemos()
        }
        // Pages redirect to /login without a session. The redirect must not be followed.
        let (_, status) = try await HTTPMemoAPI.network(URLRequest(url: good.address.homeURL))
        XCTAssertTrue((300...399).contains(status), "\(status)")
    }

    private func assertFailure(_ expected: APIFailure, _ body: () async throws -> Void) async {
        do {
            try await body()
            XCTFail("did not throw")
        } catch {
            XCTAssertEqual(error as? APIFailure, expected)
        }
    }
}
