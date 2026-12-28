import Foundation

nonisolated struct HTTPReply: Sendable {
    let status: Int
    let data: Data
}

nonisolated enum NetError: Error, Equatable {
    case offline
}

/// One request in, one reply out. Real code uses `URLSessionTransport`; tests use a fake.
nonisolated protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPReply
}

nonisolated struct URLSessionTransport: HTTPTransport {
    /// Ephemeral: no disk cache and no cookies, so account data and tokens never land in the shared URL cache,
    /// and deleting the account leaves nothing of it there. One per transport; copies share it.
    private let session = URLSession(configuration: .ephemeral)

    func send(_ request: URLRequest) async throws -> HTTPReply {
        var request = request
        request.timeoutInterval = 20
        do {
            let (data, response) = try await session.data(for: request)
            return HTTPReply(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut,
                 .cannotFindHost, .cannotConnectToHost, .dataNotAllowed:
                throw NetError.offline
            default:
                throw error
            }
        }
    }
}

nonisolated extension URLRequest {
    /// A POST with an `application/x-www-form-urlencoded` body. Keys are sorted so the body is stable.
    static func form(_ url: URL, _ fields: [String: String], headers: [String: String] = [:]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        let body = fields.keys.sorted().map { "\(encode($0))=\(encode(fields[$0] ?? ""))" }.joined(separator: "&")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = Data(body.utf8)
        return request
    }

    /// A POST with a JSON body.
    static func json(_ url: URL, _ body: Data, headers: [String: String] = [:]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = body
        return request
    }
}
