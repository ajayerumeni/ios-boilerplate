//
//  CrashReporter.swift
//  Scaffold
//

import Foundation
import os

/// A crash and error sink.
protocol CrashReporter: Sendable {
    func start()
    func capture(_ error: Error, context: String)
    func setUser(id: String?)
    /// Attaches a searchable key to every subsequent event. `nil` removes it.
    func setTag(_ key: String, value: String?)
}

extension CrashReporter {
    /// The one way a caught error leaves the app.
    ///
    /// View models catch errors to render them, and a caught error is invisible to the
    /// crash reporter unless something forwards it. This is that something. Cancellation
    /// is skipped because a user leaving a screen mid-request is not a defect. A device with
    /// no connection is logged but not captured: every foreground on a train would otherwise
    /// file an issue, and the quota goes on noise nobody can fix.
    func report(_ error: Error, context: String) {
        guard !error.isCancellation else { return }
        Log.app.error("\(context, privacy: .public): \(error.localizedDescription, privacy: .public)")
        guard !error.isOffline else { return }
        capture(error, context: context)
    }
}

extension Error {
    /// `Task` cancellation and a cancelled `URLSession` request. Both mean the work was
    /// abandoned on purpose, not that it failed.
    var isCancellation: Bool {
        if self is CancellationError {
            return true
        }
        if let urlError = self as? URLError, urlError.code == .cancelled {
            return true
        }
        return false
    }

    /// The device has no usable connection: the failure is the network's, not the app's.
    /// A timeout is deliberately not in the list, because a slow or hung server is worth
    /// knowing about.
    var isOffline: Bool {
        guard let urlError = self as? URLError else { return false }
        switch urlError.code {
        case .notConnectedToInternet,
             .networkConnectionLost,
             .dataNotAllowed,
             .internationalRoamingOff,
             .cannotFindHost,
             .cannotConnectToHost,
             .dnsLookupFailed:
            return true
        default:
            return false
        }
    }
}

/// Used whenever no DSN is configured. Keeps a fresh clone green.
struct NoOpCrashReporter: CrashReporter {
    func start() {}
    func capture(_ error: Error, context: String) {}
    func setUser(id: String?) {}
    func setTag(_ key: String, value: String?) {}
}
