//
//  HomeViewModelTests.swift
//  ScaffoldTests
//

import Foundation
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

    /// The screen going away mid-load cancels the request; that is not a failure to show,
    /// and leaving `.loading` behind would spin forever when the screen comes back.
    @Test(arguments: [CancellationError() as any Error, URLError(.cancelled)])
    func `a cancelled refresh shows no error and restores the previous state`(error: any Error) async {
        let crashReporter = SpyCrashReporter()
        let viewModel = HomeViewModel(
            userRepository: FakeUserRepository(result: .failure(error)),
            crashReporter: crashReporter,
        )

        await viewModel.refresh()

        #expect(viewModel.state == .empty)
        #expect(crashReporter.captured.isEmpty)
    }

    @Test func `a cancelled refresh keeps what was already loaded`() async {
        let repository = SequencedUserRepository(results: [
            .success(User(email: "home@example.com")),
            .failure(CancellationError()),
        ])
        let viewModel = HomeViewModel(userRepository: repository)

        await viewModel.refresh()
        await viewModel.refresh()

        #expect(viewModel.state == .data(userEmailTitle: "home@example.com"))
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

private struct FakeUserRepository: UserRepository {
    let result: Result<User, Error>

    func getUser() async throws -> User {
        try result.get()
    }
}

/// Answers each call with the next result, for tests that refresh more than once.
private final class SequencedUserRepository: UserRepository, @unchecked Sendable {
    private var results: [Result<User, Error>]
    private let lock = NSLock()

    init(results: [Result<User, Error>]) {
        self.results = results
    }

    func getUser() async throws -> User {
        try lock.withLock { results.removeFirst() }.get()
    }
}
