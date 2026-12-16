//
//  URLSchemeTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// `APP_URL_SCHEME` is derived from the app name in `Config/Shared.xcconfig`, so a rename
/// carries it. This catches the Info.plist entry going missing or the derivation drifting.
struct URLSchemeTests {
    @Test func `the app answers its lowercased name as a URL scheme`() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let name = try #require(info["CFBundleName"] as? String)
        let urlTypes = try #require(info["CFBundleURLTypes"] as? [[String: Any]])
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }

        #expect(schemes.contains(Self.scheme(forAppName: name)))
    }

    /// Xcode's `rfc1034identifier`: anything but an ASCII letter or digit becomes a hyphen.
    private static func scheme(forAppName name: String) -> String {
        String(name.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
    }
}
