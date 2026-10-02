//
//  RootView.swift
//  Scaffold
//

import FactoryKit
import SwiftUI

struct RootView: View {
    var body: some View {
        NavigationStack {
            HomeView(
                viewModel: HomeViewModel(
                    userRepository: Container.shared.userRepository(),
                    crashReporter: Container.shared.crashReporter(),
                    analytics: Container.shared.analyticsClient(),
                ),
            )
        }
        // The one place the app is themed. Point this at your own `Theme` and every screen
        // follows; nothing below reads a colour or a metric from anywhere else. See
        // `Shared/UI/DesignSystem/Theme.swift`.
        .environment(\.theme, .standard)
    }
}

#Preview {
    RootView()
}
