//
//  SettingsViewModelTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct SettingsViewModelTests {
    private let store = InMemoryStore()
    private let analytics = SpyAnalyticsClient()
    private let purchases = FakePurchaseClient()
    private let crashReporter = SpyCrashReporter()

    // MARK: - Subscription status

    @Test func `starts loading and shows neither Premium nor the upgrade`() {
        let viewModel = makeViewModel()

        #expect(viewModel.subscription == .loading)
        #expect(!viewModel.subscription.isPremium)
        #expect(!viewModel.subscription.offersUpgrade)
        #expect(!viewModel.subscription.offersManage)
    }

    @Test func `a subscribed read shows Premium and offers manage, not the upgrade`() async {
        purchases.entitlementResult = .success(.subscribed)
        let viewModel = makeViewModel()

        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .premium)
        #expect(viewModel.subscription.isPremium)
        #expect(!viewModel.subscription.offersUpgrade)
        #expect(viewModel.subscription.offersManage)
    }

    @Test func `a not-subscribed read shows Free and offers the upgrade`() async {
        purchases.entitlementResult = .success(.notSubscribed)
        let viewModel = makeViewModel()

        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .free)
        #expect(viewModel.subscription.offersUpgrade)
        #expect(!viewModel.subscription.offersManage)
    }

    /// Fail closed: an unknown answer is never Premium, and never the upgrade either, since
    /// the person may already be paying. Manage stays, so cancelling never needs the read.
    @Test func `a failed read is unavailable, reported, and never Premium`() async {
        purchases.entitlementResult = .failure(ScaffoldError(message: "Status unknown"))
        let viewModel = makeViewModel()

        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .unavailable(PresentableError(message: "Status unknown")))
        #expect(!viewModel.subscription.isPremium)
        #expect(!viewModel.subscription.offersUpgrade)
        #expect(viewModel.subscription.offersManage)
        #expect(crashReporter.captured.map(\.context) == ["Settings.refreshEntitlement"])
    }

    @Test func `a failed re-read replaces an earlier Premium`() async {
        let purchases = FakePurchaseClient(results: [
            .success(.subscribed),
            .failure(ScaffoldError(message: "Status unknown")),
        ])
        let viewModel = makeViewModel(purchases: purchases)

        await viewModel.refreshEntitlement()
        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .unavailable(PresentableError(message: "Status unknown")))
        #expect(!viewModel.subscription.isPremium)
    }

    @Test func `a cancelled read keeps what was showing and reports nothing`() async {
        let purchases = FakePurchaseClient(results: [.success(.subscribed), .failure(CancellationError())])
        let viewModel = makeViewModel(purchases: purchases)

        await viewModel.refreshEntitlement()
        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .premium)
        #expect(crashReporter.captured.isEmpty)
    }

    @Test func `a retry after a failure shows the new answer`() async {
        let purchases = FakePurchaseClient(results: [
            .failure(ScaffoldError(message: "Status unknown")),
            .success(.subscribed),
        ])
        let viewModel = makeViewModel(purchases: purchases)

        await viewModel.refreshEntitlement()
        await viewModel.refreshEntitlement()

        #expect(viewModel.subscription == .premium)
    }

    // MARK: - Restore, redeem and the paywall

    @Test func `restore runs and then re-reads the subscription`() async {
        purchases.entitlementResult = .success(.notSubscribed)
        purchases.restoreResult = .success(.subscribed)
        let viewModel = makeViewModel()
        await viewModel.refreshEntitlement()

        await viewModel.restore()

        #expect(purchases.restoreCount == 1)
        #expect(purchases.entitlementReadCount == 2)
        #expect(viewModel.subscription == .premium)
    }

    /// The client shows its own failure alert; the screen reports and changes nothing.
    @Test func `a failed restore is reported and leaves the status as it was`() async {
        purchases.entitlementResult = .success(.notSubscribed)
        purchases.restoreResult = .failure(ScaffoldError(message: "Restore failed"))
        let viewModel = makeViewModel()
        await viewModel.refreshEntitlement()

        await viewModel.restore()

        #expect(viewModel.subscription == .free)
        #expect(purchases.entitlementReadCount == 1)
        #expect(crashReporter.captured.map(\.context) == ["Settings.restore"])
    }

    @Test func `a redeemed code re-reads the subscription`() async {
        let purchases = FakePurchaseClient(results: [.success(.notSubscribed), .success(.subscribed)])
        let viewModel = makeViewModel(purchases: purchases)
        await viewModel.refreshEntitlement()

        await viewModel.offerCodeRedemptionFinished(.success(()))

        #expect(viewModel.subscription == .premium)
        #expect(crashReporter.captured.isEmpty)
    }

    @Test func `a failed redemption is reported and still re-read`() async {
        let viewModel = makeViewModel()

        await viewModel.offerCodeRedemptionFinished(.failure(ScaffoldError(message: "Sheet failed")))

        #expect(purchases.entitlementReadCount == 1)
        #expect(crashReporter.captured.map(\.context) == ["Settings.redeemCode"])
    }

    @Test(arguments: [PaywallOutcome.purchased, .restored])
    func `a purchase or restore in the paywall re-reads the subscription`(outcome: PaywallOutcome) async {
        let purchases = FakePurchaseClient(results: [.success(.notSubscribed), .success(.subscribed)])
        let viewModel = makeViewModel(purchases: purchases)
        await viewModel.refreshEntitlement()

        await viewModel.paywallClosed(outcome)

        #expect(viewModel.subscription == .premium)
    }

    @Test(arguments: [PaywallOutcome.declined, .unavailable])
    func `a paywall closed without buying costs no read`(outcome: PaywallOutcome) async {
        let viewModel = makeViewModel()

        await viewModel.paywallClosed(outcome)

        #expect(purchases.entitlementReadCount == 0)
        #expect(viewModel.subscription == .loading)
    }

    // MARK: - Share usage data

    @Test func `usage sharing is on until turned off`() {
        let viewModel = makeViewModel()

        #expect(viewModel.isSharingUsageData)
        #expect(SettingsViewModel.isSharingUsageData(in: store))
    }

    @Test func `turning usage sharing off stores it and tells analytics and purchases`() {
        let viewModel = makeViewModel()

        viewModel.setSharingUsageData(false)

        #expect(!viewModel.isSharingUsageData)
        #expect(store.value(forKey: .shareUsageData) == false)
        #expect(analytics.collectionChanges == [false])
        #expect(purchases.analyticsChanges == [false])
        #expect(!SettingsViewModel.isSharingUsageData(in: store))
    }

    @Test func `the stored choice survives a new screen`() {
        makeViewModel().setSharingUsageData(false)

        let viewModel = makeViewModel()

        #expect(!viewModel.isSharingUsageData)
    }

    @Test func `turning usage sharing back on reaches both clients`() {
        store.set(false, forKey: .shareUsageData)
        let viewModel = makeViewModel()

        viewModel.setSharingUsageData(true)

        #expect(viewModel.isSharingUsageData)
        #expect(store.value(forKey: .shareUsageData) == true)
        #expect(analytics.collectionChanges == [true])
        #expect(purchases.analyticsChanges == [true])
    }

    @Test func `setting the value it already has calls nothing`() {
        let viewModel = makeViewModel()

        viewModel.setSharingUsageData(true)

        #expect(analytics.collectionChanges.isEmpty)
        #expect(purchases.analyticsChanges.isEmpty)
    }

    // MARK: - Screen and rows

    @Test func `appearing records the screen once`() {
        let viewModel = makeViewModel()

        viewModel.didAppear()
        viewModel.didAppear()

        #expect(analytics.screens == [.settings])
    }

    @Test func `rows with no configured value are hidden`() {
        let viewModel = makeViewModel(links: SettingsLinks())

        #expect(viewModel.privacyPolicyURL == nil)
        #expect(viewModel.termsOfUseURL == nil)
        #expect(viewModel.supportMailURL == nil)
        #expect(viewModel.reviewURL == nil)
    }

    @Test func `configured links are passed through`() throws {
        let privacy = try #require(URL(string: "https://example.com/privacy"))
        let terms = try #require(URL(string: "https://example.com/terms"))
        let viewModel = makeViewModel(
            links: SettingsLinks(
                privacyPolicyURL: privacy,
                termsOfUseURL: terms,
                supportEmail: "help@example.com",
                appStoreID: "1234567890",
            ),
        )

        #expect(viewModel.privacyPolicyURL == privacy)
        #expect(viewModel.termsOfUseURL == terms)
        #expect(viewModel.reviewURL?.absoluteString == "https://apps.apple.com/app/id1234567890?action=write-review")
        #expect(viewModel.supportMailURL?.scheme == "mailto")
    }

    @Test func `the version shows the marketing version and the build`() {
        #expect(makeViewModel().version == "2.3 (45)")
    }

    /// The body carries what a reply needs, and the URL decodes back to exactly that text.
    @Test func `the support email carries the version, device and install id`() throws {
        let installID = try #require(UUID(uuidString: "6B1F1A52-3C1B-4E57-9B0B-2B8F9F3C8D11"))
        let viewModel = makeViewModel(
            links: SettingsLinks(supportEmail: "help@example.com"),
            installID: installID,
        )

        let url = try #require(viewModel.supportMailURL)
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let body = try #require(items.first { $0.name == "body" }?.value)

        #expect(url.absoluteString.hasPrefix("mailto:help@example.com?subject="))
        #expect(items.first { $0.name == "subject" }?.value?.contains("Habit & Co+") == true)
        #expect(body.contains("Habit & Co+ 2.3 (45)"))
        #expect(body.contains("iOS 18.4, iPhone17,1"))
        #expect(body.contains("Install ID: 6B1F1A52-3C1B-4E57-9B0B-2B8F9F3C8D11"))
    }

    @Test func `manage is offered unless the app runs on a Mac`() {
        #expect(makeViewModel().canManageSubscriptions)
        #expect(!makeViewModel(canManageSubscriptions: false).canManageSubscriptions)
    }

    // MARK: - Helpers

    /// An app name with `&` and `+` in it, so the support email has to encode both.
    private static let device = DeviceInfo(
        appName: "Habit & Co+",
        appVersion: "2.3",
        buildNumber: "45",
        systemName: "iOS",
        systemVersion: "18.4",
        hardwareIdentifier: "iPhone17,1",
    )

    private func makeViewModel(
        purchases: FakePurchaseClient? = nil,
        links: SettingsLinks = SettingsLinks(),
        installID: UUID = UUID(),
        canManageSubscriptions: Bool = true,
    ) -> SettingsViewModel {
        SettingsViewModel(
            purchases: purchases ?? self.purchases,
            analytics: analytics,
            store: store,
            links: links,
            installID: installID,
            device: Self.device,
            canManageSubscriptions: canManageSubscriptions,
            crashReporter: crashReporter,
        )
    }
}
