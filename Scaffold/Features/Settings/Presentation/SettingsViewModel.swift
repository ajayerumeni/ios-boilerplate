//
//  SettingsViewModel.swift
//  Scaffold
//

import Foundation

/// Subscription status, the usage-data switch, and the links Settings opens.
///
/// Every path that can change the subscription — appearing, returning to the foreground, a
/// restore, a redeemed code, a purchase in the upgrade paywall, the manage sheet closing —
/// ends in `refreshEntitlement()`, so "Premium" shows exactly when a successful read said so.
@Observable
final class SettingsViewModel {
    private(set) var subscription: SettingsSubscriptionState = .loading
    private(set) var isSharingUsageData: Bool

    let privacyPolicyURL: URL?
    let termsOfUseURL: URL?
    let supportMailURL: URL?
    let reviewURL: URL?
    /// "1.4 (27)": the marketing version and the build, which is what a support reply needs.
    let version: String
    /// False for an iPhone app running on a Mac, where the App Store's manage sheet is not
    /// offered and the row would open nothing.
    let canManageSubscriptions: Bool

    /// A sheet or the paywall closing brings the screen back on screen; that is not a
    /// second visit.
    @ObservationIgnored private var hasAppeared = false

    private let purchases: any PurchaseClient
    private let analytics: any AnalyticsClient
    private let store: any KeyValueStore
    private let crashReporter: any CrashReporter

    /// - Parameter installID: The `InstallIdentity` id, put in the support email so a
    ///   message can be matched to the analytics person and the purchase history.
    init(
        purchases: any PurchaseClient,
        analytics: any AnalyticsClient,
        store: any KeyValueStore,
        links: SettingsLinks,
        installID: UUID,
        device: DeviceInfo = .current(),
        canManageSubscriptions: Bool = !ProcessInfo.processInfo.isiOSAppOnMac,
        crashReporter: any CrashReporter = NoOpCrashReporter(),
    ) {
        self.purchases = purchases
        self.analytics = analytics
        self.store = store
        self.crashReporter = crashReporter
        self.canManageSubscriptions = canManageSubscriptions
        privacyPolicyURL = links.privacyPolicyURL
        termsOfUseURL = links.termsOfUseURL
        reviewURL = links.reviewURL
        version = "\(device.appVersion) (\(device.buildNumber))"
        supportMailURL = links.supportMailURL(
            subject: String(localized: "\(device.appName) support"),
            body: Self.supportMailBody(device: device, installID: installID),
        )
        isSharingUsageData = Self.isSharingUsageData(in: store)
    }

    /// The stored choice, on until someone turns it off. The app delegate applies it to the
    /// analytics and purchase clients at launch, before either sends anything.
    static func isSharingUsageData(in store: any KeyValueStore) -> Bool {
        store.value(forKey: .shareUsageData) ?? true
    }

    func didAppear() {
        guard !hasAppeared else { return }
        hasAppeared = true
        analytics.screen(.settings)
    }

    /// Never passes back through `.loading`, so a re-read does not flash a spinner over a
    /// status already shown.
    func refreshEntitlement() async {
        do {
            subscription = switch try await purchases.entitlement() {
            case .subscribed: .premium
            case .notSubscribed: .free
            }
        } catch where error.isCancellation {
            // The read was abandoned, not answered; whatever was showing still stands.
        } catch {
            // Fail closed, even over a "Premium" read earlier: an answer that cannot be
            // confirmed now is not one to keep showing.
            subscription = .unavailable(
                PresentableError(error, reportedTo: crashReporter, context: "Settings.refreshEntitlement"),
            )
        }
    }

    /// A failure is reported and nothing more: the purchase client shows its own alert, and
    /// a second message here would double it.
    func restore() async {
        do {
            try await purchases.restore()
        } catch {
            crashReporter.report(error, context: "Settings.restore")
            return
        }
        await refreshEntitlement()
    }

