import Foundation

/// A memo written on this Mac that the server has not confirmed yet.
public struct UnsentMemo: Codable, Equatable, Sendable {
    public let text: String
    /// Stays the same for every attempt, so a resend can never create a second memo.
    public let idempotencyKey: String

    public init(text: String, idempotencyKey: String = UUID().uuidString.lowercased()) {
        self.text = text
        self.idempotencyKey = idempotencyKey
    }
}

/// Every new memo is written here first and removed once the server has it.
@MainActor
public final class Outbox {
    private let file: JSONFile<[UnsentMemo]>
    public private(set) var memos: [UnsentMemo]

    public init(file: JSONFile<[UnsentMemo]>) {
        self.file = file
        memos = file.read() ?? []
    }

    /// Returns false, and keeps nothing, when the memo could not be written to disk.
    public func add(_ memo: UnsentMemo) -> Bool {
        guard file.write(memos + [memo]) else { return false }
        memos.append(memo)
        return true
    }

    public func remove(key: String) {
        memos.removeAll { $0.idempotencyKey == key }
        // If this write fails the memo is sent once more after a restart, and the key makes that harmless.
        file.write(memos)
    }
}
