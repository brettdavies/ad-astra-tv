@testable import AdAstraCore
import XCTest

final class MultiviewSessionTests: XCTestCase {
  private typealias Fixture = MultiviewFixture

  private func ids(_ session: MultiviewSession) -> [String] { session.videos.map(\.id) }

  func testFiveLiveShowTheNewestFourWithTheSoundOnTheNewest() {
    let session = MultiviewSession(live: Fixture.live(5))
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(session.soundID, "v1")
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v5"])
  }

  func testLiveVideosAreOrderedNewestFirstWhateverOrderTheyArriveIn() {
    let shuffled = [Fixture.video("old", minutesAgo: 30), Fixture.video("new", minutesAgo: 1), Fixture.video("mid", minutesAgo: 9)]
    XCTAssertEqual(ids(MultiviewSession(live: shuffled)), ["new", "mid", "old"])
  }

  func testTwoLiveShowBoth() {
    let session = MultiviewSession(live: Fixture.live(2))
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.hiddenLive, [])
  }

  func testANamedVideoAmongTheShownGetsTheSoundWithoutMovingAnything() {
    let session = MultiviewSession(live: Fixture.live(5), soundOn: "v3")
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(session.soundID, "v3")
  }

  func testANamedVideoBeyondTheNewestFourTakesTheOldestOfThemAndHasTheSound() {
    let session = MultiviewSession(live: Fixture.live(6), soundOn: "v6")
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v6"])
    XCTAssertEqual(session.soundID, "v6")
    XCTAssertEqual(Set(session.hiddenLive.map(\.id)), ["v4", "v5"])
  }

  func testANamedVideoThatIsNotLiveFallsBackToTheNewest() {
    let session = MultiviewSession(live: Fixture.live(3), soundOn: "gone")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testTheVideoThePlayerWasShowingComesFirstAndHasTheSoundThenWhatIsLive() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: Fixture.live(5), first: recording)
    XCTAssertEqual(ids(session), ["rec", "v1", "v2", "v3"])
    XCTAssertEqual(session.soundID, "rec")
  }

  func testALiveVideoNamedFirstIsNeverShownTwice() {
    let session = MultiviewSession(live: Fixture.live(3), first: Fixture.live(3)[2])
    XCTAssertEqual(ids(session), ["v3", "v1", "v2"])
    XCTAssertEqual(session.soundID, "v3")
  }

  func testARecordingFirstWithFiveLiveShowsThreeLiveAndCountsTheTwoLeftOut() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: Fixture.live(5), first: recording)
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v4", "v5"])
  }

  func testNothingToShowIsEmpty() {
    let session = MultiviewSession(live: [])
    XCTAssertTrue(session.videos.isEmpty)
    XCTAssertNil(session.soundID)
    XCTAssertFalse(session.allFinished)
  }

  func testMovingToAPictureMovesTheSoundAtOnce() {
    var session = MultiviewSession(live: Fixture.live(4))
    XCTAssertTrue(session.hear("v3"))
    XCTAssertEqual(session.soundID, "v3")
    XCTAssertFalse(session.hear("v3"))
  }

  func testMovingToAnUnknownPictureChangesNothing() {
    var session = MultiviewSession(live: Fixture.live(2))
    XCTAssertFalse(session.hear("nope"))
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenTheOneWithTheSoundEndsTheSoundGoesToTheLastOneHeard() {
    var session = MultiviewSession(live: Fixture.live(4))
    session.hear("v2")
    session.hear("v3")
    XCTAssertEqual(session.finish("v3"), "v2")
    XCTAssertEqual(session.soundID, "v2")
    XCTAssertEqual(session.finish("v2"), "v1")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenNobodyElseWasHeardTheSoundGoesToTheFirstOneStillGoing() {
    var session = MultiviewSession(live: Fixture.live(3))
    XCTAssertEqual(session.finish("v1"), "v2")
    XCTAssertEqual(session.finish("v2"), "v3")
  }

  func testMovingToAnEndedPictureStillMovesTheSoundSoTheControlsActOnIt() {
    var session = MultiviewSession(live: Fixture.live(3))
    session.hear("v2")
    session.finish("v2")
    XCTAssertTrue(session.hear("v2"))
    XCTAssertEqual(session.soundID, "v2")
  }

  func testTheAutomaticMoveSkipsPicturesThatHaveEnded() {
    var session = MultiviewSession(live: Fixture.live(3))
    session.hear("v2")
    session.finish("v2")
    session.hear("v2")
    session.hear("v3")
    XCTAssertEqual(session.finish("v3"), "v1")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testAPictureThatEndsKeepsItsSpaceAndTheOthersKeepTheirs() {
    var session = MultiviewSession(live: Fixture.live(4))
    let before = (session.videos, session.frames)
    session.finish("v2")
    XCTAssertEqual(session.videos, before.0)
    XCTAssertEqual(session.frames, before.1)
    XCTAssertTrue(session.finished.contains("v2"))
  }

  func testAPictureThatDoesNotHaveTheSoundEndingMovesNothing() {
    var session = MultiviewSession(live: Fixture.live(3))
    XCTAssertNil(session.finish("v3"))
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenEveryPictureHasEndedThereIsNoSoundAndTheViewerLeaves() {
    var session = MultiviewSession(live: Fixture.live(2))
    XCTAssertFalse(session.allFinished)
    XCTAssertEqual(session.finish("v1"), "v2")
    XCTAssertNil(session.finish("v2"))
    XCTAssertTrue(session.allFinished)
    XCTAssertNil(session.soundID)
  }

  func testTwoStallsAcrossPicturesWithinAMinuteLowerEveryPictureToSevenTwenty() {
    var session = MultiviewSession(live: Fixture.live(2))
    XCTAssertEqual(session.maximumHeight, 1080)
    session.recordStall(at: Fixture.now)
    session.recordStall(at: Fixture.now.addingTimeInterval(59))
    XCTAssertEqual(session.maximumHeight, 720)
  }

  func testStallsMoreThanAMinuteApartChangeNothing() {
    var session = MultiviewSession(live: Fixture.live(2))
    session.recordStall(at: Fixture.now)
    session.recordStall(at: Fixture.now.addingTimeInterval(61))
    XCTAssertEqual(session.maximumHeight, 1080)
  }
}
