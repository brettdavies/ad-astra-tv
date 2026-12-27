import XCTest

@MainActor
final class PlayerTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var reconnecting: XCUIElement { app.descendants(matching: .any)["reconnecting"] }
  private static let shortDropSpeed = "2"

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
    app.launchEnvironment["PLAYBACK_READOUT"] = "1"
  }

  private func openRecording() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    app.open(URL(string: "adastratv://play/sample-3")!)
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "transport bar did not hide")
  }

  private func openRecordingAndGoLive() async throws {
    try await openRecording()
    app.dismissTheOffer()
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(
      wait(until: { app.controlsField("actions") == 2 }, upTo: 40),
      "the go-live offer did not appear; actions \(app.controlsField("actions"))"
    )
  }

  func testAnOfferOverARecordingTakesSelectAndWatchLiveFromThePanelOpensTheBroadcast() async throws {
    try await openRecordingAndGoLive()
    let screens = shellScreens()
    let before = seconds()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { app.controlsField("actions") == 0 }, upTo: 5), "Select left the offer up")
    XCTAssertTrue(wait(until: { seconds() > before + 1 }, upTo: 10), "the recording stopped")
    XCTAssertEqual(shellScreens(), screens, "Select opened something")
    XCTAssertEqual(app.controlsField("leaves"), 0)

    XCTAssertTrue(wait(until: { !bar.exists }, upTo: 15), "the bar stayed up after Select")
    XCTAssertNil(app.chooseInPanel("Watch Live"))
    XCTAssertTrue(wait(until: { shellField("players") == 1 }, upTo: 10), "players: \(shellField("players"))")
    XCTAssertTrue(position.appears(within: 15), "the live video did not open")
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")

    app.waitForFocus()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.appears(within: 6), "one Down did not open the panel on the live video")
    app.waitForFocusInPanel()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(
      wait(until: { app.actionButtons(labeled: "Watch from Start").count > 0 }, upTo: 5),
      "the live video's panel has no Watch from Start button"
    )
  }

  func testADroppedStreamShowsReconnectingAndReturnsOnANewPlayer() async throws {
    app.launchEnvironment["RECONNECT_SPEED"] = Self.shortDropSpeed
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 }, upTo: 20), "the stream did not play")
    XCTAssertTrue(app.otherElements["reconnectState"].appears(within: 5), "no state readout")
    let swapsBefore = reconnectField("swaps")

    try await DevServer.control(["drop": "sample-1"])
    XCTAssertTrue(reconnecting.appears(within: 60), "no reconnecting screen")
    XCTAssertEqual(reconnecting.label, "Reconnecting")
    // A player that has not failed can recover by itself; only a failed one has to be replaced.
    XCTAssertTrue(wait(until: { reconnectField("failures") >= 1 }, upTo: 60), "the stopped player never failed")
    try await DevServer.control(["restore": "sample-1"])
    XCTAssertTrue(wait(until: { reconnectMode() == "hidden" }, upTo: 60), "the reconnecting screen stayed")
    XCTAssertFalse(reconnecting.exists, "the reconnecting screen stayed")

    XCTAssertGreaterThan(reconnectField("swaps"), swapsBefore, "the picture did not come from a new player")
    XCTAssertTrue(wait(until: { shellField("players") == 1 }, upTo: 5), "a player was left open: \(shellField("players"))")
    XCTAssertTrue(
      wait(until: { reconnectField("open") == 1 }, upTo: 5),
      "the reconnect left a second player open: \(reconnectField("open"))"
    )
    let start = seconds()
    XCTAssertTrue(wait(until: { seconds() - start >= 2 }, upTo: 15), "the position did not advance")
  }

  func testTheDarkReconnectingScreensButtonHasFocusKeepsItWhenTheTextMovesAndSelectLeaves() async throws {
    app.launchEnvironment["RECONNECT_SPEED"] = "2"
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 }, upTo: 20), "the stream did not play")
    try await DevServer.control(["drop": "sample-1"])
    let leave = app.buttons["reconnectLeave"]
    XCTAssertTrue(leave.appears(within: 90), "the dark screen did not appear")
    XCTAssertTrue(wait(until: { leave.hasFocus }, upTo: 3), "the only button has no focus")
    let place = leave.frame
    XCTAssertTrue(wait(until: { leave.frame.minX > place.minX + 200 }, upTo: 25), "the text did not move")
    XCTAssertTrue(wait(until: { leave.hasFocus }, upTo: 3), "the button lost focus as it moved")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(gallery.appears(within: 5), "Select did not leave")
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }

  private func shellScreens() -> String {
    guard app.otherElements["shellState"].exists else { return "" }
    let value = app.otherElements["shellState"].value as? String ?? ""
    return value.split(separator: " ").first.map(String.init) ?? ""
  }

  private func reconnectMode() -> String {
    let value = app.otherElements["reconnectState"].value as? String ?? ""
    return value.split(separator: " ").first { $0.hasPrefix("mode=") }.map { String($0.dropFirst("mode=".count)) } ?? ""
  }

  private func shellField(_ name: String) -> Int { app.readoutField("shellState", name) }
  private func reconnectField(_ name: String) -> Int { app.readoutField("reconnectState", name) }
}
