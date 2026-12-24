import XCTest

@MainActor
final class ShortVersionTests: ShortVersionCase {
  func testRightMovesFromTheFirstPartToTheSecondAndTheSubtitleSaysSo() async throws {
    try await openRecording()
    choose("Short Version")
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "the first part did not start at liftoff")
    XCTAssertTrue(partName.appears(within: 5), "no part name")
    XCTAssertEqual(partName.label, "Liftoff")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Short Version, 1 of 2").appears(within: 5), "no first subtitle")
    waitForTheBarToHide()
    app.waitForFocus()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { abs(seconds() - 3175) < 4 }, upTo: 15), "Right did not reach the second part")
    XCTAssertTrue(partName.appears(within: 5), "no second part name")
    XCTAssertEqual(partName.label, "Booster Landing 1")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Short Version, 2 of 2").appears(within: 5), "the subtitle did not change")
  }

  func testRightOnTheLastPartAndLeftOnTheFirstDoNothing() async throws {
    try await openRecording()
    choose("Short Version")
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "the first part did not start")
    waitForTheBarToHide()
    let before = seconds()
    XCUIRemote.shared.press(.left)
    _ = wait(until: { false }, upTo: 2)
    XCTAssertGreaterThanOrEqual(seconds(), before, "Left on the first part moved the video back")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { abs(seconds() - 3175) < 4 }, upTo: 15), "Right did not reach the second part")
    XCUIRemote.shared.press(.right)
    _ = wait(until: { false }, upTo: 2)
    XCTAssertTrue((3170 ... 3200).contains(seconds()), "Right on the last part moved the video to \(seconds())")
  }

  func testCatchUpGoesBackToTheFirstPartOnTheLiveVideoAndSaysSo() async throws {
    try await openBroadcast()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")
    XCTAssertTrue(partName.appears(within: 10), "no first part name")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Catch Up, 1 of 3").appears(within: 5), "no first subtitle")
  }

  func testCatchUpWalksThePartsAndLandsAtTheLiveEdge() async throws {
    try await walkToTheLiveEdge()
  }

  private func walkToTheLiveEdge() async throws {
    try await openBroadcast()
    let started = Date()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")
    XCTAssertTrue(partName.appears(within: 10), "no first part name")
    var names = [partName.label]
    waitForTheBarToHide()
    for number in 2 ... 3 {
      app.waitForFocus()
      XCUIRemote.shared.press(.right)
      let previous = names[names.count - 1]
      XCTAssertTrue(wait(until: { partName.exists && partName.label != previous }, upTo: 25), "Right did not reach part \(number)")
      names.append(partName.label)
      settle(0.8)
    }
    XCUIRemote.shared.press(.right)
    let expected = { edge + Date().timeIntervalSince(started) }
    XCTAssertTrue(wait(until: { abs(seconds() - expected()) < 15 }, upTo: 30), "Catch Up did not reach the live edge")
  }
}
