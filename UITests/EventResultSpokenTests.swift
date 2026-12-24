import XCTest

@MainActor
private func turnSpaceflightTermsOn(_ app: XCUIApplication, scenario: String) async throws {
  let screens = LaunchScreens(app: app)
  let terms = screens.any("spaceflightTerms")
  try await screens.openSettings(scenario: scenario)
  XCUIRemote.shared.press(.down)
  XCTAssertTrue(Poll.until(upTo: 5) { terms.hasFocus }, "Down did not reach Spaceflight Terms")
  XCUIRemote.shared.press(.select)
  XCTAssertEqual(terms.value as? String, "on")
  app.terminate()
  app.launchArguments = []
}

@MainActor
final class EventResultSpokenTests: ShortVersionCase {
  func testAPartNameIsSpokenInFullWithSpaceflightTermsOn() async throws {
    try await turnSpaceflightTermsOn(app, scenario: "outcomes")
    try await LaunchScreens(app: app).openGallery(scenario: "outcomes", arguments: [])
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-3")))
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    waitForTheBarToHide()
    choose("Short Version")
    XCTAssertTrue(partName.appears(within: 10), "no first part name")
    var names = [partName.label]
    waitForTheBarToHide()
    for number in 2 ... 3 {
      app.waitForFocus()
      XCUIRemote.shared.press(.right)
      let previous = names[names.count - 1]
      XCTAssertTrue(wait(until: { partName.exists && partName.label != previous }, upTo: 25), "no part \(number): \(names)")
      names.append(partName.label)
      settle(0.8)
    }
    XCTAssertEqual(names, ["Liftoff", "Stage Separation", "drone ship Landing"])
  }

  func testTheHeadsUpIsSpokenAsAMinusCountWithSpaceflightTermsOn() async throws {
    try await turnSpaceflightTermsOn(app, scenario: "nothing-live")
    try await DevServer.control(["scenario": "slip"])
    try await DevServer.control(["golive": "sample-2"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    waitForTheBarToHide()
    dismissTheOffer()
    showTheBar()
    let headsUp = app.descendants(matching: .any)["headsUp"]
    XCTAssertTrue(headsUp.appears(within: 15), "no Heads Up")
    XCTAssertTrue(headsUp.label.hasPrefix("T minus "), headsUp.label)
  }
}

@MainActor
final class EventResultSpokenMultiviewTests: MultiviewUITestCase {
  func testTheShelfHeadsUpIsSpokenAsAMinusCountWithSpaceflightTermsOn() async throws {
    try await turnSpaceflightTermsOn(app, scenario: "nothing-live")
    try await openSplit(scenario: "two-live", waitsForTheFirstControlsToClose: false)
    XCTAssertTrue(wait(upTo: 3) { controlsAreOpen }, "the controls did not open")
    let title = element("controlsTitle")
    XCTAssertTrue(wait(upTo: 4) { title.exists && title.label.contains("T minus ") }, title.exists ? title.label : "no title")
  }
}
