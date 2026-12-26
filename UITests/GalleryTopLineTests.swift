import XCTest

@MainActor
final class GalleryTopLineTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var nextLaunch: XCUIElement { app.buttons["nextLaunchButton"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var multiview: XCUIElement { app.buttons["galleryMultiview"] }
  private var settings: XCUIElement { app.buttons["settingsButton"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func line(first: XCUIElement) -> [CGRect] {
    [first, multiview, settings].map(\.frame)
  }

  private func settle() { _ = wait(until: { false }, upTo: 1) }

  private func assertSame(_ now: [CGRect], as before: [CGRect], _ message: String) {
    XCTAssertEqual(now.count, before.count, message)
    for (a, b) in zip(now, before) {
      XCTAssertEqual(a.minX, b.minX, accuracy: 1, message)
      XCTAssertEqual(a.minY, b.minY, accuracy: 1, message)
      XCTAssertEqual(a.width, b.width, accuracy: 1, message)
      XCTAssertEqual(a.height, b.height, accuracy: 1, message)
    }
  }

  func testABroadcastThatGoesLiveOrEndsLeavesWhatHasFocusAloneAndTheLineChangesOnlyOnceFocusLeaves() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    XCTAssertFalse(app.buttons["sample-6"].exists, "a posted video is in a new install's row")
    XCTAssertTrue(app.buttons["sample-7"].exists, "the broadcast after the posted video is missing")
    try await assertGoingLiveWhileMultiviewHasFocusLeavesTheLine()
    try await assertEndingWhileTheFirstButtonHasFocusLeavesTheLine()
    try await assertGoingLiveWhileAStillHasFocusKeepsFocusOnIt()
  }

  func testABroadcastThatGoesLiveWhileTheLineHasFocusIsOneRightOfMultiviewAndSelectOpensIt() async throws {
    let added = app.buttons["watchLiveAdded"]
    try await openTheGallery(app, scenario: "nothing-live")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Up did not reach the nearest button")
    let lineBefore = line(first: nextLaunch)

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(added.appears(within: 30), "nothing in the line says that something went live")
    XCTAssertEqual(added.label, "Watch Live, Sample Flight 2")
    XCTAssertTrue(nextLaunch.hasFocus, "focus moved when something went live")
    assertSame(line(first: nextLaunch), as: lineBefore, "a button moved when something went live")
    XCTAssertLessThan(added.frame.maxX, app.buttons["gallerySearch"].frame.minX, "the added button runs under Search")

    for target in [multiview, added] {
      settle()
      XCUIRemote.shared.press(.right)
      XCTAssertTrue(wait(until: { target.hasFocus }, upTo: 5), "Right did not reach \(target)")
    }
    settle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Select did not open the broadcast")
  }

  func testWatchLiveForABroadcastThatEndedNeverOpensAnotherOneAndLeadsToTheAddedButton() async throws {
    let added = app.buttons["watchLiveAdded"]
    try await openTheGallery(app, scenario: "nothing-live")
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "Watch Live did not appear")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.watchLive.hasFocus }, upTo: 5), "Up did not reach Watch Live")

    try await DevServer.control(["end": "sample-2"])
    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(added.appears(within: 30), "the new broadcast was not added")
    XCTAssertTrue(wait(until: { !self.app.buttons["sample-2"].exists }, upTo: 30), "the first is still live")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")

    settle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { added.exists && added.hasFocus }, upTo: 5), "focus did not move to the added button")
    XCTAssertFalse(app.otherElements["playerPosition"].exists, "it opened another broadcast")
  }

  private func assertGoingLiveWhileMultiviewHasFocusLeavesTheLine() async throws {
    let first = app.buttons["sample-1"]
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Up did not reach the nearest button")
    settle()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { self.multiview.hasFocus }, upTo: 5), "Right did not reach Multiview")
    let (lineBefore, firstBefore, label) = (line(first: nextLaunch), first.frame, nextLaunch.label)

    try await DevServer.control(["golive": "sample-2"])
    let live = app.buttons["sample-2"]
    XCTAssertTrue(wait(until: { live.exists && live.label.contains("live broadcast") }, upTo: 30), "the live still was not added")

    XCTAssertTrue(multiview.hasFocus, "focus moved when something went live")
    XCTAssertEqual(nextLaunch.label, label, "the countdown text changed while Multiview had focus")
    XCTAssertFalse(watchLive.exists, "Watch Live took the place while Multiview had focus")
    assertSame(line(first: nextLaunch), as: lineBefore, "the line moved when something went live")
    XCTAssertEqual(first.frame.minX, firstBefore.minX, accuracy: 1, "the row jumped")

    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Left did not reach the first button")
    XCTAssertFalse(watchLive.exists, "Watch Live took the place while the first button had focus")
    settle()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(watchLive.appears(within: 5), "the first button did not change once focus left")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")
    XCTAssertFalse(nextLaunch.exists, "Next Launch stayed")
    XCTAssertTrue(wait(until: { first.hasFocus }, upTo: 5), "Down did not return to the first still")
  }

  private func assertEndingWhileTheFirstButtonHasFocusLeavesTheLine() async throws {
    settle()
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.watchLive.hasFocus }, upTo: 5), "Up did not reach Watch Live")
    let (lineBefore, label) = (line(first: watchLive), watchLive.label)

    try await DevServer.control(["end": "sample-2"])
    XCTAssertTrue(wait(until: { !self.app.buttons["sample-2"].exists }, upTo: 30), "the ended broadcast stayed in the row")

    XCTAssertTrue(watchLive.hasFocus, "focus moved when the broadcast ended")
    XCTAssertEqual(watchLive.label, label, "Watch Live changed under focus")
    assertSame(line(first: watchLive), as: lineBefore, "the line moved when the broadcast ended")

    settle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { !self.watchLive.exists }, upTo: 5), "a press with nothing live left changed nothing")
    let line = [nextLaunch, app.buttons["galleryMultiview"]]
    XCTAssertTrue(wait(until: { line.contains { $0.exists && $0.hasFocus } }, upTo: 5), "focus left the line")
    settle()
    XCUIRemote.shared.press(.down)
  }

  private func assertGoingLiveWhileAStillHasFocusKeepsFocusOnIt() async throws {
    let still = app.buttons["sample-1"]
    XCTAssertTrue(wait(until: { still.hasFocus }, upTo: 5), "Down did not return to the first still")
    settle()
    let minX = still.frame.minX

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "the first button did not change when a broadcast went live")
    XCTAssertTrue(still.hasFocus, "focus left the still when a broadcast went live")
    XCTAssertEqual(still.frame.minX, minX, accuracy: 1, "the focused still moved when a broadcast went live")
  }
}
