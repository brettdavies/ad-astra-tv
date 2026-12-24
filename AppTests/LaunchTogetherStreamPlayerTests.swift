import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import XCTest

/// A correction is a second timed start on a player that is already playing; the real AVPlayer has to take it.
@MainActor
final class LaunchTogetherStreamPlayerTests: XCTestCase {
  private func silentSound(seconds: Int = 60) throws -> URL {
    let rate = 8000
    let byteCount = seconds * rate * 2
    var data = Data()
    func append(_ text: String) { data.append(Data(text.utf8)) }
    func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    append("RIFF")
    append(UInt32(36 + byteCount))
    append("WAVEfmt ")
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(rate))
    append(UInt32(rate * 2))
    append(UInt16(2))
    append(UInt16(16))
    append("data")
    append(UInt32(byteCount))
    data.append(Data(count: byteCount))
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    try data.write(to: url)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }

  private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0 ..< 5 where await waitUntil(condition) { return true }
    return false
  }

  func testASecondStartOnAPlayingPlayerMovesItToTheNewPlaceAndKeepsItPlaying() async throws {
    let player = StreamPlayer(hosts: nil)
    addTeardownBlock { @MainActor in player.close() }
    player.waitsToMinimizeStalling = false
    try player.load(silentSound(), isLive: false)
    let ready = await eventually { player.avPlayer.currentItem?.status == .readyToPlay }
    XCTAssertTrue(ready)
    let prerolled = await player.preroll()
    XCTAssertTrue(prerolled)

    player.start(at: 5, hostTime: player.hostTime + 0.2)
    let started = await eventually { player.position > 5.2 }
    XCTAssertTrue(started)

    player.start(at: 40, hostTime: player.hostTime + 0.2)
    let corrected = await eventually { player.position > 40.2 }
    XCTAssertTrue(corrected, "the correction did not move the player")
    XCTAssertEqual(player.state, .playing)
    XCTAssertTrue(player.wantsToPlay)
  }

  /// Starts a player `miss` seconds away from where the others are, corrects it to them, and returns how far from them it ends up.
  private func missAfterCorrecting(from miss: Double) async throws -> (error: Double, player: StreamPlayer) {
    let player = StreamPlayer(hosts: nil)
    addTeardownBlock { @MainActor in player.close() }
    player.waitsToMinimizeStalling = false
    try player.load(silentSound(), isLive: false)
    let ready = await eventually { player.avPlayer.currentItem?.status == .readyToPlay }
    XCTAssertTrue(ready)
    let prerolled = await player.preroll()
    XCTAssertTrue(prerolled)

    let origin = player.hostTime + 0.2
    player.start(at: 5 + miss, hostTime: origin)
    let started = await eventually { player.position > 5.5 + miss }
    XCTAssertTrue(started)

    let landing = player.hostTime + StepKeeper.headStart
    player.start(at: 5 + (landing - origin), hostTime: landing)
    let landed = await eventually { player.hostTime > landing + 0.5 }
    XCTAssertTrue(landed)
    let position = player.position
    let others = 5 + (player.hostTime - origin)
    return (position - others, player)
  }

  func testACorrectionOfATenthAheadLeavesItWithinTwoHundredthsOfItsPlaceAndPlaying() async throws {
    let result = try await missAfterCorrecting(from: 0.1)
    XCTAssertEqual(result.error, 0, accuracy: StepKeeper.toleranceSeconds)
    XCTAssertEqual(result.player.state, .playing)
    XCTAssertTrue(result.player.wantsToPlay)
  }

  func testACorrectionOfATenthBehindLeavesItWithinTwoHundredthsOfItsPlaceAndPlaying() async throws {
    let result = try await missAfterCorrecting(from: -0.1)
    XCTAssertEqual(result.error, 0, accuracy: StepKeeper.toleranceSeconds)
    XCTAssertEqual(result.player.state, .playing)
    XCTAssertTrue(result.player.wantsToPlay)
  }
}
