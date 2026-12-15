//
//  ScaffoldApp.swift
//  Scaffold
//

import FactoryKit
import SwiftUI

@main
struct ScaffoldApp: App {
    @UIApplicationDelegateAdaptor var appDelegate: ScaffoldAppDelegate

    init() {
        #if DEBUG
            UITestLaunchState.apply(
                store: Container.shared.keyValueStore(),
                appGroupID: Container.shared.appEnvironment().config.appGroupID,
            )
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
