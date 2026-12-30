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

  /// A new start makes a new group, so which group there is says whether one was made.
  private func loads(_ rig: TogetherRig) -> ObjectIdentifier { ObjectIdentifier(rig.together.group) }

  func testAGroupOutOfStepAfterAStartIsStartedAgainOnce() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    await rig.turnOn()
    let first = loads(rig)
    rig.fake("b").position += 0.3
    await rig.play(1)
    XCTAssertEqual(loads(rig), first, "it compared before the videos had played for a second")
    await rig.play(1)
    let second = loads(rig)
    XCTAssertNotEqual(second, first)
    XCTAssertEqual(rig.clock("a"), rig.clock("b"), accuracy: 0.02)
    rig.fake("b").position += 0.3
    await rig.play(5)
    XCTAssertEqual(loads(rig), second, "a second new start was made")
  }

  func testAGroupInStepButNotWhereItWasSentIsStartedAgainThere() async throws {
    let rig = try await running()
    let group = loads(rig)
    rig.fake("a").seeksSucceed = false
    await rig.perform(.liftoff)
    let target = try XCTUnwrap(rig.together.run?.target)
    await rig.rig.advance(8.1)
    rig.fake("a").seeksSucceed = true
    XCTAssertEqual(rig.clock("a"), rig.clock("b"), accuracy: 0.02)
    await rig.play(2)
    XCTAssertNotEqual(loads(rig), group)
    XCTAssertEqual(rig.clock("a"), target, accuracy: 2)
    XCTAssertEqual(rig.clock("b"), target, accuracy: 2)
  }

  func testAVideoLeftOffByAPauseIsMovedOnce() async throws {
    let rig = try await running()
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    rig.model.togglePlayPause()
    rig.fake("a").holdsSeeks = false
    rig.fake("a").releaseHeldSeeks()
    await rig.rig.advance(0.05)
    rig.fake("b").position += 0.069
    await rig.rig.tick(2)
    XCTAssertEqual(rig.clock("a"), rig.clock("b"), accuracy: 0.02)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
    let moves = rig.movesByTheApp
    rig.fake("b").position += 0.069
    await rig.rig.tick(3)
    XCTAssertEqual(rig.movesByTheApp, moves, "a second try was made")
  }

  func testAVideoThatEndsLeavesAtOnceAndTheOthersPlayOn() async throws {
    let rig = try await running()
    rig.fake("b").pause()
    rig.fake("a").send(.ended)
    await settle()
    XCTAssertNil(rig.fake("a").group)
    XCTAssertTrue(rig.fake("b").wantsToPlay)
  }

  private func shortRunning() async throws -> TogetherRig {
    try await running([Flights.a, Flights.b, Flight(id: "s", leadIn: 40, hoursAgo: 4, duration: 100)])
  }

  func testComingBackPastAVideosEndEndsItBeforeTheOthersAreBrought() async throws {
    let rig = try await shortRunning()
    _ = rig.model.enterFullScreen("a")
    rig.set("a", clock: 200)
    rig.model.exitFullScreen()
    await settle()
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertNil(rig.fake("s").group)
    XCTAssertEqual(rig.clock("b"), 200, accuracy: 0.001)
  }

  func testAPauseMadeInFullScreenIsSentAsOneMoveToThatPlace() async throws {
    let rig = try await running()
    _ = rig.model.enterFullScreen("a")
    rig.set("a", clock: 200)
    rig.fake("a").pause()
    let moves = rig.movesByTheApp
    rig.model.exitFullScreen()
    await settle()
    await rig.rig.advance(0.05)
    XCTAssertEqual(rig.movesByTheApp, moves + 1)
    XCTAssertEqual(rig.clock("b"), 200, accuracy: 0.001)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
  }

  func testFullScreenOpenedDuringAJumpKeepsItsPlace() async throws {
    let rig = try await running()
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    _ = try XCTUnwrap(rig.model.enterFullScreen("b"))
    await settle()
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001, "it did not open where the jump goes")
    rig.set("b", clock: 200)
    rig.fake("a").releaseHeldSeeks()
    await rig.rig.advance(8.1)
    XCTAssertEqual(rig.clock("b"), 200, accuracy: 0.001)
  }

  func testAVideoThatEndsInTheBackgroundPlaysNothing() async throws {
    let rig = try await running()
    rig.model.scenePhaseChanged(.background)
    rig.fake("a").send(.ended)
    await settle()
    XCTAssertFalse(rig.fake("b").wantsToPlay)
  }

  func testAJumpThatTakesLongPutsTheCheckOffAndDoesNotSkipIt() async throws {
    let rig = try await running()
    await rig.perform(.liftoff)
    let group = loads(rig)
    rig.fake("b").position += 0.3
    rig.fake("b").state = .waiting
    await rig.play(8)
    XCTAssertEqual(loads(rig), group, "it compared a video that does not play")
    rig.fake("b").state = .playing
    await rig.play(2)
    XCTAssertNotEqual(loads(rig), group, "the check was skipped")
  }

  func testAStalledVideoDoesNotPauseTheOthersAndAPressGoesThroughOneOfThem() async throws {
    let rig = try await running()
    XCTAssertEqual(rig.model.soundID, "a")
    await rig.stall("a")
    XCTAssertTrue(rig.fake("b").wantsToPlay, "the others waited")
    var told: [String] = []
    for id in ["a", "b"] { rig.fake(id).log = { told.append("\($0) \(id)") } }
    await rig.perform(.liftoff)
    XCTAssertEqual(told, ["seek b", "play b"])
    rig.model.togglePlayPause()
    XCTAssertEqual(told.last, "pause b")
  }

  func testPauseAndPlayReachEveryPictureAndMoveNone() async throws {
    let rig = try await running()
    let moves = rig.movesByTheApp
    rig.model.togglePlayPause()
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
    rig.model.togglePlayPause()
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).wantsToPlay })
    XCTAssertEqual(rig.movesByTheApp, moves)
  }

  func testAPausePressedDuringAJumpIsSent() async throws {
    let rig = try await running()
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    rig.model.togglePlayPause()
    XCTAssertFalse(rig.fake("b").wantsToPlay, "the pause waited for the jump")
    rig.fake("a").releaseHeldSeeks()
    await rig.rig.advance(0.05)
    XCTAssertNil(rig.together.run)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
  }

  func testAfterHomeWithAFirstVideoWithoutDataTheOthersPlayAgain() async throws {
    let rig = try await running()
    await rig.stall("a")
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    await rig.rig.tick(1)
    XCTAssertTrue(rig.fake("a").wantsToPlay, "the video without data stayed paused")
  }

  func testAnInterruptionThatEndsWithoutResumingStaysPaused() async throws {
    let rig = try await running()
    let name = AVAudioSession.interruptionNotification
    NotificationCenter.default.post(
      name: name, object: nil,
      userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]
    )
    await settle()
    rig.fake("a").state = .paused
    rig.fake("b").state = .paused
    NotificationCenter.default.post(
      name: name, object: nil,
      userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue]
    )
    await settle()
    await rig.rig.tick(2)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
    rig.model.togglePlayPause()
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).wantsToPlay })
  }

  func testAnInterruptionThatEndsPlaysEveryPictureAgain() async throws {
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
    let playing = await waitUntil { ["a", "b"].allSatisfy { rig.fake($0).state == .playing } }
    XCTAssertTrue(playing)
  }

  func testComingBackFromTheBackgroundPlaysEveryPictureAgainWithoutLoadingIt() async throws {
    let rig = try await running()
    let group = loads(rig)
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    await settle()
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).state == .playing })
    XCTAssertEqual(loads(rig), group)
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
