@testable import AdAstraCore
import XCTest

final class MultiviewSessionChangesTests: XCTestCase {
  private typealias Fixture = MultiviewFixture

  private func ids(_ session: MultiviewSession) -> [String] { session.videos.map(\.id) }

  private func session(_ live: Int) -> MultiviewSession {
    MultiviewSession(live: Fixture.live(live))
  }

  func testAddingFillsTheNextSpaceAndLeavesTheSoundWhereItWas() {
    var session = session(2)
    XCTAssertEqual(session.add(Fixture.video("v9", minutesAgo: 9)), .filled)
    XCTAssertEqual(ids(session), ["v1", "v2", "v9"])
    XCTAssertEqual(session.soundID, "v1")
  }

  func testAddingWithFourShowingReplacesThePictureWithTheSoundAtItsPlaceAndTakesTheSound() {
    var session = session(4)
    session.hear("v3")
    XCTAssertEqual(session.add(Fixture.video("v9", minutesAgo: 9)), .replaced("v3"))
    XCTAssertEqual(ids(session), ["v1", "v2", "v9", "v4"])
    XCTAssertEqual(session.soundID, "v9")
  }

  func testTheOneReplacedLeavesTheSoundHistory() {
    var session = session(4)
    session.hear("v3")
    session.add(Fixture.video("v9", minutesAgo: 9))
    session.finish("v9")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testAnEndedPictureIsReplacedInPlaceEvenWithRoomToSpare() {
    var session = session(3)
    session.finish("v1")
    session.hear("v1")
    XCTAssertTrue(session.soundIsOver)
    XCTAssertEqual(session.add(Fixture.video("v9", minutesAgo: 9)), .replaced("v1"))
    XCTAssertEqual(ids(session), ["v9", "v2", "v3"])
    XCTAssertEqual(session.soundID, "v9")
    XCTAssertFalse(session.finished.contains("v1"))
    XCTAssertFalse(session.soundIsOver)
  }

  func testAddingWhatIsAlreadyShownChangesNothing() {
    var session = session(2)
    let before = session
    XCTAssertEqual(session.add(Fixture.video("v2", minutesAgo: 2)), .none)
    XCTAssertEqual(session, before)
  }

  func testRemovingThePictureWithTheSoundGivesItToTheLastOneHeard() {
    var session = session(3)
    session.hear("v2")
    session.hear("v3")
    session.remove("v3")
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.soundID, "v2")
  }

  func testRemovingAnotherPictureKeepsTheSound() {
    var session = session(3)
    session.hear("v2")
    session.remove("v3")
    XCTAssertEqual(session.soundID, "v2")
    XCTAssertEqual(ids(session), ["v1", "v2"])
  }

  func testRemovingTheOnlyOneHeardGivesTheSoundToTheFirstPictureStillGoing() {
    var session = session(3)
    session.finish("v1")
    session.hear("v3")
    session.remove("v3")
    XCTAssertEqual(session.soundID, "v2")
  }

  func testRemovingAnUnknownPictureChangesNothing() {
    var session = session(2)
    let before = session
    session.remove("nope")
    XCTAssertEqual(session, before)
  }

  func testRemovingAnEndedPictureForgetsItEnded() {
    var session = session(3)
    session.finish("v2")
    session.remove("v2")
    XCTAssertFalse(session.finished.contains("v2"))
  }

  func testMakeLargeSwapsThePictureWithTheLargeOneAndLeavesTheThirdInPlace() {
    var session = session(3)
    session.hear("v3")
    session.makeLarge("v3")
    XCTAssertEqual(ids(session), ["v3", "v2", "v1"])
    XCTAssertEqual(session.soundID, "v3")
    session.makeLarge("v2")
    XCTAssertEqual(ids(session), ["v2", "v3", "v1"])
    session.makeLarge("nope")
    XCTAssertEqual(ids(session), ["v2", "v3", "v1"])
  }

  func testReopeningAnEndedPictureLetsItPlayAgainWithoutMovingTheSound() {
    var session = session(2)
    session.finish("v2")
    session.hear("v2")
    session.reopen("v2")
    XCTAssertFalse(session.finished.contains("v2"))
    XCTAssertEqual(session.soundID, "v2")
    XCTAssertFalse(session.allFinished)
  }

  func testReplacingAVideoKeepsItsPlaceAndSoundAndClearsItsEnd() {
    var session = session(2)
    session.finish("v1")
    session.hear("v1")
    let recording = Fixture.video("v1", minutesAgo: 1, live: false)
    session.replace("v1", with: recording)
    XCTAssertEqual(session.videos.first, recording)
    XCTAssertEqual(session.soundID, "v1")
    XCTAssertFalse(session.finished.contains("v1"))
  }

  func testReplacingAnUnknownVideoChangesNothing() {
    var session = session(2)
    let before = session
    session.replace("nope", with: Fixture.video("nope"))
    XCTAssertEqual(session, before)
  }

  func testNewLiveBroadcastsJoinTheCountOfMoreLiveAndEndedOnesLeaveIt() {
    var session = session(4)
    XCTAssertEqual(session.hiddenLive, [])
    session.update(live: Fixture.live(4) + [Fixture.video("v9", minutesAgo: 0)])
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v9"])
    session.update(live: Fixture.live(4))
    XCTAssertEqual(session.hiddenLive, [])
  }
}
