//
//  HTTPClient.swift
//  Scaffold
//

import Foundation

/// JSON over HTTP: build a request, check the status, decode the body.
///
/// Deliberately not a protocol, not a request builder and not a retry policy. `URLSession`
/// already does caching, cookies, proxies, connection retry, background transfer and
/// cancellation. The one thing it does not do is treat a 500 as a failure — it hands back
/// the error page as `Data` and a decode failure ten lines later. That is the bug this
/// type exists to prevent; everything else here is passing values through.
///
/// Auth goes through `headers`, which may await a token refresh. Replace the type the day you
/// need multipart or upload progress; until then it is the whole networking layer.
nonisolated struct HTTPClient: Sendable {
    /// Extra headers resolved per request, such as `Authorization` read from a token store.
    /// Async so it can wait on a keychain read or a refresh; a throw fails the request before
    /// it is sent.
    typealias HeadersProvider = @Sendable () async throws -> [String: String]

    let baseURL: URL
    let userAgent: String
    let session: URLSession
    let headers: HeadersProvider

    init(
        baseURL: URL,
        userAgent: String,
        session: URLSession = .shared,
        headers: @escaping HeadersProvider = { [:] },
    ) {
        self.baseURL = baseURL
        self.userAgent = userAgent
        self.session = session
        self.headers = headers
    }

    func get<Value: Decodable & Sendable>(_ path: String, query: [URLQueryItem] = []) async throws -> Value {
        try await send(.get, path, query: query)
    }

    /// A request without a body. Decode into `EmptyResponse` when the answer carries none.
    ///
    /// `@concurrent` because approachable concurrency otherwise runs a `nonisolated` async
    /// function on its caller's actor, which would put the decode of every response on the
    /// main thread.
    @concurrent
    func send<Value: Decodable & Sendable>(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
    ) async throws -> Value {
        try await perform(method, path, query: query, body: nil)
    }

    /// A request with a JSON body. `@concurrent` so the encode, like the decode, stays off
    /// the main thread.
    @concurrent
    func send<Value: Decodable & Sendable>(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: some Encodable & Sendable,
    ) async throws -> Value {
        try await perform(method, path, query: query, body: Self.encoder().encode(body))
    }

    private func perform<Value: Decodable & Sendable>(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem],
        body: Data?,
    ) async throws -> Value {
        var request = try URLRequest(url: Self.url(baseURL, path: path, query: query))
        request.httpMethod = method.rawValue
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        for (name, value) in try await headers() {
            request.setValue(value, forHTTPHeaderField: name)
        }

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw HTTPError.notHTTP
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw HTTPError.status(http.statusCode)
        }

        if let empty = EmptyResponse() as? Value {
            return empty
        }
        return try Self.decoder().decode(Value.self, from: data)
    }

    /// `appending(path:)` percent-encodes `?`, so a query written into `path` would reach the
    /// server as part of the path and 404. It is split off and sent as a query instead, ahead
    /// of `query`.
    static func url(_ baseURL: URL, path: String, query: [URLQueryItem]) throws -> URL {
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var items: [URLQueryItem] = []
        if parts.count > 1 {
            guard let inline = URLComponents(string: "?\(parts[1])") else { throw URLError(.badURL) }
            items += inline.queryItems ?? []
        }
        items += query

        guard var components = URLComponents(
            url: baseURL.appending(path: parts.first ?? ""),
            resolvingAgainstBaseURL: false,
        ) else { throw URLError(.badURL) }
        if !items.isEmpty {
            components.queryItems = (components.queryItems ?? []) + items
            // `queryItems` leaves `+` as it is, and most servers read a bare `+` in a query
            // as a space, so "a+b@example.com" would arrive as "a b@example.com".
            components.percentEncodedQuery = components.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = components.url else { throw URLError(.badURL) }
        return url
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// ISO 8601 with or without fractional seconds. The built-in `.iso8601` strategy rejects
    /// fractional seconds, which is what a JavaScript backend's `toISOString()` always sends.
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { field in
            let container = try field.singleValueContainer()
            let string = try container.decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: string) {
                return date
            }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: string) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected an ISO 8601 date, found \(string)",
            )
        }
        return decoder
    }
}

nonisolated enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

/// The response type for an endpoint that answers with no body, such as a 204. The body is
/// not read, so it also serves an endpoint whose answer the caller does not need.
nonisolated struct EmptyResponse: Decodable, Equatable, Sendable {}

/// Transport failures stay as `URLError` and decode failures stay as `DecodingError` —
/// both already say what went wrong. This covers only what `URLSession` does not.
nonisolated enum HTTPError: Error, Equatable {
    /// A response that is not HTTP. Only reachable through a custom `URLProtocol`.
    case notHTTP
    case status(Int)
}

nonisolated extension HTTPError: LocalizedError {
    /// Without this, `PresentableError` shows "The operation couldn't be completed
    /// (Scaffold.HTTPError error 1.)" on screen.
    var errorDescription: String? {
        switch self {
        case .notHTTP:
            String(localized: "The server sent a response the app could not read.")
        case let .status(code) where code == 401 || code == 403:
            String(localized: "You are not allowed to see this.")
        case let .status(code) where code >= 500:
            String(localized: "The server is having trouble. Try again shortly.")
        case let .status(code):
            String(localized: "The request failed (\(code)).")
        }
    }
}
