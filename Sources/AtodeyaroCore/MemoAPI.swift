import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum APIFailure: Error, Equatable, Sendable {
    /// 401: the token is wrong or was changed.
    case unauthorized
    /// The server refused this memo for good (too long, empty, ...). Sending it again cannot work.
    case rejected
    /// Something answered, but not this app's API: a redirect, a 404, or an answer that is not the expected JSON.
    case notThisApp
    /// 5xx, 408 or 429: try again later.
    case serverTrouble
    /// No answer at all.
    case offline
}

/// The two calls this app makes.
public protocol MemoAPI: Sendable {
    func openMemos() async throws -> [Memo]
    /// Sending the same key twice creates one memo.
    func create(text: String, idempotencyKey: String) async throws -> Memo
}

public struct HTTPMemoAPI: MemoAPI {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    private let connection: Connection
    private let transport: Transport

    public init(connection: Connection, transport: @escaping Transport = HTTPMemoAPI.network) {
        self.connection = connection
        self.transport = transport
    }

    public func openMemos() async throws -> [Memo] {
        struct Answer: Decodable { let memos: [Memo] }
        return try await call(request("GET"), as: Answer.self).memos
    }

    public func create(text: String, idempotencyKey: String) async throws -> Memo {
        struct Body: Encodable { let text, source, idempotencyKey: String }
        struct Answer: Decodable { let memo: Memo }
        var request = request("POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The API knows two sources, "shortcut" and "web". This app counts as "web".
        request.httpBody = try JSONEncoder().encode(Body(text: text, source: "web", idempotencyKey: idempotencyKey))
        return try await call(request, as: Answer.self).memo
    }

    private func request(_ method: String) -> URLRequest {
        var request = URLRequest(url: connection.address.memosURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = method
        request.setValue("Bearer \(connection.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func call<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data: Data
        let status: Int
        do {
            (data, status) = try await transport(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIFailure.offline
        }
        switch status {
        case 200...299:
            guard let answer = try? JSONDecoder().decode(type, from: data) else { throw APIFailure.notThisApp }
            return answer
        case 401: throw APIFailure.unauthorized
        case 400, 409, 413, 422: throw APIFailure.rejected
        case 408, 429, 500...: throw APIFailure.serverTrouble
        default: throw APIFailure.notThisApp
        }
    }
}

extension HTTPMemoAPI {
    /// No cookies, no cache on disk, and no redirects: the token must not follow one to another host.
    private static let session = URLSession(
        configuration: .ephemeral,
        delegate: RefuseRedirects(),
        delegateQueue: nil
    )

    @Sendable
    public static func network(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIFailure.offline }
        return (data, http.statusCode)
    }
}

private final class RefuseRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
