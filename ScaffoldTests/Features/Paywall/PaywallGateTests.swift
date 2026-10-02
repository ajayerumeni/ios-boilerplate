//
//  PaywallGateTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// The gate decides who gets the paid product, so the two failure modes worth naming are
/// asymmetric but both fatal: unlock without a subscription and the app is free; lock out a
/// subscriber whose network blipped and the refund arrives instead.
///
/// The app module defaults to `MainActor` isolation, so `PurchaseClient` is main-actor
/// isolated at the protocol surface. The test target has no such default, so it opts in.
@MainActor
struct PaywallGateTests {
    @Test func `starts in loading before the first read`() {
        let viewModel = PaywallGateViewModel(purchases: FakePurchaseClient(), isPaywallAvailable: true)

        #expect(viewModel.state == .loading)
        #expect(viewModel.state.isEntitled == false)
    }

    @Test func `an active entitlement passes through to the content`() async {
        let viewModel = PaywallGateViewModel(
            purchases: FakePurchaseClient(results: [.success(.subscribed)]),
            isPaywallAvailable: true,
        )

        await viewModel.refresh()

        #expect(viewModel.state == .entitled)
        #expect(viewModel.state.isEntitled)
    }

    @Test func `no entitlement shows the paywall`() async {
        let viewModel = PaywallGateViewModel(
            purchases: FakePurchaseClient(results: [.success(.notSubscribed)]),
            isPaywallAvailable: true,
        )

        await viewModel.refresh()

        #expect(viewModel.state == .notEntitled)
        #expect(viewModel.state.isEntitled == false)
    }

    /// The one that gives the product away if it regresses.
    @Test func `a failed read does not grant access`() async {
        let crashReporter = SpyCrashReporter()
        let viewModel = PaywallGateViewModel(
            purchases: FakePurchaseClient(results: [.failure(offlineError)]),
            crashReporter: crashReporter,
            isPaywallAvailable: true,
        )

        await viewModel.refresh()

        #expect(viewModel.state.isEntitled == false)
        #expect(viewModel.state == .failed(PresentableError(message: "Offline")))
        #expect(crashReporter.captured.map(\.context) == ["PaywallGate.refresh"])
    }

    /// The one that locks out paying users if it regresses.
    @Test func `retrying after a failure succeeds`() async {
        let client = FakePurchaseClient(results: [.failure(offlineError), .success(.subscribed)])
        let viewModel = PaywallGateViewModel(purchases: client, isPaywallAvailable: true)

        await viewModel.refresh()
        #expect(viewModel.state.isEntitled == false)

        await viewModel.refresh()

        #expect(viewModel.state == .entitled)
        #expect(client.entitlementReadCount == 2)
    }

    /// Leaving the screen, or the app going inactive, cancels a read in flight. That is not
    /// an answer, and rendering it would put a raw error where the upsell was.
    @Test func `a cancelled read leaves the state unchanged`() async {
        let client = FakePurchaseClient(results: [.success(.notSubscribed), .failure(CancellationError())])
        let viewModel = PaywallGateViewModel(purchases: client, isPaywallAvailable: true)

        await viewModel.refresh()
        await viewModel.refresh()

        #expect(viewModel.state == .notEntitled)
    }

    /// Passing through `.loading` would also remove the button that started the read, and
    /// SwiftUI cancels a removed button's work.
    @Test func `a refresh after the first answer does not pass through loading`() async {
        let client = FakePurchaseClient(results: [.success(.subscribed)])
        let viewModel = PaywallGateViewModel(purchases: client, isPaywallAvailable: true)
        await viewModel.refresh()
        var stateDuringRead: PaywallGateViewState?
        client.onRead = { stateDuringRead = viewModel.state }

        await viewModel.refresh()

        #expect(stateDuringRead == .entitled)
    }

    @Test func `entitlement is re-read after a restore`() async {
        let client = FakePurchaseClient(results: [.success(.notSubscribed)])
        client.restoreResult = .success(.subscribed)
        let viewModel = PaywallGateViewModel(purchases: client, isPaywallAvailable: true)

        await viewModel.refresh()
        #expect(viewModel.state == .notEntitled)

        await viewModel.restore()

        #expect(viewModel.state == .entitled)
        #expect(client.restoreCount == 1)
        #expect(client.entitlementReadCount == 2)
    }

