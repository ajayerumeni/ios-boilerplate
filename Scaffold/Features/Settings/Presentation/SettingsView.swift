//
//  SettingsView.swift
//  Scaffold
//

import StoreKit
import SwiftUI
import UIKit

/// Subscription, notifications, privacy, support, legal and version, in a system grouped
/// list.
///
/// A system `List` rather than custom rows: it brings Dynamic Type, resizing and Liquid Glass
/// on iOS 26 for nothing, and Settings is the one screen people expect to look like Settings.
/// Theme tokens still colour it, so a rebrand reaches it.
///
/// The parent owns every presentation (paywall, manage sheet, redeem sheet); each section is
/// its own view and only asks for one through a closure.
struct SettingsView: View {
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: SettingsViewModel
    @State private var isPaywallPresented = false
    @State private var isManagingSubscriptions = false
    @State private var isRedeemingCode = false

    init(viewModel: SettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            SettingsSubscriptionSection(
                state: viewModel.subscription,
                canManageSubscriptions: viewModel.canManageSubscriptions,
                upgrade: { isPaywallPresented = true },
                manage: { isManagingSubscriptions = true },
                redeem: { isRedeemingCode = true },
                restore: { await viewModel.restore() },
                retry: { await viewModel.refreshEntitlement() },
            )

            SettingsNotificationsSection()

            SettingsPrivacySection(
                isSharingUsageData: Binding(
                    get: { viewModel.isSharingUsageData },
                    set: { viewModel.setSharingUsageData($0) },
                ),
            )

            if viewModel.supportMailURL != nil || viewModel.reviewURL != nil {
                SettingsSupportSection(mailURL: viewModel.supportMailURL, reviewURL: viewModel.reviewURL)
            }

            if viewModel.privacyPolicyURL != nil || viewModel.termsOfUseURL != nil {
                SettingsLegalSection(
                    privacyPolicyURL: viewModel.privacyPolicyURL,
                    termsOfUseURL: viewModel.termsOfUseURL,
                )
            }

            SettingsAboutSection(version: viewModel.version)
        }
        .listStyle(.insetGrouped)
        // Rows otherwise take the system's fonts, which a theme change would not reach.
        // Headers and footers set the caption role themselves.
        .font(theme.font.body)
        .scrollContentBackground(.hidden)
        .background(theme.color.background)
        .tint(theme.color.accent)
        .navigationTitle("Settings")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("SettingsView")
        .onAppear { viewModel.didAppear() }
        // Each return to the foreground re-reads, which is when a change made in the App
        // Store's subscription settings, a refund or an expiry shows up.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await viewModel.refreshEntitlement()
        }
        .paywall(.settingsUpgrade, isPresented: $isPaywallPresented) { outcome in
            Task { await viewModel.paywallClosed(outcome) }
        }
        .manageSubscriptionsSheet(isPresented: $isManagingSubscriptions)
        // The sheet reports nothing back, so its closing is the moment to read: a cancel or
        // a plan change made in it would otherwise wait for the next foreground.
        .onChange(of: isManagingSubscriptions) { _, isPresented in
            guard !isPresented else { return }
            Task { await viewModel.refreshEntitlement() }
        }
        // Deprecated from iOS 27 in favour of `offerCodeRedemption(options:isPresented:onCompletion:)`,
        // which does not exist on iOS 18. The deprecation does not warn while the deployment
        // target is below 27; move to the new one when the target reaches it.
        .offerCodeRedemption(isPresented: $isRedeemingCode) { result in
            Task { await viewModel.offerCodeRedemptionFinished(result) }
        }
    }
}

// MARK: - Sections

private struct SettingsSubscriptionSection: View {
    @Environment(\.theme) private var theme

    let state: SettingsSubscriptionState
    let canManageSubscriptions: Bool
    let upgrade: () -> Void
    let manage: () -> Void
    let redeem: () -> Void
    let restore: () async -> Void
    let retry: () async -> Void

    var body: some View {
        Section {
            LabeledContent("Status") {
                SettingsSubscriptionStatus(state: state)
            }
            .accessibilityIdentifier("settingsSubscriptionStatus")

            if state.offersUpgrade {
                Button("Upgrade to Premium", action: upgrade)
                    .accessibilityIdentifier("settingsUpgradeButton")
            }

            if case .unavailable = state {
                AsyncButton("Try again") {
                    await retry()
                }
                .accessibilityIdentifier("settingsRetryButton")
            }

            if canManageSubscriptions, state.offersManage {
                Button("Manage subscription", action: manage)
                    .accessibilityIdentifier("settingsManageSubscriptionButton")
            }

            AsyncButton("Restore purchases") {
                await restore()
            }
            .accessibilityIdentifier("settingsRestoreButton")

            Button("Redeem code", action: redeem)
                .accessibilityIdentifier("settingsRedeemCodeButton")
        } header: {
            Text("Subscription")
                .font(theme.font.caption)
        } footer: {
            if case let .unavailable(error) = state {
                Text(error.message)
                    .font(theme.font.caption)
            }
        }
        .listRowBackground(theme.color.surface)
    }
}

