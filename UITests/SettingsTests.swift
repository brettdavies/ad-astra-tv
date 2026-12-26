import XCTest

@MainActor
final class SettingsTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var videos: XCUIElement { screens.any("videosToShow") }
  private var descriptions: XCUIElement { screens.any("videoDescriptions") }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var policyRow: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var hero: XCUIElement { screens.any("galleryHero") }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func press(_ button: XCUIRemote.Button) { XCUIRemote.shared.press(button) }

  private func assertFocus(_ element: XCUIElement, _ message: String) {
    XCTAssertTrue(screens.eventually(upTo: 5) { element.hasFocus }, message)
  }

  private func row() -> (broadcast: Bool, posted: Bool) {
    (app.buttons["sample-1"].exists, app.buttons["sample-6"].exists)
  }

  private func backToTheGallery() {
    press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.settingsButton.hasFocus }, "focus is not on the Settings button")
  }

  private func openSettingsAgain() {
    _ = screens.eventually(upTo: 1) { false }
    press(.select)
    XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open again")
    assertFocus(videos, "Settings did not start on Videos to Show")
    _ = screens.eventually(upTo: 1) { false }
  }

  func testEveryRowTakesFocusChangesWhatItNamesAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings(on: .videosToShow)
    assertTheRowsStartAsTheyShould()
    walkTheRowsAndSwitchTwo()
    stepTheChoicesAndSeeTheGalleryFollow()
    assertTheChoicesAreKeptAfterARelaunch()
  }

  private func assertTheRowsStartAsTheyShould() {
    XCTAssertEqual(app.staticTexts["Settings"].frame.minX, 80, accuracy: 1, "the title is not at the left margin")
    XCTAssertTrue(app.staticTexts["How the app looks at the top of the Home Screen."].exists, "Top Shelf has no help line")
    XCTAssertEqual(videos.value as? String, "Broadcasts", "Videos to Show does not start on Broadcasts")
    XCTAssertEqual(descriptions.value as? String, "off", "Video Descriptions does not start off")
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
    XCTAssertTrue(videos.hasFocus, "focus left the first row for something else")
    press(.down)
    assertFocus(descriptions, "Down did not reach Video Descriptions")
    press(.down)
    assertFocus(terms, "Down did not reach Spaceflight Terms")
    press(.select)
    XCTAssertEqual(terms.value as? String, "on", "Select did not turn Spaceflight Terms on")
    XCTAssertEqual(descriptions.value as? String, "off", "Spaceflight Terms changed Video Descriptions")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Full Screen", "Select did not step the Top Shelf row")
    XCTAssertEqual(terms.value as? String, "on", "the Top Shelf row changed Spaceflight Terms")
    press(.down)
    assertFocus(policyRow, "Down did not reach the Privacy Policy row")
    press(.down)
    XCTAssertTrue(policyRow.hasFocus, "focus left the last row for something else")
    _ = screens.eventually(upTo: 1) { false }
    for (name, element) in [("Top Shelf", shelf), ("Spaceflight Terms", terms), ("Video Descriptions", descriptions), ("Videos to Show", videos)] {
      press(.up)
      assertFocus(element, "Up did not return to \(name)")
    }
  }

  private func stepTheChoicesAndSeeTheGalleryFollow() {
    _ = screens.eventually(upTo: 1) { false }
    press(.select)
    XCTAssertTrue(screens.eventually(upTo: 5) { videos.value as? String == "Broadcasts and Posted Videos" }, "Select did not step the choice")
    backToTheGallery()
    XCTAssertTrue(screens.eventually(upTo: 5) { row() == (true, true) }, "the row does not follow the choice: \(row())")
    let without = hero.label
    openSettingsAgain()
    press(.down)
    assertFocus(descriptions, "Down did not reach Video Descriptions")
    press(.select)
    XCTAssertEqual(descriptions.value as? String, "on", "Select did not turn Video Descriptions on")
    backToTheGallery()
    XCTAssertGreaterThan(hero.label.count, without.count, "the line did not appear in the Gallery")

    openSettingsAgain()
    press(.select)
    XCTAssertTrue(screens.eventually(upTo: 5) { videos.value as? String == "Posted Videos" }, "Select did not step the choice")
    backToTheGallery()
    XCTAssertTrue(screens.eventually(upTo: 5) { row() == (false, true) }, "the row does not follow the choice: \(row())")
  }

  private func assertTheChoicesAreKeptAfterARelaunch() {
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(screens.gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-6"].appears(within: 10), "the posted video is not first after a restart")
    XCTAssertFalse(app.buttons["sample-1"].exists, "a broadcast is in the row after a restart")
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: screens.settingsButton), "focus did not reach the gear")
    press(.select)
    XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open")
    XCTAssertEqual(videos.value as? String, "Posted Videos", "the choice was not kept")
    XCTAssertEqual(descriptions.value as? String, "on", "Video Descriptions was not kept")
    XCTAssertEqual(terms.value as? String, "on", "Spaceflight Terms was not kept")
    XCTAssertEqual(shelf.value as? String, "Full Screen", "the Top Shelf row was not kept")
    _ = screens.eventually(upTo: 1) { false }
    press(.down)
    assertFocus(descriptions, "Down did not reach Video Descriptions")
    press(.select)
    XCTAssertEqual(descriptions.value as? String, "off", "Select did not turn Video Descriptions off again")
    press(.down)
    assertFocus(terms, "Down did not reach Spaceflight Terms")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Cards", "Select did not step the Top Shelf row back to Cards")
  }
}
