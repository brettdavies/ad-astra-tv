import XCTest

@MainActor
final class FocusedVideoLineTests: XCTestCase {
  private let app = XCUIApplication()
  private var line: XCUIElement { item("focusedVideoLine") }
  private var lengths: [String: Int] = [:]

  private func item(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func open(at size: String) async throws {
    app.launchArguments = []
    try await openTheGallery(app, scenario: "years", extra: ["-AATReset", "YES", "-AATTextSize", size])
    let manifest = try await DevServer.manifest()
    let videos = try XCTUnwrap(manifest["videos"] as? [[String: Any]])
    lengths = Dictionary(uniqueKeysWithValues: videos.compactMap { video in
      (video["id"] as? String).flatMap { id in (video["durationSeconds"] as? Int).map { (id, $0) } }
    })
  }

  private static func spoken(_ seconds: Int) -> String {
    func count(_ number: Int, _ unit: String) -> String? { number == 0 ? nil : "\(number) \(unit)\(number == 1 ? "" : "s")" }
    let minutes = (seconds + 30) / 60
    return [count(minutes / 60, "hour"), count(minutes % 60, "minute")].compactMap(\.self).joined(separator: " ")
  }

  /// The strip behind the line reaches up to 20 points below it.
  private func assertTheLineIsAboutTheStillInFocusAndClearOfIt(at place: String) {
    var id = ""
    let matches = eventually {
      id = self.focusedButtonID(in: self.app)
      guard let seconds = self.lengths[id], self.line.exists else { return false }
      return self.line.label.hasPrefix("\(Self.spoken(seconds)), ")
    }
    XCTAssertTrue(matches, "\(place): the line reads '\(line.exists ? line.label : "")' with focus on '\(id)'")
    let still = app.buttons[id]
    let isClear = eventually { self.line.frame.minY >= 40 && self.line.frame.maxY + 20 <= still.frame.minY && still.frame.maxY <= 1080 }
    XCTAssertTrue(isClear, "\(place): the line at \(line.frame) is off the screen or on the still in focus at \(still.frame)")
  }

  private func walkDownAndBackUp(rows: Int, at place: String) {
    for _ in 0 ..< rows { XCUIRemote.shared.press(.down) }
    _ = eventually(1) { false }
    XCTAssertFalse(app.buttons["sample-1"].exists && app.buttons["sample-1"].frame.maxY > 0, "\(place): the page did not scroll")
    assertTheLineIsAboutTheStillInFocusAndClearOfIt(at: "\(place), far down")
    // A press that comes while the page still scrolls can be lost, so the way up can be shorter than the way down.
    for row in 1 ... rows where focusedButtonID(in: app) != "sample-1" {
      XCUIRemote.shared.press(.up)
      _ = eventually(1) { false }
      assertTheLineIsAboutTheStillInFocusAndClearOfIt(at: "\(place), \(row) up")
    }
    XCTAssertEqual(focusedButtonID(in: app), "sample-1", "\(place): Up did not lead back to the first still")
  }

  func testTheLineFollowsFocusStaysInViewFarDownAndMovesNothingWhenItEmpties() async throws {
    for size in ["normal", "largest"] {
      try await open(at: size)
      XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
      XCUIRemote.shared.press(.select)
      let first = app.buttons["sample-1"]
      XCTAssertTrue(eventually(15) { first.hasFocus }, "the page did not open on its first still")
      assertTheLineIsAboutTheStillInFocusAndClearOfIt(at: "\(size), first row")
      let top = first.frame.minY
      let count = size == "largest" ? item("allVideosTitle").value as? String : item("launchCount").label

      XCUIRemote.shared.press(.up)
      XCTAssertTrue(eventually { !self.line.exists }, "\(size): the line stayed with focus on a menu")
      XCTAssertEqual(first.frame.minY, top, accuracy: 16, "\(size): the first still moved")
      XCTAssertEqual(count, item("launchCount").label, "\(size): the count was not there to read beside the line")

      XCUIRemote.shared.press(.down)
      XCTAssertTrue(eventually { first.hasFocus }, "\(size): Down did not return to the first still")
      walkDownAndBackUp(rows: 8, at: size)
    }
  }

  private func searchForAll() {
    XCTAssertTrue(LaunchScreens(app: app).moveFocusAcrossTheTopBand(to: app.buttons["gallerySearch"]), "focus did not reach Search")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(10) { self.app.keyboards.firstMatch.hasFocus }, "the keyboard has no focus")
    app.typeText("sample")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 5), "nothing was found")
    XCUIRemote.shared.press(.down)
    _ = eventually(1) { false }
  }

  func testInSearchTheLineStaysClearOfTheStillInFocusDownTheListAndBackUp() async throws {
    for size in ["normal", "largest"] {
      try await open(at: size)
      searchForAll()
      assertTheLineIsAboutTheStillInFocusAndClearOfIt(at: "Search, \(size), first row")
      walkDownAndBackUp(rows: 8, at: "Search, \(size)")
    }
  }

  func testInSearchAStillThatALivestreamMovesToTheNextRowStaysWhollyInView() async throws {
    try await open(at: "normal")
    searchForAll()
    for button in [XCUIRemote.Button.down, .down, .right, .right, .right] {
      XCUIRemote.shared.press(button)
      _ = eventually(1) { false }
    }
    let still = app.buttons[focusedButtonID(in: app)]
    let column = still.frame.minX
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(eventually(30) { still.frame.minX != column }, "the still did not move")
    _ = eventually(2) { false }
    assertTheLineIsAboutTheStillInFocusAndClearOfIt(at: "after the livestream")
  }
}
