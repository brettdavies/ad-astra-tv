import XCTest

@MainActor
final class PlayerTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var reconnecting: XCUIElement { app.descendants(matching: .any)["reconnecting"] }
  private static let shortDropSpeed = "2"
  private static let longDropSpeed = "6"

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
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(wait(until: { field("controlsState", "actions") == 2 }, upTo: 40), "the offer did not appear")
  }

  func testAnOfferDuringARecordingTakesSelectWithoutChangingAnything() async throws {
    try await openRecordingAndGoLive()
    let screens = shellScreens()
    let before = seconds()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { field("controlsState", "actions") == 0 }, upTo: 5), "Select left the offer up")
    XCTAssertTrue(wait(until: { seconds() > before + 1 }, upTo: 10), "the recording stopped")
    XCTAssertEqual(shellScreens(), screens, "Select opened something")
    XCTAssertEqual(field("controlsState", "leaves"), 0)
  }

  func testBackRemovesTheOfferAndTheRecordingPlaysOn() async throws {
    try await openRecordingAndGoLive()
    let before = seconds()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait(until: { field("controlsState", "actions") == 0 }, upTo: 5), "Back left the offer up")
    XCTAssertEqual(field("controlsState", "leaves"), 0, "Back left the player")
    XCTAssertTrue(wait(until: { seconds() > before + 1 }, upTo: 10), "the recording stopped")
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

  func testTheOpeningOfferStaysWhileVoiceOverIsOn() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { field("controlsState", "actions") == 3 }, upTo: 20), "no opening offer")
    XCTAssertFalse(wait(until: { field("controlsState", "actions") != 3 }, upTo: 12), "the offer left with VoiceOver on")
  }

  func testALongDropShowsTheCoverWithItsButtonFocusedAndBackLeaves() async throws {
    app.launchEnvironment["RECONNECT_SPEED"] = Self.longDropSpeed
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 }, upTo: 20), "the stream did not play")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "the controls did not open")

    try await DevServer.control(["drop": "sample-1"])
    let leave = app.buttons["reconnectLeave"]
    // The player can take about 35 s to give up on a dropped stream, and RECONNECT_SPEED does not speed that part up.
    XCTAssertTrue(leave.appears(within: 90), "no cover after the long drop")
    XCTAssertTrue(wait(until: { leave.hasFocus }, upTo: 5), "the button to leave does not have focus")
    XCTAssertEqual(leave.label, "Go to Gallery")

    let cover = app.descendants(matching: .any)["reconnectCover"]
    XCTAssertTrue(cover.exists, "the cover is not one group")
    let labels = cover.descendants(matching: .any).allElementsBoundByIndex.map(\.label)
    let message = labels.firstIndex { $0.contains("The stream dropped at") }
    let button = labels.firstIndex(of: "Go to Gallery")
    XCTAssertNotNil(message, "the cover has no message")
    XCTAssertNotNil(button, "the cover has no button")
    XCTAssertLessThan(message ?? Int.max, button ?? Int.min, "the message does not come before the button")

    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "cover"
    shot.lifetime = .keepAlways
    add(shot)

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 5), "Back did not leave the player")
    XCTAssertTrue(wait(until: { shellField("players") == 0 }, upTo: 5), "a player is still open")
    try await DevServer.control(["restore": "sample-1"])
  }

  func testARecordingOpensAtThePlaceItWasLeftAt() async throws {
    try await openRecording()
    XCTAssertTrue(wait(until: { seconds() >= 14 }, upTo: 30), "the recording did not reach 14 seconds")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 5), "Back did not return to the list")
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list after the new launch")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-3")))
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 10 }, upTo: 6), "the recording started from the beginning")

    XCTAssertNil(app.chooseInPanel("Play from Start"))
    XCTAssertTrue(wait(until: { seconds() < 8 }, upTo: 10), "Play from Start did not go back to the beginning")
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

  private func shellField(_ name: String) -> Int { field("shellState", name) }
  private func reconnectField(_ name: String) -> Int { field("reconnectState", name) }

  private func field(_ element: String, _ name: String) -> Int {
    guard app.otherElements[element].exists else { return -1 }
    let value = app.otherElements[element].value as? String ?? ""
    let part = value.split(separator: " ").first { $0.hasPrefix("\(name)=") }
    return Int(part?.dropFirst(name.count + 1) ?? "") ?? -1
  }
}
