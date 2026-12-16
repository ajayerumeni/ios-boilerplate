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
        let previous = state
        state = .loading
        do {
            let user = try await userRepository.getUser()
            state = .data(userEmailTitle: user.email)
        } catch where error.isCancellation {
            // The screen went away mid-load (`AsyncButton` cancels on disappear). That is not
            // a failure, so no error is shown; the previous state comes back so a screen that
            // returns is not left spinning, unless something else has replaced it meanwhile.
            if state == .loading {
                state = previous
            }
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
