import XCTest

@MainActor
final class EventResultTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var catchCard: XCUIElement { app.buttons["moment-event-land-catch-400"] }
  private var shipCard: XCUIElement { app.buttons["moment-event-land-catch-3600"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func play(_ video: String) throws {
    try app.open(XCTUnwrap(URL(string: "adastratv://play/\(video)")))
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    XCTAssertTrue(wait(until: { !bar.exists }, upTo: 20), "the transport bar did not hide")
    app.dismissTheOffer()
  }

  private func openMomentsTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.appears(within: 5), "the panel did not open")
    app.waitForFocusInPanel()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(app.buttons["moment-liftoff"].appears(within: 5), "the Moments tab did not open")
    XCUIRemote.shared.press(.down)
  }

  private func moveTo(_ element: XCUIElement) {
    for _ in 0 ..< 12 where !element.hasFocus { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(element.hasFocus, "focus never reached \(element)")
  }

  private func turnTermsOn() async throws {
    try await screens.openSettings(scenario: "outcomes")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { terms.hasFocus }, upTo: 5), "Down did not reach Spaceflight Terms")
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(terms.value as? String, "on")
  }

  func testTheMomentsNameACalledOffCatchAndALostShip() async throws {
    try await DevServer.control(["scenario": "outcomes"])
    app.launch()
    XCTAssertTrue(screens.gallery.appears(within: 15), "no list")
    try play("sample-1")
    openMomentsTab()
    moveTo(catchCard)
    XCTAssertTrue(catchCard.label.hasPrefix("Catch Called Off, "), catchCard.label)
    moveTo(shipCard)
    XCTAssertTrue(shipCard.label.hasPrefix("Ship Lost, "), shipCard.label)
  }

  func testWithSpaceflightTermsOnTheSameCardsUseTheTerms() async throws {
    try await turnTermsOn()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    let still = app.buttons["sample-1"]
    for _ in 0 ..< 3 where !still.hasFocus { XCUIRemote.shared.press(.down) }
    XCTAssertTrue(still.hasFocus, "focus did not reach the first still")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    XCTAssertTrue(wait(until: { !bar.exists }, upTo: 20), "the transport bar did not hide")
    app.dismissTheOffer()
    openMomentsTab()
    moveTo(catchCard)
    XCTAssertTrue(catchCard.label.hasPrefix("Catch Abort, "), catchCard.label)
    moveTo(shipCard)
    XCTAssertTrue(shipCard.label.hasPrefix("Ship rapid unscheduled disassembly, "), shipCard.label)
  }

  func testTheCountdownClockReadsTMinusWithSpaceflightTermsOn() async throws {
    try await screens.openSettings(scenario: "nothing-live")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { terms.hasFocus }, upTo: 5), "Down did not reach Spaceflight Terms")
    XCUIRemote.shared.press(.select)
    XCTAssertEqual(terms.value as? String, "on")
    app.terminate()

    try await screens.openGallery(scenario: "nothing-live", arguments: [])
    XCTAssertTrue(screens.nextLaunch.appears(within: 15), "the next launch button is missing")
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: screens.nextLaunch), "focus did not reach the next launch button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.countdown.appears(within: 10), "the countdown did not open")
    XCTAssertTrue(screens.clock.appears(within: 10), "the clock did not show")
    XCTAssertTrue(screens.clock.label.hasPrefix("T minus "), screens.clock.label)
  }
}
