//
//  DeepLinkTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

struct DeepLinkTests {
    @Test(arguments: [
        ("myapp://", DeepLink.home),
        ("myapp://home", .home),
        ("myapp://settings", .settings),
        ("MYAPP://Settings", .settings),
        ("https://example.com", .home),
        ("https://example.com/settings", .settings),
        ("https://example.com/settings/extra?x=1", .settings),
    ])
    func `parses known routes`(url: String, expected: DeepLink) throws {
        #expect(try DeepLink(url: #require(URL(string: url))) == expected)
    }

    @Test(arguments: ["myapp://unknown", "https://example.com/admin", "/settings"])
    func `rejects anything unrecognised`(url: String) throws {
        #expect(try DeepLink(url: #require(URL(string: url))) == nil)
    }
}

@MainActor
struct AppRouterTests {
    @Test func `holds a link until ready, then opens it`() {
        let router = AppRouter()
        router.open(.settings)
        #expect(router.path.isEmpty)
        #expect(router.pendingLink == .settings)

        router.becomeReady()
        #expect(router.path == [.settings])
        #expect(router.pendingLink == nil)
    }

    @Test func `home pops to the root`() {
        let router = AppRouter()
        router.becomeReady()
        router.open(.settings)
        router.open(.home)
        #expect(router.path.isEmpty)
    }
}
