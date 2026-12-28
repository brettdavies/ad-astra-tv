import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsJumpTests: XCTestCase {
  private let landing = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", confirmed: true)

  private func finish(_ rig: MomentsRig) async {
    let done = await waitUntil { rig.fixture.player.dateTargets.count + rig.fixture.player.seekTargets.count > 0 }
    XCTAssertTrue(done, "no seek was made")
    await settle()
  }

  func testChoosingLiftoffJumpsByDateTenSecondsEarlyAndLandsOnIt() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    tab.select("liftoff")
    await finish(rig)
    XCTAssertEqual(rig.fixture.player.dateTargets, [rig.liftoff.addingTimeInterval(-20)])
    XCTAssertEqual(rig.fixture.player.position, MomentsData.liftoffOffset - 20, accuracy: 0.001)
  }

  func testChoosingAMomentWhilePausedPlaysFromIt() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    rig.fixture.player.pause()
    tab.select("liftoff")
    await finish(rig)
    XCTAssertEqual(rig.fixture.player.state, .playing)
  }

  func testStartOnARecordingGoesToZero() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    tab.select("start")
    await finish(rig)
    XCTAssertEqual(rig.fixture.player.seekTargets, [0])
  }

  func testStartOnLiveGoesToTheLowerEndOfTheSeekableRange() async throws {
    let rig = try MomentsRig.make(video: .flown(live: true), test: self)
    rig.fixture.player.seekableRange = 120 ... 1620
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1620)
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.start.addingTimeInterval(-600)))
    await rig.startCatalog()
    rig.startAndAttach(at: 1620)
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    let tab = try XCTUnwrap(rig.tab)
    tab.select("start")
    await finish(rig)
    XCTAssertEqual(rig.fixture.player.seekTargets, [120])
  }

  func testAMomentsFileJumpUsesPlainSecondsTenEarly() async throws {
    let address = try XCTUnwrap(URL(string: "https://catalog.example/v1/videos/sample-3/moments.json"))
    let rig = try MomentsRig.make(video: .listed(momentsURL: address), test: self)
    rig.serve(MomentsData.moments([("Opening", 0), ("Demo", 300)]), for: address)
    rig.fixture.startAndAttach()
    await rig.tick()
    let loaded = await waitUntil { rig.fixture.services.launches.momentsFile("sample-3") != nil }
    XCTAssertTrue(loaded)
    await rig.tick()
    try XCTUnwrap(rig.tab).select("moment-1")
    await finish(rig)
    XCTAssertEqual(rig.fixture.player.seekTargets, [290])
    XCTAssertTrue(rig.fixture.player.dateTargets.isEmpty)
  }

  func testLeavingFourMinutesAfterAJumpKeepsTheOldPlaceAndFiveMinutesSavesTheNewOne() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab(events: [landing])
    await rig.tick(10)
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100)

    tab.select("liftoff")
    await finish(rig)
    await rig.tick(240)
    rig.fixture.model.close()
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100, "leaving at 4 minutes moved the saved place")
  }

  func testFiveMinutesAfterAJumpTheNewPlaceIsSaved() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    await rig.tick(10)
    tab.select("liftoff")
    await finish(rig)
    await rig.tick(310)
    XCTAssertEqual(rig.places.place(for: "sample-1") ?? 0, MomentsData.liftoffOffset - 20, accuracy: 0.5)
  }

  func testAFailedJumpLeavesThePlacePolicyAsItWas() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    rig.fixture.player.seeksSucceed = false
    tab.select("liftoff")
    await finish(rig)
    await rig.tick(12)
    XCTAssertNotNil(rig.places.place(for: "sample-1"), "the policy was replaced by a failed jump")
  }

  func testPressesWhileAJumpRunsAreIgnoredAndOneJumpSetsThePolicyOnce() async throws {
    let rig = try MomentsRig.make(test: self)
    let gated = rig.install(GatedPlayer())
    let spy = PolicySpy(rig.fixture.model)
    let jump = MomentsJump(context: spy)
    let liftoff = try XCTUnwrap(rig.moments().first { $0.id == "liftoff" })
    jump.start(liftoff)
    let held = await waitUntil { gated.isHolding }
    XCTAssertTrue(held)
    jump.start(liftoff)
    try jump.start(XCTUnwrap(rig.moments().first))
    XCTAssertEqual(gated.seeks, 1)
    gated.release()
    let done = await waitUntil { !jump.isRunning }
    XCTAssertTrue(done)
    XCTAssertEqual(spy.policies, [.after(seconds: 300)])
    XCTAssertEqual(spy.holds, [true, false], "saves were held before the seek and released when it ended")
  }

  func testClosingDuringAJumpCancelsItAndSetsNoPolicy() async throws {
    let rig = try MomentsRig.make(test: self)
    let gated = rig.install(GatedPlayer())
    let spy = PolicySpy(rig.fixture.model)
    let jump = MomentsJump(context: spy)
    try jump.start(XCTUnwrap(rig.moments().first { $0.id == "liftoff" }))
    let held = await waitUntil { gated.isHolding }
    XCTAssertTrue(held)
    jump.close()
    gated.release()
    await settle()
    XCTAssertTrue(spy.policies.isEmpty)
    XCTAssertEqual(spy.holds, [true, false])
    XCTAssertFalse(jump.isRunning)
  }

  func testAPlayerSwappedDuringAJumpSetsNoPolicy() async throws {
    let rig = try MomentsRig.make(test: self)
    let gated = rig.install(GatedPlayer())
    let spy = PolicySpy(rig.fixture.model)
    let jump = MomentsJump(context: spy)
    try jump.start(XCTUnwrap(rig.moments().first { $0.id == "liftoff" }))
    let held = await waitUntil { gated.isHolding }
    XCTAssertTrue(held)
    rig.fixture.model.swapPlayer(to: FakePlayer())
    gated.release()
    await settle()
    XCTAssertTrue(spy.policies.isEmpty)
    XCTAssertEqual(spy.holds, [true, false])
  }

  func testAJumpThatFailsSetsNoPolicyAndALaterOneMayStart() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.fixture.player.seeksSucceed = false
    let spy = PolicySpy(rig.fixture.model)
    let jump = MomentsJump(context: spy)
    let liftoff = try XCTUnwrap(rig.moments().first { $0.id == "liftoff" })
    jump.start(liftoff)
    let done = await waitUntil { !jump.isRunning }
    XCTAssertTrue(done)
    XCTAssertTrue(spy.policies.isEmpty)
    XCTAssertEqual(spy.holds, [true, false])
    rig.fixture.player.seeksSucceed = true
    jump.start(liftoff)
    let again = await waitUntil { !jump.isRunning && !spy.policies.isEmpty }
    XCTAssertTrue(again)
    XCTAssertEqual(spy.policies, [.after(seconds: 300)])
    XCTAssertEqual(spy.holds, [true, false, true, false])
  }
}
