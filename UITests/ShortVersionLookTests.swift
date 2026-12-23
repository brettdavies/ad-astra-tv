import XCTest

@MainActor
final class ShortVersionLookTests: ShortVersionCase {
  private func catchUpAndShoot(_ name: String, arguments: [String]) async throws {
    app.launchArguments += arguments
    try await openBroadcast()
    choose("Catch Up")
    XCTAssertTrue(partName.waitForExistence(timeout: 20), "no part name")
    settle(0.2)
    shoot(name)
  }

  func testPartNameWithTheHeadsUpLineAtTheDefaultSize() async throws {
    try await catchUpAndShoot("part-default", arguments: [])
  }

  func testPartNameAtTheLargestText() async throws {
    try await catchUpAndShoot("part-largest", arguments: ["-AATTextSize", "largest"])
  }

  func testPartNameWithIncreaseContrast() async throws {
    try await catchUpAndShoot("part-contrast", arguments: ["-AATContrast", "YES"])
  }

  func testPartNameWithReduceTransparency() async throws {
    try await catchUpAndShoot("part-solid", arguments: ["-AATSolid", "YES"])
  }

  func testPartNameWithReduceMotion() async throws {
    try await catchUpAndShoot("part-motion", arguments: ["-AATReduceMotion", "YES"])
  }

  func testTheFadeCoversThePicture() async throws {
    try await openRecording()
    choose("Short Version")
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "the first part did not start")
    XCUIRemote.shared.press(.right)
    for index in 0 ..< 8 { shoot("fade-\(index)") }
  }
}
