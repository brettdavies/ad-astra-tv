import XCTest

@MainActor
final class TogetherPageFocusTests: LaunchTogetherUITestCase {
  func testUpFromTheTopOfTheListGoesToTheLastMenu() async throws {
    try await openTogetherPage(scenario: "years", card: "launchTogether")
    let lastMenu = element("menu-year")
    focusStart()
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { lastMenu.hasFocusInside }, upTo: 5), "Up from Start went to \(focusedIDs)")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.stills.contains { $0.hasFocus } }, upTo: 5), "Down did not reach a still")
    for move in [XCUIRemote.Button.left, .right] {
      XCUIRemote.shared.press(.select)
      _ = wait(until: { false }, upTo: 1)
      XCUIRemote.shared.press(move)
    }
    XCTAssertTrue(wait(until: { self.chosenRows.count == 2 }, upTo: 5), "\(chosenRows)")
    focusStart()
    for row in chosenRows.reversed() {
      XCUIRemote.shared.press(.up)
      XCTAssertTrue(wait(until: { app.buttons[row].hasFocus }, upTo: 5), "Up did not reach \(row): \(focusedIDs)")
    }
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { lastMenu.hasFocusInside }, upTo: 5), "Up from the first launch went to \(focusedIDs)")
  }

  func testBackFromWatchLiveChosenAfterAFilterMenuChangedPutsFocusOnAStill() async throws {
    try await openTogetherPage(scenario: "years", card: "launchTogether")
    let watchLive = app.buttons["watchLive"], menu = element("menu-site")
    XCUIRemote.shared.press(.up)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { menu.hasFocusInside }, upTo: 5), "focus did not reach the second menu: \(focusedIDs)")
    let was = menu.value as? String
    XCUIRemote.shared.press(.select)
    _ = wait(until: { false }, upTo: 1)
    XCUIRemote.shared.press(.down)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { menu.hasFocusInside }, upTo: 5), "the menu did not close: \(focusedIDs)")
    XCTAssertNotEqual(menu.value as? String, was, "the filter did not change")

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "the notice did not come")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { watchLive.hasFocus }, upTo: 5), "Up did not reach Watch Live: \(focusedIDs)")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.vanishes(within: 15), "the livestream did not open")
    pressBackUntil(page, in: app)
    XCTAssertTrue(wait(until: { self.stills.contains { $0.hasFocus } }, upTo: 5), "Back left focus on \(focusedIDs)")
  }

  func testWhenTheLivestreamEndsFocusGoesFromTheNoticeBackToWhereItCameFrom() async throws {
    try await openTogetherPage(scenario: "years", card: "launchTogether")
    let watchLive = app.buttons["watchLive"], menu = element("menu-site")
    XCUIRemote.shared.press(.up)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { menu.hasFocusInside }, upTo: 5), "focus did not reach the second menu: \(focusedIDs)")
    for leavesFromStart in [false, true] {
      try await DevServer.control(["golive": "sample-2"])
      XCTAssertTrue(watchLive.appears(within: 30), "the notice did not come")
      if leavesFromStart { focusStart() }
      XCUIRemote.shared.press(.up)
      XCTAssertTrue(wait(until: { watchLive.hasFocus }, upTo: 5), "Up did not reach Watch Live: \(focusedIDs)")
      try await DevServer.control(["end": "sample-2"])
      XCTAssertTrue(watchLive.vanishes(within: 30), "the notice stayed")
      let place = leavesFromStart ? start : menu
      XCTAssertTrue(wait(until: { place.hasFocusInside || place.hasFocus }, upTo: 5), "focus went to \(focusedIDs)")
    }
  }
}
