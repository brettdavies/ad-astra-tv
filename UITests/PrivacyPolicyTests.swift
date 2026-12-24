import XCTest

@MainActor
final class PrivacyPolicyTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var row: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var text: XCUIElement { screens.any("privacyPolicyText") }
  private var edge: String? { screens.any("privacyPolicyScroll").value as? String }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private static func words(_ text: String) -> [String] {
    text.split(whereSeparator: \.isWhitespace).map(String.init)
  }

  private static func sourceText() throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appending(path: "App/Settings/PrivacyPolicy.txt"), encoding: .utf8)
  }

  private func reachTheRow() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Down did not reach the second switch")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { shelf.hasFocus }, "Down did not reach the Top Shelf row")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Down did not reach the row")
  }

  private func openPolicy(arguments: [String] = ["-AATReset", "YES"]) async throws {
    try await screens.openSettings(arguments: arguments)
    reachTheRow()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(text.appears(within: 10), "the policy did not open")
  }

  private func scroll(_ button: XCUIRemote.Button, until target: String) -> Bool {
    for _ in 0 ..< 120 where edge != target {
      XCUIRemote.shared.press(button)
    }
    return screens.eventually(upTo: 3) { edge == target }
  }

  func testTheTextIsTheWholeFileScrollsToItsEndAndBackAndBackReturnsToTheRow() async throws {
    try await openPolicy()

    let shown = app.descendants(matching: .any).matching(identifier: "privacyPolicyParagraph").allElementsBoundByIndex
    XCTAssertEqual(
      Self.words(shown.map(\.label).joined(separator: " ")), try Self.words(Self.sourceText()),
      "the text is not the whole file"
    )
    XCTAssertEqual(edge, "start")
    XCTAssertTrue(scroll(.down, until: "end"), "Down presses did not reach the last line")
    XCTAssertTrue(scroll(.up, until: "start"), "Up presses did not return to the first line")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(screens.eventually(upTo: 5) { !text.exists }, "Back left the text on screen")
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Back did not return to the row")
  }

  func testAtTheLargestTextTheRowBringsTheStatementAndTheMakersLineOnScreen() async throws {
    try await screens.openSettings(arguments: ["-AATReset", "YES", "-AATTextSize", "largest"])
    reachTheRow()

    for name in ["settingsStatement", "settingsMaker", "privacyPolicyRow"] {
      let frame = screens.any(name).frame
      XCTAssertGreaterThanOrEqual(frame.minY, 0, "\(name) is above the screen")
      XCTAssertLessThanOrEqual(frame.maxY, 1080.5, "\(name) is below the screen")
    }

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(text.appears(within: 10))
    XCTAssertTrue(scroll(.down, until: "end"), "Down presses did not reach the last line at the largest text")
    XCTAssertTrue(scroll(.up, until: "start"))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus })
  }

  func testAGoLiveWhilePrivacyIsOpenLeavesTheTextAloneAndRightReachesWatchLive() async throws {
    try await openPolicy()
    for _ in 0 ..< 30 where edge != "middle" { XCUIRemote.shared.press(.down) }
    XCTAssertTrue(screens.eventually(upTo: 3) { edge == "middle" }, "Down presses did not scroll the text")
    let before = text.frame

    try await DevServer.control(["golive": "sample-2"])

    XCTAssertTrue(screens.any("liveNotice").appears(within: 30), "the notice did not show")
    XCTAssertEqual(edge, "middle", "the text moved when something went live")
    XCTAssertEqual(text.frame, before)
    let notice = screens.any("liveNotice").frame
    XCTAssertFalse(notice.intersects(text.frame), "the notice \(notice) covers the text \(text.frame)")
    for _ in 0 ..< 3 where !screens.watchLive.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = screens.eventually(upTo: 1.5) { screens.watchLive.hasFocus }
    }
    XCTAssertTrue(screens.watchLive.hasFocus, "Right did not reach Watch Live: \(app.debugDescription)")
  }
}