    /// The client has already shown its own failure alert; a second error screen on top
    /// of it would also hide the paywall and restore buttons.
    @Test func `a failed restore stays on the upsell`() async {
        let crashReporter = SpyCrashReporter()
        let client = FakePurchaseClient(results: [.success(.notSubscribed)])
        client.restoreResult = .failure(offlineError)
        let viewModel = PaywallGateViewModel(purchases: client, crashReporter: crashReporter, isPaywallAvailable: true)
        await viewModel.refresh()

        await viewModel.restore()

        #expect(viewModel.state == .notEntitled)
        #expect(crashReporter.captured.map(\.context) == ["PaywallGate.restore"])
    }

    // MARK: Closing the paywall

    @Test func `a soft gate still showing the upsell exits with the paywall`() async {
        let viewModel = PaywallGateViewModel(
            purchases: FakePurchaseClient(results: [.success(.notSubscribed)]),
            isPaywallAvailable: true,
        )

        await viewModel.refresh()

        #expect(viewModel.exitsOnPaywallDismissal)
    }

    @Test func `a buyer stays on what they paid for`() async {
        let client = FakePurchaseClient(results: [.success(.notSubscribed), .success(.subscribed)])
        let viewModel = PaywallGateViewModel(purchases: client, isPaywallAvailable: true)
        await viewModel.refresh()

        await viewModel.refresh()

        #expect(viewModel.state == .entitled)
        #expect(viewModel.exitsOnPaywallDismissal == false)
    }

    @Test func `a hard gate never exits with the paywall`() async {
        let viewModel = PaywallGateViewModel(
            purchases: FakePurchaseClient(results: [.success(.notSubscribed)]),
            hardPaywall: true,
            isPaywallAvailable: true,
        )

        await viewModel.refresh()

        #expect(viewModel.exitsOnPaywallDismissal == false)
    }

    // MARK: The unconfigured clone

    @Test func `an unconfigured build locks premium rather than granting it`() async {
        let viewModel = PaywallGateViewModel(purchases: NoOpPurchaseClient(), isPaywallAvailable: false)

        await viewModel.refresh()

        #expect(viewModel.state == .notEntitled)
        #expect(viewModel.state.isEntitled == false)
    }

    @Test func `a hard paywall is downgraded when there is no paywall to show`() {
        let unconfigured = PaywallGateViewModel(
            purchases: NoOpPurchaseClient(),
            hardPaywall: true,
            isPaywallAvailable: false,
        )
        let configured = PaywallGateViewModel(
            purchases: FakePurchaseClient(),
            hardPaywall: true,
            isPaywallAvailable: true,
        )

        #expect(unconfigured.isHardPaywallActive == false)
        #expect(configured.isHardPaywallActive)
    }

    private var offlineError: ScaffoldError {
        ScaffoldError(message: "Offline")
    }
}

/// Drives entitlement without the SDK. The queue lets a test express "fails, then succeeds",
/// which is the shape of every retry case; the last element repeats once exhausted so a test
/// that only cares about the steady state says it once.
@MainActor
private final class FakePurchaseClient: PurchaseClient {
    private(set) var entitlementReadCount = 0
    private(set) var restoreCount = 0
    var restoreResult: Result<Entitlement, Error> = .success(.notSubscribed)
    var onRead: (() -> Void)?

    private var pending: [Result<Entitlement, Error>]
    private var current: Result<Entitlement, Error> = .success(.notSubscribed)

    init(results: [Result<Entitlement, Error>] = []) {
        pending = results
    }

    func start() {}

    func entitlement() async throws -> Entitlement {
        entitlementReadCount += 1
        onRead?()
        if !pending.isEmpty {
            current = pending.removeFirst()
        }
        return try current.get()
    }

    func restore() async throws {
        restoreCount += 1
        // A real restore changes what the next read reports. Mirroring that is what lets the
        // re-read test tell "the gate read again" from "the gate assumed the answer".
        try pending.append(.success(restoreResult.get()))
    }
}
