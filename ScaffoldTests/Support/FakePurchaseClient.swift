//
//  FakePurchaseClient.swift
//  ScaffoldTests
//

import Foundation
@testable import Scaffold

/// Drives entitlement without the SDK and records everything else.
///
/// The queue lets a test express "fails, then succeeds", which is the shape of every retry
/// case; the last answer repeats once the queue is exhausted, so a test that only cares
/// about the steady state says it once.
///
/// Main-actor isolated like the view models it stands behind, which also makes `onRead` safe
/// to point at a view model's state.
@MainActor
final class FakePurchaseClient: PurchaseClient {
    private(set) var startedWith: UUID?
    private(set) var entitlementReadCount = 0
    private(set) var restoreCount = 0
    /// Merged the way the SDK merges them: a later value for a key replaces the earlier.
    private(set) var attributes: [UserAttribute: AttributeValue] = [:]
    /// Starts on, as the SDK does; `analyticsChanges` tells "never set" from "set on".
    private(set) var analyticsEnabled = true
    private(set) var analyticsChanges: [Bool] = []
    /// What the next read reports after a restore.
    var restoreResult: Result<Entitlement, Error> = .success(.notSubscribed)
    var onRead: (() -> Void)?

    private var pending: [Result<Entitlement, Error>]
    private var current: Result<Entitlement, Error> = .success(.notSubscribed)

    init(results: [Result<Entitlement, Error>] = []) {
        pending = results
    }

    convenience init(entitlement: Entitlement) {
        self.init(results: [.success(entitlement)])
    }

    /// The answer every later read gives. Setting it drops anything still queued.
    var entitlementResult: Result<Entitlement, Error> {
        get {
            pending.last ?? current
        }
        set {
            pending = []
            current = newValue
        }
    }

    func start(installID: UUID) {
        startedWith = installID
    }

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
        // A real restore changes what the next read reports. Mirroring that is what lets a
        // re-read test tell "read again" from "assumed the answer".
        try pending.append(.success(restoreResult.get()))
    }

    func setAttributes(_ attributes: [UserAttribute: AttributeValue]) {
        self.attributes.merge(attributes) { _, new in new }
    }

    func setAnalyticsEnabled(_ isEnabled: Bool) {
        analyticsEnabled = isEnabled
        analyticsChanges.append(isEnabled)
    }
}
