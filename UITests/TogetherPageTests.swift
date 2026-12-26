import XCTest

@MainActor
final class TogetherPageTests: LaunchTogetherUITestCase {
  private var card: XCUIElement { app.buttons["launchTogether"] }
  private var ids: [String] = []

  private func still(_ index: Int) -> XCUIElement { app.buttons[ids[index]] }

  func testChoosingTwoLinesThemUpTheControlsDriveThemHomeKeepsThemAndBackReturnsToThePageThenTheCard() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await openTogetherPage(scenario: "years", card: "launchTogether")
    ids = stills.prefix(6).map(\.identifier)
    try await chooseTwoAndStart()
    try await theControlsDriveTheClocks()
    goHomeAndBack()
    try await turnItOffAndOnAgain()
    try await backReturnsToThePageThenTheCard()
  }

  func testWithIncreaseContrastStartAndTheListAreSolidWithAnOutlineAndSupportingTextIsFull() async throws {
    app.launchArguments += ["-AATContrast", "YES"]
    try await openTogetherPage(scenario: "years", card: "launchTogether")
    let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pair-'")).firstMatch
    XCTAssertTrue(row.appears(within: 10), "no ready-made row")
    let bitmap = try Bitmap(XCUIScreen.main.screenshot().image)
    let scale = CGFloat(bitmap.width) / 1920

    for (name, frame) in [("Start", start.frame), ("the chosen row", row.frame)] {
      let fill = bitmap.brightest(in: CGRect(x: frame.minX + 5, y: frame.midY - 3, width: 5, height: 6), scale: scale)
      let rim = bitmap.brightest(in: CGRect(x: frame.minX, y: frame.midY - 3, width: 3, height: 6), scale: scale)
      XCTAssertLessThan(fill, 0.05, "\(name) has no solid dark fill")
      XCTAssertGreaterThan(rim, 0.75, "\(name) has no full outline")
    }
    let count = bitmap.brightest(in: element("launchCount").frame, scale: scale)
    XCTAssertGreaterThan(count, 0.8, "supporting text is not full cool white")
  }

  private func chooseTwoAndStart() async throws {
    let first = still(0), second = still(1), third = still(2)
    XCTAssertEqual(second.frame.width, 410, accuracy: 2, "a still is not 410 wide")
    XCTAssertEqual(third.frame.minX - second.frame.minX, 450, accuracy: 2, "the stills are not three across")
    XCTAssertEqual(third.frame.minY, second.frame.minY, accuracy: 2, "the stills are not in one row")
    XCTAssertEqual(start.frame.minX, 1450 + 24, accuracy: 12, "the list is not at 1450")
    XCTAssertTrue(start.isEnabled, "Start is off with the ready-made pair")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { first.label.hasSuffix("chosen, 1 of 4") }, upTo: 5), first.label)
    XCTAssertFalse(start.isEnabled, "Start is on with one chosen")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { second.hasFocus }, upTo: 5), "Right did not reach the second still")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { second.label.hasSuffix("chosen, 2 of 4") }, upTo: 5), second.label)

    for _ in 0 ..< 8 { XCUIRemote.shared.press(.down) }
    app.waitForFocus()
    XCTAssertTrue(stills.contains { $0.hasFocus }, "focus left the stills")
    focusStart()
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait(until: { self.stills.contains { $0.hasFocus } }, upTo: 5), "Left did not return to a still")
    focusStart()
    XCUIRemote.shared.press(.select)
    waitForTheClocks(pictures: 2)
    waitForTheClocksToMeet(pictures: 2)
  }

  private func theControlsDriveTheClocks() async throws {
    XCTAssertEqual(sharedClock.label, "Launch clock", "the shared clock has another name")
    XCTAssertFalse(sharedClockSays.isEmpty, "the clock has nothing to say")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("control-liftoff").exists }, "the buttons did not change")
    XCTAssertFalse(element("control-two").exists, "Two stayed while it is on")
    XCTAssertFalse(element("control-upToFour").exists, "Up to Four stayed while it is on")
    let labels = [
      "control-launchTogether": "Launch Together", "control-liftoff": "Liftoff", "control-nextMoment": "Next Moment",
      "control-remove": "Remove",
    ]
    for (id, label) in labels {
      XCTAssertTrue(wait { element(id).exists }, "\(id) is missing while it is on")
      XCTAssertEqual(element(id).label, label, "\(id) has another label")
    }
    XCTAssertTrue(element("control-launchTogether").isSelected, "the button does not read as selected while it is on")
    XCTAssertFalse(element("control-liftoff").isSelected, "Liftoff reads as selected")
    let order = ["control-launchTogether", "control-liftoff", "control-nextMoment", "control-remove"]
    let positions = order.map { element($0).frame.minX }
    XCTAssertEqual(positions, positions.sorted(), "the buttons are not in order from the left: \(positions)")
    XCTAssertFalse(sharedClock.exists, "the clock stayed over the open controls")

    liftoff()
    focus("control-nextMoment")
    let before = try XCTUnwrap(clocks.values.min())
    let read = Date()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { !controlsAreOpen }, "Next Moment left the controls open")
    XCTAssertTrue(
      wait(upTo: 30) { clocks.count == 2 && clocks.values.allSatisfy { $0 - before > Date().timeIntervalSince(read) + 3 } },
      "Next Moment did not jump ahead of \(before) by more than the \(Date().timeIntervalSince(read)) s that passed: \(clocks)"
    )

    liftoff()
    let after = largestSpread(over: 4, pictures: 2)
    XCTAssertGreaterThan(after.reads, 3, "the clocks were not read after Liftoff")
    XCTAssertLessThan(after.gap, 0.5, "the two clocks drifted apart after Liftoff")
  }

  private func liftoff() {
    press("control-liftoff")
    XCTAssertTrue(wait { !controlsAreOpen }, "Liftoff left the controls open")
    XCTAssertTrue(
      wait(upTo: 30) { clocks.count == 2 && clocks.values.allSatisfy { $0 < -20 && $0 > -31 } },
      "Liftoff did not go back to thirty seconds before: \(clocks)"
    )
  }

  private func turnItOffAndOnAgain() async throws {
    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait { !sharedClock.exists && clocks.isEmpty }, "it did not turn off: \(clocks)")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("control-two").exists && element("control-upToFour").exists }, "Two did not come back")
    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait(upTo: 30) { clocks.count == 2 && sharedClock.exists }, "it did not turn on again: \(clocks)")
  }

  private func backReturnsToThePageThenTheCard() async throws {
    XCUIRemote.shared.press(.menu)
    if !page.appears(within: 3) { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(page.appears(within: 10), "Back did not return to the page")
    XCTAssertTrue(wait(until: { self.start.hasFocus }, upTo: 10), "focus did not return to Start")
    XCTAssertTrue(still(0).label.hasSuffix("chosen, 1 of 4"), "the first choice was lost")
    XCTAssertTrue(still(1).label.hasSuffix("chosen, 2 of 4"), "the second choice was lost")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 10), "focus did not return to the card")
  }
}
