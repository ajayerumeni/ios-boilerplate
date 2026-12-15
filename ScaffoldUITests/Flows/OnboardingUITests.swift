import XCTest

/// Walks the first-run flow on a fresh install.
///
/// Integrations are disabled, so the notification scheduler is the no-op and the paywall
/// step shows its "not available in this build" screen: no vendor is contacted and the
/// system notification prompt can never appear. Steps are found by their step id, and
/// choices by position, so editing the copy or the options needs no change here; adding,
/// removing or reordering steps in `OnboardingFlow.standard` does.
@MainActor
final class OnboardingUITests: XCTestCase {
    private let app = XCUIApplication()

    /// The async variant of setUp is main-actor isolated; the synchronous one is
    /// nonisolated, so XCUIApplication calls cannot be made from it under Swift 6.
    override func setUp() async throws {
        continueAfterFailure = false
        // The test plan's environment reaches this runner, not the app it launches.
        app.launchEnvironment["DISABLE_INTEGRATIONS"] = "1"
        app.launchEnvironment["UITEST_RESET_STATE"] = "1"
        app.launch()
    }

    func testFinishingOnboardingLandsOnHome() {
        step("welcome").buttons["onboardingContinueButton"].tap()
        chooseFirstOption(in: step("goal"))
        chooseFirstOption(in: step("source"))

        let creatorCode = step("creator_code")
        XCTAssertTrue(creatorCode.descendants(matching: .any)["onboardingTextField"].exists)
        creatorCode.buttons["onboardingSkipButton"].tap()

        step("notifications").buttons["notNowButton"].tap()

        let closePaywall = app.buttons["closePaywallButton"]
        XCTAssertTrue(closePaywall.waitForExistence(timeout: 5))
        closePaywall.tap()

        XCTAssertTrue(app.otherElements["HomeView"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["onboardingStep.paywall"].exists)
    }

    func testBackReturnsToThePreviousStepWithItsChoice() {
        step("welcome").buttons["onboardingContinueButton"].tap()
        chooseFirstOption(in: step("goal"))

        step("source").buttons["flowBackButton"].tap()

        let goal = step("goal")
        XCTAssertTrue(goal.buttons["onboardingContinueButton"].isEnabled)
    }

    func testResumesOnTheSameStepAfterBeingKilled() {
        step("welcome").buttons["onboardingContinueButton"].tap()
        _ = step("goal")

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "UITEST_RESET_STATE")
        app.launch()

        _ = step("goal")
    }

    // MARK: - Helpers

    /// Waits for the step with this `OnboardingStepID` raw value and returns it, so queries
    /// scoped to it cannot match the step that is still leaving.
    private func step(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let step = app.descendants(matching: .any)["onboardingStep.\(id)"]
        XCTAssertTrue(step.waitForExistence(timeout: 5), "Step \(id) never appeared", file: file, line: line)
        return step
    }

    private func chooseFirstOption(in step: XCUIElement) {
        let continueButton = step.buttons["onboardingContinueButton"]
        XCTAssertFalse(continueButton.isEnabled, "Continue should wait for a choice")

        // `ChoiceList` names each row's button `choiceRow.<option id>`.
        step.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "choiceRow."))
            .firstMatch
            .tap()

        XCTAssertTrue(continueButton.isEnabled)
        continueButton.tap()
    }
}
