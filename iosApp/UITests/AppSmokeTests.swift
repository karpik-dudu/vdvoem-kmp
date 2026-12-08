import XCTest

/// Runs the actual shared Compose UI. Screenshots are evidence, not pixel-diff assertions.
final class AppSmokeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPairKeyboardThemesLargeTextAndRelaunch() throws {
        let application = XCUIApplication()
        application.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        application.launch()
        assertHome(application)
        attachScreen("01-home-light")

        let pair = application.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label == %@", "Пара: изменить", "Couple: edit")
        ).firstMatch
        XCTAssertTrue(pair.waitForExistence(timeout: 20), "Pair editor must be accessible from Home")
        pair.tap()
        let fields = application.textFields
        XCTAssertTrue(fields.firstMatch.waitForExistence(timeout: 10), "Shared pair editor is visible")
        XCTAssertGreaterThanOrEqual(fields.count, 2)
        assertFormattedResources(application)
        replaceText(in: fields.element(boundBy: 0), with: "CI Anna")
        replaceText(in: fields.element(boundBy: 1), with: "CI Victor")
        XCTAssertTrue(application.keyboards.firstMatch.waitForExistence(timeout: 10))
        attachScreen("02-pair-keyboard")

        let save = application.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Сохранить", "Save")
        ).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10), "Save is exposed by Compose accessibility")
        if !save.isHittable {
            application.swipeUp()
        }
        XCTAssertTrue(save.isHittable, "Save must remain reachable above the keyboard")
        save.tap()
        assertHome(application)
        assertPair(application)
        application.terminate()
        application.launch()
        assertHome(application)
        assertPair(application)
        attachScreen("03-after-process-relaunch")

        XCUIDevice.shared.orientation = .landscapeLeft
        assertHome(application)
        attachScreen("04-landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    func testCurrentSystemAppearanceAndTextSize() {
        let application = XCUIApplication()
        application.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        application.launch()
        assertHome(application)
        attachScreen("system-appearance-and-text-size")
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        // The CI simulator starts with a fresh app container. Avoid synthetic
        // delete key events: their semantics differ between iOS keyboard layouts.
        field.typeText(value)
    }

    private func assertHome(_ application: XCUIApplication) {
        let home = application.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label == %@", "Главная", "Home")
        ).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 30), "The shared Compose home is visible")
        assertFormattedResources(application)
    }

    private func assertFormattedResources(_ application: XCUIApplication) {
        let marker = application.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@", ".*%(?:[0-9]+\\$)?[ds].*|.*\\\\['\"].*")
        ).firstMatch
        XCTAssertFalse(marker.exists, "Shared resources must format counts and decode apostrophes")
    }

    private func assertPair(_ application: XCUIApplication) {
        let anna = application.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "CI Anna")
        ).firstMatch
        let victor = application.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "CI Victor")
        ).firstMatch
        XCTAssertTrue(anna.waitForExistence(timeout: 15), "Saved first name survives process restart")
        XCTAssertTrue(victor.waitForExistence(timeout: 15), "Saved second name survives process restart")
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
