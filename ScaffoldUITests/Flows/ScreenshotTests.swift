import XCTest

/// Captures the first screens at the default text size and at the largest accessibility size,
/// for a person or an agent to look at after a UI change.
///
/// Review, not a gate: nothing here compares pixels, and the suite skips unless `make shots`
/// asks for it, so `make test` costs what it did. Each screenshot is a kept attachment; `make
/// shots` exports them to `.shots/`. Integrations are disabled on every launch, so no vendor
/// is contacted and no system prompt can cover a screen.
@MainActor
final class ScreenshotTests: XCTestCase {
    /// The async variant of setUp is main-actor isolated; the synchronous one is
    /// nonisolated, so XCUIApplication calls cannot be made from it under Swift 6.
    override func setUp() async throws {
        continueAfterFailure = false
        // xcodebuild hands the runner every `TEST_RUNNER_`-prefixed variable with the prefix
        // stripped, so `make shots` sets TEST_RUNNER_SCREENSHOTS=1 to arrive here as SCREENSHOTS.
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["SCREENSHOTS"] == "1",
            "Screenshots are taken by make shots, not the gate.",
        )
    }

    func testOnboardingAtDefaultTextSize() {
        captureOnboarding(at: .standard)
    }

    func testOnboardingAtLargestTextSize() {
        captureOnboarding(at: .accessibilityXXXL)
    }

    func testHomeAndSettingsAtDefaultTextSize() {
        captureHomeAndSettings(at: .standard)
    }

    func testHomeAndSettingsAtLargestTextSize() {
        captureHomeAndSettings(at: .accessibilityXXXL)
    }

    // MARK: - Flows

    private func captureOnboarding(at size: TextSize) {
        let app = launch(at: size, environment: ["UITEST_RESET_STATE": "1"])

        waitFor(app.descendants(matching: .any)["onboardingStep.welcome"], "the first onboarding step")
        capture(app, "01-onboarding-welcome", at: size)
    }

    private func captureHomeAndSettings(at size: TextSize) {
        let app = launch(at: size, environment: ["UITEST_SKIP_ONBOARDING": "1"])

        waitFor(app.otherElements["HomeView"], "Home")
        capture(app, "02-home", at: size)

        let settingsButton = app.buttons["settingsButton"]
        waitFor(settingsButton, "the Settings button")
        settingsButton.tap()
        waitFor(app.descendants(matching: .any)["SettingsView"].firstMatch, "Settings")
        // The subscription row reads its status asynchronously. Give it the time it takes on a
        // clone with no keys, without failing: a screenshot of the loading row still reviews.
        _ = app.buttons["settingsUpgradeButton"].waitForExistence(timeout: 5)
        capture(app, "03-settings", at: size)
    }

    // MARK: - Helpers

    /// Dynamic Type sizes, set through the launch argument UIKit reads at startup, which
    /// changes this launch only and leaves the simulator's own setting alone.
    enum TextSize {
        case standard
        case accessibilityXXXL

        var launchArguments: [String] {
            switch self {
            case .standard: []
            case .accessibilityXXXL: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
        }

        var label: String {
            switch self {
            case .standard: "default"
            case .accessibilityXXXL: "accessibility-xxxl"
            }
        }
    }

    private func launch(at size: TextSize, environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        // The test plan's environment reaches this runner, not the app it launches.
        app.launchEnvironment["DISABLE_INTEGRATIONS"] = "1"
        app.launchEnvironment.merge(environment) { _, new in new }
        app.launchArguments += size.launchArguments
        app.launch()
        return app
    }

    private func waitFor(
        _ element: XCUIElement,
        _ description: String,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(description) never appeared", file: file, line: line)
    }

    private func capture(_ app: XCUIApplication, _ name: String, at size: TextSize) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-\(size.label)"
        // The default lifetime drops attachments from passing tests, which is every test here.
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
