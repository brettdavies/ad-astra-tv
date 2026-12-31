import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageBackTests: XCTestCase {
  private func opened(
    choosing chosen: [String], places: [String: Double] = [:]
  ) async throws -> (TogetherPageRig, MultiviewModel) {
    let rig = try TogetherPageRig(test: self)
    try rig.serveFiles()
    for (id, place) in places { rig.services.savedPlaces.save(place, for: id) }
    await rig.openPage()
    rig.choose(chosen)
    await rig.sync()
    return try await (rig, rig.start())
  }

  private func assertBackOnThePage(_ rig: TogetherPageRig, chosen: [String], file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(rig.model.screen.name, "launchTogether", file: file, line: line)
    XCTAssertNil(rig.model.multiview, file: file, line: line)
    XCTAssertEqual(rig.model.together?.choices.ids, chosen, "the choices were lost", file: file, line: line)
    XCTAssertTrue(rig.model.together?.hasStarted ?? false, file: file, line: line)
  }

  func testBackFromThePicturesReturnsToThePageWithItsChoices() async throws {
    let (rig, _) = try await opened(choosing: ["b", "c"])

    rig.model.exitPressedOnSplit()

    assertBackOnThePage(rig, chosen: ["b", "c"])
  }

  func testBackWithOnePictureLeftReturnsToThePage() async throws {
    let (rig, multiview) = try await opened(choosing: ["a", "b", "c"])
    multiview.perform(.remove)
    multiview.performLater(.remove)
    XCTAssertEqual(multiview.tiles.count, 1)

    rig.model.exitPressedOnSplit()

    assertBackOnThePage(rig, chosen: ["a", "b", "c"])
  }

  func testBackAfterEveryPictureEndedReturnsToThePage() async throws {
    let (rig, multiview) = try await opened(choosing: ["a", "b"])
    // An end is heeded only once the videos are lined up.
    rig.giveDates(to: ["a", "b"])
    await rig.walkUntilStarted(multiview)
    for id in ["a", "b"] { rig.fake(id).send(.ended) }

    let back = await waitUntil { rig.model.screen.name == "launchTogether" }

    XCTAssertTrue(back, "the pictures ended and the page did not come back; screen \(rig.model.screen.name)")
    XCTAssertTrue(multiview.isClosed)
    assertBackOnThePage(rig, chosen: ["a", "b"])
  }

  func testRemovingDownToOneTurnsTheModeOffAndBackStillReturnsToThePage() async throws {
    let (rig, multiview) = try await opened(choosing: ["a", "b"])
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertTrue(multiview.together.isOn)

    multiview.perform(.remove)
    XCTAssertFalse(multiview.together.isOn)
    rig.model.exitPressedOnSplit()

    assertBackOnThePage(rig, chosen: ["a", "b"])
  }

  func testTheSavedPlacesStayAsTheyWereAfterTheHeldPicturesAndAfterThePicturesPlayed() async throws {
    let (rig, multiview) = try await opened(choosing: ["a", "b"], places: ["a": 123])
    rig.model.exitPressedOnSplit()
    XCTAssertEqual(rig.services.savedPlaces.place(for: "a"), 123)
    XCTAssertNil(rig.services.savedPlaces.place(for: "b"))

    let again = try await rig.start()
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertTrue(again.together.isOn)
    await rig.walk(12)
    rig.model.exitPressedOnSplit()

    XCTAssertEqual(rig.services.savedPlaces.place(for: "a"), 123)
    XCTAssertNil(rig.services.savedPlaces.place(for: "b"))
    XCTAssertTrue(multiview.isClosed)
  }
}
