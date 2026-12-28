import Foundation
import XCTest
@testable import AtodeyaroCore

/// Stands in for the server: keeps memos in memory and honours the idempotency key, like the real one.
actor FakeServer: MemoAPI {
    private(set) var memos: [Memo]
    private(set) var attempts: [String] = []
    private(set) var reads = 0
    private var byKey: [String: Memo] = [:]
    private var failure: APIFailure?
    private var losesNextAnswer = false
    private var onRead: (@Sendable () async -> Void)?

    init(_ memos: [Memo] = []) { self.memos = memos }

    func fail(with failure: APIFailure?) { self.failure = failure }
    func loseNextAnswer() { losesNextAnswer = true }
    func set(_ memos: [Memo]) { self.memos = memos }
    func duringNextRead(_ action: @escaping @Sendable () async -> Void) { onRead = action }

    func openMemos() async throws -> [Memo] {
        reads += 1
        if let failure { throw failure }
        let answer = memos
        if let action = onRead {
            onRead = nil
            await action()
        }
        return answer
    }

    func create(text: String, idempotencyKey: String) async throws -> Memo {
        attempts.append(idempotencyKey)
        if let failure { throw failure }
        let memo = byKey[idempotencyKey] ?? Memo(id: UUID().uuidString.lowercased(), rawText: text)
        if byKey[idempotencyKey] == nil {
            byKey[idempotencyKey] = memo
            memos.append(memo)
        }
        if losesNextAnswer {
            losesNextAnswer = false
            throw APIFailure.offline
        }
        return memo
    }
}

@MainActor
final class MemoryTokens: TokenStore {
    var saved: [String: String] = [:]
    var refuses = false

    func token(for origin: String) -> String? { saved[origin] }
    func save(_ token: String, for origin: String) -> Bool {
        if refuses { return false }
        saved[origin] = token
        return true
    }
    func remove(for origin: String) { saved[origin] = nil }
}

/// A clock that only moves when the test says so. Like the real one, a cancelled sleep ends at once.
final class ManualClock: @unchecked Sendable {
    private struct Sleeper {
        let id: UUID
        let duration: Duration
        let continuation: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var sleepers: [Sleeper] = []

    @Sendable func sleep(_ duration: Duration) async throws {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.withLock { sleepers.append(Sleeper(id: id, duration: duration, continuation: continuation)) }
                if Task.isCancelled { wake { $0.id == id } }
            }
        } onCancel: {
            wake { $0.id == id }
        }
        try Task.checkCancellation()
    }

    @discardableResult
    private func wake(where matches: (Sleeper) -> Bool) -> Bool {
        let found: Sleeper? = lock.withLock {
            sleepers.firstIndex(where: matches).map { sleepers.remove(at: $0) }
        }
        found?.continuation.resume()
        return found != nil
    }

    /// Ends one sleep of this length, waiting (briefly) for someone to start it.
    func finish(_ duration: Duration, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<500 {
            if wake(where: { $0.duration == duration }) { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        XCTFail("nobody is sleeping for \(duration)", file: file, line: line)
    }

    func isWaiting(_ duration: Duration) -> Bool {
        lock.withLock { sleepers.contains { $0.duration == duration } }
    }
}

func memo(_ number: Int, title: String? = nil) -> Memo {
    Memo(
        id: "00000000-0000-4000-8000-00000000000\(number)",
        rawText: "raw \(number)",
        title: title ?? "memo \(number)",
        priorityReason: "今日メモした",
        organizeStatus: "done"
    )
}

@MainActor
func eventually(_ what: String, file: StaticString = #filePath, line: UInt = #line, _ condition: () async -> Bool) async {
    for _ in 0..<500 {
        if await condition() { return }
        try? await Task.sleep(for: .milliseconds(2))
    }
    XCTFail("never happened: \(what)", file: file, line: line)
}
