//
//  PresentableError.swift
//  Scaffold
//

import Foundation

/// A domain error flattened to what the UI actually renders.
///
/// `Error` is not `Equatable`, so a view state carrying one directly would forfeit the
/// `@Observable` setter's skip of redundant invalidations.
struct PresentableError: Error, Equatable {
    let message: String

    /// Reports as it converts, so an error cannot reach the screen without also reaching
    /// whoever has to fix it.
    @MainActor
    init(_ error: some Error, reportedTo crashReporter: any CrashReporter, context: String) {
        crashReporter.report(error, context: context)
        message = error.localizedDescription
    }

    init(message: String) {
        self.message = message
    }
}

extension PresentableError: LocalizedError {
    var errorDescription: String? {
        message
    }
}
