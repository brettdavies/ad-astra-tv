@testable import AdAstraCore
import XCTest

final class MultiviewSessionTests: XCTestCase {
  private typealias Fixture = MultiviewFixture

  private func ids(_ session: MultiviewSession) -> [String] { session.videos.map(\.id) }

  func testFiveLiveTheFirstTimeShowTheNewestFourWithTheSoundOnTheNewest() {
    let session = MultiviewSession(live: Fixture.live(5), mode: nil)
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(session.soundID, "v1")
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v5"])
    XCTAssertEqual(session.moreLiveCount, 1)
  }

  func testTwoRememberedShowsTheNewestTwo() {
    let session = MultiviewSession(live: Fixture.live(5), mode: .two)
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.soundID, "v1")
    XCTAssertEqual(session.moreLiveCount, 0)
  }

  func testLiveVideosAreOrderedNewestFirstWhateverOrderTheyArriveIn() {
    let shuffled = [Fixture.video("old", minutesAgo: 30), Fixture.video("new", minutesAgo: 1), Fixture.video("mid", minutesAgo: 9)]
    XCTAssertEqual(ids(MultiviewSession(live: shuffled, mode: nil)), ["new", "mid", "old"])
  }

  func testThreeShowingWithinUpToFourUseTheThreeFrames() {
    let session = MultiviewSession(live: Fixture.live(3), mode: .upToFour)
    XCTAssertEqual(session.frames.count, 3)
    XCTAssertEqual(session.frames, TileLayout.frames(forPictures: 3))
  }

  func testTwoLiveShowBoth() {
    let session = MultiviewSession(live: Fixture.live(2), mode: nil)
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.hiddenLive, [])
  }

  func testANamedVideoAmongTheShownGetsTheSoundWithoutMovingAnything() {
    let session = MultiviewSession(live: Fixture.live(5), soundOn: "v3", mode: nil)
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(session.soundID, "v3")
  }

  func testANamedVideoBeyondTheNewestFourTakesTheOldestOfThemAndHasTheSound() {
    let session = MultiviewSession(live: Fixture.live(6), soundOn: "v6", mode: nil)
    XCTAssertEqual(ids(session), ["v1", "v2", "v3", "v6"])
    XCTAssertEqual(session.soundID, "v6")
    XCTAssertEqual(Set(session.hiddenLive.map(\.id)), ["v4", "v5"])
  }

  func testANamedVideoBeyondTheNewestTwoTakesTheOldestOfThem() {
    let session = MultiviewSession(live: Fixture.live(5), soundOn: "v5", mode: .two)
    XCTAssertEqual(ids(session), ["v1", "v5"])
    XCTAssertEqual(session.soundID, "v5")
  }

  func testANamedVideoThatIsNotLiveFallsBackToTheNewest() {
    let session = MultiviewSession(live: Fixture.live(3), soundOn: "gone", mode: nil)
    XCTAssertEqual(session.soundID, "v1")
  }

  func testTheVideoThePlayerWasShowingComesFirstAndHasTheSoundThenWhatIsLive() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: Fixture.live(5), first: recording, mode: nil)
    XCTAssertEqual(ids(session), ["rec", "v1", "v2", "v3"])
    XCTAssertEqual(session.soundID, "rec")
  }

  func testTheRememberedModeLimitsHowManyFollowTheFirstVideo() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: Fixture.live(5), first: recording, mode: .two)
    XCTAssertEqual(ids(session), ["rec", "v1"])
  }

  func testALiveVideoNamedFirstIsNeverShownTwice() {
    let session = MultiviewSession(live: Fixture.live(3), first: Fixture.live(3)[2], mode: nil)
    XCTAssertEqual(ids(session), ["v3", "v1", "v2"])
    XCTAssertEqual(session.soundID, "v3")
  }

  func testOneVideoAloneUsesTheFirstTwoFrame() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: [], first: recording, mode: nil)
    XCTAssertEqual(ids(session), ["rec"])
    XCTAssertEqual(session.frames.map(\.picture), [TileRect(x: 88, y: 277, width: 852, height: 479)])
  }

  func testARecordingFirstWithFiveLiveShowsThreeLiveAndCountsTheTwoLeftOut() {
    let recording = Fixture.video("rec", minutesAgo: 600, live: false)
    let session = MultiviewSession(live: Fixture.live(5), first: recording, mode: nil)
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v4", "v5"])
    XCTAssertEqual(session.moreLiveCount, 2)
  }

  func testNothingToShowIsEmpty() {
    let session = MultiviewSession(live: [], mode: nil)
    XCTAssertTrue(session.videos.isEmpty)
    XCTAssertNil(session.soundID)
    XCTAssertFalse(session.allFinished)
  }

  func testMovingToAPictureMovesTheSoundAtOnce() {
    var session = MultiviewSession(live: Fixture.live(4), mode: nil)
    XCTAssertTrue(session.hear("v3"))
    XCTAssertEqual(session.soundID, "v3")
    XCTAssertFalse(session.hear("v3"))
  }

  func testMovingToAnUnknownPictureChangesNothing() {
    var session = MultiviewSession(live: Fixture.live(2), mode: nil)
    XCTAssertFalse(session.hear("nope"))
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenTheOneWithTheSoundEndsTheSoundGoesToTheLastOneHeard() {
    var session = MultiviewSession(live: Fixture.live(4), mode: nil)
    session.hear("v2")
    session.hear("v3")
    XCTAssertEqual(session.finish("v3"), "v2")
    XCTAssertEqual(session.soundID, "v2")
    XCTAssertEqual(session.finish("v2"), "v1")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenNobodyElseWasHeardTheSoundGoesToTheFirstOneStillGoing() {
    var session = MultiviewSession(live: Fixture.live(3), mode: nil)
    XCTAssertEqual(session.finish("v1"), "v2")
    XCTAssertEqual(session.finish("v2"), "v3")
  }

  func testMovingToAnEndedPictureStillMovesTheSoundSoTheControlsActOnIt() {
    var session = MultiviewSession(live: Fixture.live(3), mode: nil)
    session.hear("v2")
    session.finish("v2")
    XCTAssertTrue(session.hear("v2"))
    XCTAssertEqual(session.soundID, "v2")
  }

  func testTheAutomaticMoveSkipsPicturesThatHaveEnded() {
    var session = MultiviewSession(live: Fixture.live(3), mode: nil)
    session.hear("v2")
    session.finish("v2")
    session.hear("v2")
    session.hear("v3")
    XCTAssertEqual(session.finish("v3"), "v1")
    XCTAssertEqual(session.soundID, "v1")
  }

  func testAPictureThatEndsKeepsItsSpaceAndTheOthersKeepTheirs() {
    var session = MultiviewSession(live: Fixture.live(4), mode: nil)
    let before = (session.videos, session.frames)
    session.finish("v2")
    XCTAssertEqual(session.videos, before.0)
    XCTAssertEqual(session.frames, before.1)
    XCTAssertTrue(session.finished.contains("v2"))
  }

  func testAPictureThatDoesNotHaveTheSoundEndingMovesNothing() {
    var session = MultiviewSession(live: Fixture.live(3), mode: nil)
    XCTAssertNil(session.finish("v3"))
    XCTAssertEqual(session.soundID, "v1")
  }

  func testWhenEveryPictureHasEndedThereIsNoSoundAndTheViewerLeaves() {
    var session = MultiviewSession(live: Fixture.live(2), mode: nil)
    XCTAssertFalse(session.allFinished)
    XCTAssertEqual(session.finish("v1"), "v2")
    XCTAssertNil(session.finish("v2"))
    XCTAssertTrue(session.allFinished)
    XCTAssertNil(session.soundID)
  }

  func testAPictureKnowsItsPlaceForTheSpokenLabel() {
    let session = MultiviewSession(live: Fixture.live(4), mode: nil)
    XCTAssertEqual(session.index(of: "v2"), 1)
    XCTAssertNil(session.index(of: "nope"))
  }

  func testTwoStallsAcrossPicturesWithinAMinuteLowerEveryPictureToSevenTwenty() {
    var session = MultiviewSession(live: Fixture.live(2), mode: nil)
    XCTAssertEqual(session.maximumHeight, 1080)
    session.recordStall(at: Fixture.now)
    session.recordStall(at: Fixture.now.addingTimeInterval(59))
    XCTAssertEqual(session.maximumHeight, 720)
  }

  func testStallsMoreThanAMinuteApartChangeNothing() {
    var session = MultiviewSession(live: Fixture.live(2), mode: nil)
    session.recordStall(at: Fixture.now)
    session.recordStall(at: Fixture.now.addingTimeInterval(61))
    XCTAssertEqual(session.maximumHeight, 1080)
  }
}
