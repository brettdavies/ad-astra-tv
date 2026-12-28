import UIKit
import XCTest

@MainActor
final class MultiviewControlsTests: MultiviewUITestCase {
  func testOneVideoFromTheListOpensWithTheControlsAndKeepsFocusOnAButtonAndBackLeavesAtOnce() async throws {
    app.launchArguments += ["-AATContrast", "YES"]
    try await openOneVideo()
    XCTAssertTrue(wait { tiles.first?.id == "sample-1" }, "the focused video did not come first: \(tiles.map(\.id))")
    XCTAssertTrue(element("controlsShelf").appears(within: 10), "the controls were not open alone")
    XCTAssertTrue(wait { controlsAreOpen }, "the controls were not open alone")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCTAssertEqual(shelfLabel, "none", "a label showed with one picture and focus in the controls")
    moveFocus(to: "tile-sample-1", pressing: .up, upTo: 2)
    XCTAssertTrue(element("tile-sample-1").hasFocus, "focus did not go up to the picture")
    XCTAssertTrue(wait { shelfLabel == "Full Screen" }, "Select on the one picture was not named: \(shelfLabel)")
    let button = element("control-playFromStart")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { button.hasFocus }, "Down from the picture did not reach its button")
    let heading = element("addVideoHeading")
    XCTAssertTrue(heading.appears(within: 10), "the heading is missing")
    let row = element("add-sample-2").exists ? element("add-sample-2") : element("add-sample-3")
    XCTAssertLessThan(heading.frame.minX, 100, "the heading is not at the left margin")
    XCTAssertGreaterThan(heading.frame.minY, button.frame.maxY + 20, "the heading is not apart from the button")
    XCTAssertLessThan(heading.frame.maxY, row.frame.minY + 1, "the heading is not above its row")
    let brightest = brightestGreen(in: heading.frame)
    XCTAssertGreaterThan(brightest, 225, "the heading is not full white with Increase Contrast: \(brightest)")

    let second = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-'")).element(boundBy: 1)
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { focusIsInTheControls && !button.hasFocus }, "Down from the button did not reach the row")
    for _ in 0 ..< 2 where !second.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(upTo: 1) { second.hasFocus }
    }
    XCTAssertTrue(second.hasFocus, "focus did not reach the second video")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { button.hasFocus }, "Up from the second video did not reach the button")
    var seen: Set<String> = []
    let moved = wait(upTo: 12) {
      XCTAssertTrue(button.hasFocus, "the update took focus off the button")
      seen.insert(element("controlsTitle").label)
      return seen.count >= 3
    }
    XCTAssertTrue(moved, "the labels did not change: \(seen)")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not leave at once")
  }

  func testDownFromTheRightPictureReachesItsFirstButtonAndThenAShortRow() async throws {
    try await openOneVideo(scenario: "outcomes")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 2 }, "the second picture did not open")
    let only = element("add-sample-4")
    XCTAssertTrue(wait { only.hasFocus }, "focus did not land on the one video left to add")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { focusIsInTheControls && !only.hasFocus && !element("control-remove").hasFocus }, "Up did not reach the first button")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { element("tile-sample-1").exists && element("tile-sample-1").hasFocus }, "focus did not go up to a picture")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { element("tile-sample-3").hasFocus }, "focus did not reach the right picture")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { focusIsInTheControls && !only.hasFocus }, "Down did not reach the buttons")
    XCTAssertFalse(element("control-remove").hasFocus, "Down landed on Remove")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { only.hasFocus }, "Down skipped the one video in the row")
  }

  func testUpFromTheThirdCardReachesTheFirstButtonAndNotRemove() async throws {
    app.launchArguments += ["-AATTextSize", "largest"]
    try await openSplit(scenario: "two-live")
    pressDownForTheControls()
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    let third = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-sample-'")).element(boundBy: 2)
    moveFocus(to: third.identifier, pressing: .right, upTo: 3)
    XCTAssertTrue(third.hasFocus, "focus did not reach the third video")
    let first = element("control-watchFromStart")
    XCTAssertGreaterThan(first.frame.minY, element("controlsTitle").frame.maxY - 1, "the buttons run into the title")
    XCTAssertLessThan(first.frame.maxY, element("addVideoHeading").frame.minY, "the buttons run into the heading")
    XCTAssertLessThanOrEqual(third.frame.maxY, 1040, "the row runs off the screen")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { first.exists && first.hasFocus }, "Up did not reach the first button")
    moveFocus(to: "control-remove", pressing: .right, upTo: 3)
    XCTAssertTrue(element("control-remove").hasFocus, "Right did not reach Remove")
  }

  func testWithAModeOnUpFromACardSkipsTheButtonThatSwitchesIt() async throws {
    try await DevServer.control(["scenario": "landings"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    try app.open(XCTUnwrap(URL(string: "adastratv://together/sample-1/sample-3")))
    XCTAssertTrue(element("sharedClock").appears(within: 40), "the mode did not start")
    pressDownForTheControls()
    let ownButton = element("control-liftoff")
    XCTAssertTrue(wait { ownButton.exists && ownButton.hasFocus }, "the controls did not open on the mode's button")
    let card = element("add-sample-4")
    XCTAssertTrue(card.appears(within: 10), "the row did not fill")
    moveFocus(to: "add-sample-4", pressing: .down, upTo: 1)
    moveFocus(to: "add-sample-4", pressing: .left, upTo: 3)
    XCTAssertTrue(card.hasFocus, "focus did not reach the first card")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(upTo: 3) { ownButton.exists && ownButton.hasFocus }, "Up from a card did not reach the mode's button")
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
}
