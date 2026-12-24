import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageStartTests: XCTestCase {
  private func makeRig(
    _ ids: [String] = ["a", "b", "c", "d"], missing: Set<String> = [], live: Bool = false
  ) throws -> TogetherPageRig {
    let rig = try TogetherPageRig(ids: ids, live: live, test: self)
    try rig.serveFiles(missing: missing)
    return rig
  }

  private func opened(_ rig: TogetherPageRig, choosing chosen: [String]) async throws -> MultiviewModel {
    await rig.openPage()
    rig.choose(chosen)
    await rig.sync()
    return try await rig.start()
  }

  private func assertLinedUp(_ rig: TogetherPageRig, _ ids: [String], file: StaticString = #filePath, line: UInt = #line) {
    for id in ids {
      let start = rig.fake(id).starts.last
      XCTAssertEqual(
        start?.seconds ?? -1, TogetherPageRig.leadIn - 30, accuracy: 0.5, "\(id) did not start 30 seconds before liftoff",
        file: file, line: line
      )
    }
  }

  func testStartWithTheReadyMadePairHoldsBothPicturesThenLinesThemUp() async throws {
    let rig = try makeRig()
    let multiview = try await opened(rig, choosing: [])
    XCTAssertEqual(multiview.tiles.map(\.id), ["a", "b"])
    XCTAssertEqual(multiview.soundID, "a")
    for id in ["a", "b"] {
      XCTAssertFalse(rig.fake(id).wantsToPlay, "\(id) played before it was lined up")
      XCTAssertTrue(rig.fake(id).starts.isEmpty)
      XCTAssertTrue(multiview.tile(id)?.isCovered ?? false, "\(id) shows its picture before it is lined up")
    }

    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    assertLinedUp(rig, ["a", "b"])
    XCTAssertEqual(multiview.tiles.map(\.id), ["a", "b"])
  }

  func testTwoChosenStartInTheOrderChosenWithTheSoundOnTheFirst() async throws {
    let rig = try makeRig()
    let multiview = try await opened(rig, choosing: ["c", "a"])
    rig.giveDates(to: ["c", "a"])
    await rig.walk(1)

    XCTAssertEqual(multiview.tiles.map(\.id), ["c", "a"])
    XCTAssertEqual(multiview.soundID, "c")
    XCTAssertFalse(rig.fake("c").isMuted)
    XCTAssertTrue(rig.fake("a").isMuted)
    XCTAssertTrue(multiview.together.isOn)
    assertLinedUp(rig, ["c", "a"])
  }

  func testFourChosenStartTogetherAndNoLivePictureJoins() async throws {
    let rig = try makeRig(live: true)
    let multiview = try await opened(rig, choosing: ["b", "a", "d", "c"])
    rig.giveDates(to: ["b", "a", "d", "c"])
    await rig.walk(1)

    XCTAssertEqual(multiview.tiles.map(\.id), ["b", "a", "d", "c"])
    XCTAssertEqual(multiview.soundID, "b")
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertNil(multiview.moreLine, "a live video was offered to the pictures")
    assertLinedUp(rig, ["b", "a", "d", "c"])
  }

  func testNothingPlaysWhileAFileIsStillMissingAndPlayPauseDoesNothing() async throws {
    let rig = try makeRig(missing: ["b"])
    let multiview = try await opened(rig, choosing: [])
    rig.giveDates(to: ["a", "b"])
    await rig.walk(5)

    multiview.togglePlayPause()
    await rig.walk(0.5)

    XCTAssertFalse(multiview.together.isOn)
    for id in ["a", "b"] { XCTAssertFalse(rig.fake(id).wantsToPlay, "\(id) played") }
  }

  func testOneFileMissingOfThreeStartsTheOthersAfterTenSecondsAndTheMissingOneCannotPlay() async throws {
    let rig = try makeRig(missing: ["c"])
    let multiview = try await opened(rig, choosing: ["a", "b", "c"])
    rig.giveDates(to: ["a", "b", "c"])

    await rig.walk(9.5)
    XCTAssertFalse(multiview.together.isOn, "it came on before ten seconds")
    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    assertLinedUp(rig, ["a", "b"])
    XCTAssertTrue(rig.fake("c").starts.isEmpty)
    XCTAssertEqual(multiview.tile("c")?.phase, .cannotPlay)
    XCTAssertEqual(multiview.tile("c")?.soundPicture(canPlayFromStart: false), .cannotPlay)
    XCTAssertTrue(ControlRules.buttons(for: .cannotPlay, at: 2, of: 3).contains(.tryAgain))
    XCTAssertEqual(multiview.soundID, "a")
  }

  func testOneFileMissingOfTwoPlaysBothAsOrdinaryMultiviewAfterThirtySeconds() async throws {
    let rig = try makeRig(missing: ["b"])
    let multiview = try await opened(rig, choosing: [])
    rig.giveDates(to: ["a", "b"])

    await rig.walk(29)
    XCTAssertFalse(rig.fake("a").wantsToPlay, "a picture played before thirty seconds")
    await rig.walk(2)

    XCTAssertFalse(multiview.together.isOn)
    XCTAssertFalse(multiview.holdsStart)
    for id in ["a", "b"] { XCTAssertTrue(rig.fake(id).wantsToPlay, "\(id) stayed still for good") }
    rig.fake("a").send(.firstFrame)
    await settle()
    XCTAssertFalse(multiview.tile("a")?.isCovered ?? true, "the still stayed over a picture that plays")
  }

  func testAFileThatComesAtNineSecondsStartsAllThree() async throws {
    let rig = try makeRig(missing: ["c"])
    await rig.openPage()
    rig.choose(["a", "b", "c"])
    await rig.sync()
    await rig.fixture.advance(by: 1)
    let multiview = try await rig.start()
    rig.giveDates(to: ["a", "b", "c"])

    await rig.walk(5)
    try rig.serveFiles()
    await rig.walk(3.5)
    XCTAssertFalse(multiview.together.isOn)
    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    assertLinedUp(rig, ["a", "b", "c"])
    XCTAssertNotEqual(multiview.tile("c")?.phase, .cannotPlay)
  }

  func testAPictureThatPlaysLiftsItsStill() async throws {
    let rig = try makeRig()
    let multiview = try await opened(rig, choosing: [])
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertTrue(multiview.tile("a")?.isCovered ?? false)

    rig.fake("a").send(.state(.playing))
    await settle()

    XCTAssertFalse(multiview.tile("a")?.isCovered ?? true)
  }

  func testAPictureGoingFullScreenWhileHeldPlaysTheOthers() async throws {
    let rig = try makeRig()
    let multiview = try await opened(rig, choosing: [])
    rig.model.openTile("a")

    await rig.walk(0.5)

    XCTAssertFalse(multiview.holdsStart)
    XCTAssertTrue(rig.fake("b").wantsToPlay)
  }
}
