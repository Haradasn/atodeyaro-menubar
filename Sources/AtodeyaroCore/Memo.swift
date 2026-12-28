import Foundation

/// One open memo as `GET /api/memos` returns it. Only the fields this app shows are read.
public struct Memo: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let rawText: String
    public let title: String?
    public let deadline: String?
    public let priorityReason: String?
    public let organizeStatus: String

    public init(
        id: String,
        rawText: String,
        title: String? = nil,
        deadline: String? = nil,
        priorityReason: String? = nil,
        organizeStatus: String = "pending"
    ) {
        self.id = id
        self.rawText = rawText
        self.title = title
        self.deadline = deadline
        self.priorityReason = priorityReason
        self.organizeStatus = organizeStatus
    }

    /// The server's AI has not given this memo a title yet.
    public var isOrganizing: Bool { organizeStatus == "pending" }

    /// Same rule as the web app: the words as written, in quotes, until there is a title.
    public var displayTitle: String {
        isOrganizing ? "「\(rawText)」" : (title ?? rawText)
    }
}

public enum MemoText {
    /// The server's limit (`MEMO_TEXT_MAX`), counted as it counts: Unicode code points, without the outer spaces.
    public static let maxLength = 10_000

    public static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How many characters over the limit the text is (0 when it fits).
    public static func excess(_ text: String) -> Int {
        max(0, trimmed(text).unicodeScalars.count - maxLength)
    }
}
