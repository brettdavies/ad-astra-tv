import XCTest

@MainActor
final class SettingsTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var descriptions: XCUIElement { screens.any("videoDescriptions") }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var policyRow: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var hero: XCUIElement { screens.any("galleryHero") }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testTurningDescriptionsOnShowsTheLineInTheGalleryAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings()
    XCTAssertEqual(descriptions.value as? String, "off")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.settingsButton.hasFocus }, "focus is not on the Settings button")
    let without = hero.label

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(descriptions.appears(within: 10))
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(descriptions.value as? String, "on")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10))
    XCTAssertGreaterThan(hero.label.count, without.count, "the line did not appear in the Gallery")

    app.terminate()
    try await screens.openSettings(arguments: [])
    XCTAssertEqual(descriptions.value as? String, "on", "the setting was not kept")
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(descriptions.value as? String, "off")
  }

  func testOnlyTheTwoSwitchesAndThePrivacyPolicyRowTakeFocus() async throws {
    try await screens.openSettings()
    XCTAssertTrue(descriptions.hasFocus, "the first switch does not have focus first")
    XCTAssertEqual(descriptions.label, "Video Descriptions")
    XCTAssertEqual(terms.label, "Spaceflight Terms")
    XCTAssertEqual(terms.value as? String, "off")
    XCTAssertEqual(policyRow.label, "Privacy Policy")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Down did not reach the second switch")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { policyRow.hasFocus }, "Down did not reach the row")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(policyRow.hasFocus, "focus left the row for something else")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Up did not return to the second switch")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(screens.eventually(upTo: 5) { descriptions.hasFocus }, "Up did not return to the first switch")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(descriptions.hasFocus, "focus left the first switch for something else")
  }

  func testSpaceflightTermsIsKeptAfterARelaunchAndLeavesVideoDescriptionsAlone() async throws {
    try await screens.openSettings()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Down did not reach the second switch")
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(terms.value as? String, "on")
    XCTAssertEqual(descriptions.value as? String, "off")

    app.terminate()
    try await screens.openSettings(arguments: [])
    XCTAssertEqual(terms.value as? String, "on", "the setting was not kept")
    XCTAssertEqual(descriptions.value as? String, "off")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus })
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(terms.value as? String, "off")
  }

  func testTheStatementAndTheMakersLineAreOnScreenAndNeverTakeFocus() async throws {
    try await screens.openSettings()
    let statement = app.staticTexts["settingsStatement"]
    let maker = app.staticTexts["settingsMaker"]

    XCTAssertEqual(maker.label, "Made by Brett Davies. Privacy and support: adastratv.davies.fyi")
    XCTAssertTrue(statement.label.hasPrefix("Ad Astra TV is unofficial. It isn\u{2019}t made by or connected with "))
    XCTAssertTrue(statement.label.hasSuffix(" or X. It has no ads, purchases, or tracking."))
    XCTAssertEqual(statement.label.count, 113)
    XCTAssertFalse(statement.hasFocus)
    XCTAssertFalse(maker.hasFocus)
    XCTAssertGreaterThanOrEqual(maker.frame.minX, 79.5)
    XCTAssertLessThanOrEqual(maker.frame.maxY, 1020.5, "the maker's line is below the safe area")
  }
}