    /// Only an outcome that can have changed the subscription costs a read.
    func paywallClosed(_ outcome: PaywallOutcome) async {
        switch outcome {
        case .purchased, .restored:
            await refreshEntitlement()
        case .declined, .unavailable:
            break
        }
    }

    /// Re-reads on failure too: the sheet can fail after the code was already redeemed, and
    /// the read is what says so. The redeemed transaction reaches the purchase client through
    /// StoreKit's transaction updates, never through this result.
    func offerCodeRedemptionFinished(_ result: Result<Void, any Error>) async {
        if case let .failure(error) = result {
            crashReporter.report(error, context: "Settings.redeemCode")
        }
        await refreshEntitlement()
    }

    /// Stored first, so the choice holds at the next launch even if a client call misbehaves.
    func setSharingUsageData(_ isOn: Bool) {
        guard isOn != isSharingUsageData else { return }
        isSharingUsageData = isOn
        store.set(isOn, forKey: .shareUsageData)
        analytics.setCollectionEnabled(isOn)
        purchases.setAnalyticsEnabled(isOn)
    }

    /// Blank lines first, for the user to write in. The diagnostics stay in English whatever
    /// the app's language, because they are read by whoever answers, not by the sender.
    /// Lines end in CRLF, which RFC 6068 requires of a `mailto:` body.
    private static func supportMailBody(device: DeviceInfo, installID: UUID) -> String {
        [
            "",
            "",
            "---",
            "\(device.appName) \(device.appVersion) (\(device.buildNumber))",
            "\(device.systemName) \(device.systemVersion), \(device.hardwareIdentifier)",
            "Install ID: \(installID.uuidString)",
        ]
        .joined(separator: "\r\n")
    }
}

/// What the subscription section shows.
///
/// There is deliberately no case meaning "probably Premium": a read that failed is
/// `.unavailable`, which offers a retry and a restore and never the Premium badge.
///
/// `Equatable` so the `@Observable` setter can skip redundant invalidations.
enum SettingsSubscriptionState: Equatable {
    case loading
    case premium
    case free
    case unavailable(PresentableError)

    var isPremium: Bool {
        self == .premium
    }

    /// Only a confirmed free user is offered the upgrade paywall. Someone whose read failed
    /// may already be paying, and selling them the same plan again is the worse mistake.
    var offersUpgrade: Bool {
        self == .free
    }

    /// For anyone who may have a subscription to change or cancel, including when the read
    /// failed: cancelling must never depend on the app being able to confirm the plan.
    var offersManage: Bool {
        switch self {
        case .premium, .unavailable: true
        case .loading, .free: false
        }
    }
}

nonisolated extension StorageKey where Value == Bool {
    static var shareUsageData: StorageKey<Bool> {
        .init("settings.shareUsageData")
    }
}

extension SettingsViewModel {
    /// Seeds a view model in a fixed state for `#Preview`.
    static func preview(
        subscription: SettingsSubscriptionState,
        links: SettingsLinks = SettingsLinks(
            privacyPolicyURL: URL(string: "https://example.com/privacy"),
            termsOfUseURL: URL(string: "https://example.com/terms"),
            supportEmail: "support@example.com",
            appStoreID: "1234567890",
        ),
    ) -> SettingsViewModel {
        let viewModel = SettingsViewModel(
            purchases: PreviewPurchaseClient(),
            analytics: NoOpAnalyticsClient(),
            store: UserDefaultsKeyValueStore(),
            links: links,
            installID: UUID(),
        )
        viewModel.subscription = subscription
        return viewModel
    }
}

/// Every read comes back cancelled, which `refreshEntitlement()` ignores, so a preview keeps
/// the status it was seeded with when the screen reads on appearing.
private struct PreviewPurchaseClient: PurchaseClient {
    func start(installID: UUID) {}
    func entitlement() async throws -> Entitlement {
        throw CancellationError()
    }

    func restore() async throws {}
    func setAttributes(_ attributes: [UserAttribute: AttributeValue]) {}
    func setAnalyticsEnabled(_ isEnabled: Bool) {}
}
