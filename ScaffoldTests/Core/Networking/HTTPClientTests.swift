//
//  HTTPClientTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// The reason `HTTPClient` exists is that `URLSession` hands back a 500's error page as
/// `Data` and lets it fail during decoding instead. These assert the status check, which is
/// the behaviour the type adds, and that the request it builds is the one the server sees.
@Suite(.timeLimit(.minutes(1)))
struct HTTPClientTests {
    @Test func `decodes a 200 body`() async throws {
        let user: User = try await Self.client(host: "api.test").get("user")

        #expect(user.email == StubURLProtocol.email)
    }

    @Test func `sends the user agent`() async throws {
        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").get("user")

        #expect(echo.userAgent == "Test/1.0")
    }

    /// The case the type exists for: a body that would decode cleanly is still a failure.
    @Test(arguments: [400, 401, 404, 500, 503])
    func `throws on a non-2xx status even when the body parses`(status: Int) async throws {
        let client = try Self.client(host: "status-\(status).test")

        await #expect(throws: HTTPError.status(status)) {
            let _: User = try await client.get("user")
        }
    }

    /// `PresentableError` renders `localizedDescription`, which for a bare enum is
    /// "The operation couldn't be completed. (Scaffold.HTTPError error 1.)".
    @Test func `status errors read as a sentence`() throws {
        let message = try #require(HTTPError.status(503).errorDescription)

        #expect(!message.isEmpty)
        #expect(!message.contains("HTTPError"))
    }

    @Test(arguments: [HTTPMethod.get, .post, .put, .patch, .delete])
    func `sends the method`(method: HTTPMethod) async throws {
        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").send(method, "user")

        #expect(echo.method == method.rawValue)
    }

    @Test func `a request without a body sends no content type`() async throws {
        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").send(.delete, "user")

        #expect(echo.contentType == nil)
        #expect(echo.accept == "application/json")
    }

    @Test func `encodes the body as JSON with ISO 8601 dates`() async throws {
        let payload = Payload(name: "Ada", sentAt: Date(timeIntervalSince1970: 1_800_000_000))

        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").send(.post, "events", body: payload)

        #expect(echo.method == "POST")
        #expect(echo.contentType == "application/json")
        let body = try #require(echo.body)
        #expect(body.contains(#""sentAt":"2027-01-15T08:00:00Z""#))
        let decoded = try HTTPClient.decoder().decode(Payload.self, from: Data(body.utf8))
        #expect(decoded == payload)
    }

    @Test func `decodes ISO 8601 dates with and without fractional seconds or an offset`() async throws {
        let dates: ServedDates = try await Self.client(host: "api.test").get("user")

        let whole = Date(timeIntervalSince1970: 1_797_330_600)
        #expect(dates.wholeSecondDate == whole)
        #expect(dates.offsetDate == whole)
        #expect(abs(dates.fractionalDate.timeIntervalSince(whole) - 0.25) < 0.001)
    }

    @Test func `query items are percent-encoded, plus signs included`() async throws {
        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").get(
            "search",
            query: [URLQueryItem(name: "q", value: "a+b c&d=e"), URLQueryItem(name: "page", value: "2")],
        )

        #expect(echo.path == "/search")
        #expect(echo.query == ["q": "a+b c&d=e", "page": "2"])
        #expect(echo.rawQuery?.contains("+") == false)
    }

    /// `URL.appending(path:)` would send `user%3Fid=7` as the path.
    @Test func `a query written into the path is sent as a query`() async throws {
        let echo: StubURLProtocol.Body = try await Self.client(host: "api.test").get(
            "user?id=7",
            query: [URLQueryItem(name: "fields", value: "email")],
        )

        #expect(echo.path == "/user")
        #expect(echo.query == ["id": "7", "fields": "email"])
    }

    @Test func `keeps the base URL's path prefix`() throws {
        let base = try #require(URL(string: "https://api.test/v1"))

        let url = try HTTPClient.url(base, path: "user", query: [])

        #expect(url.absoluteString == "https://api.test/v1/user")
    }

    @Test func `the headers provider is consulted for every request`() async throws {
        let client = try HTTPClient(
            baseURL: #require(URL(string: "https://api.test")),
            userAgent: "Test/1.0",
            session: StubURLProtocol.session(),
            headers: { ["Authorization": "Bearer token-1"] },
        )

        let echo: StubURLProtocol.Body = try await client.get("user")

        #expect(echo.authorization == "Bearer token-1")
    }

    @Test func `a failing headers provider fails the request`() async throws {
        let client = try HTTPClient(
            baseURL: #require(URL(string: "https://api.test")),
            userAgent: "Test/1.0",
            session: StubURLProtocol.session(),
            headers: { throw ScaffoldError(message: "Signed out") },
        )

        await #expect(throws: ScaffoldError.self) {
            let _: User = try await client.get("user")
        }
    }

    @Test func `a 204 decodes as an empty response`() async throws {
        let response: EmptyResponse = try await Self.client(host: "status-204.test").send(.delete, "user")

        #expect(response == EmptyResponse())
    }

    /// The empty body of a 204 is not valid JSON, so anything but `EmptyResponse` fails loudly.
    @Test func `a 204 decoded as a value throws`() async throws {
        let client = try Self.client(host: "status-204.test")

        await #expect(throws: DecodingError.self) {
            let _: User = try await client.get("user")
        }
    }

    private static func client(host: String) throws -> HTTPClient {
        try HTTPClient(
            baseURL: #require(URL(string: "https://\(host)")),
            userAgent: "Test/1.0",
            session: StubURLProtocol.session(),
        )
    }
}

private struct Payload: Codable, Equatable, Sendable {
    let name: String
    let sentAt: Date
}

private struct ServedDates: Decodable, Sendable {
    let fractionalDate: Date
    let wholeSecondDate: Date
    let offsetDate: Date
}
