//
//  SettingsLinksTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

struct SettingsLinksTests {
    // MARK: - Review link

    @Test func `the review link opens the write-a-review page for the app`() {
        let links = SettingsLinks(appStoreID: "6478123456")

        #expect(links.reviewURL?.absoluteString == "https://apps.apple.com/app/id6478123456?action=write-review")
    }

    /// A bundle identifier or a stray "id" prefix in the key would open a "not found" page.
    @Test(arguments: ["", "com.example.app", "id6478123456", "64781 23456", "+6478123456"])
    func `an App Store ID that is not all digits hides the review row`(appStoreID: String) {
        #expect(SettingsLinks(appStoreID: appStoreID).reviewURL == nil)
    }

    @Test func `no App Store ID hides the review row`() {
        #expect(SettingsLinks().reviewURL == nil)
    }

    // MARK: - Support email

    @Test func `the support email encodes everything but unreserved characters`() {
        let links = SettingsLinks(supportEmail: "help@example.com")

        let url = links.supportMailURL(subject: "Hi & bye+", body: "a=b\r\nc?d#e 100%")

        #expect(
            url?.absoluteString
                == "mailto:help@example.com?subject=Hi%20%26%20bye%2B&body=a%3Db%0D%0Ac%3Fd%23e%20100%25",
        )
    }

    @Test func `the support email decodes back to the original text`() throws {
        let subject = "Support: Habit & Co+ ✓"
        let body = "\r\n\r\n---\r\nInstall ID: 123"
        let links = SettingsLinks(supportEmail: "help+app@example.com")

        let url = try #require(links.supportMailURL(subject: subject, body: body))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(components.path == "help+app@example.com")
        #expect(components.queryItems?.first { $0.name == "subject" }?.value == subject)
        #expect(components.queryItems?.first { $0.name == "body" }?.value == body)
    }

    @Test(arguments: [nil, "", "support"] as [String?])
    func `no usable support address hides the support row`(supportEmail: String?) {
        let links = SettingsLinks(supportEmail: supportEmail)

        #expect(links.supportMailURL(subject: "Subject", body: "Body") == nil)
    }

    // MARK: - Configuration

    @Test func `links are read from the app configuration`() throws {
        let privacy = try #require(URL(string: "https://example.com/privacy"))
        let terms = try #require(URL(string: "https://example.com/terms"))
        let config = AppConfig(
            superwallAPIKey: nil,
            sentryDSN: nil,
            postHogAPIKey: nil,
            privacyPolicyURL: privacy,
            termsOfUseURL: terms,
            supportEmail: "help@example.com",
            appStoreID: "6478123456",
        )

        #expect(
            SettingsLinks(config: config)
                == SettingsLinks(
                    privacyPolicyURL: privacy,
                    termsOfUseURL: terms,
                    supportEmail: "help@example.com",
                    appStoreID: "6478123456",
                ),
        )
    }
}
