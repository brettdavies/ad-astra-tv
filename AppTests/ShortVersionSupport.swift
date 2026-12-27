import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
struct ShortVersionRig {
  static let landing = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", confirmed: true)
  static let separation = MomentsData.event("Stage Separation", at: 140, kind: "stage-separation")

  let moments: MomentsRig
  let spy: PolicySpy
  let feature: ShortVersion
  let announced: Announced
  private(set) var standing = 0

  var player: FakePlayer { moments.fixture.player }
  var nameShown: String? { feature.state.name }
  var chrome: PlayerChrome { feature.chrome }
  var places: SavedPlaces { moments.places }
  var requests: RequestLog { moments.fixture.requests }
  var time: ManualTime { moments.fixture.time }

  static func make(
    live: Bool = false, events: [[String: Any]] = [landing], dated: Bool = true, test: XCTestCase
  ) async throws -> ShortVersionRig {
    let moments = try MomentsRig.make(video: .flown(live: live), features: [], test: test)
    let player = moments.fixture.player
    if live {
      player.seekableRange = 0 ... 2000
      player.duration = nil
      player.position = 1990
      if dated { player.dateOrigin = moments.start.addingTimeInterval(-1990) }
    } else {
      moments.playPastLaunch()
      player.position = 100
    }
    player.play()
    moments.serveCatalog()
    let liftoff = live ? moments.start.addingTimeInterval(-1500) : moments.liftoff
    moments.serveLaunch(MomentsData.launch(now: moments.now, liftoff: liftoff, events: events))
    await moments.startCatalog()
    moments.fixture.services.preferences.partsHints = ShortVersion.hintLimit
    let spy = PolicySpy(moments.fixture.model)
    let announced = Announced()
    ShortVersion.announce = { announced.words.append($0) }
    test.addTeardownBlock { @MainActor in ShortVersion.announce = { Announcer.post($0) } }
    let feature = ShortVersion(context: spy)
    var rig = ShortVersionRig(moments: moments, spy: spy, feature: feature, announced: announced)
    test.addTeardownBlock { @MainActor in feature.close() }
    if live, !dated { await moments.waitForFile() } else { await rig.waitForOffer() }
    await settle()
    rig.standing = moments.fixture.time.pendingSleepers
    return rig
  }

  func waitForOffer() async {
    let loaded = await waitUntil {
      feature.handle(.tick)
      return feature.chrome.overlay != nil
    }
    XCTAssertTrue(loaded, "the reel was not offered")
  }

  func press(_ action: InfoAction) async {
    chrome.infoActions[action]?()
    await finishFades()
  }

  func tick(_ seconds: Int = 1) async {
    for _ in 0 ..< seconds {
      player.advance(by: 1)
      feature.handle(.tick)
      await finishFades()
    }
  }

  func skip(forward: Bool) async {
    feature.handle(.skip(forward: forward))
    await finishFades()
  }

  func waitForFade() async {
    let started = await waitUntil { time.pendingSleepers > standing }
    XCTAssertTrue(started, "the reel did not start a fade")
  }

  func finishFades() async {
    for _ in 0 ..< 200 {
      await settle()
      guard time.pendingSleepers > standing else { break }
      await time.advance(by: ReelPlayer.fadeSeconds)
    }
  }
}

@MainActor
final class Announced {
  var words: [String] = []
}
