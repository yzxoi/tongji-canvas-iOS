import Foundation

/// One bounded race per scan or login verification. Never share cookie state across identities.
enum CanvasMobileRequest {
    // Absolute offsets from the start of the operation. The gaps double after each launch.
    static let offsets: [Duration] = [.zero, .milliseconds(50), .milliseconds(150),
                                      .milliseconds(350), .milliseconds(750)]
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/120.0.0.0 Mobile/15E148 Safari/604.1"

    private static let urlSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 10
        config.httpMaximumConnectionsPerHost = 8
        config.httpAdditionalHeaders = [
            "User-Agent": mobileUA,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8"
        ]
        return URLSession(configuration: config)
    }()

    struct Reply: Sendable {
        let http: HTTPURLResponse
        let data: Data

        var isEmpty404: Bool {
            http.statusCode == 404 && http.mimeType == "application/json"
                && data == Data("{}".utf8) && http.value(forHTTPHeaderField: "Retry-After") == nil
        }

        var html: String {
            if let encoding = http.textEncodingName {
                let cf = CFStringConvertIANACharSetNameToEncoding(encoding as CFString)
                if cf != kCFStringEncodingInvalidId {
                    let ns = CFStringConvertEncodingToNSStringEncoding(cf)
                    if let decoded = String(data: data, encoding: String.Encoding(rawValue: ns)) { return decoded }
                }
            }
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        }
    }

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await urlSession.data(for: request, delegate: CanvasRedirectPolicy())
    }

    private enum Event: Sendable {
        case launch
        case completed(Result<Reply, Error>)
    }

    static func firstOK(
        _ request: URLRequest,
        send: @escaping Transport = send,
        accepts: @Sendable (Reply) -> Bool
    ) async throws -> Reply {
        guard let url = request.url, request.httpMethod == "GET", CookieHelper.isAttendanceURL(url) else {
            throw URLError(.badURL)
        }
        try Task.checkCancellation()
        let attempt: @Sendable () async -> Event = {
            do {
                try Task.checkCancellation()
                let (data, response) = try await send(request)
                guard let http = response as? HTTPURLResponse, http.url == url else {
                    throw URLError(.badServerResponse)
                }
                return .completed(.success(Reply(http: http, data: data)))
            } catch {
                return .completed(.failure(error))
            }
        }

        return try await withThrowingTaskGroup(of: Event.self) { group in
            defer { group.cancelAll() }
            let start = ContinuousClock.now
            group.addTask(operation: attempt)
            for offset in offsets.dropFirst() {
                group.addTask {
                    try await Task.sleep(until: start + offset, clock: .continuous)
                    return .launch
                }
            }
            var inFlight = 1
            var terminal: Result<Reply, Error>?
            var lastEmpty404: Reply?
            for try await event in group {
                try Task.checkCancellation()
                switch event {
                case .launch:
                    guard terminal == nil else { continue }
                    inFlight += 1
                    group.addTask(operation: attempt)
                case .completed(let result):
                    inFlight -= 1
                    if case .success(let reply) = result, reply.http.statusCode == 200, accepts(reply) {
                        return reply
                    }
                    // Stop scheduling on a definitive response or transport error. A request
                    // already on the wire may still return a confirmed success.
                    if case .success(let reply) = result, reply.isEmpty404 {
                        lastEmpty404 = reply
                    } else if terminal == nil {
                        terminal = result
                    }
                }
                if let terminal, inFlight == 0 { return try terminal.get() }
            }
            if let terminal { return try terminal.get() }
            if let lastEmpty404 { return lastEmpty404 }
            throw URLError(.badServerResponse)
        }
    }
}

/// Never forward an explicit Canvas Cookie header to a redirect target.
private final class CanvasRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
