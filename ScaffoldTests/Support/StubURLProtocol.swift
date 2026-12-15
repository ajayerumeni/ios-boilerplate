//
//  StubURLProtocol.swift
//  ScaffoldTests
//

import Foundation

/// Intercepts inside `URLSession` so the request building and response handling under test
/// are the real ones, rather than mocking `HTTPClient` and testing nothing.
///
/// The response comes from the host — `status-503.test` answers 503, anything else answers
/// 200 — because `URLSessionConfiguration` only accepts a `URLProtocol` *type*. Reading the
/// intended status out of static storage instead would have every parallel test case
/// picking up whichever status a sibling set last.
///
/// For the same reason the request is echoed back in the body rather than recorded in a
/// static: the stub holds no mutable state, so every suite using it can run in parallel.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    static let email = "remote@example.com"
    /// Served in every echo, in the shapes real backends send dates in.
    static let fractionalDate = "2026-12-15T10:30:00.250Z"
    static let wholeSecondDate = "2026-12-15T10:30:00Z"
    static let offsetDate = "2026-12-15T11:30:00+01:00"

    /// A session that answers every request through this protocol. `.ephemeral` so nothing
    /// is cached between tests.
    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// `https://status-503.test` → 503. Any other host → 200.
    static func status(forHost host: String?) -> Int {
        guard let host, host.hasPrefix("status-"), let code = Int(host.dropFirst(7).prefix(3)) else {
            return 200
        }
        return code
    }

    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let status = Self.status(forHost: request.url?.host())
        guard
            let url = request.url,
            let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: nil,
            )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        // A 204 has no body by definition; sending one would hide a client that decodes it.
        if status != 204 {
            client?.urlProtocol(self, didLoad: (try? JSONEncoder().encode(Body(echoing: request))) ?? Data())
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// Decodes as a `User` and, for the request tests, as itself.
    struct Body: Codable, Sendable {
        let email: String
        let userAgent: String?
        let method: String?
        let path: String
        /// As sent, still percent-encoded.
        let rawQuery: String?
        /// Decoded name → value pairs.
        let query: [String: String]
        let accept: String?
        let contentType: String?
        let authorization: String?
        /// The request body as UTF-8 text.
        let body: String?
        let fractionalDate: String
        let wholeSecondDate: String
        let offsetDate: String

        init(echoing request: URLRequest) {
            let url = request.url
            let items = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
            email = StubURLProtocol.email
            userAgent = request.value(forHTTPHeaderField: "User-Agent")
            method = request.httpMethod
            path = url?.path() ?? ""
            rawQuery = url?.query(percentEncoded: true)
            query = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
            accept = request.value(forHTTPHeaderField: "Accept")
            contentType = request.value(forHTTPHeaderField: "Content-Type")
            authorization = request.value(forHTTPHeaderField: "Authorization")
            body = Self.bodyData(of: request).flatMap { String(bytes: $0, encoding: .utf8) }
            fractionalDate = StubURLProtocol.fractionalDate
            wholeSecondDate = StubURLProtocol.wholeSecondDate
            offsetDate = StubURLProtocol.offsetDate
        }

        /// Inside a `URLProtocol` the body usually arrives as a stream: `URLSession` moves
        /// `httpBody` into `httpBodyStream` before the protocol sees the request.
        private static func bodyData(of request: URLRequest) -> Data? {
            if let body = request.httpBody {
                return body
            }
            guard let stream = request.httpBodyStream else { return nil }
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                guard read > 0 else { break }
                data.append(contentsOf: buffer[0 ..< read])
            }
            return data
        }
    }
}
