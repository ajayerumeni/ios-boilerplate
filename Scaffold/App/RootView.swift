//
//  RootView.swift
//  Scaffold
//

import FactoryKit
import SwiftUI

/// Chooses the first screen, onboarding or the app, and owns navigation for the app.
struct RootView: View {
    @State private var isOnboarded = OnboardingViewModel.isComplete(in: Container.shared.keyValueStore())

    var body: some View {
        Group {
            if isOnboarded {
                MainView(router: Container.shared.appRouter())
            } else {
                OnboardingView(
                    viewModel: OnboardingViewModel(
                        store: Container.shared.keyValueStore(),
                        analytics: Container.shared.analyticsClient(),
                        purchases: Container.shared.purchaseClient(),
                        notifications: Container.shared.notificationScheduler(),
                        crashReporter: Container.shared.crashReporter(),
                        onFinish: { isOnboarded = true },
                    ),
                )
            }
        }
        // A link that arrives during onboarding is held by the router until Home shows.
        .onOpenURL { url in
            if let link = DeepLink(url: url) {
                Container.shared.appRouter().open(link)
            }
        }
        // The one place the app is themed. Point this at your own `Theme` and every screen
        // follows; nothing below reads a colour or a metric from anywhere else. See
        // `Shared/UI/DesignSystem/Theme.swift`.
        .environment(\.theme, .standard)
    }
}

/// The app after onboarding: Home, and every screen reachable from it by route.
private struct MainView: View {
    @Bindable var router: AppRouter

    var body: some View {
        NavigationStack(path: $router.path) {
            HomeView(
                viewModel: HomeViewModel(
                    userRepository: Container.shared.userRepository(),
                    crashReporter: Container.shared.crashReporter(),
                    analytics: Container.shared.analyticsClient(),
                ),
                onOpenSettings: { router.open(.settings) },
            )
            .navigationDestination(for: AppRouter.Route.self) { route in
                switch route {
                case .settings:
                    SettingsView(
                        viewModel: SettingsViewModel(
                            purchases: Container.shared.purchaseClient(),
                            analytics: Container.shared.analyticsClient(),
                            store: Container.shared.keyValueStore(),
                            links: SettingsLinks(config: Container.shared.appEnvironment().config),
                            installID: InstallIdentity(store: Container.shared.keyValueStore()).id(),
                            crashReporter: Container.shared.crashReporter(),
                        ),
                    )
                }
            }
        }
        .onAppear { router.becomeReady() }
    }
}

#Preview {
    RootView()
}
