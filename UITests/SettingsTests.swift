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

  func testTurningDescriptionsOnShowsTheLineInTheGalleryAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings()
    XCTAssertEqual(descriptions.value as? String, "off")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.settingsButton.hasFocus }, "focus is not on the Settings button")
    let without = hero.label

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(videos.appears(within: 10))
    XCTAssertTrue(screens.eventually(upTo: 5) { videos.hasFocus }, "Settings did not start on Videos to Show")
    _ = screens.eventually(upTo: 1) { false }
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { descriptions.hasFocus }, "Down did not reach Video Descriptions")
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

  private func reachTheShelfRow() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Down did not reach the second switch")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { shelf.hasFocus }, "Down did not reach the Top Shelf row")
  }

  func testTheTopShelfRowShowsCardsSelectGivesFullScreenAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings()
    XCTAssertEqual(shelf.label, "Top Shelf")
    XCTAssertEqual(shelf.value as? String, "Cards")
    XCTAssertEqual(shelf.elementType, .button, "the row is not a plain button")
    reachTheShelfRow()

    XCUIRemote.shared.press(.select)
    XCTAssertEqual(shelf.value as? String, "Full Screen")
    XCTAssertEqual(descriptions.value as? String, "off")
    XCTAssertEqual(terms.value as? String, "off")

    app.terminate()
    try await screens.openSettings(arguments: [])
    XCTAssertEqual(shelf.value as? String, "Full Screen", "the setting was not kept")
    reachTheShelfRow()
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(shelf.value as? String, "Cards")
  }

  func testOnlyTheFourRowsAndThePrivacyPolicyRowTakeFocus() async throws {
    try await screens.openSettings(on: .videosToShow)
    XCTAssertTrue(videos.hasFocus, "Videos to Show does not have focus first")
    XCTAssertEqual(videos.label, "Videos to Show")
    XCTAssertEqual(descriptions.label, "Video Descriptions")
    XCTAssertEqual(terms.label, "Spaceflight Terms")
    XCTAssertEqual(terms.value as? String, "off")
    XCTAssertEqual(policyRow.label, "Privacy Policy")

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(videos.hasFocus, "focus left the first row for something else")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { descriptions.hasFocus }, "Down did not reach the first switch")
    reachTheShelfRow()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { policyRow.hasFocus }, "Down did not reach the row")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(policyRow.hasFocus, "focus left the row for something else")
    for (name, row) in [("Top Shelf", shelf), ("the second switch", terms), ("the first switch", descriptions), ("Videos to Show", videos)] {
      XCUIRemote.shared.press(.up)
      XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Up did not return to \(name)")
    }
  }

  func testVideosToShowIsTheFirstRowAtTheRowSizeAndStepsThroughThreeChoicesAndRound() async throws {
    try await screens.openSettings(on: .videosToShow)

    XCTAssertEqual(videos.label, "Videos to Show")
    XCTAssertEqual(videos.value as? String, "Broadcasts")
    XCTAssertEqual(videos.elementType, .button, "the row is not a plain button")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { descriptions.hasFocus }, "Down did not reach the first switch")
    XCTAssertEqual(videos.frame.width, 960, accuracy: 3, "the row is not 960 wide")
    XCTAssertEqual(videos.frame.height, 92, accuracy: 3, "the row is not 92 high")
    XCTAssertLessThan(videos.frame.minY, descriptions.frame.minY, "the row is not the first")
    _ = screens.eventually(upTo: 1) { false }
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(screens.eventually(upTo: 5) { videos.hasFocus }, "Up did not return to Videos to Show")
    _ = screens.eventually(upTo: 1) { false }
    XCTAssertTrue(
      app.staticTexts["Posted videos are short clips. For the Gallery, All Videos, and Multiview."].exists,
      "the help line is missing"
    )
    XCTAssertEqual(app.staticTexts["Settings"].frame.minY, 60, accuracy: 6, "the column does not start at 60")
    for expected in ["Broadcasts and Posted Videos", "Posted Videos", "Broadcasts"] {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(screens.eventually(upTo: 5) { videos.value as? String == expected }, "Select did not give \(expected)")
    }
  }

  func testTheGalleryFollowsTheChoiceAndItIsKeptAfterARestart() async throws {
    try await screens.openSettings(on: .videosToShow)
    func row() -> (broadcast: Bool, posted: Bool) {
      (app.buttons["sample-1"].exists, app.buttons["sample-6"].exists)
    }
    func choose(_ value: String, expects: (broadcast: Bool, posted: Bool)) {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(screens.eventually(upTo: 5) { videos.value as? String == value }, "Select did not give \(value)")
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
      XCTAssertTrue(screens.eventually(upTo: 5) { row() == expects }, "the row does not follow \(value): \(row())")
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open again")
      XCTAssertTrue(screens.eventually(upTo: 5) { videos.hasFocus }, "Settings did not start on Videos to Show")
      _ = screens.eventually(upTo: 1) { false }
    }
    XCTAssertTrue(screens.eventually(upTo: 5) { videos.hasFocus })
    choose("Broadcasts and Posted Videos", expects: (true, true))
    choose("Posted Videos", expects: (false, true))

    app.terminate()
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(screens.gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-6"].appears(within: 10), "the posted video is not first after a restart")
    XCTAssertFalse(app.buttons["sample-1"].exists, "a broadcast is in the row after a restart")
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: screens.settingsButton), "focus did not reach the gear")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open")
    XCTAssertEqual(videos.value as? String, "Posted Videos", "the choice was not kept")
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
    XCTAssertLessThanOrEqual(maker.frame.maxY, 1030, "the maker's line runs off the screen")
    XCTAssertEqual(app.buttons["privacyPolicyRow"].frame.minY, 1080, accuracy: 12, "the policy row is not just below the screen")
  }
}
