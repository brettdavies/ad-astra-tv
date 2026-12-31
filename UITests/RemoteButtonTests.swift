import XCTest

/// What the remote does the same way on every page, proved where only the running app can show it.
@MainActor
final class RemoteButtonTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var player: XCUIElement { app.otherElements["playerPosition"] }
  private func screen(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func upToWatchLive() {
    for _ in 0 ..< 4 where !watchLive.hasFocus {
      XCUIRemote.shared.press(.up)
      _ = wait(until: { self.watchLive.hasFocus }, upTo: 2)
    }
    XCTAssertTrue(watchLive.hasFocus, "Up did not reach Watch Live")
  }

  private func openPage(card id: String, screen name: String) {
    let card = app.buttons[id]
    app.waitForFocus()
    for _ in 0 ..< 3 where !card.hasFocus { app.press(.down, until: { card.hasFocus }, upTo: 3) }
    for side in [XCUIRemote.Button.right, .left] {
      for _ in 0 ..< 4 where !card.hasFocus { app.press(side, until: { card.hasFocus }, upTo: 2) }
    }
    XCTAssertTrue(card.hasFocus, "focus did not reach the \(id) card")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screen(name).appears(within: 10), "\(name) did not open")
    XCTAssertTrue(wait(until: { focusedButtonID(in: self.app).hasPrefix("sample-") }, upTo: 10), "no still has focus")
  }

  func testPlayPauseOnWatchLivePlaysItButNotOnATogetherPage() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "nothing went live")
    upToWatchLive()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(player.appears(within: 15), "Play/Pause on the Gallery's Watch Live did not open the broadcast")
    pressBackUntil(screen("gallery"), in: app)

    openPage(card: "allVideos", screen: "allVideosScreen")
    upToWatchLive()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(player.appears(within: 15), "Play/Pause on a page's Watch Live did not open the broadcast")
    pressBackUntil(screen("allVideosScreen"), in: app)
    XCUIRemote.shared.press(.menu)
    if !screen("gallery").appears(within: 3) { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(screen("gallery").appears(within: 10), "Back did not reach the Gallery")

    openPage(card: "launchTogether", screen: "togetherScreen")
    upToWatchLive()
    XCUIRemote.shared.press(.playPause)
    XCTAssertFalse(player.appears(within: 6), "Play/Pause on a Together page's Watch Live opened the broadcast")
  }
}
