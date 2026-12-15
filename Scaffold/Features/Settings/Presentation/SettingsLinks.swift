//
//  SettingsLinks.swift
//  Scaffold
//

import Foundation

/// The public links and identifiers Settings shows. Each is optional, and a `nil` hides its
/// row: a clone that has not filled them in ships no dead link and no `mailto:` to nobody.
///
/// A value rather than a read of `AppConfig` inside the view model, so a test can show or
/// hide any row without a bundle.
nonisolated struct SettingsLinks: Equatable, Sendable {
    let privacyPolicyURL: URL?
    let termsOfUseURL: URL?
    let supportEmail: String?
    /// The numeric Apple ID from App Store Connect, not the bundle identifier.
    let appStoreID: String?

    init(
        privacyPolicyURL: URL? = nil,
        termsOfUseURL: URL? = nil,
        supportEmail: String? = nil,
        appStoreID: String? = nil,
    ) {
        self.privacyPolicyURL = privacyPolicyURL
        self.termsOfUseURL = termsOfUseURL
        self.supportEmail = supportEmail
        self.appStoreID = appStoreID
    }

    init(config: AppConfig) {
        self.init(
            privacyPolicyURL: config.privacyPolicyURL,
            termsOfUseURL: config.termsOfUseURL,
            supportEmail: config.supportEmail,
            appStoreID: config.appStoreID,
        )
    }

    /// The App Store's write-a-review page, which opens straight to the review sheet.
    ///
    /// A link rather than `requestReview`: the system prompt is rationed to three a year and
    /// may show nothing at all, which reads as a broken button when someone asked to rate.
    /// `nil` unless the ID is all digits, so a bundle identifier pasted into the wrong key
    /// hides the row instead of opening a "not found" page.
    var reviewURL: URL? {
        guard let appStoreID, !appStoreID.isEmpty, appStoreID.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")
    }

    /// A `mailto:` to the support address with the subject and body filled in.
    ///
    /// Encoded by hand rather than through `URLComponents.queryItems`, which leaves `+`, `&`
    /// and `=` as they are inside a value: Mail reads a `+` as a space and cuts the body at
    /// the first `&`. Only RFC 3986's unreserved characters pass through here.
    func supportMailURL(subject: String, body: String) -> URL? {
        guard
            let supportEmail,
            supportEmail.contains("@"),
            let address = supportEmail.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let subject = subject.addingPercentEncoding(withAllowedCharacters: Self.unreserved),
            let body = body.addingPercentEncoding(withAllowedCharacters: Self.unreserved)
        else {
            return nil
        }
        return URL(string: "mailto:\(address)?subject=\(subject)&body=\(body)")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~",
    )
}
