import Foundation
import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import AtodeyaroCore

final class APITests: XCTestCase {
    private func api(status: Int, body: String, seen: @escaping @Sendable (URLRequest) -> Void = { _ in }) throws -> HTTPMemoAPI {
        let connection = Connection(address: try ServerAddress(parsing: "https://memo.example.com"), token: "secret")
        return HTTPMemoAPI(connection: connection) { request in
            seen(request)
            return (Data(body.utf8), status)
        }
    }

    /// One memo exactly as the server sends it, with the fields this app ignores.
    private let memoJSON = """
    {"id":"3b0d6c1e-6a52-4f0e-9d53-2f6d0c6f9a11","rawText":"しりょう あした","title":"資料を出す","status":"open","sortKey":1000,\
    "place":null,"createdAt":"2026-12-27T01:00:00.000Z","doneAt":null,"category":"仕事","deadline":"2026-12-29T14:59:00.000Z",\
    "effortMinutes":20,"pinnedUntil":null,"priorityReason":"あと1日・20分くらい","organizeStatus":"done","ambiguousTerms":[],\
    "clarifyQuestion":null,"userEdited":[],"reorganizing":false,"reorganizeFailed":false,"noteCount":0}
    """

    func testReadsTheList() async throws {
        let api = try api(status: 200, body: "{\"memos\":[\(memoJSON)]}") { request in
            XCTAssertEqual(request.url?.absoluteString, "https://memo.example.com/api/memos")
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        }
        let memos = try await api.openMemos()
        XCTAssertEqual(memos.count, 1)
        XCTAssertEqual(memos[0].displayTitle, "資料を出す")
        XCTAssertEqual(memos[0].priorityReason, "あと1日・20分くらい")
        XCTAssertNotNil(memos[0].deadline)
    }

    func testSendsAMemo() async throws {
        let api = try api(status: 201, body: "{\"memo\":\(memoJSON)}") { request in
            XCTAssertEqual(request.httpMethod, "POST")
            let body = try? JSONDecoder().decode([String: String].self, from: request.httpBody ?? Data())
            XCTAssertEqual(body, ["text": "牛乳 \"2本\"", "source": "web", "idempotencyKey": "key-1"])
        }
        let memo = try await api.create(text: "牛乳 \"2本\"", idempotencyKey: "key-1")
        XCTAssertEqual(memo.id, "3b0d6c1e-6a52-4f0e-9d53-2f6d0c6f9a11")
    }

    func testStatusCodes() async throws {
        let expected: [(Int, APIFailure)] = [
            (400, .rejected), (401, .unauthorized), (404, .notThisApp), (307, .notThisApp),
            (408, .serverTrouble), (429, .serverTrouble), (500, .serverTrouble), (503, .serverTrouble),
        ]
        for (status, failure) in expected {
            do {
                _ = try await api(status: status, body: "{}").openMemos()
                XCTFail("\(status) did not throw")
            } catch {
                XCTAssertEqual(error as? APIFailure, failure, "\(status)")
            }
        }
    }

    func testAWebPageIsNotThisApp() async throws {
        do {
            _ = try await api(status: 200, body: "<html></html>").openMemos()
            XCTFail("did not throw")
        } catch {
            XCTAssertEqual(error as? APIFailure, .notThisApp)
        }
    }
}

final class ServerAddressTests: XCTestCase {
    func testAcceptsWhatPeoplePaste() throws {
        for input in [
            "https://memo.example.com", "https://memo.example.com/", " memo.example.com\n",
            "https://memo.example.com/settings?x=1#y", "HTTPS://Memo.Example.com",
        ] {
            XCTAssertEqual(try ServerAddress(parsing: input).origin, "https://memo.example.com", input)
        }
        XCTAssertEqual(try ServerAddress(parsing: "http://localhost:3000/").origin, "http://localhost:3000")
    }

    func testRefusesTheRest() {
        for input in ["", "   ", "memo", "https://", "https://user:pw@memo.example.com", "日本語 の 文"] {
            XCTAssertThrowsError(try ServerAddress(parsing: input), input) { XCTAssertEqual($0 as? ServerAddress.Problem, .unreadable, input) }
        }
        for input in ["http://memo.example.com", "ftp://memo.example.com", "http://localhost.example.com"] {
            XCTAssertThrowsError(try ServerAddress(parsing: input), input) { XCTAssertEqual($0 as? ServerAddress.Problem, .notHTTPS, input) }
        }
    }

    func testMemoLinks() throws {
        let address = try ServerAddress(parsing: "memo.example.com")
        let id = "3b0d6c1e-6a52-4f0e-9d53-2f6d0c6f9a11"
        XCTAssertEqual(address.webURL(memoID: id).absoluteString, "https://memo.example.com/?memo=\(id)")
        XCTAssertEqual(address.webURL(memoID: "x&y=//evil").absoluteString, "https://memo.example.com/")
    }
}

final class SmallThingsTests: XCTestCase {
    func testLengthIsCountedLikeTheServer() {
        XCTAssertEqual(MemoText.excess(" " + String(repeating: "a", count: 10_000) + "\n"), 0)
        XCTAssertEqual(MemoText.excess(String(repeating: "👍", count: 10_002)), 2) // one each, though JavaScript's length says two
    }

    func testTodayIsTokyo() {
        XCTAssertEqual(Today.label(Date(timeIntervalSince1970: 1_798_383_600)), "12/28(月)") // 2026-12-27T15:00Z
        XCTAssertEqual(Today.label(Date(timeIntervalSince1970: 1_798_383_599)), "12/27(日)")
    }

    func testUnreadableFileIsMovedAsideNotOverwritten() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("atodeyaro-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = JSONFile<[UnsentMemo]>(folder: folder, name: "unsent.json")
        XCTAssertNil(file.read())
        XCTAssertTrue(file.write([UnsentMemo(text: "a", idempotencyKey: "1")]))
        try Data("not json".utf8).write(to: file.url)
        XCTAssertNil(file.read())
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(names.count, 1)
        XCTAssertTrue(names[0].hasPrefix("unsent.json.unreadable-"))
    }
}
