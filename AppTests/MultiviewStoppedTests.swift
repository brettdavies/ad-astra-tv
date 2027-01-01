import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewStoppedTests: XCTestCase {
  func testAStoppedLivestreamIsNamedOnceAtTheStopAndOnceWhenItPlaysAgain() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    rig.show()
    await settle()
    rig.fake("v1").state = .waiting
    await rig.tick(3)
    XCTAssertTrue(rig.tile("v1").isReconnecting)
    XCTAssertEqual(rig.spoken.last, "Title v1 stopped. Reconnecting.")
    let atTheStop = rig.spoken.count
    await rig.tick(7)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertEqual(rig.spoken.count, atTheStop, "the stop was said again: \(rig.spoken)")

    rig.fake("v2").state = .waiting
    await rig.tick(3)
    rig.fake("v2").state = .playing
    rig.fake("v2").send(.state(.playing))
    await settle()
    XCTAssertFalse(rig.tile("v2").isReconnecting)
    XCTAssertEqual(rig.spoken.suffix(2), ["Title v2 stopped. Reconnecting.", "Title v2 is back."])
  }

  func testAJumpThatLoadsSlowlyIsNoStopUntilTheRetryBegins() async throws {
    let jumps: [@MainActor (TileModel) -> Void] = [
      { $0.watchFromStart() },
      {
        $0.pauseForBackground()
        $0.resumeFromBackground()
      },
    ]
    for (index, jump) in jumps.enumerated() {
      let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
      rig.start()
      rig.show()
      let player = rig.fake("v1")
      player.play()
      player.seekableRange = 0 ... 600
      await rig.tick()
      let before = rig.spoken

      jump(rig.tile("v1"))
      await settle()
      player.state = .waiting
      await rig.tick(4)
      XCTAssertFalse(rig.tile("v1").isReconnecting, "jump \(index) was shown as a stop")
      XCTAssertEqual(rig.spoken, before, "jump \(index) was said as a stop")
      await rig.tick(6)
      XCTAssertTrue(rig.tile("v1").isReconnecting, "the retry after jump \(index) was not shown")
      XCTAssertEqual(rig.spoken.last, "Title v1 stopped. Reconnecting.")
    }
  }

  func testAStopAfterAJumpHasPlayedIsNamedAsUsual() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    rig.show()
    rig.fake("v1").seekableRange = 0 ... 600
    rig.tile("v1").watchFromStart()
    await rig.tick()
    rig.fake("v1").state = .waiting
    await rig.tick(3)
    XCTAssertTrue(rig.tile("v1").isReconnecting)
  }

  func testPausingAStoppedLivestreamDoesNotSayItIsBackUntilItPlays() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    rig.show()
    await settle()
    rig.fake("v1").play()
    rig.fake("v1").state = .waiting
    await rig.tick(3)
    rig.tile("v1").togglePlayPause()
    await rig.tick()
    XCTAssertEqual(rig.spoken.last, "Title v1 stopped. Reconnecting.")
    rig.tile("v1").togglePlayPause()
    await rig.tick()
    XCTAssertEqual(rig.spoken.last, "Title v1 is back.")
  }

  func testAnEndedPictureShowsNoSpeaker() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    rig.show()
    await settle()
    XCTAssertTrue(line(under: rig.tile("v1")).showsSpeaker)
    rig.fake("v1").send(.ended)
    await settle()
    XCTAssertFalse(line(under: rig.tile("v1")).showsSpeaker)
  }

  private func line(under tile: TileModel) -> TileTitle {
    TileTitle(tile: tile, hasSound: true, width: 720, height: 60)
  }
}
