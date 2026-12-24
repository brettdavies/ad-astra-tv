import UIKit
import XCTest

@MainActor
final class MultiviewControlsTests: MultiviewUITestCase {
  private var line: XCUIElement { app.staticTexts["liveLine"] }

  private var offerIsUp: Bool {
    let state = app.otherElements["controlsState"].value as? String ?? ""
    return state.contains("actions=") && !state.hasSuffix("actions=0")
  }

  func testTheFirstTimeTheControlsOpenWithFocusOnThePictureAndCloseOnTheirOwn() async throws {
    try await openSplit(scenario: "two-live", waitsForTheFirstControlsToClose: false)
    XCTAssertTrue(wait(upTo: 3) { controlsAreOpen }, "the controls did not open the first time")
    let heard = try XCTUnwrap(sound)
    XCTAssertTrue(element("controlsShelf").exists)
    XCTAssertTrue(wait { element("tile-\(heard)").hasFocus }, "focus left the picture")
    XCTAssertTrue(wait(upTo: 9) { !controlsAreOpen }, "the controls stayed open past the five seconds")
    XCTAssertTrue(element("tile-\(heard)").hasFocus, "focus left the picture when the controls closed")
  }

  func testWhileTheControlsAreOpenTheTitleFollowsTheSound() async throws {
    try await openSplit(scenario: "two-live", waitsForTheFirstControlsToClose: false)
    XCTAssertTrue(wait(upTo: 3) { controlsAreOpen })
    let first = try XCTUnwrap(sound)
    XCTAssertTrue(wait { element("controlsTitle").label.contains(title(of: first)) }, element("controlsTitle").label)
    XCTAssertTrue(wait { soundHasFocus }, "focus did not settle on the picture")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { sound != nil && sound != first }, "Right did not move the sound")
    let second = try XCTUnwrap(sound)
    XCTAssertTrue(wait { element("controlsTitle").label.contains(title(of: second)) }, element("controlsTitle").label)
    XCTAssertTrue(controlsAreOpen, "the controls closed when the sound moved")
  }

  func testAFocusedButtonKeepsItsFocusWhileTheLabelsUpdateEverySecond() async throws {
    try await openOneVideo()
    XCTAssertTrue(element("controlsShelf").appears(within: 10), "the controls were not open alone")
    XCTAssertTrue(controlsAreOpen)
    moveFocus(to: "control-playFromStart", pressing: .down)
    let button = element("control-playFromStart")
    XCTAssertTrue(button.hasFocus, "focus did not reach the button")
    var seen: Set<String> = []
    let moved = wait(upTo: 12) {
      XCTAssertTrue(button.hasFocus, "the update took focus off the button")
      seen.insert(element("controlsTitle").label)
      return seen.count >= 3
    }
    XCTAssertTrue(moved, "the labels did not change: \(seen)")
  }

  func testOneVideoAloneHasNoCloseTimerAndBackLeavesAtOnce() async throws {
    try await openOneVideo()
    XCTAssertTrue(wait { controlsAreOpen })
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not leave at once")
  }

  func testBackWithOneVideoOpenedFromThePlayerBarReturnsToThePlayer() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15))
    moveFocus(to: "sample-3", pressing: .right, upTo: 6)
    XCTAssertTrue(element("sample-3").hasFocus, "focus did not reach the recording")
    XCUIRemote.shared.press(.select)
    let position = app.otherElements["playerPosition"]
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    XCTAssertTrue(wait { (Double(position.value as? String ?? "") ?? 0) > 1 }, "the video did not play")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    XCTAssertTrue(wait { barItem.exists }, "the bar has no button for it")
    XCUIRemote.shared.press(.up)
    _ = wait(upTo: 2) { barItemFocused }
    for _ in 0 ..< 4 where !barItemFocused {
      XCUIRemote.shared.press(.left)
      _ = wait(upTo: 1) { barItemFocused }
    }
    XCTAssertTrue(barItemFocused, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
    XCTAssertTrue(wait { tiles.map(\.id) == ["sample-3"] }, "it did not open with the one video: \(tiles.map(\.id))")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.appears(within: 15), "Back did not return to the player")
    XCTAssertTrue(wait { !readout.exists }, "the split stayed")
  }

  func testIncreaseContrastShowsTheHeadingInFullWhite() async throws {
    app.launchArguments += ["-AATContrast", "YES"]
    try await openOneVideo()
    XCTAssertTrue(wait { controlsAreOpen })
    let heading = element("addVideoHeading")
    XCTAssertTrue(heading.appears(within: 10), "the heading is missing")
    let brightest = brightestGreen(in: heading.frame)
    XCTAssertGreaterThan(brightest, 225, "the heading is not full white: \(brightest)")
  }

  private func brightestGreen(in frame: CGRect) -> Int {
    guard let image = XCUIScreen.main.screenshot().image.cgImage, let data = image.dataProvider?.data,
          let bytes = CFDataGetBytePtr(data)
    else { return 0 }
    let scale = CGFloat(image.width) / app.frame.width
    let step = image.bitsPerPixel / 8
    var brightest = 0
    for y in Int(frame.minY * scale) ..< min(image.height, Int(frame.maxY * scale)) {
      for x in Int(frame.minX * scale) ..< min(image.width, Int(frame.maxX * scale)) {
        brightest = max(brightest, Int(bytes[y * image.bytesPerRow + x * step + 1]))
      }
    }
    return brightest
  }

  func testBackClosesTheControlsFirstAndThenShowsTheList() async throws {
    try await openSplit(scenario: "two-live")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "Back did not close the controls")
    XCTAssertTrue(readout.exists)
    XCTAssertTrue(wait { element("tile-\(sound ?? "")").hasFocus }, "focus did not return to the picture")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "the second Back did not show the list")
  }

  func testAPressOnAPictureWithTheControlsOpenGoesToTheButtonsAndNotFullScreen() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(wait { tiles.count == 4 })
    let top = try XCTUnwrap(sound)
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { sound != nil && sound != top && soundHasFocus }, "Down did not move to the picture below")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "the controls did not open")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { element("tile-\(sound ?? "")").hasFocus }, "focus did not go up to the picture")
    XCTAssertTrue(controlsAreOpen, "the controls closed before the press: \(readout.value as? String ?? "")")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { element("control-watchFromStart").hasFocus }, "the press did not go to the buttons")
    XCTAssertFalse(shellState.contains(">player"), shellState)
    XCTAssertTrue(controlsAreOpen)
  }

  func testTwoAndUpToFourKeepFocusOnTheButtonThatWasPressed() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(wait { tiles.count == 4 })
    let top = try XCTUnwrap(sound)
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { sound != nil && sound != top && soundHasFocus }, "Down did not move to the picture below")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen })
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    moveFocus(to: "control-two", pressing: .down, upTo: 2)
    moveFocus(to: "control-two", pressing: .left, upTo: 4)
    XCTAssertTrue(element("control-two").hasFocus, "focus did not reach Two")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 2 }, "Two did not leave two pictures")
    XCTAssertTrue(wait { element("control-two").hasFocus }, "focus left Two")
    XCTAssertTrue(element("control-two").isSelected)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { element("control-upToFour").hasFocus })
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 4 }, "Up to Four did not bring the pictures back")
    XCTAssertTrue(wait { element("control-upToFour").hasFocus }, "focus left Up to Four")
    XCTAssertTrue(element("control-upToFour").isSelected)
  }

  func testABroadcastGoingLiveWithTwoShowingShowsALineAndDownOpensTheControlsOnItAndSelectAddsIt() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil })
    let heard = try XCTUnwrap(sound)
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(line.appears(within: 30), "no line for the broadcast that went live")
    XCTAssertEqual(line.label, "Sample Flight 2 is live. Press Down to add it.")
    XCTAssertTrue(element("tile-\(heard)").hasFocus, "the line moved focus")
    XCTAssertEqual(sound, heard, "the line moved the sound")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("add-sample-2").hasFocus }, "focus did not go to the new broadcast")
    XCTAssertTrue(element("add-sample-2").label.hasPrefix("Add Sample Flight 2"), element("add-sample-2").label)
    XCTAssertFalse(line.exists, "the line stayed with the controls open")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 3 && tiles.contains { $0.id == "sample-2" } }, "Select did not add it")
  }

  func testABroadcastGoingLiveWithFourShowingTakesTwoDownsAndTheFirstOnlyMovesToThePictureBelow() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(wait { tiles.count == 4 })
    let ids = tiles.map(\.id)
    XCTAssertTrue(wait { element("tile-\(ids[0])").hasFocus })
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(line.appears(within: 30), "no line for the broadcast that went live")
    XCTAssertEqual(line.label, "Sample Flight 2 is live.")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { element("tile-\(ids[2])").hasFocus }, "Down did not move to the picture below")
    XCTAssertEqual(sound, ids[2], "the sound did not move with focus")
    XCTAssertFalse(controlsAreOpen, "the first Down opened the controls")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "the second Down did not open the controls")
    XCTAssertTrue(wait { element("add-sample-2").hasFocus }, "focus did not go to the new broadcast")
    XCTAssertTrue(
      element("add-sample-2").label.hasPrefix("Replace with Sample Flight 2"), element("add-sample-2").label
    )
  }

  func testWatchLiveInAFullScreenPictureAddsTheBroadcastToTheSplitAndBackLeavesIt() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil })
    app.waitForFocus()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { shellState.contains(">player") }, "Select did not open the picture full screen")
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(wait(upTo: 40) { offerIsUp }, "the offer did not appear")
    app.waitForFocus()
    // The offer's buttons report no focus, so nothing shows when Left will land; a press in its first second is dropped.
    _ = Poll.until(upTo: 1) { false }
    XCUIRemote.shared.press(.left)
    let added = { self.readout.exists && self.tiles.count == 3 }
    for _ in 0 ..< 3 where !added() {
      XCUIRemote.shared.press(.select)
      _ = wait(upTo: 4, added)
    }
    XCTAssertTrue(added(), "Watch Live did not add the broadcast: \(shellState)")
    XCTAssertEqual(sound, "sample-2", "the new picture has no sound")
    XCTAssertTrue(wait { element("tile-sample-2").hasFocus }, "focus is not on the new picture")
    XCTAssertTrue(shellState.contains("players=3"), shellState)
    app.waitForFocus()
    for _ in 0 ..< 3 where !gallery.exists {
      XCUIRemote.shared.press(.menu)
      _ = gallery.appears(within: 5)
    }
    XCTAssertTrue(gallery.exists, "Back did not show the list")
  }
}
