import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import XCTest

@MainActor
final class LaunchTogetherStepTests: XCTestCase {
  private func running(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, test: self)
    await rig.turnOn()
    await rig.play(60)
    return rig
  }

  func testNothingCorrectsWhileThePicturesJustPlayForFiveMinutes() async throws {
    let rig = try await running()
    await rig.play(300)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 1)
  }

  func testTheFirstCheckAfterTheStartWaitsForTheSettleWindowAndThenCorrectsAPictureThatIsOff() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    await rig.turnOn()
    rig.fake("b").position += 0.3
    await rig.play(1)
    XCTAssertEqual(rig.startsCount("b"), 1, "it compared inside the settle window")
    await rig.play(1)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testACorrectionKeepsTheLeaderOnItsOwnPlaceAndMovesTheOtherByTheMiss() async throws {
    let rig = try await running()
    let leader = rig.fake("a").position
    rig.fake("b").position += 0.3
    let other = rig.fake("b").position
    await rig.stall("b")
    XCTAssertEqual(rig.lastStart("a")?.seconds ?? 0, leader, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("b")?.seconds ?? 0, other - 0.3, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, 1061)
    XCTAssertEqual(rig.clock("a"), rig.clock("b"), accuracy: 1e-6)
  }

  func testAStallWithThePicturesAHundredthOffAlignsNothing() async throws {
    let rig = try await running()
    rig.fake("b").position += 0.01
    let before = (rig.fake("a").position, rig.fake("b").position)
    await rig.stall("b")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.lastStart("a")?.seconds ?? 0, before.0, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("b")?.seconds ?? 0, before.1, accuracy: 1e-6)
  }

  func testTwoCorrectionsInARowBothWork() async throws {
    let rig = try await running()
    rig.fake("b").position += 0.3
    await rig.stall("b")
    await rig.play(5)
    rig.fake("b").position -= 0.4
    let place = rig.fake("b").position
    await rig.stall("a")
    XCTAssertEqual(rig.startsCount("a"), 3)
    XCTAssertEqual(rig.lastStart("b")?.seconds ?? 0, place + 0.4, accuracy: 1e-6)
    XCTAssertEqual(rig.clock("a"), rig.clock("b"), accuracy: 1e-6)
  }

  func testMoreThanFiveSecondsOffStartsEverythingAgainAtTheSoundPicturesSecond() async throws {
    let rig = try await running()
    rig.fake("b").position += 6
    let jumps = rig.fake("b").dateTargets.count
    await rig.stall("b")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.fake("b").dateTargets.count, jumps, "the kept zero places it, with no jump by date")
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.place("a", atClock: 30))
    XCTAssertEqual(rig.lastStart("b")?.seconds, rig.place("b", atClock: 30))
    XCTAssertEqual(rig.lastStart("a")?.hostTime, 1061)
  }

  func testPausingAndPlayingStartsEveryPictureAtOneHostTimeAndAlignsTheOnesThatDrifted() async throws {
    let rig = try await running()
    rig.model.togglePlayPause()
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    XCTAssertFalse(rig.fake("b").wantsToPlay)
    rig.fake("b").position += 0.3
    let place = rig.fake("b").position
    rig.model.togglePlayPause()
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.lastStart("b")?.seconds ?? 0, place - 0.3, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, 1061)
    XCTAssertEqual(rig.lastStart("b")?.hostTime, 1061)
  }

  func testAnInterruptionThatEndsStartsEveryPictureTogetherAgain() async throws {
    let rig = try await running()
    NotificationCenter.default.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]
    )
    await settle()
    rig.fake("a").state = .paused
    rig.fake("b").state = .paused
    NotificationCenter.default.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue,
        AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue,
      ]
    )
    let started = await waitUntil { rig.startsCount("a") == 2 }
    XCTAssertTrue(started, "the pictures did not start through the shared start")
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
    XCTAssertFalse(try XCTUnwrap(rig.lastStart("b")).waited)
  }

  func testComingBackFromTheBackgroundStartsEveryPictureTogetherAgain() async throws {
    let rig = try await running()
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    await settle()
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
  }

  func testComingBackFromFullScreenComparesOnceAndCorrectsAPictureThatMoved() async throws {
    let rig = try await running()
    _ = rig.model.enterFullScreen("b")
    rig.fake("b").position += 0.3
    rig.model.exitFullScreen()
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 2)
    rig.fake("a").position += StepKeeper.headStart
    await rig.play(60)
    XCTAssertEqual(rig.startsCount("b"), 2)
  }

  func testComingBackFromFullScreenSavesNoPlace() async throws {
    let rig = try await running()
    _ = rig.model.enterFullScreen("b")
    rig.fake("b").position += 900
    rig.model.exitFullScreen()
    await rig.play(400)
    XCTAssertNil(rig.rig.places.place(for: "b"))
    XCTAssertNil(rig.rig.places.place(for: "a"))
  }
}
