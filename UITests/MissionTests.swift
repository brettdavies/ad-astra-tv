import notify
import XCTest

@MainActor
final class MissionTests: XCTestCase {
  func testSelectOnAStillOpensThePageWatchPlaysAndEachBackReturnsToWhatWasPressed() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let page = app.descendants(matching: .any)["mission"]
    let watch = app.buttons["mission-first"]
    let position = app.otherElements["playerPosition"]
    try await openTheGallery(app, scenario: "past-launch", extra: ["-AATReset", "YES"])
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually { app.buttons["sample-3"].hasFocus }, "Right did not move focus")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.appears(within: 5), "Select did not open the page")
    XCTAssertTrue(eventually { watch.hasFocus }, "Watch has no focus")
    XCTAssertEqual(watch.label, "Watch")
    XCTAssertFalse(position.exists, "the page started the video")
    let shortVersion = app.buttons["mission-shortVersion"]
    XCTAssertTrue(shortVersion.appears(within: 10), "the page has no Short Version")
    XCTAssertTrue(shortVersion.label.hasSuffix("minutes"), "VoiceOver says \(shortVersion.label)")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "Watch did not play the video")
    pressBackUntil(page, in: app)
    XCTAssertTrue(eventually { watch.hasFocus }, "focus did not return to Watch")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { app.buttons["sample-3"].hasFocus }, "Back did not return to the still")
  }

  func testAButtonThatIsGoneLeavesFocusOnWatchWhileSomethingElseIsLive() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let page = app.descendants(matching: .any)["mission"], position = app.otherElements["playerPosition"]
    let watch = app.buttons["mission-first"], fromStart = app.buttons["mission-fromStart"]
    let watchLive = app.buttons["watchLive"]
    try await openTheGallery(app, scenario: "nothing-live", extra: ["-AATReset", "YES"])
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually { app.buttons["sample-3"].hasFocus }, "Right did not move focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually { watch.hasFocus }, "Watch has no focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "Watch did not play the video")
    let seconds = { Double(position.value as? String ?? "") ?? 0 }
    XCTAssertTrue(eventually(15) { seconds() > 1 }, "the video did not start")
    for _ in 0 ..< 12 where seconds() < 65 {
      let before = seconds()
      XCUIRemote.shared.press(.right)
      _ = eventually(3) { seconds() > before + 5 }
    }
    // A place is kept only after ten seconds of watching.
    XCTAssertTrue(eventually(25) { seconds() > 78 }, "Right did not skip ahead")
    pressBackUntil(page, in: app)
    XCTAssertTrue(fromStart.appears(within: 5), "no place was saved")

    try await DevServer.control(["scenario": "one-live"])
    XCTAssertTrue(watchLive.appears(within: 30), "the notice did not come")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually { fromStart.hasFocus }, "Right did not reach Watch from Start")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(eventually { watchLive.hasFocus }, "Up did not reach Watch Live")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually { fromStart.hasFocus }, "Down did not return to the button that had focus")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "Watch from Start did not play the video")
    XCTAssertTrue(eventually(25) { (11 ..< 60).contains(seconds()) }, "the video did not start over")
    pressBackUntil(page, in: app)
    XCTAssertTrue(eventually { !fromStart.exists }, "the place stayed")
    XCTAssertTrue(eventually { watch.hasFocus }, "focus is on \(focusedButtonID(in: app)), not on Watch")
  }

  func testBackFromWatchLiveReturnsToTheButtonAndALostConnectionThereLeavesFocusOnTheFirstButton() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let page = app.descendants(matching: .any)["mission"]
    let shortVersion = app.buttons["mission-shortVersion"], watchLive = app.buttons["watchLive"]
    try await openTheGallery(app, scenario: "past-launch", extra: ["-AATReset", "YES", "-AATLosesConnection", "YES"])
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(shortVersion.appears(within: 10), "the page has no Short Version")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually { shortVersion.hasFocus }, "Right did not reach Short Version")
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "the notice did not come")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(eventually { watchLive.hasFocus }, "Up did not reach Watch Live")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.vanishes(within: 15), "the livestream did not open")
    pressBackUntil(page, in: app)
    XCTAssertTrue(
      eventually { shortVersion.hasFocus }, "Back left focus on \(focusedButtonID(in: app)), not on Short Version"
    )
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(eventually { watchLive.hasFocus }, "Up did not reach Watch Live again")
    notify_post("AATLoseConnection")
    XCTAssertTrue(watchLive.vanishes(within: 5), "Watch Live stayed without a connection")
    XCTAssertTrue(
      eventually { app.buttons["mission-first"].hasFocus }, "focus is on \(focusedButtonID(in: app)), not on the first button"
    )
  }

  func testBackTwiceWhileTheMultiviewMenuClosesStaysInTheAppAndAModesPageLeadsBack() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let page = app.descendants(matching: .any)["mission"], gallery = app.descendants(matching: .any)["gallery"]
    let multiview = app.buttons["mission-multiview"]
    let choice = { app.cells.containing(NSPredicate(format: "label == %@", $0)).firstMatch }
    let addVideo = choice("Add Video"), launchTogether = choice("Launch Together")
    try await openTheGallery(app, scenario: "past-launch", extra: ["-AATReset", "YES"])
    func openTheMenu() {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(app.buttons["mission-shortVersion"].appears(within: 10), "the page has no Short Version")
      for _ in 0 ..< 3 where !multiview.hasFocusInside {
        XCUIRemote.shared.press(.right)
        _ = eventually(1) { multiview.hasFocusInside }
      }
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(addVideo.appears(within: 5), "the menu did not open")
    }

    openTheMenu()
    XCUIRemote.shared.press(.menu)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(5) { !addVideo.exists && (page.exists || gallery.exists) })
    XCTAssertEqual(app.state, .runningForeground)
    if page.exists { pressBackUntil(gallery, in: app) }
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "Back no longer reaches the app")
    XCTAssertTrue(eventually { app.buttons["sample-1"].hasFocus }, "Back did not return to the still")

    openTheMenu()
    XCUIRemote.shared.press(.select)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(5) { !addVideo.exists }, "the menu stayed open")
    pressBackUntil(page, in: app)
    XCTAssertTrue(multiview.appears(within: 5), "Back at once after Add Video no longer reaches the app")
    XCTAssertTrue(eventually { multiview.hasFocusInside }, "focus did not return to Multiview")
    pressBackUntil(gallery, in: app)
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "Back no longer reaches the app")
    XCTAssertTrue(eventually { app.buttons["sample-1"].hasFocus }, "Back did not return to the still")

    openTheMenu()
    XCTAssertTrue(launchTogether.exists, "the menu has no Launch Together")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually { launchTogether.hasFocus }, "Down did not reach Launch Together")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.buttons["chosen-sample-1"].appears(within: 10), "Launch Together did not open its page")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(page.appears(within: 5), "Back did not return to the page")
    XCTAssertTrue(eventually { multiview.hasFocusInside }, "focus did not return to Multiview")
  }

  func testDownAtTheLargestTextKeepsFocusWhenEveryFactIsOnTheScreen() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let watch = app.buttons["mission-first"]
    try await openTheGallery(app, scenario: "years", extra: ["-AATReset", "YES", "-AATTextSize", "largest"])
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(10) { watch.hasFocus }, "Watch has no focus")
    let facts = app.descendants(matching: .any)["missionFacts"]
    XCTAssertTrue(facts.appears(within: 10), "the page has no facts")
    XCTAssertLessThanOrEqual(facts.frame.maxY, app.windows.firstMatch.frame.maxY - 60, "the facts do not fit")
    XCUIRemote.shared.press(.down)
    _ = eventually(2) { false }
    XCTAssertTrue(watch.hasFocus, "Down took focus from the buttons")
  }
}
