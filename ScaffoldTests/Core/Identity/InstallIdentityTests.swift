//
//  InstallIdentityTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// Analytics, purchases and the App Store all key on this id, so it must not move.
struct InstallIdentityTests {
    @Test func `the id is the same on every read`() {
        let identity = InstallIdentity(store: InMemoryStore())

        #expect(identity.id() == identity.id())
    }

    @Test func `the id survives a relaunch`() {
        let store = InMemoryStore()
        let first = InstallIdentity(store: store).id()

        #expect(InstallIdentity(store: store).id() == first)
    }

    @Test func `separate installs get separate ids`() {
        #expect(InstallIdentity(store: InMemoryStore()).id() != InstallIdentity(store: InMemoryStore()).id())
    }

    @Test func `an existing id is read, not replaced`() {
        let store = InMemoryStore()
        let existing = UUID()
        store.set(existing, forKey: StorageKey<UUID>("identity.installID"))

        #expect(InstallIdentity(store: store).id() == existing)
    }
}
