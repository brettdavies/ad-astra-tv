import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewBringBackTests: XCTestCase {
  func testARemovedVideoOlderThanTheRowsNewestComesFirstWithTheFocusUntilAnotherIsAdded() async throws {
    let old = MultiviewVideos.video("oldest", minutesAgo: 9000, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(1), first: old, test: self)
    rig.start()
    rig.show()
    await rig.publish(rig.entries(live: 1, others: (1 ... 25).map { "old\($0)" }) + [rig.ended("oldest", minutes: 9000)])
    rig.model.downPressed(on: "oldest")
    XCTAssertFalse(rig.model.controls.row.contains { $0.id == "oldest" })

    rig.model.perform(.remove)

    XCTAssertEqual(rig.model.controls.row.first?.id, "oldest")
    XCTAssertEqual(rig.model.controls.row.count, ControlRules.rowLimit)
    XCTAssertEqual(rig.model.focusRequest?.target, .row("oldest"))
    try rig.model.addLater(XCTUnwrap(rig.model.controls.row.last))
    XCTAssertFalse(rig.model.controls.row.contains { $0.id == "oldest" })
  }

  func testAVideoBroughtStraightBackLinesUpAgainWhereTheOtherOneIs() async throws {
    let cases: [(mode: TogetherMode, isPaused: Bool)] = [(.launch, false), (.launch, true), (.land(.booster), false)]
    for (mode, isPaused) in cases {
      let name = "\(mode), paused \(isPaused)"
      let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.b], test: self)
      if mode == .launch { await rig.turnOn() } else { await rig.land() }
      await rig.play(100)
      if isPaused { rig.model.togglePlayPause() }
      rig.model.openControls(.first)
      await rig.perform(.remove)
      XCTAssertFalse(rig.together.isOn, name)
      let place = rig.fake("b").position

      try await rig.add(LandFlights.a)
      await rig.rig.advance(1)

      let isOn = await waitUntil { rig.together.isOn && rig.together.run == nil }
      XCTAssertTrue(isOn, name)
      XCTAssertEqual(rig.together.mode, mode, name)
      XCTAssertEqual(rig.fake("b").position, place, accuracy: 1, name)
      let clocks = mode == .launch ? ["a", "b"].map { rig.clock($0) } : ["a", "b"].map { rig.landingClock($0) }
      XCTAssertEqual(clocks[0], clocks[1], accuracy: 0.1, name)
      XCTAssertEqual(rig.fake("a").wantsToPlay, !isPaused, name)
      XCTAssertEqual(rig.fake("b").wantsToPlay, !isPaused, name)
      await rig.rig.tick(1)
      XCTAssertTrue(rig.together.readout.isVisible, name)
    }
  }

  func testTheModeComingBackMovesTheFocusFromACardThatLeftToItsOwnButtonAndTheRefilledRowLeavesItThere() async throws {
    for (mode, button) in [(TogetherMode.launch, ControlButton.liftoff), (.land(.booster), .landing)] {
      let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.b], also: [LandFlights.e], test: self)
      if mode == .launch { await rig.turnOn() } else { await rig.land() }
      await rig.play(100)
      rig.model.openControls(.first)
      await rig.perform(.remove)
      rig.offer(LandFlights.a)
      rig.model.addLater(LandFlights.a.video)
      rig.model.focusMoved(to: .row("e"))
      await rig.rig.advance(1)

      let isOn = await waitUntil { rig.together.isOn }
      XCTAssertTrue(isOn, "\(mode)")
      XCTAssertEqual(rig.model.focusRequest?.target, .button(button), "\(mode)")
      rig.model.focusMoved(to: .button(button))
      let request = rig.model.focusRequest
      await rig.rig.tick(2)
      XCTAssertEqual(rig.model.controls.row.map(\.id), ["e"], "\(mode)")
      XCTAssertEqual(rig.model.focusRequest, request, "\(mode): the focus moved again")
    }
  }
}
