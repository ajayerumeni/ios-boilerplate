//
//  SpyAnalyticsClient.swift
//  ScaffoldTests
//

import Foundation
@testable import Scaffold

/// Records every call, so a test asserts what a flow reports rather than how.
///
/// `@unchecked Sendable` without a lock: each test drives it from one actor at a time, and
/// leaving it nonisolated lets a suite on any actor read it synchronously.
final class SpyAnalyticsClient: AnalyticsClient, @unchecked Sendable {
    private(set) var startedWith: UUID?
    private(set) var events: [AnalyticsEvent] = []
    private(set) var screens: [AnalyticsScreen] = []
    /// Merged the way super properties are: a later value for a key replaces the earlier.
    private(set) var registered: [String: String] = [:]
    private(set) var identified: [(userID: String, traits: [String: String])] = []
    /// Starts on, as the SDK does; `collectionChanges` tells "never set" from "set on".
    private(set) var collectionEnabled = true
    private(set) var collectionChanges: [Bool] = []
    private(set) var resetCount = 0
    var distinctID: String?

    init(distinctID: String? = nil) {
        self.distinctID = distinctID
    }

    /// The names alone, for a test that pins an order without restating every property.
    var eventNames: [AnalyticsEvent.Name] {
        events.map(\.name)
    }

    func start(installID: UUID) {
        startedWith = installID
    }

    func identify(userID: String, traits: [String: String]) {
        identified.append((userID, traits))
    }

    func track(_ event: AnalyticsEvent) {
        events.append(event)
    }

    func screen(_ screen: AnalyticsScreen) {
        screens.append(screen)
    }

    func register(_ properties: [String: String]) {
        registered.merge(properties) { _, new in new }
    }

    func reset() {
        resetCount += 1
    }

    func setCollectionEnabled(_ isEnabled: Bool) {
        collectionEnabled = isEnabled
        collectionChanges.append(isEnabled)
    }
}
