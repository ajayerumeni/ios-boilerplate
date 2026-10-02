//
//  HomeViewModel.swift
//  Scaffold
//

import Foundation

@Observable
final class HomeViewModel {
    private(set) var state: HomeViewState = .empty

    private let userRepository: any UserRepository
    private let crashReporter: any CrashReporter
    private let analytics: any AnalyticsClient

    init(
        userRepository: any UserRepository,
        crashReporter: any CrashReporter = NoOpCrashReporter(),
        analytics: any AnalyticsClient = NoOpAnalyticsClient(),
    ) {
        self.userRepository = userRepository
        self.crashReporter = crashReporter
        self.analytics = analytics
    }

    func didAppear() {
        analytics.screen(.home)
    }

    func refresh() async {
        state = .loading
        do {
            let user = try await userRepository.getUser()
            state = .data(userEmailTitle: user.email)
        } catch {
            state = .failed(PresentableError(error, reportedTo: crashReporter, context: "Home.refresh"))
        }
    }
}

extension HomeViewModel {
    /// Seeds a view model in a fixed state for `#Preview`.
    static func preview(state: HomeViewState) -> HomeViewModel {
        let viewModel = HomeViewModel(
            userRepository: APIUserRepository(http: nil, store: UserDefaultsKeyValueStore()),
        )
        viewModel.state = state
        return viewModel
    }
}
