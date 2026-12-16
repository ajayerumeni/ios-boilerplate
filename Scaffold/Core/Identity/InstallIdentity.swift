//
//  InstallIdentity.swift
//  Scaffold
//

import Foundation

/// The one identifier this install is known by, before and without any account.
///
/// Analytics bootstraps its anonymous id with it and Superwall identifies with it, which
/// makes it the StoreKit `appAccountToken` on every purchase too. One id across the three is
/// what joins a paywall view, a purchase and a renewal reported by a server into one person.
///
/// It lives in the app's `KeyValueStore`, not the keychain, on purpose: deleting the app ends
/// the install, and a reinstall is a new one, as it is for PostHog's own anonymous id.
nonisolated struct InstallIdentity: Sendable {
    private static let key = StorageKey<UUID>("identity.installID")

    private let store: any KeyValueStore

    init(store: any KeyValueStore) {
        self.store = store
    }

    /// The stored id, created and stored on first use. Read once at launch, before any SDK
    /// starts, so two first reads cannot race to create different ids.
    func id() -> UUID {
        if let existing = store.value(forKey: Self.key) {
            return existing
        }
        let created = UUID()
        store.set(created, forKey: Self.key)
        return created
    }
}
