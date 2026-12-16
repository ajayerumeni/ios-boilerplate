//
//  AppRouter.swift
//  Scaffold
//

import Observation

/// The one place a `DeepLink` becomes navigation state, so a link that goes to the wrong
/// screen is fixed here and nowhere else.
///
/// A link that arrives before onboarding finishes (a notification tap or URL on a fresh
/// install) is held and opened once the router is ready, instead of interrupting the flow.
@Observable
final class AppRouter {
    nonisolated enum Route: Hashable {
        case settings
    }

    var path: [Route] = []
    private(set) var pendingLink: DeepLink?
    private var isReady = false

    func open(_ link: DeepLink) {
        guard isReady else {
            pendingLink = link
            return
        }
        switch link {
        case .home: path = []
        case .settings: path = [.settings]
        }
    }

    /// Call once the main interface is on screen. Opens the link held since launch, if any.
    func becomeReady() {
        isReady = true
        guard let link = pendingLink else { return }
        pendingLink = nil
        open(link)
    }
}
