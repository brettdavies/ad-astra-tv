import XCTest

@MainActor
final class SettingsTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var helpRow: XCUIElement { app.buttons["helpRow"] }
  private var glossaryRow: XCUIElement { app.buttons["glossaryRow"] }
  private var creditsRow: XCUIElement { app.buttons["photoCreditsRow"] }
  private var policyRow: XCUIElement { app.buttons["privacyPolicyRow"] }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func press(_ button: XCUIRemote.Button) { XCUIRemote.shared.press(button) }

  private func assertFocus(_ element: XCUIElement, _ message: String) {
    XCTAssertTrue(screens.eventually(upTo: 5) { element.hasFocus }, message)
  }

  private func backToTheGallery() {
    press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.settingsButton.hasFocus }, "focus is not on the Settings button")
  }

  func testEveryRowTakesFocusChangesWhatItNamesAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings()
    assertTheRowsStartAsTheyShould()
    walkTheRowsAndSwitchTwo()
    openHelpAndComeBack()
    openTheGlossaryAndComeBack()
    openThePhotoCreditsAndComeBack()
    backToTheGallery()
    assertTheChoicesAreKeptAfterARelaunch()
  }

  func testBackFromWatchLiveAndALivestreamThatEndsBothLeaveFocusOnTheRowItCameFrom() async throws {
    try await screens.openSettings()
    for element in [shelf, helpRow] {
      press(.down)
      assertFocus(element, "Down did not reach \(element)")
    }
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(screens.watchLive.appears(within: 30), "the notice did not show")
    press(.right)
    assertFocus(screens.watchLive, "Right did not reach Watch Live")
    press(.select)
    XCTAssertTrue(screens.settings.vanishes(within: 15), "the livestream did not open")
    pressBackUntil(screens.settings, in: app)
    assertFocus(helpRow, "Back from Watch Live did not return to the Help row")
    XCTAssertTrue(screens.watchLive.appears(within: 10), "the notice did not come back")
    press(.right)
    assertFocus(screens.watchLive, "Right did not reach Watch Live again")
    try await DevServer.control(["end": "sample-2"])
    XCTAssertTrue(screens.eventually(upTo: 30) { !screens.watchLive.exists }, "the notice did not leave")
    assertFocus(helpRow, "focus did not return to the Help row")
  }

  private func assertTheRowsStartAsTheyShould() {
    XCTAssertEqual(app.staticTexts["Settings"].frame.minX, 80, accuracy: 1, "the title is not at the left margin")
    XCTAssertGreaterThanOrEqual(
      terms.frame.minY - app.staticTexts["Settings"].frame.maxY, 32, "the first row almost touches the title"
    )
    XCTAssertTrue(app.staticTexts["A row of pictures at the top of the Home Screen."].exists, "Top Shelf has no help line")
    XCTAssertEqual(terms.value as? String, "off", "Spaceflight Terms does not start off")
    XCTAssertEqual(shelf.value as? String, "Cards", "the Top Shelf row does not start on Cards")
    for name in ["settingsStatement", "settingsMaker"] {
      let line = app.staticTexts[name]
      XCTAssertGreaterThanOrEqual(line.frame.minX, 79.5, "\(name) is left of the safe area")
      XCTAssertLessThanOrEqual(line.frame.maxY, 1030, "\(name) runs off the screen")
      XCTAssertFalse(line.hasFocus, "\(name) took focus")
    }
  }

  private func walkTheRowsAndSwitchTwo() {
    press(.up)
    XCTAssertTrue(terms.hasFocus, "focus left the first row for something else")
    press(.select)
    XCTAssertEqual(terms.value as? String, "on", "Select did not turn Spaceflight Terms on")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Full Screen", "Select did not step the Top Shelf row")
    XCTAssertTrue(
      app.staticTexts["One large picture at a time, behind the Home Screen."].exists, "the help line did not follow the choice"
    )
    XCTAssertEqual(terms.value as? String, "on", "the Top Shelf row changed Spaceflight Terms")
    press(.down)
    assertFocus(helpRow, "Down did not reach the Help row")
    press(.down)
    assertFocus(glossaryRow, "Down did not reach the Glossary row")
    press(.down)
    assertFocus(creditsRow, "Down did not reach the Photo Credits row")
    press(.down)
    assertFocus(policyRow, "Down did not reach the Privacy Policy row")
    press(.down)
    XCTAssertTrue(policyRow.hasFocus, "focus left the last row for something else")
    XCTAssertGreaterThanOrEqual(app.staticTexts["Settings"].frame.minY, 50, "the last row scrolled the title away")
    _ = screens.eventually(upTo: 1) { false }
    let above = [
      ("Photo Credits", creditsRow), ("Glossary", glossaryRow), ("Help", helpRow), ("Top Shelf", shelf),
      ("Spaceflight Terms", terms),
    ]
    for (name, element) in above {
      press(.up)
      assertFocus(element, "Up did not return to \(name)")
    }
  }

  private func openHelpAndComeBack() {
    _ = screens.eventually(upTo: 1) { false }
    for element in [shelf, helpRow] {
      press(.down)
      assertFocus(element, "Down did not reach \(element)")
    }
    press(.select)
    let page = screens.any("helpPage")
    XCTAssertTrue(page.appears(within: 5), "Help did not open")
    XCTAssertTrue(page.label.hasPrefix("Help") && page.label.hasSuffix("to start."), "VoiceOver reads only \(page.label)")
    press(.menu)
    assertFocus(helpRow, "Back did not return to the Help row")
  }

  private func openTheGlossaryAndComeBack() {
    press(.down)
    assertFocus(glossaryRow, "Down did not reach the Glossary row")
    press(.select)
    let page = screens.any("glossaryText")
    XCTAssertTrue(page.appears(within: 5), "the Glossary did not open")
    let words = page.value as? String ?? ""
    XCTAssertTrue(words.hasPrefix("Glossary") && words.hasSuffix("until liftoff."), "VoiceOver reads only \(words)")
    press(.menu)
    assertFocus(glossaryRow, "Back did not return to the Glossary row")
  }

  private func openThePhotoCreditsAndComeBack() {
    press(.down)
    assertFocus(creditsRow, "Down did not reach the Photo Credits row")
    press(.select)
    let page = screens.any("photoCreditsText")
    XCTAssertTrue(page.appears(within: 5), "the Photo Credits did not open")
    XCTAssertTrue(
      screens.eventually(upTo: 5) { (page.value as? String)?.contains("Sample Mission 27") == true },
      "the last photo of the list is not credited"
    )
    press(.menu)
    assertFocus(creditsRow, "Back did not return to the Photo Credits row")
  }

  private func assertTheChoicesAreKeptAfterARelaunch() {
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(screens.gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: screens.settingsButton), "focus did not reach the gear")
    press(.select)
    XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open")
    XCTAssertEqual(terms.value as? String, "on", "Spaceflight Terms was not kept")
    XCTAssertEqual(shelf.value as? String, "Full Screen", "the Top Shelf row was not kept")
    assertFocus(terms, "Settings did not start on Spaceflight Terms")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Cards", "Select did not step the Top Shelf row back to Cards")
  }
}
