//
//  HomeViewModelTests.swift
//  ScaffoldTests
//

import Testing
@testable import Scaffold

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct HomeViewModelTests {
    @Test func `starts empty`() {
        let viewModel = HomeViewModel(userRepository: FakeUserRepository(result: .success(User(email: "a@b.com"))))

        #expect(viewModel.state == .empty)
    }

    @Test func `refresh publishes the loaded user`() async {
        let viewModel =
            HomeViewModel(userRepository: FakeUserRepository(result: .success(User(email: "home@example.com"))))

        await viewModel.refresh()

        #expect(viewModel.state == .data(userEmailTitle: "home@example.com"))
    }

    @Test func `refresh publishes and reports errors`() async {
        let crashReporter = SpyCrashReporter()
        let viewModel = HomeViewModel(
            userRepository: FakeUserRepository(result: .failure(ScaffoldError(message: "Failed"))),
            crashReporter: crashReporter,
        )

        await viewModel.refresh()

        #expect(viewModel.state == .failed(PresentableError(message: "Failed")))
        #expect(crashReporter.captured.map(\.context) == ["Home.refresh"])
    }

    @Test func `appearing records the Home screen`() {
        let analytics = SpyAnalyticsClient()
        let viewModel = HomeViewModel(
            userRepository: FakeUserRepository(result: .success(User(email: "a@b.com"))),
            analytics: analytics,
        )

        viewModel.didAppear()

        #expect(analytics.screens == [.home])
    }
}

@MainActor
private final class SpyAnalyticsClient: AnalyticsClient {
    private(set) var screens: [AnalyticsScreen] = []

    func start() {}
    func identify(userID: String, traits: [String: String]) {}
    func track(_ event: AnalyticsEvent) {}
    func screen(_ screen: AnalyticsScreen) {
        screens.append(screen)
    }

    func reset() {}
    func setCollectionEnabled(_ isEnabled: Bool) {}
    var distinctID: String? {
        nil
    }
}

private struct FakeUserRepository: UserRepository {
    let result: Result<User, Error>

    func getUser() async throws -> User {
        try result.get()
    }
}
