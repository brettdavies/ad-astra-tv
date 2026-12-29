import XCTest

@MainActor
final class SearchTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var search: XCUIElement { screens.any("searchScreen") }
  private var field: XCUIElement { app.searchFields.firstMatch }
  private var keyboard: XCUIElement { app.keyboards.firstMatch }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func still(_ number: Int) -> XCUIElement { app.buttons["sample-\(number)"] }

  /// Nothing marks the end of a focus move, and a press sent while one is under way is dropped. A press waits until
  /// one element has held focus for most of a second.
  private func settleFocus() {
    var held: (id: String, since: Date)?
    _ = Poll.until(upTo: 8) {
      let element = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
      guard element.exists else {
        held = nil
        return false
      }
      let id = "\(element.elementType.rawValue)/\(element.identifier)/\(element.label)"
      if held?.id != id { held = (id, Date()) }
      return Date().timeIntervalSince(held?.since ?? Date()) >= 0.7
    }
  }

  private func press(_ button: XCUIRemote.Button, times: Int = 1) {
    app.waitForFocus()
    for _ in 0 ..< times { XCUIRemote.shared.press(button) }
    settleFocus()
  }

  private func assertFocus(_ element: XCUIElement, _ message: String) {
    XCTAssertTrue(wait(upTo: 5) { element.hasFocus }, message)
  }

  private func type(_ text: String) {
    XCTAssertTrue(wait(upTo: 5) { keyboard.hasFocus }, "the keyboard has no focus")
    app.typeText(text)
  }

  private func openSearchFromTheGallery() async throws -> XCUIElement {
    try await screens.openGallery(scenario: "years", arguments: app.launchArguments)
    let button = app.buttons["gallerySearch"]
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: button), "focus did not reach Search")
    settleFocus()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(search.appears(within: 10), "Search did not open")
    return button
  }

  private func isInView(_ card: XCUIElement) -> Bool {
    card.exists && app.windows.firstMatch.frame.contains(CGPoint(x: card.frame.midX, y: card.frame.midY))
  }

  func testTheGalleryButtonOpensSearchAndAFlightNumberFindsItsCardWhichPlaysAndComesBack() async throws {
    let button = try await openSearchFromTheGallery()
    XCTAssertTrue(app.staticTexts["Search all videos by title and description."].exists, "the first line is missing")
    XCTAssertTrue(wait(upTo: 5) { keyboard.hasFocus }, "the keyboard has no focus on opening")

    press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back from the empty keyboard did not reach the Gallery")
    assertFocus(button, "Back from the empty keyboard did not reach the Search button")
    XCTAssertEqual(app.state, .runningForeground, "Back left the app")

    press(.select)
    XCTAssertTrue(search.appears(within: 10), "Search did not open again")
    type("12")
    XCTAssertTrue(still(12).appears(within: 5), "the flight was not found")
    press(.down)
    assertFocus(still(12), "Down did not reach the first result")

    press(.select)
    let watch = app.buttons["mission-first"]
    XCTAssertTrue(watch.appears(within: 10), "Select did not open the page")
    assertFocus(watch, "Watch has no focus")
    press(.select)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Watch did not play the result")
    pressBackUntil(watch, in: app)
    pressBackUntil(search, in: app)
    assertFocus(still(12), "Back did not return to the card")
    XCTAssertEqual(field.value as? String, "12", "the typed text was lost")

    press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not leave Search")
    assertFocus(button, "Back did not reach the Search button")
  }

  private func typeWhatFindsNothingAndTakeItBack() {
    press(.up)
    type("zz")
    XCTAssertTrue(app.staticTexts["No Videos Found"].appears(within: 5), "No Videos Found is missing")
    XCTAssertFalse(still(1).exists, "a card stayed under No Videos Found")
    app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
    XCTAssertTrue(still(1).appears(within: 5), "the cards did not come back")
    settleFocus()
    XCTAssertTrue(keyboard.hasFocus, "focus left the keyboard when the cards came back")
  }

  /// A key never reports focus, but the one that has it stands on a white tile, taller than any letter.
  private func assertAKeyInTheRightHalfHasFocus() throws {
    let row = keyboard.frame
    let bitmap = try Bitmap(XCUIScreen.main.screenshot().image)
    let tops = CGRect(x: row.midX, y: row.minY, width: row.width / 2, height: 6)
    let light = bitmap.brightest(in: tops, scale: CGFloat(bitmap.width) / 1920)
    XCTAssertGreaterThan(light, 0.6, "no key in the right half has focus")
  }

  func testAllVideosButtonOpensSearchDownFindsTheFirstCardBackClimbsAndThenLeavesToItsButton() async throws {
    try await DevServer.control(["scenario": "years"])
    app.launch()
    XCTAssertTrue(still(1).appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
    settleFocus()
    XCUIRemote.shared.press(.select)
    let allVideos = screens.any("allVideosScreen")
    XCTAssertTrue(allVideos.appears(within: 10), "Browse Videos did not open")
    assertFocus(still(1), "the first still has no focus")
    settleFocus()

    let button = app.buttons["allVideosSearch"]
    press(.up)
    XCTAssertTrue(wait(upTo: 5) { screens.any("menu-rocket").hasFocusInside }, "Up did not reach the menus")
    for _ in 0 ..< 6 where !button.hasFocus { press(.right) }
    assertFocus(button, "Right did not reach the Search button")
    press(.select)
    XCTAssertTrue(search.appears(within: 10), "Search did not open")

    type("sample")
    XCTAssertTrue(still(1).appears(within: 5), "nothing was found")
    press(.right, times: 15)
    try assertAKeyInTheRightHalfHasFocus()
    press(.down)
    assertFocus(still(1), "Down from a key far to the right did not reach the first result")
    let left = still(1).frame.minX

    press(.down, times: 5)
    let deep = focusedButtonID(in: app)
    XCTAssertTrue(deep.hasPrefix("sample-") && deep != "sample-1", "Down did not move on; focus is on '\(deep)'")
    XCTAssertFalse(isInView(still(1)), "Down did not reach a low row; focus is on '\(deep)'")
    press(.playPause)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Play/Pause did not play the card")
    pressBackUntil(search, in: app)
    assertFocus(app.buttons[deep], "Back from the player did not return to the card")
    XCTAssertTrue(wait(upTo: 5) { isInView(app.buttons[deep]) }, "the card is out of view")
    XCTAssertEqual(field.value as? String, "sample", "the typed text was lost")

    press(.menu)
    assertFocus(still(1), "Back from a lower row did not reach the first card")
    XCTAssertTrue(search.exists, "Back left Search from a lower row")
    XCTAssertEqual(still(1).frame.minX, left, accuracy: 1, "the cards moved sideways")

    press(.down)
    XCTAssertFalse(still(1).hasFocus, "Down did not leave the first card")
    press(.menu)
    assertFocus(still(1), "Back from the second row did not reach the first card")
    XCTAssertTrue(search.exists, "Back left Search from the second row")

    typeWhatFindsNothingAndTakeItBack()

    press(.menu)
    XCTAssertTrue(allVideos.appears(within: 10), "Back did not return to Browse Videos")
    assertFocus(button, "Back did not reach the Search button")
  }

  func testAtTheLargestTextBackAfterAReturnToALowRowReachesTheFirstCard() async throws {
    app.launchArguments += ["-AATTextSize", "largest"]
    _ = try await openSearchFromTheGallery()
    type("sample")
    XCTAssertTrue(still(1).appears(within: 5), "nothing was found")
    press(.down, times: 8)
    let deep = focusedButtonID(in: app)
    XCTAssertFalse(isInView(still(1)), "Down did not reach a low row; focus is on '\(deep)'")
    press(.playPause)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Play/Pause did not play the card")
    pressBackUntil(search, in: app)
    assertFocus(app.buttons[deep], "Back from the player did not return to the card")

    press(.menu)
    assertFocus(still(1), "Back from a lower row did not reach the first card")
    XCTAssertTrue(isInView(still(1)), "the first card is out of view")
  }

  /// Opens the panel over the playing video, goes to its Videos tab and chooses the still that has focus there.
  private func chooseTheVideoUnderFocusInTheVideosTab() -> String {
    let position = app.otherElements["playerPosition"]
    let bar = app.otherElements["Media Controls"]
    let tab = screens.any("videosTab")
    XCTAssertTrue(wait(upTo: 20) { (Double(position.value as? String ?? "") ?? 0) >= 3 && !bar.exists }, "the bar did not hide")
    for _ in 0 ..< 3 where !app.openPanel.exists {
      app.waitForFocus()
      XCUIRemote.shared.press(.down)
      _ = wait(upTo: 4) { app.openPanel.exists }
    }
    app.waitForFocusInPanel()
    for _ in 0 ..< 3 where !tab.exists {
      XCUIRemote.shared.press(.right)
      _ = tab.appears(within: 2)
    }
    XCTAssertTrue(tab.exists, "the Videos tab did not show")
    XCUIRemote.shared.press(.down)
    settleFocus()
    let chosen = focusedButtonID(in: app)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(tab.vanishes(within: 5), "the panel stayed open")
    return chosen
  }

  func testAVideoChosenInThePlayersVideosTabLeavesTheKeyboardAloneWhenItsCardAppearsLater() async throws {
    _ = try await openSearchFromTheGallery()
    type("12")
    XCTAssertTrue(still(12).appears(within: 5), "the flight was not found")
    press(.down)
    press(.playPause)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Play/Pause did not play the result")

    let chosen = chooseTheVideoUnderFocusInTheVideosTab()
    XCTAssertEqual(chosen, "sample-1", "the tab chose another video")
    pressBackUntil(search, in: app)
    XCTAssertEqual((field.value as? String)?.prefix(2), "12", "the typed text was lost")
    XCTAssertFalse(app.buttons[chosen].exists, "the chosen video is among the results")

    if !keyboard.hasFocus { press(.up) }
    assertFocus(keyboard, "focus did not rest on the keyboard")
    app.typeText(XCUIKeyboardKey.delete.rawValue)
    XCTAssertTrue(app.buttons[chosen].appears(within: 5), "the chosen video was not found")
    settleFocus()
    XCTAssertTrue(keyboard.hasFocus, "focus left the keyboard when the chosen video's card appeared")
  }
}
