import XCTest

@MainActor
final class GalleryTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var hero: XCUIElement { app.descendants(matching: .any)["galleryHero"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var anyCardHasFocus: Bool { app.buttons["launchTogether"].hasFocus || app.buttons["allVideos"].hasFocus }
  private var topButtonHasFocus: Bool {
    ["galleryMultiview", "nextLaunchButton", "watchLive", "gallerySearch", "settingsButton"].contains {
      app.buttons[$0].exists && app.buttons[$0].hasFocus
    }
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func still(_ number: Int) -> XCUIElement { app.buttons["sample-\(number)"] }

  private func press(_ button: XCUIRemote.Button, times: Int = 1) {
    for _ in 0 ..< times { XCUIRemote.shared.press(button) }
  }

  private func assertFocus(_ element: XCUIElement, _ message: String) {
    XCTAssertTrue(wait(until: { element.hasFocus }, upTo: 5), message)
  }

  private func settle() { _ = wait(until: { false }, upTo: 1) }

  private func assertTheCardsSitUnderTheRow() {
    let together = app.buttons["launchTogether"].frame
    let all = app.buttons["allVideos"].frame
    XCTAssertEqual(together.minX, 80, accuracy: 2, "Launch Together is not at the left margin")
    XCTAssertGreaterThan(all.minX, together.maxX, "Browse Videos is not beside Launch Together")
    XCTAssertEqual(all.minY, together.minY, accuracy: 2, "the cards are not in one line")
    XCTAssertLessThan(still(3).frame.maxY, together.minY, "a still reaches the cards")
    XCTAssertLessThanOrEqual(all.maxY, 1020.5, "the cards are below the safe area")
  }

  func testTheRowTheTopLineAndTheCardsAtNormalTextAndEveryMoveAroundThem() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    let stills = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'"))
    XCTAssertEqual(stills.count, 20, "the row does not hold twenty stills")
    XCTAssertLessThan(still(1).frame.minX, still(3).frame.minX, "the newest still is not first")
    assertTheTopLineIsOneLineAtTheMargins(in: app, at: "normal text")
    assertTheCardsSitUnderTheRow()

    press(.right, times: 3)
    assertFocus(still(5), "the fourth still did not get focus")
    let (title, heroFrame, stillFrame) = (hero.label, hero.frame, still(3).frame)
    XCTAssertTrue(title.contains("A sample video for testing."), "no description under the title: \(title)")
    press(.down)
    XCTAssertTrue(wait(until: { self.anyCardHasFocus }, upTo: 5), "Down did not reach a card")
    XCTAssertEqual(hero.label, title, "the title changed on the card")
    XCTAssertEqual(hero.frame, heroFrame, "the title moved on the card")
    XCTAssertEqual(still(3).frame, stillFrame, "the stills moved on the card")
    settle()
    press(.up)
    assertFocus(still(5), "Up did not return to the fourth still")

    settle()
    press(.up)
    XCTAssertTrue(wait(until: { self.topButtonHasFocus }, upTo: 5), "Up did not reach a button")
    settle()
    press(.down)
    assertFocus(still(5), "Down did not return to the still that had focus")

    settle()
    press(.playPause)
    XCTAssertTrue(position.appears(within: 15), "Play/Pause did not play the still")
    XCTAssertFalse(gallery.exists, "the Gallery stayed under the video")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not return to the Gallery")
    assertFocus(still(5), "focus did not return to the played still")

    settle()
    press(.right, times: 6)
    assertFocus(still(11), "the tenth still did not get focus")
    press(.menu)
    assertFocus(still(1), "Back did not return to the first still")
    XCTAssertEqual(app.state, .runningForeground, "Back left the app from deep in the row")
    settle()
    press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back from the first still did not leave the app")
  }

  func testTheFirstStillHasFocusAtTheStartEvenWhenFocusComesEarly() async throws {
    app.launchArguments += ["-AATEarlyFocus", "YES"]
    try await openTheGallery(app, scenario: "nothing-live")
    settle()
    assertFocus(still(1), "the first still does not have focus")
  }

  func testBackFromAPageThatACardOpenedShowsTheFirstStillAgain() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    let (title, place) = (hero.label, still(1).frame.minX)
    press(.right, times: 7)
    assertFocus(still(9), "the eighth still did not get focus")
    settle()
    press(.down)
    settle()
    if !app.buttons["allVideos"].hasFocus { press(.right) }
    assertFocus(app.buttons["allVideos"], "focus did not reach Browse Videos")
    press(.select)
    XCTAssertTrue(gallery.vanishes(within: 15), "Browse Videos did not open")
    settle()
    press(.menu)
    assertFocus(app.buttons["allVideos"], "Back did not return to the card")
    XCTAssertEqual(hero.label, title, "the picture is not the first still's")
    XCTAssertEqual(still(1).frame.minX, place, accuracy: 40, "the row is not at its start")
    settle()
    press(.up)
    assertFocus(still(1), "Up went to \(focusedButtonID(in: app))")
  }

  func testBackFromEveryCardAndEveryButtonGoesToTheFirstStillAndTheNextBackLeaves() async throws {
    try await openTheGallery(app, scenario: "landings")
    press(.right, times: 3)
    settle()
    for card in ["launchTogether", "landTogether", "allVideos"] {
      try await assertBackReachesTheFirstStill(from: card, by: .down)
    }
    try await DevServer.control(["scenario": "nothing-live"])
    XCTAssertTrue(app.buttons["nextLaunchButton"].appears(within: 60), "no next launch")
    for button in ["nextLaunchButton", "galleryMultiview", "gallerySearch", "settingsButton"] {
      try await assertBackReachesTheFirstStill(from: button, by: .up)
    }
    press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back from the first still did not leave the app")
  }

  private func assertBackReachesTheFirstStill(from id: String, by way: XCUIRemote.Button) async throws {
    let target = app.buttons[id]
    press(way)
    settle()
    for _ in 0 ..< 4 where !target.hasFocus {
      let isRight = target.frame.minX > app.buttons[focusedButtonID(in: app)].frame.minX
      press(isRight ? .right : .left)
      settle()
    }
    XCTAssertTrue(target.hasFocus, "focus did not reach \(id)")
    press(.menu)
    assertFocus(app.buttons["sample-1"], "Back from \(id) did not reach the first still")
    XCTAssertEqual(app.state, .runningForeground, "Back from \(id) left the app")
    settle()
  }
}
