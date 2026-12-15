import XCTest

/// Opens Settings from Home and checks the sections a clone always has.
///
/// Integrations are disabled and the store is reset, so the subscription reads as Free from
/// the no-op client and usage sharing starts on. Support and Legal are not asserted: their
/// rows appear only once the app's links are configured. Nothing here taps a row that leaves
/// the app.
@MainActor
final class SettingsUITests: XCTestCase {
    private let app = XCUIApplication()

    /// The async variant of setUp is main-actor isolated; the synchronous one is
    /// nonisolated, so XCUIApplication calls cannot be made from it under Swift 6.
    override func setUp() async throws {
        continueAfterFailure = false
        // The test plan's environment reaches this runner, not the app it launches.
        app.launchEnvironment["DISABLE_INTEGRATIONS"] = "1"
        app.launchEnvironment["UITEST_RESET_STATE"] = "1"
        app.launch()
        finishOnboardingIfShown()
    }

    func testSettingsShowsEverySection() {
        openSettings()

        // The top of the list, on screen before any scrolling.
        XCTAssertTrue(app.descendants(matching: .any)["settingsSubscriptionStatus"].firstMatch.exists)
        XCTAssertTrue(app.buttons["settingsUpgradeButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(row("settingsRestoreButton").exists)
        XCTAssertTrue(row("settingsRedeemCodeButton").exists)
        XCTAssertTrue(row("settingsNotificationsLink").exists)
        XCTAssertTrue(row("settingsShareUsageToggle").exists)
        XCTAssertTrue(row("settingsVersionLabel").exists)
    }

    func testShareUsageDataTogglesAndStaysOffWhenReopened() {
        openSettings()
        let toggle = row("settingsShareUsageToggle")
        XCTAssertEqual(toggle.value as? String, "1")

        flip(toggle)
        XCTAssertEqual(toggle.value as? String, "0")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        openSettings()
        XCTAssertEqual(row("settingsShareUsageToggle").value as? String, "0")
    }

    // MARK: - Helpers

    private func openSettings(file: StaticString = #filePath, line: UInt = #line) {
        let settingsButton = app.buttons["settingsButton"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "No Settings button on Home", file: file, line: line)
        settingsButton.tap()

        let settings = app.descendants(matching: .any)["SettingsView"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings never appeared", file: file, line: line)
    }

    /// A list builds rows as they scroll in, so a row below the fold does not exist until the
    /// list has been scrolled to it.
    private func row(_ identifier: String) -> XCUIElement {
        let row = app.descendants(matching: .any)[identifier].firstMatch
        var swipes = 0
        while !row.exists, swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        return row
    }

    /// A tap on a SwiftUI `Toggle`'s centre lands on its label, which does not flip it; the
    /// switch itself sits at the trailing edge.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// The reset store puts a fresh install through onboarding first. This takes the quickest
    /// way through any step order: the first option, Skip, Not now, and closing the paywall,
    /// using the identifiers `OnboardingUITests` relies on.
    private func finishOnboardingIfShown() {
        let home = app.otherElements["HomeView"]
        let anyStep = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "onboardingStep."))
            .firstMatch
        let closePaywall = app.buttons["closePaywallButton"]

        for _ in 0 ..< 12 {
            if home.exists {
                return
            }
            if closePaywall.exists {
                closePaywall.tap()
            } else if anyStep.exists {
                advance(from: anyStep)
            }
            _ = home.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(home.waitForExistence(timeout: 5), "Never reached Home")
    }

    /// Acts on the step by its own identifier rather than through the "any step" query, which
    /// would resolve to the next step as soon as it arrives.
    private func advance(from anyStep: XCUIElement) {
        let step = app.descendants(matching: .any)[anyStep.identifier]
        let notNow = step.buttons["notNowButton"]
        let skip = step.buttons["onboardingSkipButton"]
        let continueButton = step.buttons["onboardingContinueButton"]

        if notNow.exists {
            notNow.tap()
        } else if skip.exists {
            skip.tap()
        } else if continueButton.exists {
            if !continueButton.isEnabled {
                step.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH %@", "onboardingOption."))
                    .firstMatch
                    .tap()
            }
            continueButton.tap()
        } else {
            // The paywall step, waiting for its cover to come up.
            return
        }
        // The leaving step stays in the tree while it animates out; acting before it has gone
        // would tap it a second time.
        _ = step.waitForNonExistence(timeout: 5)
    }
}
