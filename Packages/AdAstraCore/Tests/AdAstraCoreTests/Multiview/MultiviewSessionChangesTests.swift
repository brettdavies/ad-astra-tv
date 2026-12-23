@testable import AdAstraCore
import XCTest

final class MultiviewSessionChangesTests: XCTestCase {
  private typealias Fixture = MultiviewFixture

  private func ids(_ session: MultiviewSession) -> [String] { session.videos.map(\.id) }

  private func session(_ live: Int, mode: MultiviewMode? = nil) -> MultiviewSession {
    MultiviewSession(live: Fixture.live(live), mode: mode)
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

  func testAddingAVideoThatWasSetAsideTakesItOffTheAsideList() {
    var session = session(4)
    session.hear("v2")
    session.keepTwo()
    XCTAssertTrue(session.aside.contains("v3"))
    session.add(Fixture.video("v3", minutesAgo: 3))
    XCTAssertFalse(session.aside.contains("v3"))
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

  func testTwoKeepsThePictureWithTheSoundAndTheOneHeardBeforeItInTheirOldOrder() {
    var session = session(4)
    session.hear("v3")
    XCTAssertEqual(session.keepTwo(), ["v2", "v4"])
    XCTAssertEqual(ids(session), ["v1", "v3"])
    XCTAssertEqual(session.soundID, "v3")
    XCTAssertEqual(session.aside, ["v2", "v4"])
    XCTAssertEqual(session.mode, .two)
  }

  func testTwoWithNobodyHeardBeforeKeepsTheFirstOtherPictureStillGoing() {
    var session = session(3)
    session.finish("v2")
    session.hear("v1")
    session.keepTwo()
    XCTAssertEqual(ids(session), ["v1", "v3"])
  }

  func testTwoWithTwoShowingChangesNothingButTheMode() {
    var session = session(2)
    XCTAssertEqual(session.keepTwo(), [])
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.mode, .two)
  }

  func testTwoForgetsTheEndedStateOfWhatItSetAside() {
    var session = session(4)
    session.finish("v4")
    session.hear("v1")
    session.hear("v2")
    session.keepTwo()
    XCTAssertFalse(session.finished.contains("v4"))
  }

  func testUpToFourBringsTheSetAsideBackFirstThenAddsLiveOnes() {
    var session = session(4)
    session.hear("v3")
    session.keepTwo()
    let candidates = Fixture.live(5) + [Fixture.video("v6", minutesAgo: 0.5)]
    let added = session.widen(using: candidates)
    XCTAssertEqual(added.map(\.id), ["v2", "v4"])
    XCTAssertEqual(ids(session), ["v1", "v3", "v2", "v4"])
    XCTAssertEqual(session.mode, .upToFour)
    XCTAssertEqual(session.aside, [])
  }

  func testUpToFourAddsLiveOnesWhenNothingWasSetAside() {
    var session = session(2, mode: .two)
    let added = session.widen(using: Fixture.live(5))
    XCTAssertEqual(added.map(\.id), ["v3", "v4"])
    XCTAssertEqual(session.mode, .upToFour)
  }

  func testUpToFourFillsOnlyTheRoomThereIs() {
    var session = session(3)
    XCTAssertEqual(session.widen(using: Fixture.live(5)).map(\.id), ["v4"])
    XCTAssertEqual(session.widen(using: Fixture.live(5)), [])
    XCTAssertEqual(session.videos.count, 4)
  }

  func testUpToFourWithNothingToAddAddsNothing() {
    var session = session(2, mode: .two)
    XCTAssertEqual(session.widen(using: Fixture.live(2)), [])
    XCTAssertEqual(ids(session), ["v1", "v2"])
    XCTAssertEqual(session.mode, .upToFour)
  }

  func testUpToFourUsesTheNewestCopyOfWhatWasSetAsideAndSkipsWhatIsGone() {
    var session = session(4)
    session.hear("v3")
    session.keepTwo()
    var newer = Fixture.video("v2", minutesAgo: 2)
    newer.streamURL = URL(string: "https://example.com/new-v2.m3u8")
    let added = session.widen(using: [newer, Fixture.video("v1", minutesAgo: 1), Fixture.video("v3", minutesAgo: 3)])
    XCTAssertEqual(added, [newer])
    XCTAssertEqual(session.videos.last, newer)
    XCTAssertEqual(session.aside, [])
  }

  func testUpToFourBringsBackASetAsideVideoThatHasSinceEnded() {
    var session = session(3)
    session.hear("v2")
    session.keepTwo()
    let ended = Fixture.video("v3", minutesAgo: 3, live: false)
    XCTAssertEqual(session.widen(using: [ended, Fixture.video("v1", minutesAgo: 1)]).map(\.id), ["v3"])
  }

  func testMakeLargePutsThePictureFirstAndKeepsTheOthersInOrder() {
    var session = session(3)
    session.hear("v3")
    session.makeLarge("v3")
    XCTAssertEqual(ids(session), ["v3", "v1", "v2"])
    XCTAssertEqual(session.soundID, "v3")
    session.makeLarge("nope")
    XCTAssertEqual(ids(session), ["v3", "v1", "v2"])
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
    XCTAssertEqual(session.moreLiveCount, 0)
    session.update(live: Fixture.live(4) + [Fixture.video("v9", minutesAgo: 0)])
    XCTAssertEqual(session.hiddenLive.map(\.id), ["v9"])
    XCTAssertEqual(session.moreLiveCount, 1)
    session.update(live: Fixture.live(4))
    XCTAssertEqual(session.moreLiveCount, 0)
  }

  func testTheMoreLiveLineFollowsWhatIsOnScreenNotWhatWasRemembered() {
    var session = MultiviewSession(live: Fixture.live(5), mode: .two)
    XCTAssertEqual(session.moreLiveCount, 0)
    session.add(Fixture.video("v3", minutesAgo: 3))
    XCTAssertEqual(session.shownMode, .upToFour)
    XCTAssertEqual(session.mode, .two)
    XCTAssertEqual(session.moreLiveCount, 2)
  }

  func testTheLineIsGoneAgainWhenOnlyTwoAreShown() {
    var session = session(4)
    session.update(live: Fixture.live(5))
    XCTAssertEqual(session.moreLiveCount, 1)
    session.keepTwo()
    XCTAssertEqual(session.moreLiveCount, 0)
  }
}
