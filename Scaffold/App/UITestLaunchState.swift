//
//  UITestLaunchState.swift
//  Scaffold
//

#if DEBUG
    import Foundation

    /// Launch switches for the UI tests. Debug-only, so no shipped build can be told to wipe
    /// its data or skip its first run.
    ///
    /// - `UITEST_RESET_STATE=1` clears the app's defaults, so the launch is a first launch.
    /// - `UITEST_SKIP_ONBOARDING=1` marks onboarding finished, for tests that start on Home.
    enum UITestLaunchState {
        /// Runs before anything reads the store: from `App.init`, ahead of the app delegate.
        static func apply(
            store: any KeyValueStore,
            appGroupID: String?,
            environment: [String: String] = ProcessInfo.processInfo.environment,
        ) {
            if environment["UITEST_RESET_STATE"] == "1" {
                if let bundleID = Bundle.main.bundleIdentifier {
                    UserDefaults.standard.removePersistentDomain(forName: bundleID)
                }
                if let appGroupID {
                    UserDefaults(suiteName: appGroupID)?.removePersistentDomain(forName: appGroupID)
                }
            }
            if environment["UITEST_SKIP_ONBOARDING"] == "1" {
                var progress = OnboardingProgress(flowVersion: OnboardingFlow.standard.version)
                progress.completedAt = Date()
                store.set(progress, forKey: .onboardingProgress)
            }
        }
    }
#endif
