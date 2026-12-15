//
//  SuperwallPurchaseClientTests.swift
//  ScaffoldTests
//

import Foundation
import SuperwallKit
import Testing
@testable import Scaffold

/// Pins the translation from the SDK's subscription status to the app's `Entitlement`.
///
/// Nothing here configures the SDK: that installs a process-wide singleton and opens a
/// connection, which is precisely what a unit test must not do.
///
/// The app module defaults to `MainActor` isolation, which isolates `Entitlement`'s
/// `Equatable` conformance. The test target has no such default, so it opts in.
@MainActor
struct SuperwallPurchaseClientTests {
    /// The one that matters. `.unknown` means the SDK has not decided yet — offline on a
    /// first launch it may never decide — and an answer in either direction would be a guess.
    @Test func `an unknown status is not an answer`() {
        #expect(SuperwallPurchaseClient.entitlement(for: .unknown, identifier: nil) == nil)
    }

    @Test func `an inactive status is not subscribed`() {
        #expect(SuperwallPurchaseClient.entitlement(for: .inactive, identifier: nil) == .notSubscribed)
    }

    @Test func `any active entitlement subscribes when no identifier is required`() {
        let status = SubscriptionStatus.active([SuperwallKit.Entitlement(id: "pro")])

        #expect(SuperwallPurchaseClient.entitlement(for: status, identifier: nil) == .subscribed)
    }

    @Test func `a required identifier ignores other tiers`() {
        let status = SubscriptionStatus.active([SuperwallKit.Entitlement(id: "basic")])

        #expect(SuperwallPurchaseClient.entitlement(for: status, identifier: "pro") == .notSubscribed)
        #expect(SuperwallPurchaseClient.entitlement(for: status, identifier: "basic") == .subscribed)
    }

    /// `.active` is the SDK's claim about the set, not about each member.
    @Test func `an inactive entitlement inside an active status does not subscribe`() throws {
        let status = try SubscriptionStatus.active([Self.entitlement(id: "pro", isActive: false)])

        #expect(SuperwallPurchaseClient.entitlement(for: status, identifier: nil) == .notSubscribed)
    }

    /// A build with a Superwall key boots the SDK in the test host, so this only runs
    /// where `start(installID:)` has not been called.
    @Test(.enabled(if: !Superwall.isInitialized))
    func `a read before start fails rather than reporting not subscribed`() async {
        await #expect(throws: (any Error).self) {
            try await SuperwallPurchaseClient(apiKey: "pk_x", analytics: NoOpAnalyticsClient()).entitlement()
        }
    }

    /// The SDK's memberwise initialiser is internal, so anything beyond an identifier is
    /// built the way the SDK itself receives it: decoded.
    private static func entitlement(id: String, isActive: Bool) throws -> SuperwallKit.Entitlement {
        let fields: [String: Any] = ["identifier": id, "type": "SERVICE_LEVEL", "isActive": isActive]
        let data = try JSONSerialization.data(withJSONObject: fields)
        return try JSONDecoder().decode(SuperwallKit.Entitlement.self, from: data)
    }
}
