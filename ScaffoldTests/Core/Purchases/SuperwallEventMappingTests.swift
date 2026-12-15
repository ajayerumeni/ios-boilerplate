//
//  SuperwallEventMappingTests.swift
//  ScaffoldTests
//

import Foundation
import SuperwallKit
import Testing
@testable import Scaffold

/// Pins which Superwall events reach analytics and what they carry.
///
/// Most paywall events wrap a `PaywallInfo`, which the SDK gives no public initialiser, so
/// those are covered through `paywallEvent(_:paywall:productID:extra:)`, the one place their
/// properties are built. Events that need no `PaywallInfo` go through the whole mapping.
struct SuperwallEventMappingTests {
    @Test func `lifecycle events are not forwarded`() {
        let unforwarded: [SuperwallEvent] = [
            .firstSeen,
            .appOpen,
            .appLaunch,
            .sessionStart,
            .appClose,
            .configRefresh,
            .paywallResponseLoadStart(triggeredPlacementName: "premium_feature"),
            .userAttributes([:]),
        ]

        for event in unforwarded {
            #expect(SuperwallPurchaseClient.analyticsEvent(for: event) == nil, "\(event.description)")
        }
    }

    @Test func `a paywall that fails to load names its placement`() {
        let event = SuperwallPurchaseClient.analyticsEvent(
            for: .paywallResponseLoadFail(triggeredPlacementName: "onboarding_complete"),
        )

        #expect(event == AnalyticsEvent(.paywallLoadFailed, properties: ["placement": "onboarding_complete"]))
    }

    @Test func `a load failure without a placement sends no empty property`() {
        let event = SuperwallPurchaseClient.analyticsEvent(for: .paywallResponseLoadFail(triggeredPlacementName: nil))

        #expect(event == AnalyticsEvent(.paywallLoadFailed))
    }

    @Test func `an Apple Ads match carries its source and confidence`() {
        let info = AttributionMatchInfo(
            provider: .appleSearchAds,
            matched: true,
            source: "apple_search_ads",
            confidence: .high,
        )

        let event = SuperwallPurchaseClient.analyticsEvent(for: .attributionMatch(info: info))

        #expect(event?.name == .attributionMatched)
        #expect(event?.properties == [
            "provider": "apple_search_ads",
            "matched": "true",
            "source": "apple_search_ads",
            "confidence": "high",
        ])
    }

    /// The share of installs with no attributable source is worth seeing, so a miss is sent.
    @Test func `an attribution miss is forwarded with its reason`() {
        let info = AttributionMatchInfo(provider: .appleSearchAds, matched: false, reason: "no_attribution")

        let event = SuperwallPurchaseClient.analyticsEvent(for: .attributionMatch(info: info))

        #expect(event?.properties == ["provider": "apple_search_ads", "matched": "false", "reason": "no_attribution"])
    }

    @Test func `a review request from a paywall is told apart from the app's own`() {
        let event = SuperwallPurchaseClient.analyticsEvent(for: .reviewRequested(count: 2))

        #expect(event == AnalyticsEvent(.reviewRequested, properties: ["source": "paywall", "count": "2"]))
    }

    @Test func `paywall events carry the paywall, placement, experiment and product`() {
        let paywall = SuperwallPurchaseClient.PaywallFields(
            identifier: "onboarding-v2",
            placement: "onboarding_complete",
            experimentID: "exp_1",
            variantID: "var_b",
        )

        let event = SuperwallPurchaseClient.paywallEvent(
            .transactionStarted,
            paywall: paywall,
            productID: "pro_annual",
        )

        #expect(event.name == .transactionStarted)
        #expect(event.properties == [
            "paywall_id": "onboarding-v2",
            "placement": "onboarding_complete",
            "experiment_id": "exp_1",
            "variant_id": "var_b",
            "product_id": "pro_annual",
        ])
    }

    @Test func `absent paywall fields are left out rather than sent empty`() {
        let event = SuperwallPurchaseClient.paywallEvent(
            .paywallDeclined,
            paywall: SuperwallPurchaseClient.PaywallFields(identifier: "standard"),
        )

        #expect(event == AnalyticsEvent(.paywallDeclined, properties: ["paywall_id": "standard"]))
    }

    @Test func `extra properties travel alongside the paywall's`() {
        let event = SuperwallPurchaseClient.paywallEvent(
            .transactionFailed,
            paywall: SuperwallPurchaseClient.PaywallFields(identifier: "standard"),
            extra: ["reason": "pending"],
        )

        #expect(event.properties == ["paywall_id": "standard", "reason": "pending"])
    }

    /// A funnel joins the two dashboards by name, so a rename on either side is caught here.
    @Test func `forwarded names match Superwall's where the SDK spells them the same`() {
        let attribution = SuperwallEvent.attributionMatch(info: AttributionMatchInfo(provider: .mmp, matched: false))
        let review = SuperwallEvent.reviewRequested(count: 1)

        #expect(attribution.description == AnalyticsEvent.Name.attributionMatched.rawValue)
        #expect(review.description == AnalyticsEvent.Name.reviewRequested.rawValue)
    }
}
