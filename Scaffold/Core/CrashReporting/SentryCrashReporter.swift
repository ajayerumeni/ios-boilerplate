//
//  SentryCrashReporter.swift
//  Scaffold
//

import Foundation
import Sentry

final nonisolated class SentryCrashReporter: CrashReporter, Sendable {
    private let dsn: String
    private let environment: BuildEnvironment

    init(dsn: String, environment: BuildEnvironment = .current) {
        self.dsn = dsn
        self.environment = environment
    }

    /// The SDK is started here, not in `init`, so that building the composition root has
    /// no side effects. Nothing reaches Sentry until the app explicitly asks for it.
    func start() {
        SentrySDK.start { [dsn, environment] options in
            options.dsn = dsn
            options.environment = environment.name
            options.debug = environment == .development

            // Tracing and profiling are sampled: 100% of a consumer app's traffic is
            // quota spent on data nobody reads. Profiles ride along with sampled traces
            // and cover app start, which is the one place users feel slowness first.
            options.tracesSampleRate = 0.2
            options.configureProfiling = {
                $0.sessionSampleRate = 0.1
                $0.lifecycle = .trace
                $0.profileAppStarts = true
            }

            // The SDK's own hang tracking stays at its default; Sentry deprecates it for
            // removal in v10 in favour of MetricKit.
            // MetricKit adds CPU-exception, disk-write-exception and hang diagnostics.
            // Launch and memory reports need `experimental.metrickit.enabledDiagnosticReports`;
            // out-of-memory terminations already come from watchdog-termination tracking.
            options.enableMetricKit = true
            // Stitches `await` boundaries back into one stack trace. Without it every
            // async error looks like it came from the runtime.
            options.swiftAsyncStacktraces = true
            options.enablePersistingTracesWhenCrashing = true

            // Screenshots and replays mask all text and images by default. Replay is kept
            // only for sessions that hit an error.
            options.attachScreenshot = true
            options.sessionReplay.onErrorSampleRate = 1

            // Sentry infers the client IP server-side regardless of SDK options; enable
            // "Prevent Storing of IP Addresses" in the project's Security & Privacy settings.
        }
    }

    func capture(_ error: Error, context: String) {
        SentrySDK.capture(error: error) { scope in
            scope.setTag(value: context, key: "context")
        }
    }

    func setUser(id: String?) {
        guard let id else {
            SentrySDK.setUser(nil)
            return
        }
        SentrySDK.setUser(Sentry.User(userId: id))
    }

    func setTag(_ key: String, value: String?) {
        SentrySDK.configureScope { scope in
            if let value {
                scope.setTag(value: value, key: key)
            } else {
                scope.removeTag(key: key)
            }
        }
    }
}
