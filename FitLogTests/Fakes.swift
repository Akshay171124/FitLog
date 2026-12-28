import Foundation
@testable import FitLog

/// A transport that replays queued replies in order and records every request.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    private enum Reply {
        case reply(HTTPReply)
        case failure(Error)
    }

    private let lock = NSLock()
    private var replies: [Reply] = []
    private var sent: [URLRequest] = []

    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return sent
    }

    func queue(_ status: Int, _ body: String) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.reply(HTTPReply(status: status, data: Data(body.utf8))))
    }

    func queue(error: Error) {
        lock.lock(); defer { lock.unlock() }
        replies.append(.failure(error))
    }

    private func take(_ request: URLRequest) -> Reply? {
        lock.withLock {
            sent.append(request)
            return replies.isEmpty ? nil : replies.removeFirst()
        }
    }

    func send(_ request: URLRequest) async throws -> HTTPReply {
        switch take(request) {
        case .reply(let r): return r
        case .failure(let e): throw e
        case nil: throw NetError.offline
        }
    }
}

func formFields(_ r: URLRequest) -> [String: String] {
    guard let body = r.httpBody, let text = String(data: body, encoding: .utf8) else { return [:] }
    var out: [String: String] = [:]
    for pair in text.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { continue }
        let key = String(parts[0]).removingPercentEncoding ?? String(parts[0])
        let value = String(parts[1]).removingPercentEncoding ?? String(parts[1])
        out[key] = value
    }
    return out
}

func jsonBody(_ r: URLRequest) -> [String: Any] {
    guard let body = r.httpBody,
          let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return [:] }
    return object
}

let testConfig = AppConfig(apiKey: "test-key", projectID: "test-project",
                           googleClientID: "123-abc.apps.googleusercontent.com",
                           bundleID: "com.example.fitlog")