/// The value half of the status row. Premium carries a symbol as well as a colour, because
/// colour alone does not survive a colour-vision deficiency.
private struct SettingsSubscriptionStatus: View {
    @Environment(\.theme) private var theme

    let state: SettingsSubscriptionState

    var body: some View {
        switch state {
        case .loading:
            ProgressView()
                .accessibilityLabel("Checking")
        case .premium:
            Label("Premium", systemImage: "checkmark.seal.fill")
                .foregroundStyle(theme.color.success)
        case .free:
            Text("Free")
                .foregroundStyle(theme.color.textSecondary)
        case .unavailable:
            Text("Couldn't check")
                .foregroundStyle(theme.color.danger)
        }
    }
}

private struct SettingsNotificationsSection: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Section {
            // The app's own page in the Settings app, not the top level, so turning reminders
            // back on is one switch away.
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link(destination: url) {
                    SettingsRowLabel(title: "Notification settings", systemImage: "bell.badge")
                }
                .accessibilityIdentifier("settingsNotificationsLink")
            }
        } header: {
            Text("Notifications")
                .font(theme.font.caption)
        } footer: {
            Text("Choose which reminders arrive, and how, in the Settings app.")
                .font(theme.font.caption)
        }
        .listRowBackground(theme.color.surface)
    }
}

private struct SettingsPrivacySection: View {
    @Environment(\.theme) private var theme

    @Binding var isSharingUsageData: Bool

    var body: some View {
        Section {
            Toggle("Share usage data", isOn: $isSharingUsageData)
                .accessibilityIdentifier("settingsShareUsageToggle")
        } header: {
            Text("Privacy")
                .font(theme.font.caption)
        } footer: {
            Text("Shows us which features get used, so we know what to improve. Purchases work either way.")
                .font(theme.font.caption)
        }
        .listRowBackground(theme.color.surface)
    }
}

private struct SettingsSupportSection: View {
    @Environment(\.theme) private var theme

    let mailURL: URL?
    let reviewURL: URL?

    var body: some View {
        Section {
            if let mailURL {
                Link(destination: mailURL) {
                    SettingsRowLabel(title: "Contact support", systemImage: "envelope")
                }
                .accessibilityIdentifier("settingsSupportLink")
            }

            if let reviewURL {
                Link(destination: reviewURL) {
                    SettingsRowLabel(title: "Rate the app", systemImage: "star")
                }
                .accessibilityIdentifier("settingsRateLink")
            }
        } header: {
            Text("Support")
                .font(theme.font.caption)
        }
        .listRowBackground(theme.color.surface)
    }
}

private struct SettingsLegalSection: View {
    @Environment(\.theme) private var theme

    let privacyPolicyURL: URL?
    let termsOfUseURL: URL?

    var body: some View {
        Section {
            if let privacyPolicyURL {
                Link(destination: privacyPolicyURL) {
                    SettingsRowLabel(title: "Privacy policy", systemImage: "hand.raised")
                }
                .accessibilityIdentifier("settingsPrivacyPolicyLink")
            }

            if let termsOfUseURL {
                Link(destination: termsOfUseURL) {
                    SettingsRowLabel(title: "Terms of use", systemImage: "doc.text")
                }
                .accessibilityIdentifier("settingsTermsLink")
            }
        } header: {
            Text("Legal")
                .font(theme.font.caption)
        }
        .listRowBackground(theme.color.surface)
    }
}

private struct SettingsAboutSection: View {
    @Environment(\.theme) private var theme

    let version: String

    var body: some View {
        Section {
            LabeledContent("Version", value: version)
                .accessibilityIdentifier("settingsVersionLabel")
        } header: {
            Text("About")
                .font(theme.font.caption)
        }
        .listRowBackground(theme.color.surface)
    }
}

/// A link row reads as a row, in the text colour, rather than as a tinted button: it leaves
/// the app, which is navigation rather than an action.
private struct SettingsRowLabel: View {
    @Environment(\.theme) private var theme

    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .foregroundStyle(theme.color.textPrimary)
    }
}

// MARK: - Previews

#Preview("Free") {
    NavigationStack {
        SettingsView(viewModel: .preview(subscription: .free))
    }
}

#Preview("Premium — dark") {
    NavigationStack {
        SettingsView(viewModel: .preview(subscription: .premium))
    }
    .preferredColorScheme(.dark)
}

#Preview("Couldn't check") {
    NavigationStack {
        SettingsView(
            viewModel: .preview(
                subscription: .unavailable(PresentableError(message: "The Internet connection appears to be offline.")),
            ),
        )
    }
}

#Preview("No links configured — large type") {
    NavigationStack {
        SettingsView(viewModel: .preview(subscription: .loading, links: SettingsLinks()))
    }
    .dynamicTypeSize(.accessibility3)
}
