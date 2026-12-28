import Foundation

/// A small JSON file in the app's own folder. Only this user can read the folder.
public struct JSONFile<Value: Codable>: Sendable {
    public let url: URL

    public init(folder: URL, name: String) {
        url = folder.appendingPathComponent(name)
    }

    /// nil when there is no file. A file that cannot be read is moved aside, never overwritten.
    public func read() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(Value.self, from: data) { return value }
        let aside = url.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
    }

    /// Returns false when the value could not be made durable.
    @discardableResult
    public func write(_ value: Value) -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Where the API token lives. The app uses the Keychain; tests use memory.
@MainActor
public protocol TokenStore {
    func token(for origin: String) -> String?
    func save(_ token: String, for origin: String) -> Bool
    func remove(for origin: String)
}
