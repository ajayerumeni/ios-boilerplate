//
//  SpyCrashReporter.swift
//  ScaffoldTests
//

@testable import Scaffold

/// Records calls. A class rather than a struct so the funnel's extension method, which
/// takes `self` by value, still writes somewhere the test can read.
@MainActor
final class SpyCrashReporter: CrashReporter {
    private(set) var captured: [(error: any Error, context: String)] = []

    func start() {}
    func capture(_ error: any Error, context: String) {
        captured.append((error, context))
    }

    func setUser(id: String?) {}
    func setTag(_ key: String, value: String?) {}
}
