import Foundation

/// The address of the user's own deployment. The API token is only ever sent to this origin.
public struct ServerAddress: Codable, Equatable, Sendable {
    /// `https://host[:port]`, without a trailing slash.
    public let origin: String

    public enum Problem: Error, Equatable {
        case unreadable
        case notHTTPS
    }

    /// Accepts what people paste: a bare host, a trailing slash, or the address of any page in the app.
    /// Plain http is refused except on this Mac, because the token would travel unencrypted.
    public init(parsing input: String) throws {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Problem.unreadable }
        let withScheme = text.contains("://") ? text : "https://" + text
        guard
            let parts = URLComponents(string: withScheme),
            let scheme = parts.scheme?.lowercased(),
            let host = parts.host?.lowercased(), !host.isEmpty,
            parts.user == nil, parts.password == nil
        else { throw Problem.unreadable }

        let isThisMac = ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host)
        guard isThisMac || host.contains(".") else { throw Problem.unreadable }
        guard scheme == "https" || (scheme == "http" && isThisMac) else { throw Problem.notHTTPS }

        var clean = URLComponents()
        clean.scheme = scheme
        clean.host = host
        clean.port = parts.port
        guard let origin = clean.url?.absoluteString else { throw Problem.unreadable }
        self.origin = origin
    }

    // Stored as plain text and checked again when read back.
    public init(from decoder: Decoder) throws {
        try self.init(parsing: decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(origin)
    }

    public var memosURL: URL { URL(string: origin + "/api/memos")! }

    public var homeURL: URL { URL(string: origin + "/")! }

    /// The web app opens this memo's sheet. An id that is not a UUID just opens the list.
    public func webURL(memoID: String) -> URL {
        guard UUID(uuidString: memoID) != nil else { return homeURL }
        return URL(string: origin + "/?memo=" + memoID)!
    }
}

public struct Connection: Equatable, Sendable {
    public let address: ServerAddress
    public let token: String

    public init(address: ServerAddress, token: String) {
        self.address = address
        self.token = token
    }

    /// Tolerates a pasted "Bearer " prefix and stray spaces or line breaks.
    public static func cleanToken(_ input: String) -> String {
        var token = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if token.lowercased().hasPrefix("bearer ") {
            token = String(token.dropFirst("bearer ".count)).trimmingCharacters(in: .whitespaces)
        }
        return token
    }
}
