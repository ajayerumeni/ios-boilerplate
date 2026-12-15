//
//  DeepLink.swift
//  Scaffold
//

import Foundation

/// Every place a URL can take someone. A URL is user input: anything unrecognised parses
/// to `nil` and opens nothing, rather than the closest match.
///
/// Both shapes route the same way: `myapp://settings` (custom scheme, the route is the
/// host) and `https://example.com/settings` (universal link, the route is the first path
/// component). Add a case and its route string together.
nonisolated enum DeepLink: Equatable, Sendable {
    case home
    case settings

    init?(url: URL) {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        let route = switch scheme {
        case "http", "https": url.pathComponents.dropFirst().first
        default: url.host()
        }
        switch route?.lowercased() {
        case nil, "", "home": self = .home
        case "settings": self = .settings
        default: return nil
        }
    }

    /// The analytics property for this link, so the event never carries a raw URL.
    var name: String {
        switch self {
        case .home: "home"
        case .settings: "settings"
        }
    }
}
