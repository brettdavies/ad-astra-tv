import XCTest

@MainActor
final class GalleryTopLineTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var nextLaunch: XCUIElement { app.buttons["nextLaunchButton"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var multiview: XCUIElement { app.buttons["galleryMultiview"] }
  private var settings: XCUIElement { app.buttons["settingsButton"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func openGallery(scenario: String = "nothing-live", first: String = "sample-1", extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons[first].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(wait(until: { self.app.buttons[first].hasFocus }, upTo: 5), "the first still did not get focus")
  }

  private func settle() { _ = wait(until: { false }, upTo: 1) }

  private func line(_ ids: [XCUIElement]) -> [CGRect] { ids.map(\.frame) }

  private func assertSame(_ now: [CGRect], as before: [CGRect], _ message: String) {
    XCTAssertEqual(now.count, before.count, message)
    for (a, b) in zip(now, before) {
      XCTAssertEqual(a.minX, b.minX, accuracy: 1, message)
      XCTAssertEqual(a.minY, b.minY, accuracy: 1, message)
      XCTAssertEqual(a.width, b.width, accuracy: 1, message)
      XCTAssertEqual(a.height, b.height, accuracy: 1, message)
    }
  }

  private func assertOneLine(height: CGFloat) {
    let parts = [nextLaunch, multiview, settings]
    let frames = line(parts)
    for (part, frame) in zip(parts, frames) {
      XCTAssertEqual(frame.minY, 60, accuracy: 2, "\(part.identifier) is not 60 from the top")
      XCTAssertEqual(frame.height, height, accuracy: 2, "\(part.identifier) is not \(height) high")
    }
    XCTAssertEqual(frames[0].minX, 80, accuracy: 2, "the first button is not at the left margin")
    XCTAssertLessThanOrEqual(frames[0].width, 620.5, "the first button is wider than its limit")
    XCTAssertEqual(frames[1].minX, frames[0].maxX + 28, accuracy: 2, "Multiview is not 28 beside the first button")
    XCTAssertEqual(frames[2].maxX, 1840, accuracy: 2, "the gear does not end at the right margin")
  }

  func testTheTopLineIsOneLineAtTheMarginsAtNormalText() async throws {
    try await openGallery()
    assertOneLine(height: 66)
  }

  func testTheTopLineIsOneLineAtTheMarginsAtTheLargestText() async throws {
    try await openGallery(extra: ["-AATTextSize", "largest"])
    assertOneLine(height: 113)
  }

  func testWithNothingToCountDownToMultiviewComesFirst() async throws {
    try await openGallery(scenario: "extras", first: "sample-3")
    XCTAssertFalse(nextLaunch.exists, "a next launch shows")
    XCTAssertFalse(watchLive.exists, "a live button shows")
    XCTAssertEqual(multiview.frame.minX, 80, accuracy: 2, "Multiview is not first")
    XCTAssertEqual(settings.frame.maxX, 1840, accuracy: 2, "the gear does not end at the right margin")
  }

  func testUpFromThePictureReachesTheNearestButtonAndDownReturnsToIt() async throws {
    try await openGallery()
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Up did not reach the nearest button")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "Down did not return to the picture")
  }

  func testABroadcastThatGoesLiveWhileNextLaunchHasFocusLeavesTheLineAloneUntilFocusLeaves() async throws {
    try await openGallery()
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Up did not reach Next Launch")
    let before = line([nextLaunch, multiview, settings])
    let label = nextLaunch.label

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(app.buttons["sample-2"].appears(within: 30), "the live still was not added")
    settle()

    XCTAssertTrue(nextLaunch.hasFocus, "focus moved when something went live")
    XCTAssertEqual(nextLaunch.label, label, "the countdown text changed under focus")
    XCTAssertFalse(watchLive.exists, "Watch Live took the place under focus")
    assertSame(line([nextLaunch, multiview, settings]), as: before, "the line moved")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(watchLive.appears(within: 5), "the first button did not change once focus left")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")
    XCTAssertFalse(nextLaunch.exists, "Next Launch stayed")
  }

  private func openGalleryWithOneLive() async throws -> String {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the live video did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the Gallery")
    XCTAssertTrue(watchLive.appears(within: 10), "the live button did not show")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.watchLive.hasFocus }, upTo: 5), "Up did not reach Watch Live")
    let live = app.buttons.matching(NSPredicate(format: "label CONTAINS 'live broadcast'")).firstMatch
    XCTAssertTrue(live.exists, "no still reads as live")
    return live.identifier
  }

  private func endBroadcast(_ name: String) async throws {
    try await DevServer.control(["end": name])
    XCTAssertTrue(wait(until: { !self.app.buttons[name].exists }, upTo: 30), "the ended broadcast stayed in the row")
    settle()
  }

  func testABroadcastThatEndsWhileMultiviewHasFocusLeavesTheLineAloneUntilFocusLeaves() async throws {
    let name = try await openGalleryWithOneLive()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { self.multiview.hasFocus }, upTo: 5), "Right did not reach Multiview")
    let before = line([watchLive, multiview, settings])

    try await endBroadcast(name)

    XCTAssertTrue(multiview.hasFocus, "focus moved when the broadcast ended")
    XCTAssertTrue(watchLive.exists, "Watch Live left under focus")
    assertSame(line([watchLive, multiview, settings]), as: before, "the line moved")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { !self.watchLive.exists }, upTo: 5), "the first button did not change once focus left")
  }

  func testWatchLivePressedAfterItsBroadcastEndedOpensNothing() async throws {
    let name = try await openGalleryWithOneLive()

    try await endBroadcast(name)
    XCTAssertTrue(watchLive.hasFocus, "focus moved when the broadcast ended")
    XCUIRemote.shared.press(.select)
    settle()

    XCTAssertTrue(gallery.exists, "the press left the Gallery")
    XCTAssertFalse(app.otherElements["playerPosition"].exists, "a video opened")
    XCTAssertFalse(app.otherElements["multiviewState"].exists, "Multiview opened")
    XCTAssertTrue(watchLive.hasFocus, "focus moved with the press")
  }
}
